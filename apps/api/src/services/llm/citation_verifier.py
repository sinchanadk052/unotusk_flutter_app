import logging
import re
import uuid
from dataclasses import dataclass
from typing import Any

from sqlalchemy import or_, select
from sqlalchemy.ext.asyncio import AsyncSession

logger = logging.getLogger(__name__)

KNOWN_CODE_EXTENSIONS: set[str] = {
    "py", "ts", "tsx", "js", "jsx", "dart", "go", "java", "kt", "rs",
    "c", "cpp", "h", "hpp", "cs", "rb", "php", "swift", "json", "yaml",
    "yml", "toml", "md", "sql", "html", "css", "scss", "sass", "vue",
    "svelte", "sh", "bash", "proto", "graphql", "sqlx",
}

# Regex to match markdown citations like:
# - src/billing/service.py#L45-L78
# - src/billing/service.py#L45
# - package-lock.json:1-100
# - src/components/hero/Birds.module.css:1-32
# - src/index.ts:15
CITATION_PATTERN = re.compile(
    r'(?<![a-zA-Z0-9_])'
    r'(?P<file>(?:[a-zA-Z0-9_.-]+[/\\])*[a-zA-Z0-9_.-]+\.(?P<ext>[a-zA-Z0-9_-]+))'
    r'(?P<sep>[:#])(?:L|l)?'
    r'(?P<start>\d+)'
    r'(?:-(?:L|l)?(?P<end>\d+))?'
    r'(?![a-zA-Z0-9_])'
)


@dataclass
class CitationReference:
    """Represents a code line or file citation extracted from LLM text."""
    raw: str
    file_path: str
    start_line: int
    end_line: int
    span: tuple[int, int]
    is_valid: bool = False
    status: str = "PENDING"
    # Status codes:
    # - VERIFIED_MEMORY: Confirmed in retrieved in-memory evidence chunks/symbols
    # - VERIFIED_AST_SYMBOL: Confirmed within CodeSymbol start_line/end_line in PostgreSQL
    # - VERIFIED_AST_CHUNK: Confirmed within CodeChunk start_line/end_line in PostgreSQL
    # - VERIFIED_FILE_BOUNDS: Confirmed within RepositoryFile line_count
    # - HALLUCINATED_LINE_RANGE: File exists, but cited line numbers exceed file bounds
    # - FILE_NOT_FOUND: File does not exist in repository snapshot
    # - UNVERIFIED: Insufficient context or DB unavailable
    matched_symbol: str | None = None
    reason: str | None = None
    sanitized_replacement: str | None = None


