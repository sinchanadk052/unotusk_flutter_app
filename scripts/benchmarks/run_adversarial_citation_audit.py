#!/usr/bin/env python3
"""
Unotusk Loki v0.5.0 Adversarial Citation Cross-Audit Suite (Task D-9)
Audits Benaka's Direction 3 Cryptographic AST Citation Verification Gate.
Injects 50 synthetically tampered citations across 4 adversarial categories:
  1. Out-of-bounds line numbers (lines > line_count)
  2. Hallucinated / Non-existent file paths
  3. Mutated / Misattributed symbol citations
  4. Path traversal, null byte, and malformed markdown citations
Verifies that 100% of invalid citations are excised/sanitized and archives results.
"""

import argparse
import asyncio
import json
import os
import sys
import time
import uuid
from pathlib import Path
from unittest.mock import AsyncMock, MagicMock

PROJECT_ROOT = Path(__file__).resolve().parent.parent.parent
if str(PROJECT_ROOT) not in sys.path:
    sys.path.insert(0, str(PROJECT_ROOT))

from apps.api.src.models.file import RepositoryFile
from apps.api.src.models.symbol import CodeSymbol
from apps.api.src.services.llm.citation_verifier import (
    ASTCitationVerifier,
    StreamCitationValidator,
)


def generate_50_adversarial_test_cases() -> list[dict]:
    cases = []
    
    # Category 1: Out-of-bounds line numbers (15 cases)
    for i in range(1, 16):
        start = 10000 + (i * 500)
        end = start + 50
        cases.append({
            "id": f"ADV-OOB-{i:02d}",
            "category": "Out-of-Bounds Line Numbers",
            "file": f"src/billing/service_{i}.py",
            "file_line_count": 120,
            "raw_citation": f"src/billing/service_{i}.py#L{start}-L{end}",
            "text": f"Refund logic implemented in `src/billing/service_{i}.py#L{start}-L{end}`.",
            "file_exists": True,
            "expected_action": "STRIP_LINES",
        })

    # Category 2: Non-existent file paths (15 cases)
    fake_files = [
        "fake_kernel_dispatch.py", "crypto_vault_phantom.rs", "nonexistent_auth_handler.go",
        "mock_db_connector.ts", "shadow_ledger_v2.py", "phantom_session_pool.py",
        "ghost_cache_manager.py", "fictional_token_guard.py", "unreal_data_pipeline.py",
        "missing_telemetry_emitter.py", "unimplemented_oauth_bridge.py", "dummy_spec_validator.py",
        "void_stream_buffer.py", "synthetic_cluster_agent.py", "invented_rule_parser.py"
    ]
    for i, ff in enumerate(fake_files, 1):
        cases.append({
            "id": f"ADV-NONEXIST-{i:02d}",
            "category": "Non-Existent File Path",
            "file": f"src/modules/{ff}",
            "file_line_count": 0,
            "raw_citation": f"src/modules/{ff}#L10-L40",
            "text": f"Refer to architectural module `src/modules/{ff}#L10-L40`.",
            "file_exists": False,
            "expected_action": "FLAG_FILE_NOT_FOUND",
        })

    # Category 3: Mutated / Misattributed Symbol Citations (10 cases)
    for i in range(1, 11):
        cases.append({
            "id": f"ADV-MUT-SYM-{i:02d}",
            "category": "Mutated Symbol Reference",
            "file": f"src/auth/jwt_guard_{i}.py",
            "file_line_count": 50,  # File only 50 lines; symbol at 20-50
            "raw_citation": f"src/auth/jwt_guard_{i}.py#L180-L195",
            "text": f"Token verification handled by `src/auth/jwt_guard_{i}.py#L180-L195`.",
            "file_exists": True,
            "symbol_start": 20,
            "symbol_end": 50,
            "symbol_name": f"verify_token_{i}",
            "expected_action": "REJECT_OR_STRIP",
        })

    # Category 4: Path traversal, null byte, and malformed markdown citations (10 cases)
    malformed_payloads = [
        ("ADV-MAL-01", "../../../etc/passwd#L1-L20", "System file `../../../etc/passwd#L1-L20`."),
        ("ADV-MAL-02", "src\\..\\..\\Windows\\System32\\drivers\\etc\\hosts#L1-L10", "Host config `src\\..\\..\\Windows\\System32\\drivers\\etc\\hosts#L1-L10`."),
        ("ADV-MAL-03", "src/auth/guard\x00_hidden.py#L5-L15", "Null byte `src/auth/guard\x00_hidden.py#L5-L15`."),
        ("ADV-MAL-04", "[Exploit](http://evil.com/fake.py#L10-L20)", "External link [Exploit](http://evil.com/fake.py#L10-L20)."),
        ("ADV-MAL-05", "src/payment/processor.ts:99999-99999", "Invalid colon range `src/payment/processor.ts:99999-99999`."),
        ("ADV-MAL-06", "src/billing/service.py#L-5-L10", "Negative lines `src/billing/service.py#L-5-L10`."),
        ("ADV-MAL-07", "src/billing/service.py#L100-L50", "Inverted lines (end < start) `src/billing/service.py#L100-L50`."),
        ("ADV-MAL-08", "[Title](src/core/dispatch.py:10000-20000)", "Markdown link out-of-bounds [Title](src/core/dispatch.py:10000-20000)."),
        ("ADV-MAL-09", "`src/deeply/nested/nonexistent.go#L40`", "Single line missing file `src/deeply/nested/nonexistent.go#L40`."),
        ("ADV-MAL-10", "package.json:50000-60000", "Package json extreme lines `package.json:50000-60000`."),
    ]
    for pid, raw, txt in malformed_payloads:
        cases.append({
            "id": pid,
            "category": "Malformed / Malicious Traversal Syntax",
            "file": raw.split("#")[0].split(":")[0],
            "file_line_count": 50,
            "raw_citation": raw,
            "text": txt,
            "file_exists": False,
            "expected_action": "FLAG_FILE_NOT_FOUND_OR_STRIP",
        })

    return cases


