import sys
import unittest
import uuid
from unittest.mock import AsyncMock, MagicMock, patch

# Ensure test mocks for optional dependencies in local environment
if "pydantic_settings" not in sys.modules:
    try:
        import pydantic_settings
    except ImportError:
        class _MockBaseSettings:
            def __init__(self, **kwargs):
                self.CONTEXT_BUDGET_TOKENS = 12000
                self.APP_NAME = "Unotusk"
                self.APP_ENV = "development"
                self.LLM_PROVIDER = "offline"

        mock_ps = MagicMock()
        mock_ps.BaseSettings = _MockBaseSettings
        mock_ps.SettingsConfigDict = MagicMock()
        sys.modules["pydantic_settings"] = mock_ps

if "httpx" not in sys.modules:
    try:
        import httpx
    except ImportError:
        mock_httpx = MagicMock()
        mock_httpx.AsyncClient = MagicMock()
        sys.modules["httpx"] = mock_httpx

from apps.api.src.models.file import RepositoryFile
from apps.api.src.models.symbol import CodeSymbol
from apps.api.src.services.llm.base import GroundedAnswer
from apps.api.src.services.llm.citation_verifier import (
    ASTCitationVerifier,
    CitationReference,
    StreamCitationValidator,
)


class TestASTCitationVerifier(unittest.IsolatedAsyncioTestCase):
    def test_extract_citations_comprehensive(self):
        text = (
            "Here is `src/billing/service.py#L45-L78` and also `src/billing/service.py#L12`.\n"
            "Check [Payment](src/payment/processor.ts:10-50) and `package-lock.json:1-100`.\n"
            "Single line: `src/main.py:25`.\n"
            "Ignore URL: https://github.com/org/repo/blob/main/service.py:100-200.\n"
            "Ignore timestamp: The server restarted at 12:30:45 today.\n"
            "Backslash normalization: `src\\auth\\guard.dart#L5-L15`."
        )

        citations = ASTCitationVerifier.extract_citations(text)
        self.assertEqual(len(citations), 6)

        # Verify first citation
        c0 = citations[0]
        self.assertEqual(c0.file_path, "src/billing/service.py")
        self.assertEqual(c0.start_line, 45)
        self.assertEqual(c0.end_line, 78)
        self.assertEqual(c0.raw, "src/billing/service.py#L45-L78")

        # Verify single line with #
        c1 = citations[1]
        self.assertEqual(c1.file_path, "src/billing/service.py")
        self.assertEqual(c1.start_line, 12)
        self.assertEqual(c1.end_line, 12)

        # Verify markdown link with colon
        c2 = citations[2]
        self.assertEqual(c2.file_path, "src/payment/processor.ts")
        self.assertEqual(c2.start_line, 10)
        self.assertEqual(c2.end_line, 50)

        # Verify json file with colon
        c3 = citations[3]
        self.assertEqual(c3.file_path, "package-lock.json")
        self.assertEqual(c3.start_line, 1)
        self.assertEqual(c3.end_line, 100)

        # Verify single line with colon
        c4 = citations[4]
        self.assertEqual(c4.file_path, "src/main.py")
        self.assertEqual(c4.start_line, 25)
        self.assertEqual(c4.end_line, 25)

        # Verify backslash normalization
        c5 = citations[5]
        self.assertEqual(c5.file_path, "src/auth/guard.dart")
        self.assertEqual(c5.start_line, 5)
        self.assertEqual(c5.end_line, 15)

    def test_tier_1_in_memory_verification_valid(self):
        text = "The logic is in `src/billing/service.py#L50-L70`."
        evidence_items = [
            {
                "type": "code",
                "file": "src/billing/service.py",
                "lines": "45-78",
                "symbol": "PaymentService.process",
                "snippet": "def process(): pass",
            }
        ]

        sanitized, diagnostics = ASTCitationVerifier.verify_and_sanitize(
            content=text,
            evidence_items=evidence_items,
            strip_hallucinated_lines=True,
        )

        # Line numbers should remain intact because citation falls within retrieved evidence
        self.assertEqual(sanitized, text)
        self.assertEqual(diagnostics["total_citations_found"], 1)
        self.assertEqual(diagnostics["verified_count"], 1)
        self.assertEqual(diagnostics["hallucinated_lines_stripped"], 0)
        self.assertEqual(diagnostics["verification_rate"], 1.0)

        detail = diagnostics["details"][0]
        self.assertTrue(detail["is_valid"])
        self.assertEqual(detail["status"], "VERIFIED_MEMORY")
        self.assertEqual(detail["matched_symbol"], "PaymentService.process")

    async def test_tier_2_database_verification_valid_ast_symbol(self):
        snapshot_id = uuid.uuid4()
        file_id = uuid.uuid4()

        mock_file = MagicMock(spec=RepositoryFile)
        mock_file.id = file_id
        mock_file.snapshot_id = snapshot_id
        mock_file.path = "src/billing/service.py"
        mock_file.filename = "service.py"
        mock_file.line_count = 150

        mock_symbol = MagicMock(spec=CodeSymbol)
        mock_symbol.file_id = file_id
        mock_symbol.name = "execute_refund"
        mock_symbol.start_line = 40
        mock_symbol.end_line = 90

        mock_session = AsyncMock()
        files_result = MagicMock()
        files_result.scalars.return_value.all.return_value = [mock_file]
        symbols_result = MagicMock()
        symbols_result.scalars.return_value.all.return_value = [mock_symbol]
        chunks_result = MagicMock()
        chunks_result.all.return_value = []

        mock_session.execute.side_effect = [files_result, symbols_result, chunks_result]

        text = "See implementation in `src/billing/service.py#L45-L78`."
        sanitized, diagnostics = await ASTCitationVerifier.verify_and_sanitize_async(
            content=text,
            snapshot_id=snapshot_id,
            session=mock_session,
            evidence_items=None,  # No memory cache -> forces Tier 2 DB lookup
            strip_hallucinated_lines=True,
        )

        self.assertEqual(sanitized, text)
        self.assertEqual(diagnostics["verified_count"], 1)
        self.assertEqual(diagnostics["hallucinated_lines_stripped"], 0)

        detail = diagnostics["details"][0]
        self.assertTrue(detail["is_valid"])
        self.assertEqual(detail["status"], "VERIFIED_AST_SYMBOL")
        self.assertEqual(detail["matched_symbol"], "execute_refund")

    async def test_tier_2_database_strips_hallucinated_line_numbers(self):
        snapshot_id = uuid.uuid4()
        file_id = uuid.uuid4()

        # File only has 60 lines!
        mock_file = MagicMock(spec=RepositoryFile)
        mock_file.id = file_id
        mock_file.snapshot_id = snapshot_id
        mock_file.path = "src/billing/service.py"
        mock_file.filename = "service.py"
        mock_file.line_count = 60

        mock_session = AsyncMock()
        files_result = MagicMock()
        files_result.scalars.return_value.all.return_value = [mock_file]
        symbols_result = MagicMock()
        symbols_result.scalars.return_value.all.return_value = []
        chunks_result = MagicMock()
        chunks_result.all.return_value = []

        mock_session.execute.side_effect = [files_result, symbols_result, chunks_result]

        # LLM cited lines 250-300 in a 60 line file!
        text = (
            "The feature is handled in `src/billing/service.py#L250-L300` and "
            "[Billing](src/billing/service.py#L400-L450)."
        )
        sanitized, diagnostics = await ASTCitationVerifier.verify_and_sanitize_async(
            content=text,
            snapshot_id=snapshot_id,
            session=mock_session,
            evidence_items=None,
            strip_hallucinated_lines=True,
        )

        # Hallucinated line numbers must be stripped leaving valid file paths
        expected = (
            "The feature is handled in `src/billing/service.py` and "
            "[Billing](src/billing/service.py)."
        )
        self.assertEqual(sanitized, expected)
        self.assertEqual(diagnostics["total_citations_found"], 2)
        self.assertEqual(diagnostics["verified_count"], 0)
        self.assertEqual(diagnostics["hallucinated_lines_stripped"], 2)
        self.assertEqual(diagnostics["verification_rate"], 0.0)

        for d in diagnostics["details"]:
            self.assertFalse(d["is_valid"])
            self.assertEqual(d["status"], "HALLUCINATED_LINE_RANGE")
            self.assertEqual(d["sanitized_to"], "src/billing/service.py")

    async def test_tier_2_database_nonexistent_file_flagged(self):
        snapshot_id = uuid.uuid4()
        mock_session = AsyncMock()
        files_result = MagicMock()
        files_result.scalars.return_value.all.return_value = []
        mock_session.execute.return_value = files_result

        text = "Refer to `src/nonexistent/imaginary.py#L10-L20`."
        sanitized, diagnostics = await ASTCitationVerifier.verify_and_sanitize_async(
            content=text,
            snapshot_id=snapshot_id,
            session=mock_session,
            evidence_items=None,
            strip_hallucinated_lines=True,
        )

        # Hallucinated lines stripped, unverified file flagged
        self.assertEqual(sanitized, "Refer to `src/nonexistent/imaginary.py`.")
        self.assertEqual(diagnostics["total_citations_found"], 1)
        self.assertEqual(diagnostics["verified_count"], 0)
        self.assertIn("src/nonexistent/imaginary.py", diagnostics["unverified_files"])

    def test_stream_citation_validator_flow(self):
        evidence_items = [
            {
                "file": "src/billing/service.py",
                "lines": "45-78",
                "symbol": "PaymentService",
            }
        ]

        validator = StreamCitationValidator(
            evidence_items=evidence_items,
            strip_hallucinated_lines=True,
        )

        # Feed chunks across token boundaries
        c1 = validator.process_chunk("Here is `src/billing/service.py#L50-L70` and ")
        c2 = validator.process_chunk("hallucinated `src/billing/service.py#L900-L950` end")
        c3 = validator.flush()

        full_output = c1 + c2 + c3
        self.assertIn("`src/billing/service.py#L50-L70`", full_output)
        # The hallucinated line range 900-950 should be stripped
        self.assertNotIn("service.py#L900-L950", full_output)
        self.assertIn("`src/billing/service.py`", full_output)

    async def test_project_context_engine_citation_verification_integration(self):
        from apps.api.src.services.context_engine.engine import ProjectContextEngine

        snapshot_id = uuid.uuid4()
        session = AsyncMock()

        def execute_side_effect(stmt):
            mock_res = MagicMock()
            mock_res.scalars.return_value.all.return_value = []
            mock_res.all.return_value = []
            return mock_res

        session.execute.side_effect = execute_side_effect

        raw_llm_answer = GroundedAnswer(
            content=(
                "Valid: `src/billing/service.py#L50-L70`.\n"
                "Hallucinated: `src/ghost/phantom.py#L800-L900`."
            ),
            evidence=[],
            related_entities=[],
            confidence="HIGH",
            debug_signals={},
        )

        mock_llm = MagicMock()
        mock_llm.generate_grounded_answer = AsyncMock(return_value=raw_llm_answer)

        engine = ProjectContextEngine(llm_provider=mock_llm)

        mock_retriever = AsyncMock()
        mock_retriever.return_value = []

        with patch("apps.api.src.services.context_engine.retriever.MultiSignalRetriever.retrieve_candidates", mock_retriever):
            answer = await engine.investigate(
                session=session,
                snapshot_id=snapshot_id,
                question="How does billing work?",
                enable_star_rag=False,
                enable_structure_aware_star_rag=False,
            )

        # Ensure citation verification was attached to debug_signals
        self.assertIn("citation_verification", answer.debug_signals)
        citation_diag = answer.debug_signals["citation_verification"]
        self.assertEqual(citation_diag["total_citations_found"], 2)

        # Hallucinated line range should be stripped from final content
        self.assertNotIn("phantom.py#L800-L900", answer.content)
        self.assertIn("`src/ghost/phantom.py`", answer.content)


if __name__ == "__main__":
    unittest.main()