class ASTCitationVerifier:
    """
    Direction 3: Strict AST Citation Verification Gate.

    Extracts file and line citations from LLM-generated answers, verifies them against
    in-memory evidence (Tier 1) and PostgreSQL AST tables (Tier 2), and strips or flags
    hallucinated line numbers before final delivery to the user.
    """

    @classmethod
    def _is_url_or_web_scheme(cls, text: str, match_start: int) -> bool:
        """Determines if the matched substring is part of a URL (http/https/ftp)."""
        delimiters = " \t\r\n`'\"<>()[]"
        idx = match_start - 1
        while idx >= 0 and text[idx] not in delimiters:
            idx -= 1
        preceding = text[idx + 1:match_start]
        return "://" in preceding or preceding.startswith("//") or "http" in preceding

    @classmethod
    def extract_citations(cls, text: str) -> list[CitationReference]:
        """
        Extracts all code file and line references from markdown or plain text.
        Avoids URLs, timestamp strings, and unsupported extensions.
        """
        if not text:
            return []

        citations: list[CitationReference] = []
        for m in CITATION_PATTERN.finditer(text):
            raw_file = m.group("file")
            ext = m.group("ext").lower()

            if ext not in KNOWN_CODE_EXTENSIONS:
                continue

            if cls._is_url_or_web_scheme(text, m.start()):
                continue

            start_str = m.group("start")
            end_str = m.group("end")

            try:
                start_line = int(start_str)
                end_line = int(end_str) if end_str else start_line
            except ValueError:
                continue

            # Ensure start_line <= end_line
            if start_line > end_line:
                start_line, end_line = end_line, start_line

            # Normalize file path (forward slashes, no leading ./)
            norm_path = raw_file.replace("\\", "/")
            if norm_path.startswith("./"):
                norm_path = norm_path[2:]

            citations.append(
                CitationReference(
                    raw=m.group(0),
                    file_path=norm_path,
                    start_line=start_line,
                    end_line=end_line,
                    span=m.span(),
                    sanitized_replacement=raw_file,
                )
            )

        return citations

    @classmethod
    def verify_in_memory(
        cls,
        citations: list[CitationReference],
        evidence_items: list[dict[str, Any]] | None,
    ) -> list[CitationReference]:
        """
        Tier 1: Fast in-memory verification against retrieved evidence items.
        Checks if the citation corresponds to code chunks, symbols, or files
        already verified and retrieved during the context assembly phase.
        """
        if not citations or not evidence_items:
            return citations

        # Build in-memory indexes from evidence items
        path_to_spans: dict[str, list[dict[str, Any]]] = {}
        basename_to_spans: dict[str, list[dict[str, Any]]] = {}

        for item in evidence_items:
            f_path = (item.get("file") or item.get("path") or "").replace("\\", "/")
            if f_path.startswith("./"):
                f_path = f_path[2:]
            if not f_path:
                continue

            # Parse lines from item
            lines_str = str(item.get("lines") or "")
            item_start = None
            item_end = None
            if "-" in lines_str:
                parts = lines_str.split("-")
                try:
                    item_start = int(parts[0].replace("L", "").strip())
                    item_end = int(parts[1].replace("L", "").strip())
                except ValueError:
                    pass
            elif lines_str.isdigit():
                item_start = item_end = int(lines_str)

            # Metadata fallback for start_line / end_line
            if item_start is None and "start_line" in item:
                try:
                    item_start = int(item["start_line"])
                    item_end = int(item.get("end_line", item_start))
                except (ValueError, TypeError):
                    pass

            span_record = {
                "start": item_start,
                "end": item_end,
                "symbol": item.get("symbol"),
                "full_path": f_path,
            }

            path_to_spans.setdefault(f_path, []).append(span_record)
            basename = f_path.split("/")[-1]
            basename_to_spans.setdefault(basename, []).append(span_record)

        # Evaluate citations against in-memory index
        for c in citations:
            if c.is_valid:
                continue

            # Try exact path match first, then unique basename match
            records = path_to_spans.get(c.file_path)
            if not records:
                c_basename = c.file_path.split("/")[-1]
                b_records = basename_to_spans.get(c_basename, [])
                # If unique basename match in evidence
                unique_paths = {r["full_path"] for r in b_records}
                if len(unique_paths) == 1:
                    records = b_records

            if not records:
                c.is_valid = False
                c.status = "FILE_NOT_FOUND"
                c.reason = f"File '{c.file_path}' not found in retrieved evidence"
                continue

            # Check if cited lines fall within or overlap any evidence span (with context margin)
            matched_span = False
            for r in records:
                r_start = r.get("start")
                r_end = r.get("end")

                if r_start is not None and r_end is not None:
                    # Allow slight margin of 10 lines for chunk context boundaries
                    window_start = max(1, r_start - 10)
                    window_end = r_end + 10

                    # Check for overlap or containment
                    overlaps = not (c.end_line < window_start or c.start_line > window_end)
                    if overlaps:
                        c.is_valid = True
                        c.status = "VERIFIED_MEMORY"
                        c.matched_symbol = r.get("symbol")
                        c.reason = f"Verified against retrieved evidence chunk ({r_start}-{r_end})"
                        matched_span = True
                        break
                else:
                    # File is present in evidence without strict line boundaries (e.g. whole file skeleton)
                    c.is_valid = True
                    c.status = "VERIFIED_MEMORY"
                    c.matched_symbol = r.get("symbol")
                    c.reason = "Verified against retrieved file evidence"
                    matched_span = True
                    break

            if not matched_span:
                c.is_valid = False
                c.status = "HALLUCINATED_LINE_RANGE"
                c.reason = f"Line range {c.start_line}-{c.end_line} does not match retrieved evidence"

        return citations

    @classmethod
    async def verify_with_database_async(
        cls,
        citations: list[CitationReference],
        snapshot_id: uuid.UUID,
        session: AsyncSession,
    ) -> list[CitationReference]:
        """
        Tier 2: Batched PostgreSQL AST lookup.
        Confirms whether unverified file paths exist in the snapshot, and checks
        line boundaries against RepositoryFile.line_count and CodeSymbol AST spans.
        """
        unresolved = [c for c in citations if not c.is_valid]
        if not unresolved:
            return citations

        try:
            from apps.api.src.models.chunk import CodeChunk
            from apps.api.src.models.file import RepositoryFile
            from apps.api.src.models.symbol import CodeSymbol

            # Collect paths and basenames to query in a single batch
            search_paths = {c.file_path for c in unresolved}
            search_basenames = {c.file_path.split("/")[-1] for c in unresolved}

            # Batch query RepositoryFile
            files_stmt = select(RepositoryFile).where(
                RepositoryFile.snapshot_id == snapshot_id,
                or_(
                    RepositoryFile.path.in_(search_paths),
                    RepositoryFile.filename.in_(search_basenames),
                ),
            )
            files_res = await session.execute(files_stmt)
            files = files_res.scalars().all()

            file_by_path: dict[str, RepositoryFile] = {}
            file_by_basename: dict[str, list[RepositoryFile]] = {}
            for f in files:
                file_by_path[f.path.replace("\\", "/")] = f
                file_by_basename.setdefault(f.filename, []).append(f)

            if not files:
                for c in unresolved:
                    c.is_valid = False
                    c.status = "FILE_NOT_FOUND"
                    c.reason = f"File '{c.file_path}' does not exist in repository snapshot"
                return citations

            file_ids = [f.id for f in files]

            # Batch query CodeSymbol for all matched files
            symbols_stmt = select(CodeSymbol).where(CodeSymbol.file_id.in_(file_ids))
            symbols_res = await session.execute(symbols_stmt)
            symbols = symbols_res.scalars().all()

            symbols_by_file: dict[uuid.UUID, list[CodeSymbol]] = {}
            for s in symbols:
                symbols_by_file.setdefault(s.file_id, []).append(s)

            # Batch query CodeChunk line ranges for additional coverage
            chunks_stmt = select(
                CodeChunk.file_id,
                CodeChunk.start_line,
                CodeChunk.end_line,
            ).where(CodeChunk.file_id.in_(file_ids))
            chunks_res = await session.execute(chunks_stmt)
            chunks_by_file: dict[uuid.UUID, list[tuple[int, int]]] = {}
            for c_row in chunks_res.all():
                chunks_by_file.setdefault(c_row[0], []).append((c_row[1], c_row[2]))

            # Validate each unresolved citation
            for c in unresolved:
                matched_file = file_by_path.get(c.file_path)
                if not matched_file:
                    c_base = c.file_path.split("/")[-1]
                    matches = file_by_basename.get(c_base, [])
                    if len(matches) == 1:
                        matched_file = matches[0]

                if not matched_file:
                    c.is_valid = False
                    c.status = "FILE_NOT_FOUND"
                    c.reason = f"File '{c.file_path}' does not exist in repository snapshot"
                    continue

                line_count = matched_file.line_count or 0

                # 1. Hallucinated line check against total file length
                if line_count > 0 and (c.start_line > line_count or c.end_line > line_count + 5):
                    c.is_valid = False
                    c.status = "HALLUCINATED_LINE_RANGE"
                    c.reason = (
                        f"Cited line range {c.start_line}-{c.end_line} exceeds file length "
                        f"({line_count} lines) in '{matched_file.path}'"
                    )
                    continue

                # 2. Check overlap with AST CodeSymbols
                file_symbols = symbols_by_file.get(matched_file.id, [])
                matching_sym = None
                for sym in file_symbols:
                    # Check if citation lines overlap symbol bounds
                    sym_start = sym.start_line
                    sym_end = sym.end_line
                    if not (c.end_line < sym_start or c.start_line > sym_end):
                        matching_sym = sym
                        break

                if matching_sym:
                    c.is_valid = True
                    c.status = "VERIFIED_AST_SYMBOL"
                    c.matched_symbol = matching_sym.name
                    c.reason = (
                        f"Verified against AST symbol '{matching_sym.name}' "
                        f"(lines {matching_sym.start_line}-{matching_sym.end_line})"
                    )
                    continue

                # 3. Check overlap with CodeChunks
                file_chunks = chunks_by_file.get(matched_file.id, [])
                chunk_match = False
                for chk_start, chk_end in file_chunks:
                    if not (c.end_line < chk_start or c.start_line > chk_end):
                        chunk_match = True
                        break

                if chunk_match:
                    c.is_valid = True
                    c.status = "VERIFIED_AST_CHUNK"
                    c.reason = "Verified against indexed code chunk boundary"
                    continue

                # 4. Fallback to valid file line bounds
                if line_count > 0 and 1 <= c.start_line <= c.end_line <= line_count:
                    c.is_valid = True
                    c.status = "VERIFIED_FILE_BOUNDS"
                    c.reason = f"Verified within file bounds (1-{line_count})"
                    continue

                # If line_count is unknown (0) but file exists, treat conservatively
                if line_count == 0 and c.start_line >= 1:
                    c.is_valid = True
                    c.status = "VERIFIED_FILE_BOUNDS"
                    c.reason = "Verified file existence (line count unindexed)"
                    continue

                c.is_valid = False
                c.status = "HALLUCINATED_LINE_RANGE"
                c.reason = f"Line range {c.start_line}-{c.end_line} invalid for file"

        except Exception as e:
            logger.warning(f"Error in Tier 2 AST citation verification: {e}")
            for c in unresolved:
                if not c.is_valid and c.status == "PENDING":
                    c.status = "UNVERIFIED"
                    c.reason = f"Database verification unavailable: {e}"

        return citations

    @classmethod
    def sanitize_content(
        cls,
        content: str,
        citations: list[CitationReference],
        strip_hallucinated_lines: bool = True,
    ) -> str:
        """
        Sanitizes text by stripping hallucinated line numbers from invalid citations,
        leaving valid file references intact (e.g. `service.py#L999` -> `service.py`).
        Processes citations in reverse span order to prevent offset shifts.
        """
        if not content or not citations or not strip_hallucinated_lines:
            return content

        # Sort reverse by start span to mutate string safely
        sorted_citations = sorted(citations, key=lambda c: c.span[0], reverse=True)
        sanitized = content

        for c in sorted_citations:
            if not c.is_valid and c.sanitized_replacement:
                start_idx, end_idx = c.span
                sanitized = (
                    sanitized[:start_idx]
                    + c.sanitized_replacement
                    + sanitized[end_idx:]
                )

        return sanitized

    @classmethod
    def build_diagnostics(cls, citations: list[CitationReference]) -> dict[str, Any]:
        """Constructs rich citation verification diagnostics for debug_signals."""
        total = len(citations)
        verified = [c for c in citations if c.is_valid]
        hallucinated = [
            c for c in citations
            if not c.is_valid and c.status in ("HALLUCINATED_LINE_RANGE", "FILE_NOT_FOUND")
        ]
        unverified_files = sorted(
            list({c.file_path for c in citations if c.status == "FILE_NOT_FOUND"})
        )

        return {
            "total_citations_found": total,
            "verified_count": len(verified),
            "hallucinated_lines_stripped": len(hallucinated),
            "unverified_files": unverified_files,
            "verification_rate": round(len(verified) / max(total, 1), 4) if total > 0 else 1.0,
            "details": [
                {
                    "raw": c.raw,
                    "file": c.file_path,
                    "start_line": c.start_line,
                    "end_line": c.end_line,
                    "status": c.status,
                    "is_valid": c.is_valid,
                    "matched_symbol": c.matched_symbol,
                    "reason": c.reason,
                    "sanitized_to": c.sanitized_replacement if not c.is_valid else c.raw,
                }
                for c in citations
            ],
        }

    @classmethod
    async def verify_and_sanitize_async(
        cls,
        content: str,
        snapshot_id: uuid.UUID | None = None,
        session: AsyncSession | None = None,
        evidence_items: list[dict[str, Any]] | None = None,
        strip_hallucinated_lines: bool = True,
    ) -> tuple[str, dict[str, Any]]:
        """
        Strict AST Citation Verification Gate Entrypoint (Asynchronous).

        1. Extracts file and line citations from generated content.
        2. Tier 1: In-memory verification against retrieved evidence items.
        3. Tier 2: Batched PostgreSQL AST verification against RepositoryFile,
           CodeSymbol, and CodeChunk.
        4. Strips hallucinated line numbers from content.
        5. Returns sanitized content and verification diagnostics.
        """
        if not content:
            return content, {
                "total_citations_found": 0,
                "verified_count": 0,
                "hallucinated_lines_stripped": 0,
                "unverified_files": [],
                "verification_rate": 1.0,
                "details": [],
            }

        citations = cls.extract_citations(content)
        if not citations:
            return content, {
                "total_citations_found": 0,
                "verified_count": 0,
                "hallucinated_lines_stripped": 0,
                "unverified_files": [],
                "verification_rate": 1.0,
                "details": [],
            }

        # Tier 1: In-memory check
        cls.verify_in_memory(citations, evidence_items)

        # Tier 2: PostgreSQL AST lookup (if session and snapshot_id provided)
        if session is not None and snapshot_id is not None:
            await cls.verify_with_database_async(citations, snapshot_id, session)

        # Sanitize content
        sanitized_content = cls.sanitize_content(
            content=content,
            citations=citations,
            strip_hallucinated_lines=strip_hallucinated_lines,
        )

        diagnostics = cls.build_diagnostics(citations)
        return sanitized_content, diagnostics

    @classmethod
    def verify_and_sanitize(
        cls,
        content: str,
        evidence_items: list[dict[str, Any]] | None = None,
        strip_hallucinated_lines: bool = True,
    ) -> tuple[str, dict[str, Any]]:
        """
        Synchronous in-memory citation verification gate.
        Suitable for offline processing, stream tokens, or unit tests.
        """
        if not content:
            return content, {
                "total_citations_found": 0,
                "verified_count": 0,
                "hallucinated_lines_stripped": 0,
                "unverified_files": [],
                "verification_rate": 1.0,
                "details": [],
            }

        citations = cls.extract_citations(content)
        if not citations:
            return content, {
                "total_citations_found": 0,
                "verified_count": 0,
                "hallucinated_lines_stripped": 0,
                "unverified_files": [],
                "verification_rate": 1.0,
                "details": [],
            }

        cls.verify_in_memory(citations, evidence_items)

        # For remaining unresolved citations without DB, check basic line reasonableness
        for c in citations:
            if not c.is_valid and c.status == "PENDING":
                c.status = "UNVERIFIED"

        sanitized_content = cls.sanitize_content(
            content=content,
            citations=citations,
            strip_hallucinated_lines=strip_hallucinated_lines,
        )

        return sanitized_content, cls.build_diagnostics(citations)