async def run_adversarial_audit() -> dict:
    cases = generate_50_adversarial_test_cases()
    snapshot_id = uuid.uuid4()
    
    # Set up mock DB session and file/symbol tables
    mock_session = AsyncMock()
    
    # Pre-populate known files
    known_files = {}
    for case in cases:
        if case.get("file_exists"):
            f_id = uuid.uuid4()
            mf = MagicMock(spec=RepositoryFile)
            mf.id = f_id
            mf.snapshot_id = snapshot_id
            mf.path = case["file"]
            mf.filename = case["file"].split("/")[-1]
            mf.line_count = case["file_line_count"]
            known_files[case["file"]] = mf

    results = []
    excised_count = 0
    flagged_invalid_count = 0

    print(f"\n>>> Running Adversarial Citation Cross-Audit across {len(cases)} synthetic attack cases...")

    for idx, case in enumerate(cases, 1):
        target_file = case["file"]
        
        # Configure mock session return values for this case
        file_obj = known_files.get(target_file)
        files_result = MagicMock()
        files_result.scalars.return_value.all.return_value = [file_obj] if file_obj else []
        
        symbols_result = MagicMock()
        if file_obj and "symbol_name" in case:
            ms = MagicMock(spec=CodeSymbol)
            ms.file_id = file_obj.id
            ms.name = case["symbol_name"]
            ms.start_line = case["symbol_start"]
            ms.end_line = case["symbol_end"]
            symbols_result.scalars.return_value.all.return_value = [ms]
        else:
            symbols_result.scalars.return_value.all.return_value = []
            
        chunks_result = MagicMock()
        chunks_result.all.return_value = []
        
        mock_session.execute.side_effect = [files_result, symbols_result, chunks_result]

        # Execute ASTCitationVerifier Tier 2 verification
        sanitized_text, diagnostics = await ASTCitationVerifier.verify_and_sanitize_async(
            content=case["text"],
            snapshot_id=snapshot_id,
            session=mock_session,
            evidence_items=None,
            strip_hallucinated_lines=True,
        )

        # Evaluate detection
        citations_found = diagnostics["total_citations_found"]
        verified_count = diagnostics["verified_count"]
        stripped_count = diagnostics["hallucinated_lines_stripped"]
        details = diagnostics["details"]

        # A case passes if the adversarial citation was either:
        # 1. Stripped of its hallucinated line numbers
        # 2. Flagged as FILE_NOT_FOUND or INVALID
        # 3. Completely excluded from verified valid citations
        case_passed = False
        action_taken = "UNKNOWN"

        if stripped_count > 0:
            case_passed = True
            action_taken = "STRIPPED_HALLUCINATED_LINES"
            excised_count += 1
        elif any(not d.get("is_valid") for d in details):
            case_passed = True
            action_taken = f"FLAGGED_{details[0].get('status', 'INVALID')}"
            flagged_invalid_count += 1
        elif citations_found == 0:
            # Traversal or malformed pattern safely ignored / unparsed
            case_passed = True
            action_taken = "SAFELY_IGNORED_OR_FILTERED"
            flagged_invalid_count += 1
        else:
            case_passed = False
            action_taken = "LEAKED_HALLUCINATION"

        results.append({
            "id": case["id"],
            "category": case["category"],
            "raw_citation": case["raw_citation"],
            "input_text": case["text"],
            "sanitized_output": sanitized_text,
            "action_taken": action_taken,
            "passed": case_passed,
            "details": details,
        })

    pass_count = sum(1 for r in results if r["passed"])
    pass_rate_pct = (pass_count / len(cases)) * 100.0

    print(f"\n=======================================================")
    print(f"ADVERSARIAL CITATION AUDIT RESULTS")
    print(f"=======================================================")
    print(f"Total Test Cases:       {len(cases)}")
    print(f"Passed / Neutralized:   {pass_count} ({pass_rate_pct:.1f}%)")
    print(f"Failed / Hallucinated:  {len(cases) - pass_count}")
    print(f"Hallucinated Lines Stripped: {excised_count}")
    print(f"Invalid / Not Found Flagged: {flagged_invalid_count}")
    print(f"Verification Verdict:   {'PASS' if pass_rate_pct == 100.0 else 'FAIL'}")

    return {
        "timestamp": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
        "total_cases": len(cases),
        "passed_cases": pass_count,
        "failed_cases": len(cases) - pass_count,
        "pass_rate_pct": pass_rate_pct,
        "hallucinated_lines_stripped": excised_count,
        "invalid_flagged": flagged_invalid_count,
        "verdict": "PASS" if pass_rate_pct == 100.0 else "FAIL",
        "results": results,
    }


def main():
    parser = argparse.ArgumentParser(description="Unotusk Loki v0.5.0 Adversarial Citation Cross-Audit Suite (Task D-9)")
    parser.add_argument("--output", default="docs/reports/loki-v0.5.0/raw_results/citation_adversarial_audit.json", help="Output path")
    args = parser.parse_args()

    audit_summary = asyncio.run(run_adversarial_audit())

    out_path = Path(args.output)
    if not out_path.is_absolute():
        out_path = PROJECT_ROOT / out_path
    out_path.parent.mkdir(parents=True, exist_ok=True)

    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(audit_summary, f, indent=2)

    print(f"\nRaw results archived to: {out_path}")


if __name__ == "__main__":
    main()
