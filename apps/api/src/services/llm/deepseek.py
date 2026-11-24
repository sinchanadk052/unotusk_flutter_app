import asyncio
import json
import logging
import re
import time
from typing import Any

import httpx

from apps.api.src.config.settings import settings
from apps.api.src.services.llm.base import (
    GroundedAnswer,
    LLMProvider,
    extract_customer_notes,
    extract_integration_notes,
    format_insufficient_evidence_response,
    generate_grounded_mermaid_diagram,
    should_abstain_due_to_insufficient_evidence,
)
from apps.api.src.services.llm.system_prompt import PROJECT_INTELLIGENCE_SYSTEM_PROMPT
from apps.api.src.services.llm.thinking_policy import (
    ThinkingPolicy,
    ThinkingTier,
    get_thinking_policy,
)

logger = logging.getLogger("unotusk-llm-deepseek")


class DeepSeekProvider(LLMProvider):
    def __init__(
        self,
        api_key: str | None = None,
        model: str | None = None,
        base_url: str | None = None,
    ):
        self.api_key = (api_key or settings.DEEPSEEK_API_KEY or "").strip()
        self.model = model or settings.DEEPSEEK_MODEL or "deepseek-flash"
        self.base_url = (base_url or settings.DEEPSEEK_BASE_URL or "https://api.deepseek.com").rstrip("/")
        self.provider_name = "deepseek"
        self.model_name = self.model

    async def generate_grounded_answer(
        self,
        question: str,
        project_context: str,
        evidence_items: list[dict[str, Any]],
        related_entities: list[str],
        conversation_history: list[dict[str, str]] | None = None,
        thinking_tier: str | None = None,
    ) -> GroundedAnswer:
        start_time = time.time()
        policy = get_thinking_policy(thinking_tier)
        customer_notes = extract_customer_notes(project_context)
        integration_notes = extract_integration_notes(project_context)

        # Architecture V1 Section 9 Low-Confidence Synthesis Gate
        should_abstain, max_rel = should_abstain_due_to_insufficient_evidence(
            evidence_items=evidence_items,
            customer_notes=customer_notes,
            integration_notes=integration_notes,
        )

        if should_abstain:
            abstention_content = format_insufficient_evidence_response(
                question=question,
                max_relevance=max_rel,
            )
            return GroundedAnswer(
                content=abstention_content,
                evidence=[],
                related_entities=[],
                confidence="LOW",
                debug_signals={
                    "is_abstention": True,
                    "abstention_reason": "INSUFFICIENT_EVIDENCE",
                    "model": "low-confidence-synthesis-gate",
                    "provider": "offline",
                    "thinking_tier": policy.tier.value,
                    "evidence_count": len(evidence_items),
                    "max_relevance": max_rel,
                    "latency_sec": round(time.time() - start_time, 2),
                },
            )

        if max_rel >= 0.8:
            confidence = "HIGH"
        elif max_rel >= 0.5:
            confidence = "MEDIUM"
        else:
            confidence = "LOW"

        last_error_reason: str | None = None

        if self.api_key:
            try:
                system_content = f"{PROJECT_INTELLIGENCE_SYSTEM_PROMPT}\n\n{policy.system_directive}"
                messages: list[dict[str, str]] = [
                    {"role": "system", "content": system_content}
                ]

                # Sanitize & include recent turns
                if conversation_history:
                    for msg in conversation_history[-4:]:
                        c_text = str(msg.get("content", ""))
                        c_text = re.sub(r"```mermaid[\s\S]*?```", "[Diagram shown previously]", c_text)
                        c_text = re.sub(r"```[\s\S]*?```", "[Code snippet shown previously]", c_text)
                        if any(err_token in c_text for err_token in ("Service Notice", "No response generated", "Server Response:")):
                            continue
                        if len(c_text) > 400:
                            c_text = c_text[:400] + "..."
                        messages.append({"role": msg["role"], "content": c_text})

                # Safe context bounds
                max_ctx_chars = 14000
                safe_context = project_context
                if len(safe_context) > max_ctx_chars:
                    safe_context = safe_context[:max_ctx_chars] + "\n... [context trimmed for length]"

                user_prompt = (
                    f"## PROJECT CONTEXT EVIDENCE\n\n"
                    f"{safe_context}\n\n"
                    f"## USER QUESTION\n"
                    f"{question}\n\n"
                    f"Please provide an evidence-grounded answer based strictly on the above context."
                )

                q_lower = question.lower()
                if any(k in q_lower for k in ("diagram", "architecture", "flowchart", "workflow", "design", "sequence", "graph", "structure", "spec", "overview", "components")):
                    user_prompt += (
                        "\n\nDIAGRAM REQUIREMENT:\n"
                        "You MUST generate a comprehensive, deeply tailored Mermaid diagram (```mermaid ... ```) "
                        "illustrating the REAL components, modules, dependencies, and execution flow found in the context above. "
                        "Include 8 to 15 distinct nodes grouped into semantic subgraphs (e.g. UI, API / Controllers, Domain Services, Data Models, Infrastructure). "
                        "Always enclose node labels in double quotes (e.g. NodeId[\"Module Name (detail)\"]) to ensure valid parsing, "
                        "and declare the diagram type on the very first line inside the code fence (e.g. flowchart TD)."
                    )

                messages.append({"role": "user", "content": user_prompt})

                headers = {
                    "Authorization": f"Bearer {self.api_key}",
                    "Content-Type": "application/json",
                }

                payload: dict[str, Any] = {
                    "model": self.model,
                    "messages": messages,
                    "max_tokens": 3000,
                    "temperature": 0.2,
                }

                max_retries = 3
                res = None
                async with httpx.AsyncClient(timeout=60.0) as client:
                    for attempt in range(max_retries):
                        try:
                            response = await client.post(
                                f"{self.base_url}/chat/completions",
                                headers=headers,
                                json=payload,
                            )
                            if response.status_code == 200:
                                res = response.json()
                                break
                            elif response.status_code in (429, 500, 502, 503, 504) and attempt < max_retries - 1:
                                wait_sec = 2 * (attempt + 1)
                                logger.warning(f"DeepSeek status {response.status_code}, retrying in {wait_sec}s...")
                                await asyncio.sleep(wait_sec)
                                continue
                            else:
                                err_body = response.text
                                raise RuntimeError(f"DeepSeek HTTP {response.status_code}: {err_body}")
                        except httpx.RequestError as exc:
                            if attempt < max_retries - 1:
                                await asyncio.sleep(2)
                                continue
                            raise RuntimeError(f"DeepSeek connection error: {exc}") from exc

                if res and "choices" in res and res["choices"]:
                    raw_msg = res["choices"][0].get("message", {})
                    content = raw_msg.get("content") or "No response generated."
                    usage = res.get("usage", {})
                    prompt_tokens = usage.get("prompt_tokens", len(project_context) // 4)
                    completion_tokens = usage.get("completion_tokens", len(content) // 4)

                    # Ensure mermaid diagram exists if user explicitly requested one
                    if any(k in q_lower for k in ("diagram", "architecture", "flowchart", "workflow")) and "```mermaid" not in content:
                        citations = [
                            e.get("file") or e.get("file_path") or str(e)
                            for e in evidence_items
                            if (e.get("file") or e.get("file_path"))
                        ]
                        mermaid_diagram = generate_grounded_mermaid_diagram(
                            content=content,
                            question=question,
                            citations=citations[:8],
                            evidence=evidence_items,
                        )
                        if mermaid_diagram:
                            content += f"\n\n{mermaid_diagram}"

                    return GroundedAnswer(
                        content=content,
                        evidence=evidence_items,
                        related_entities=related_entities,
                        confidence=confidence,
                        debug_signals={
                            "model": self.model,
                            "provider": "deepseek",
                            "thinking_tier": policy.tier.value,
                            "evidence_count": len(evidence_items),
                            "prompt_tokens": prompt_tokens,
                            "completion_tokens": completion_tokens,
                            "latency_sec": round(time.time() - start_time, 2),
                        },
                    )

            except Exception as e:
                logger.error(f"DeepSeek API call failed: {e}", exc_info=True)
                last_error_reason = str(e)
        else:
            last_error_reason = "No API key configured"

        # Deterministic offline fallback synthesis
        offline_content = self._synthesize_offline(
            question=question,
            evidence_items=evidence_items,
            customer_notes=customer_notes,
            integration_notes=integration_notes,
            policy=policy,
        )

        return GroundedAnswer(
            content=offline_content,
            evidence=evidence_items,
            related_entities=related_entities,
            confidence=confidence,
            debug_signals={
                "model": "deterministic-synthesizer-v1",
                "provider": "offline",
                "thinking_tier": policy.tier.value,
                "evidence_count": len(evidence_items),
                "is_fallback": True,
                "fallback_reason": last_error_reason or "OFFLINE",
                "latency_sec": round(time.time() - start_time, 2),
            },
        )

    def _synthesize_offline(
        self,
        question: str,
        evidence_items: list[dict[str, Any]],
        customer_notes: list[str],
        integration_notes: list[str],
        policy: ThinkingPolicy | None = None,
    ) -> str:
        q_lower = question.lower()
        if not evidence_items and not customer_notes and not integration_notes:
            return (
                f"### Analysis\n\n"
                f"I searched the project context for references to **'{question}'**, "
                f"but no matching files, symbols, dependencies, or synchronized integration records were found in the current project context.\n\n"
                f"**Note**: If this component or issue was recently added, try re-synchronizing or re-indexing the repository."
            )

        top_evidence = evidence_items[:6]
        files = sorted(
            list(
                {
                    e.get("file") or e.get("file_path")
                    for e in top_evidence
                    if (e.get("file") or e.get("file_path")) and e.get("type") not in ("integration", "knowledge")
                }
            )
        )
        symbols = [
            e["symbol"]
            for e in top_evidence
            if e.get("symbol") and e.get("type") not in ("integration", "knowledge")
        ]

        lines = [
            f"### Project Analysis: {question}\n",
            "Based on the indexed project context, the relevant architecture and implementation details are identified below:\n",
        ]

        if integration_notes:
            lines.append("**Integrated Specifications & Requirements:**")
            for note in integration_notes:
                lines.append(note)
            lines.append("")

        if customer_notes:
            lines.append("**Customer Project Knowledge:**")
            for note in customer_notes:
                lines.append(note)
            lines.append("")

        if symbols:
            lines.append("**Key Symbols & Entities Identified in Code:**")
            for sym in symbols[:6]:
                lines.append(f"- `{sym}`")
            lines.append("")

        if files:
            lines.append("**Primary Files Involved:**")
            for f in files:
                lines.append(f"- `{f}`")
            lines.append("")

        if top_evidence:
            lines.append("**Observed Implementation Details:**")
            for i, ev in enumerate(top_evidence, start=1):
                first_file = ev.get("file") or ev.get("file_path") or "codebase"
                lines.append(f"{i}. **`{first_file}`**: {ev.get('snippet', '')}")
            lines.append("")

        if any(k in q_lower for k in ("diagram", "architecture", "flowchart", "workflow")):
            mermaid_block = generate_grounded_mermaid_diagram(
                content="\n".join(lines),
                question=question,
                citations=files[:8],
                evidence=evidence_items,
            )
            if mermaid_block:
                lines.append("\n" + mermaid_block)

        return "\n".join(lines)

    async def generate_json(self, system_prompt: str, user_prompt: str) -> dict[str, Any]:
        """Generate a JSON response for structured extraction tasks using DeepSeek."""
        if not self.api_key:
            return {}

        headers = {
            "Authorization": f"Bearer {self.api_key}",
            "Content-Type": "application/json",
        }
        payload = {
            "model": self.model,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            "response_format": {"type": "json_object"},
            "temperature": 0.1,
            "max_tokens": 2048,
        }

        try:
            async with httpx.AsyncClient(timeout=45.0) as client:
                res = await client.post(
                    f"{self.base_url}/chat/completions",
                    headers=headers,
                    json=payload,
                )
                if res.status_code == 200:
                    data = res.json()
                    content = data["choices"][0]["message"]["content"]
                    return json.loads(content)
        except Exception as e:
            logger.warning(f"DeepSeek generate_json failed: {e}")

        return {}