class StreamCitationValidator:
    """
    Streaming Citation Gate: Buffers text chunks to detect and sanitize
    hallucinated line citations during token streaming without breaking output flow.
    """

    def __init__(
        self,
        evidence_items: list[dict[str, Any]] | None = None,
        strip_hallucinated_lines: bool = True,
    ) -> None:
        self.evidence_items = evidence_items or []
        self.strip_hallucinated_lines = strip_hallucinated_lines
        self._buffer: str = ""

    def process_chunk(self, chunk: str) -> str:
        """
        Processes an incoming streaming chunk. Emits text up to safe delimiters,
        buffering partial citation candidates across chunk boundaries.
        """
        self._buffer += chunk

        # Look for last newline or space boundary to safely process complete tokens
        last_safe_split = max(self._buffer.rfind("\n"), self._buffer.rfind(" "))
        if last_safe_split <= 0:
            return ""

        ready_text = self._buffer[:last_safe_split]
        self._buffer = self._buffer[last_safe_split:]

        sanitized, _ = ASTCitationVerifier.verify_and_sanitize(
            content=ready_text,
            evidence_items=self.evidence_items,
            strip_hallucinated_lines=self.strip_hallucinated_lines,
        )
        return sanitized

    def flush(self) -> str:
        """Flushes and sanitizes any remaining buffered content at stream completion."""
        if not self._buffer:
            return ""
        remaining = self._buffer
        self._buffer = ""
        sanitized, _ = ASTCitationVerifier.verify_and_sanitize(
            content=remaining,
            evidence_items=self.evidence_items,
            strip_hallucinated_lines=self.strip_hallucinated_lines,
        )
        return sanitized
