import inspect
import os
import re
import subprocess
import uuid
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from apps.api.src.config.settings import settings
from apps.api.src.models.repository import Repository
from apps.api.src.models.snapshot import RepositorySnapshot
from apps.api.src.services.context_engine.assembler import ContextAssembler
from apps.api.src.services.context_engine.graph_expander import RelationshipExpander
from apps.api.src.services.context_engine.knowledge_retriever import KnowledgeRetriever
from apps.api.src.services.context_engine.query_analyzer import analyze_query_async
from apps.api.src.services.context_engine.ranker import MultiSignalRanker
from apps.api.src.services.context_engine.retriever import MultiSignalRetriever
from apps.api.src.services.llm.base import GroundedAnswer, LLMProvider
from apps.api.src.services.llm.factory import get_llm_provider


class ProjectContextEngine:
    def __init__(self, llm_provider: LLMProvider | None = None):
        self.llm_provider = llm_provider or get_llm_provider()

    async def investigate(
        self,
        session: AsyncSession,
        snapshot_id: uuid.UUID,
        question: str,
        conversation_history: list[dict[str, str]] | None = None,
        project_id: uuid.UUID | None = None,
        query_embedding: list[float] | None = None,
        thinking_tier: str | None = None,
        repository_id: uuid.UUID | None = None,
        enable_star_rag: bool | None = None,
        enable_memotime: bool | None = None,
        enable_evoreasoner: bool | None = None,
        enable_structure_aware_star_rag: bool | None = None,
        force_structure_aware_star_rag: bool = False,
        force_temporal_star_rag: bool = False,
    ) -> GroundedAnswer:
        # 1. Query Analysis
        analyzed = await analyze_query_async(question)

        # 1b. Resolve repository_id and snapshot metadata
        snap_stmt = select(RepositorySnapshot).where(RepositorySnapshot.id == snapshot_id)
        snap_exec = await session.execute(snap_stmt)
        if inspect.iscoroutine(snap_exec):
            snap_exec = await snap_exec
        snapshot_obj = (
            snap_exec.scalar_one_or_none()
            if hasattr(snap_exec, "scalar_one_or_none")
            else None
        )
        if inspect.iscoroutine(snapshot_obj):
            snapshot_obj = await snapshot_obj

        if repository_id is None:
            if isinstance(snapshot_obj, uuid.UUID):
                repository_id = snapshot_obj
            elif isinstance(getattr(snapshot_obj, "repository_id", None), uuid.UUID):
                repository_id = snapshot_obj.repository_id
            elif isinstance(getattr(snapshot_obj, "repository_id", None), str):
                try:
                    repository_id = uuid.UUID(snapshot_obj.repository_id)
                except Exception:
                    pass

        repo_obj = None
        if isinstance(repository_id, uuid.UUID):
            repo_stmt = select(Repository).where(Repository.id == repository_id)
            repo_exec = await session.execute(repo_stmt)
            if inspect.iscoroutine(repo_exec):
                repo_exec = await repo_exec
            repo_obj = (
                repo_exec.scalar_one_or_none()
                if hasattr(repo_exec, "scalar_one_or_none")
                else None
            )
            if inspect.iscoroutine(repo_obj):
                repo_obj = await repo_obj

        # 1c. Generate Query Embedding for semantic retrieval if not provided
        vector_status = "not_attempted"
        vector_provider = None
        is_synthetic = False
        if query_embedding is None and question:
            try:
                from apps.api.src.services.code_atom.embedding import (
                    generate_code_embedding,
                    get_embedding_provenance,
                )

                prov = get_embedding_provenance()
                vector_provider = prov.get("provider")
                is_synthetic = prov.get("is_synthetic", False)

                query_embedding = generate_code_embedding(question, input_type="query")
                if query_embedding is not None:
                    vector_status = "synthetic" if is_synthetic else "semantic"
                else:
                    vector_status = "failed"
            except Exception as e:
                query_embedding = None
                vector_status = f"error: {str(e)}"
        elif query_embedding is not None:
            vector_status = "provided"

        # 1d. Stratified Retrieval Depth (AI PIE V1 Section 8)
        # HOT (FAST): 10 candidates per signal
        # WARM (MEDIUM): 20 candidates per signal
        # COLD (DEEP): 40 candidates per signal
        tier_upper = (thinking_tier or "FAST").upper()
        if tier_upper == "DEEP" or (
            tier_upper == "MEDIUM" and (analyzed.is_architectural_query or analyzed.is_temporal)
        ):
            retrieval_depth = "COLD"
            limit_per_signal = 40
            expansion_max = 40
            expansion_depth = 2
        elif tier_upper == "MEDIUM" or analyzed.is_architectural_query or analyzed.is_temporal:
            retrieval_depth = "WARM"
            limit_per_signal = 20
            expansion_max = 20
            expansion_depth = 2
        else:
            retrieval_depth = "HOT"
            limit_per_signal = 10
            expansion_max = 10
            expansion_depth = 2

        # 2. Multi-Signal Retrieval (Lexical + Vector + Semantic)
        raw_candidates = await MultiSignalRetriever.retrieve_candidates(
            session=session,
            snapshot_id=snapshot_id,
            analyzed_query=analyzed,
            limit_per_signal=limit_per_signal,
            query_embedding=query_embedding,
            repository_id=repository_id,
        )

        # 3. Structural Relationship Expansion (Multi-hop graph traversal)
        expanded_candidates = await RelationshipExpander.expand_candidates(
            session=session,
            snapshot_id=snapshot_id,
            seed_candidates=raw_candidates,
            max_expansions=expansion_max,
            max_depth=expansion_depth,
        )

        # 3b. STAR-RAG Temporal Rule Graph Retrieval
        use_star_rag_flag = (
            enable_star_rag
            if enable_star_rag is not None
            else getattr(settings, "STAR_RAG_ENABLED", False)
        )
        from apps.api.src.services.context_engine.star_rag import (
            StarRagContextService,
            TemporalStarRagRouter,
        )

        should_route_temporal, temporal_route_reason = (
            TemporalStarRagRouter.should_route_to_temporal_star_rag(
                query_text=question,
                analyzed_query=analyzed,
                flag_enabled=use_star_rag_flag,
                force_temporal_star_rag=force_temporal_star_rag,
            )
        )

        star_rag_diagnostics: dict[str, Any] = {
            "routing_decision": temporal_route_reason,
            "selective_routing_applied": True,
        }
        star_rag_applied = False
        temporal_star_rag_evidence: list[dict[str, Any]] = []

        if should_route_temporal:
            try:
                star_res = await StarRagContextService.run_star_rag_pipeline_async(
                    candidates=expanded_candidates,
                    analyzed_query=analyzed,
                    query_text=question,
                    session=session,
                    snapshot_id=snapshot_id,
                    repository_id=repository_id,
                )
                expanded_candidates = star_res.candidates
                star_rag_applied = not star_res.is_fallback
                star_rag_diagnostics.update(
                    {
                        "is_fallback": star_res.is_fallback,
                        "fallback_reason": star_res.fallback_reason,
                        "top_rules_count": len(star_res.top_rules),
                        "rule_nodes_count": len(star_res.rule_nodes),
                        "selected_edges_count": len(star_res.selected_edges),
                        "initial_mdl_cost": round(star_res.initial_mdl_cost, 2),
                        "final_mdl_cost": round(star_res.final_mdl_cost, 2),
                        "ranked_events_count": len(star_res.ranked_events),
                        "temporal_evidence_count": len(star_res.temporal_evidence),
                    }
                )
                if not star_res.is_fallback and star_res.temporal_evidence:
                    temporal_star_rag_evidence = star_res.temporal_evidence
            except Exception as exc:
                star_rag_applied = False
                star_rag_diagnostics.update(
                    {
                        "exception_occurred": True,
                        "is_fallback": True,
                        "fallback_reason": str(exc),
                        "error": str(exc),
                    }
                )
        else:
            star_rag_diagnostics.update(
                {
                    "is_fallback": True,
                    "fallback_reason": temporal_route_reason,
                }
            )

        # 3c. MemoTime Operator-Aware Temporal Retrieval (arXiv:2510.13614: "MemoTime: Memory-Augmented Temporal Knowledge Graph Enhanced Large Language Model Reasoning")
        use_memotime = (
            enable_memotime
            if enable_memotime is not None
            else getattr(settings, "MEMOTIME_ENABLED", False)
        )
        memotime_diagnostics: dict[str, Any] = {}
        memotime_success = False
        if use_memotime:
            try:
                from apps.api.src.services.context_engine.memotime import (
                    MemoTimeExperienceStore,
                    MemoTimeService,
                )

                experiences = []
                if repository_id is not None and session is not None:
                    experiences = await MemoTimeExperienceStore.retrieve_relevant_experiences_async(
                        session=session,
                        repository_id=repository_id,
                        branch="main",
                        target_entities=analyzed.symbol_candidates if analyzed else None,
                        intent_type=(
                            analyzed.structured_temporal_intent.intent_type.value
                            if analyzed and analyzed.structured_temporal_intent
                            else None
                        ),
                    )

                memo_res = MemoTimeService.run_memotime_pipeline(
                    candidates=expanded_candidates,
                    analyzed_query=analyzed,
                    query_text=question,
                    experiences=experiences,
                )
                expanded_candidates = memo_res.candidates
                memotime_success = not memo_res.is_fallback
                memotime_diagnostics = {
                    "strategy": (
                        memo_res.strategy_used.value
                        if hasattr(memo_res.strategy_used, "value")
                        else str(memo_res.strategy_used)
                    ),
                    "is_fallback": memo_res.is_fallback,
                    "fallback_reason": memo_res.fallback_reason,
                    "applied_signals_count": memo_res.applied_signals_count,
                    "reused_experiences_count": len(memo_res.experiences_used),
                    **memo_res.diagnostics,
                }

                # Persist high-confidence verified reasoning trace to experience memory
                if (
                    memo_res.new_experience_candidate
                    and repository_id is not None
                    and session is not None
                ):
                    await MemoTimeExperienceStore.record_verified_experience_async(
                        session=session,
                        repository_id=repository_id,
                        branch="main",
                        query_text=memo_res.new_experience_candidate.query_text,
                        intent_type=memo_res.new_experience_candidate.intent_type,
                        target_entities=memo_res.new_experience_candidate.target_entities,
                        commit_sha=memo_res.new_experience_candidate.commit_sha,
                        valid_from=memo_res.new_experience_candidate.valid_from,
                        valid_to=memo_res.new_experience_candidate.valid_to,
                        verified_outcome=memo_res.new_experience_candidate.verified_outcome,
                        confidence_score=memo_res.new_experience_candidate.confidence_score,
                        is_verified=memo_res.new_experience_candidate.is_verified,
                        attribution=memo_res.new_experience_candidate.attribution,
                    )
            except Exception as exc:
                memotime_success = False
                memotime_diagnostics = {
                    "exception_occurred": True,
                    "is_fallback": True,
                    "fallback_reason": str(exc),
                    "error": str(exc),
                }

        # 4. Multi-Signal Ranking or Structure-Aware STAR-RAG (Selective Intent Routing)
        star_rag_flag = (
            enable_structure_aware_star_rag
            if enable_structure_aware_star_rag is not None
            else getattr(settings, "STRUCTURE_AWARE_STAR_RAG_ENABLED", False)
        )

        from apps.api.src.services.context_engine.star_rag_structure.selective_router import (
            StarRagSelectiveRouter,
        )

        should_route_star, route_reason = StarRagSelectiveRouter.should_route_to_star_rag(
            query_text=question,
            analyzed_query=analyzed,
            candidates=expanded_candidates,
            flag_enabled=star_rag_flag,
            force_star_rag=force_structure_aware_star_rag,
        )

        struct_star_rag_applied = False
        struct_star_rag_diagnostics: dict[str, Any] = {
            "routing_decision": route_reason,
            "selective_routing_applied": True,
        }
        struct_evidence_paths: list[Any] = []

        if should_route_star:
            try:
                from apps.api.src.services.context_engine.star_rag_structure.service import (
                    StructureAwareStarRagService,
                )

                ranked, star_struct_res = await StructureAwareStarRagService.run_pipeline_async(
                    candidates=expanded_candidates,
                    query_text=question,
                    analyzed_query=analyzed,
                    query_embedding=query_embedding,
                    session=session,
                    snapshot_id=snapshot_id,
                    enable_snr=getattr(settings, "STRUCTURE_AWARE_SNR_ENABLED", True),
                    enable_dtp=getattr(settings, "STRUCTURE_AWARE_DTP_ENABLED", True),
                    enable_ssaf=getattr(settings, "STRUCTURE_AWARE_SSAF_ENABLED", True),
                )
                struct_star_rag_applied = not star_struct_res.is_fallback
                struct_star_rag_diagnostics.update(
                    {
                        "is_fallback": star_struct_res.is_fallback,
                        "fallback_reason": star_struct_res.fallback_reason,
                        **star_struct_res.diagnostics,
                    }
                )
                if not star_struct_res.is_fallback and star_struct_res.evidence_paths:
                    struct_evidence_paths = star_struct_res.evidence_paths
            except Exception as exc:
                struct_star_rag_applied = False
                struct_star_rag_diagnostics.update(
                    {
                        "exception_occurred": True,
                        "is_fallback": True,
                        "fallback_reason": str(exc),
                        "error": str(exc),
                    }
                )
                ranked = MultiSignalRanker.rank_candidates(
                    candidates=expanded_candidates,
                    analyzed_query=analyzed,
                )
        else:
            ranked = MultiSignalRanker.rank_candidates(
                candidates=expanded_candidates,
                analyzed_query=analyzed,
            )

        # 4b. EvoReasoner Multi-Route Planning, Beam Search & Proof-Chain Aggregation (arXiv:2509.15464)
        use_evoreasoner = (
            enable_evoreasoner
            if enable_evoreasoner is not None
            else getattr(settings, "EVOREASONER_ENABLED", False)
        )
        proof_chains = []
        evoreasoner_applied = False
        evoreasoner_diagnostics: dict[str, Any] = {}

        if use_evoreasoner and repository_id is not None:
            try:
                from apps.api.src.services.evoreasoner.aggregator import ProofChainAggregator
                from apps.api.src.services.evoreasoner.beam_search import EvoBeamSearchEngine
                from apps.api.src.services.evoreasoner.planner import EvoRoutePlanner

                # Identify seed entities from query analysis and top retrieved candidates
                seed_entities = list(analyzed.symbol_candidates)
                if not seed_entities and analyzed.path_candidates:
                    seed_entities.extend(analyzed.path_candidates)
                if not seed_entities and ranked:
                    for r in ranked[:3]:
                        if r.candidate.name and r.candidate.name not in ("dependency", "import"):
                            seed_entities.append(r.candidate.name)

                # Generate bounded multi-route plan
                plan = EvoRoutePlanner.generate_multi_route_plan(
                    query_text=question,
                    seed_entities=seed_entities,
                )

                if plan.selected_routes:
                    search_res = await EvoBeamSearchEngine.search_paths(
                        session=session,
                        plan=plan,
                        repository_id=repository_id,
                        branch="main",
                        grounded_entities=seed_entities,
                    )

                    if search_res.paths:
                        agg_res = ProofChainAggregator.aggregate_paths(
                            paths=search_res.paths,
                            query_text=question,
                            temporal_intent=plan.temporal_intent,
                            repository_id=repository_id,
                            branch="main",
                        )
                        proof_chains = agg_res.chains
                        evoreasoner_applied = len(proof_chains) > 0
                        evoreasoner_diagnostics = {
                            "routes_planned": len(plan.selected_routes),
                            "paths_explored": search_res.total_paths_explored,
                            "paths_found": len(search_res.paths),
                            "proof_chains_aggregated": len(proof_chains),
                            "rejected_paths": agg_res.rejected_paths_count,
                            "deduplicated_chains": agg_res.deduplicated_chains_count,
                            **agg_res.aggregation_diagnostics,
                        }
                    else:
                        evoreasoner_applied = False
                        evoreasoner_diagnostics = {
                            "routes_planned": len(plan.selected_routes),
                            "paths_found": 0,
                            "search_diagnostics": search_res.search_diagnostics,
                            "is_grounded_abstention": True,
                            "reason": "no_grounded_proof_path_found",
                        }
                else:
                    evoreasoner_applied = False
                    evoreasoner_diagnostics = {
                        "routes_planned": 0,
                        "fallback_reason": "no_routes_generated",
                        "is_grounded_abstention": True,
                        "reason": "no_routes_generated",
                    }
            except Exception as exc:
                evoreasoner_applied = False
                evoreasoner_diagnostics = {
                    "exception_occurred": True,
                    "error": str(exc),
                }

        # 5a. Retrieve Customer Project Knowledge
        if project_id is None:
            snap_stmt = (
                select(Repository.project_id)
                .join(RepositorySnapshot, RepositorySnapshot.repository_id == Repository.id)
                .where(RepositorySnapshot.id == snapshot_id)
            )
            project_id = (await session.execute(snap_stmt)).scalar_one_or_none()

        knowledge_context = ""
        knowledge_records = []
        if project_id is not None:
            (
                knowledge_context,
                knowledge_records,
            ) = await KnowledgeRetriever.retrieve_project_knowledge(
                session=session,
                project_id=project_id,
                analyzed_query=analyzed,
                query_embedding=query_embedding,
                ranked_candidates=ranked,
            )

        # 5b. Global Repository Architecture Skeleton (Macro/Architecture Context Injection)
        skeleton_context = ""
        if analyzed.is_architectural_query or len(ranked) < 5:
            try:
                from apps.api.src.services.context_engine.skeleton import RepositorySkeletonBuilder

                skeleton_context = await RepositorySkeletonBuilder.build_skeleton(
                    session=session,
                    snapshot_id=snapshot_id,
                )
            except Exception:
                skeleton_context = ""

        # 5c. Unified Context Budget Envelope (AI PIE V1 Section 8)
        total_token_budget = settings.CONTEXT_BUDGET_TOKENS
        total_char_budget = total_token_budget * 4

        # Skeleton capped at max 15% of budget
        skeleton_budget_chars = int(total_char_budget * 0.15)
        if skeleton_context and len(skeleton_context) > skeleton_budget_chars:
            skel_suffix = "\n... [skeleton truncated to budget]"
            truncate_skel = max(0, skeleton_budget_chars - len(skel_suffix))
            skeleton_context = skeleton_context[:truncate_skel] + skel_suffix

        # Knowledge capped at max 20% of budget
        knowledge_budget_chars = int(total_char_budget * 0.20)
        if knowledge_context and len(knowledge_context) > knowledge_budget_chars:
            know_suffix = "\n... [knowledge truncated to budget]"
            truncate_know = max(0, knowledge_budget_chars - len(know_suffix))
            knowledge_context = knowledge_context[:truncate_know] + know_suffix

        # Allocate remainder to code candidates and structural paths (at least 65% of budget)
        used_aux_chars = len(skeleton_context) + len(knowledge_context)
        code_char_budget = max(2000, total_char_budget - used_aux_chars)
        code_token_budget = max(500, code_char_budget // 4)

        # 5d. Assemble Code Context within Envelope Budget
        assembled = ContextAssembler.assemble_context(
            ranked_candidates=ranked,
            max_tokens=code_token_budget,
            proof_chains=proof_chains,
            evidence_paths=struct_evidence_paths,
            temporal_evidence=temporal_star_rag_evidence,
        )

        # Convert retrieved knowledge and integration records into evidence items
        knowledge_evidence_items: list[dict[str, Any]] = []
        for rec in knowledge_records:
            source_type = rec.get("source_type") or "CUSTOMER"
            is_integration = source_type.upper() in ("GITHUB", "INTEGRATION") or bool(
                rec.get("source_reference_type")
            )
            ev_type = "integration" if is_integration else "knowledge"
            ref_type = rec.get("source_reference_type")
            ref_id = rec.get("source_reference_id")

            rec_score = float(rec.get("score", 1.0))
            norm_rel = min(1.0, max(0.2, round(rec_score / 15.0, 2)))

            file_identifier = (
                rec.get("related_file_path")
                or f"{source_type.lower()}/{ref_id or rec.get('title', 'note')}"
            )
            symbol_identifier = rec.get("related_symbol") or rec.get("title")

            item_dict: dict[str, Any] = {
                "type": ev_type,
                "file": file_identifier,
                "symbol": symbol_identifier,
                "lines": None,
                "relevance": norm_rel,
                "snippet": rec.get("content"),
                "source_type": source_type,
                "source_reference_type": ref_type,
                "source_reference_id": ref_id,
                "category": rec.get("category"),
                "title": rec.get("title"),
                "retrieval_reason": f"Project {ev_type} retrieval (score {rec_score})",
                "provenance": {
                    "id": rec.get("id"),
                    "source_type": source_type,
                    "source_reference_type": ref_type,
                    "source_reference_id": ref_id,
                    "title": rec.get("title"),
                    "category": rec.get("category"),
                    "knowledge_metadata": rec.get("knowledge_metadata", {}),
                },
            }
            knowledge_evidence_items.append(item_dict)
            if symbol_identifier and symbol_identifier not in assembled.related_entities:
                assembled.related_entities.append(symbol_identifier)

        # Check for explicit issue/PR requests that have no matching records
        query_explicit_issue_refs = set(
            re.findall(r"(?:#|issue\s*#?|pr\s*#?|pull\s*#?|ticket\s*#?)\s*(\d+)", question, re.IGNORECASE)
        )
        if query_explicit_issue_refs:
            matched_issue_refs = {
                str(rec.get("source_reference_id", "")).lstrip("#").strip()
                for rec in knowledge_records
                if rec.get("source_reference_id")
            }
            unmatched_requested_refs = query_explicit_issue_refs - matched_issue_refs
            if unmatched_requested_refs:
                GENERIC_TOKENS = {
                    "issue", "pr", "pull", "request", "ticket", "task", "say", "about",
                    "what", "how", "why", "when", "does", "the", "for", "and", "or", "to", "in"
                }
                meaningful_kws = [
                    k.lower() for k in analyzed.keywords
                    if k.lower() not in GENERIC_TOKENS and k not in query_explicit_issue_refs and len(k) > 1
                ]
                has_code_grounding = any(
                    any(kw in c.name.lower() or kw in c.path.lower() or (c.content and kw in c.content.lower()) for kw in meaningful_kws)
                    for c in raw_candidates
                )
                if not has_code_grounding:
                    missing_str = ", ".join([f"#{r}" for r in sorted(unmatched_requested_refs)])
                    abstention_content = (
                        f"### Insufficient Evidence\n\n"
                        f"I searched the project context and connected integrations for **{missing_str}** "
                        f"('{question}'), but did not find matching issues, pull requests, or specifications.\n\n"
                        f"No matching integration records or implementation code were found in the project."
                    )
                    return GroundedAnswer(
                        content=abstention_content,
                        evidence=[],
                        related_entities=[],
                        confidence="LOW",
                        debug_signals={
                            "is_abstention": True,
                            "missing_integration_reference": list(unmatched_requested_refs),
                            "synthesis_gated": True,
                            "model": getattr(self.llm_provider, "model_name", "grounded-engine"),
                            "provider": getattr(self.llm_provider, "provider_name", "offline"),
                        },
                    )

        # Merge evidence items: prioritize integration/knowledge if relevant, or combine with code
        if knowledge_evidence_items:
            has_strong_knowledge = any(k.get("score", 0.0) >= 5.0 for k in knowledge_records)
            has_explicit_ref = any(
                k.get("source_reference_id") and k["source_reference_id"].lower() in question.lower()
                for k in knowledge_records
            )
            if has_strong_knowledge or has_explicit_ref or not assembled.evidence_items:
                all_evidence_items = knowledge_evidence_items + assembled.evidence_items
            else:
                all_evidence_items = assembled.evidence_items + knowledge_evidence_items
        else:
            all_evidence_items = assembled.evidence_items

        # Extract authoritative Git Snapshot intelligence
        snap_branch = getattr(snapshot_obj, "branch", None) if isinstance(getattr(snapshot_obj, "branch", None), str) else None
        snap_sha = getattr(snapshot_obj, "commit_sha", None) if isinstance(getattr(snapshot_obj, "commit_sha", None), str) else None
        repo_name = getattr(repo_obj, "name", None) if isinstance(getattr(repo_obj, "name", None), str) else "Codebase"
        repo_full_name = getattr(repo_obj, "full_name", None) if isinstance(getattr(repo_obj, "full_name", None), str) else None
        repo_default_branch = getattr(repo_obj, "default_branch", None) if isinstance(getattr(repo_obj, "default_branch", None), str) else "main"
        active_branch = snap_branch or repo_default_branch or "main"
        active_commit_sha = snap_sha or "HEAD"
        repo_metadata_raw = getattr(repo_obj, "repo_metadata", None)
        repo_meta = dict(repo_metadata_raw) if isinstance(repo_metadata_raw, dict) else {}

        latest_commit_msg = repo_meta.get("latest_commit_message")
        latest_author = repo_meta.get("latest_commit_author")
        latest_date = repo_meta.get("latest_committed_at")
        recent_commits = list(repo_meta.get("recent_commits") or [])

        # If missing from repo_metadata, inspect CodeChunk in database
        if not latest_commit_msg:
            from apps.api.src.models.chunk import CodeChunk
            chunk_cm_stmt = (
                select(CodeChunk.commit_message, CodeChunk.commit_sha)
                .where(
                    CodeChunk.snapshot_id == snapshot_id,
                    CodeChunk.commit_message.isnot(None),
                    CodeChunk.commit_message != "",
                )
                .limit(1)
            )
            c_exec = await session.execute(chunk_cm_stmt)
            if inspect.iscoroutine(c_exec):
                c_exec = await c_exec
            c_row = c_exec.first() if hasattr(c_exec, "first") and not inspect.iscoroutine(c_exec.first) else None
            if inspect.iscoroutine(c_row):
                c_row = await c_row
            if c_row and isinstance(c_row, (tuple, list)) and len(c_row) >= 1 and c_row[0]:
                latest_commit_msg = c_row[0]
                if len(c_row) > 1 and c_row[1] and active_commit_sha in ("HEAD", "mock-initial-commit", "local-dev-commit", "unknown"):
                    active_commit_sha = c_row[1]

        # If still missing, check repository on disk
        if not latest_commit_msg and (repo_full_name or (repo_name and repo_name != "Codebase")):
            repos_base = os.getenv("UNOTUSK_REPOS_DIR", "/tmp/unotusk-repos")
            repo_slug = (repo_full_name.replace("/", "_") if repo_full_name else repo_name)
            s_dir = os.path.join(repos_base, repo_slug)
            if os.path.exists(s_dir):
                try:
                    if active_commit_sha in ("HEAD", "mock-initial-commit", "local-dev-commit", "unknown"):
                        s_res = subprocess.run(["git", "rev-parse", "HEAD"], cwd=s_dir, capture_output=True, text=True, timeout=3)
                        if s_res.returncode == 0 and s_res.stdout.strip():
                            active_commit_sha = s_res.stdout.strip()
                    m_res = subprocess.run(["git", "log", "-1", "--format=%s", "HEAD"], cwd=s_dir, capture_output=True, text=True, timeout=3)
                    if m_res.returncode == 0 and m_res.stdout.strip():
                        latest_commit_msg = m_res.stdout.strip()
                    a_res = subprocess.run(["git", "log", "-1", "--format=%an", "HEAD"], cwd=s_dir, capture_output=True, text=True, timeout=3)
                    if a_res.returncode == 0 and a_res.stdout.strip():
                        latest_author = a_res.stdout.strip()
                    d_res = subprocess.run(["git", "log", "-1", "--format=%cI", "HEAD"], cwd=s_dir, capture_output=True, text=True, timeout=3)
                    if d_res.returncode == 0 and d_res.stdout.strip():
                        latest_date = d_res.stdout.strip()
                    log_res = subprocess.run(["git", "log", "-10", "--format=%H%x1f%s%x1f%an%x1f%cI", "HEAD"], cwd=s_dir, capture_output=True, text=True, timeout=5)
                    if log_res.returncode == 0 and log_res.stdout.strip():
                        for line in log_res.stdout.strip().splitlines():
                            parts = line.split("\x1f")
                            if len(parts) >= 2:
                                recent_commits.append({
                                    "sha": parts[0],
                                    "message": parts[1],
                                    "author": parts[2] if len(parts) > 2 else "",
                                    "committed_at": parts[3] if len(parts) > 3 else "",
                                })
                except Exception:
                    pass

        git_context_parts = [
            "## REPOSITORY SNAPSHOT & GIT COMMIT METADATA",
            f"- Repository: {repo_name}",
            f"- Active Branch: {active_branch}",
            f"- Latest Commit SHA: {active_commit_sha}",
        ]
        if latest_commit_msg:
            git_context_parts.append(f"- Latest Commit Message: {latest_commit_msg}")
        if latest_author:
            git_context_parts.append(f"- Commit Author: {latest_author}")
        if latest_date:
            git_context_parts.append(f"- Committed At: {latest_date}")

        if recent_commits:
            git_context_parts.append("\n### Recent Commit History (Newest First):")
            for idx, c in enumerate(recent_commits[:10], 1):
                c_sha = (c.get("sha") or "")[:8]
                c_msg = c.get("message") or ""
                c_auth = c.get("author") or ""
                c_dt = c.get("committed_at") or ""
                details = f" ({c_auth}, {c_dt[:10]})" if c_auth or c_dt else ""
                git_context_parts.append(f"{idx}. [{c_sha}] {c_msg}{details}")

        git_context = "\n".join(git_context_parts)

        # Check if question asks about commits / git
        is_git_query = any(k in question.lower() for k in ("commit", "git", "sha", "log", "author", "revision", "hash", "latest change", "recent change"))
        if is_git_query and latest_commit_msg:
            commit_evidence_item = {
                "type": "commit",
                "file": f"git://{active_branch}/commit/{active_commit_sha[:8]}",
                "symbol": "HEAD",
                "lines": None,
                "relevance": 1.0,
                "snippet": f"Commit SHA: {active_commit_sha[:8]}\nMessage: {latest_commit_msg}\nAuthor: {latest_author or 'Repository Contributor'}\nDate: {latest_date or ''}",
                "commit_sha": active_commit_sha,
                "commit_message": latest_commit_msg,
                "retrieval_reason": "Authoritative repository snapshot commit metadata",
                "provenance": {
                    "branch": active_branch,
                    "commit_sha": active_commit_sha,
                    "commit_message": latest_commit_msg,
                    "author": latest_author,
                    "committed_at": latest_date,
                },
            }
            all_evidence_items.insert(0, commit_evidence_item)

        assembled.evidence_items = all_evidence_items

        full_prompt_parts = []
        if git_context:
            full_prompt_parts.append(git_context)
        if skeleton_context:
            full_prompt_parts.append(skeleton_context)
        if knowledge_context:
            full_prompt_parts.append(knowledge_context)
        if assembled.prompt_context:
            if skeleton_context:
                full_prompt_parts.append(f"## DETAILED REPOSITORY CODE EVIDENCE\n{assembled.prompt_context}")
            else:
                full_prompt_parts.append(assembled.prompt_context)

        full_prompt_context = "\n\n".join(full_prompt_parts)
        if len(full_prompt_context) > total_char_budget:
            budget_suffix = "\n... [context budget ceiling reached]"
            truncate_full = max(0, total_char_budget - len(budget_suffix))
            full_prompt_context = full_prompt_context[:truncate_full] + budget_suffix

        # 6. LLM Grounded Synthesis (Claude, Groq, or deterministic offline)
        answer = await self.llm_provider.generate_grounded_answer(
            question=question,
            project_context=full_prompt_context,
            evidence_items=all_evidence_items,
            related_entities=assembled.related_entities,
            conversation_history=conversation_history,
            thinking_tier=thinking_tier,
        )

        # Direction 3: Strict AST Citation Verification Gate
        from apps.api.src.services.llm.citation_verifier import ASTCitationVerifier

        sanitized_content, citation_stats = await ASTCitationVerifier.verify_and_sanitize_async(
            content=answer.content,
            snapshot_id=snapshot_id,
            session=session,
            evidence_items=all_evidence_items,
            strip_hallucinated_lines=True,
        )
        answer.content = sanitized_content
        answer.debug_signals["citation_verification"] = citation_stats

        # Attach retrieval debug signals
        has_vector = any("vector_similarity" in c.signals for c in raw_candidates)
        has_semantic = any("semantic_match" in c.signals for c in raw_candidates)
        answer.debug_signals.update(
            {
                "keywords": analyzed.keywords,
                "symbols_detected": analyzed.symbol_candidates,
                "paths_detected": analyzed.path_candidates,
                "concept_keywords": analyzed.concept_keywords,
                "is_architectural_query": analyzed.is_architectural_query,
                "skeleton_injected": bool(skeleton_context),
                "vector_search_used": has_vector,
                "semantic_search_used": has_semantic,
                "graph_traversal_depth": expansion_depth,
                "candidates_retrieved": len(raw_candidates),
                "candidates_expanded": len(expanded_candidates),
                "customer_knowledge_count": len(knowledge_records),
                "top_score": ranked[0].score if ranked else 0.0,
                "retrieval_depth": retrieval_depth,
                "limit_per_signal": limit_per_signal,
                "vector_status": vector_status,
                "vector_provider": vector_provider,
                "is_synthetic_vector": is_synthetic,
                "context_budget_tokens": total_token_budget,
                "context_budget_chars": total_char_budget,
                "final_context_chars": len(full_prompt_context),
                "skeleton_chars": len(skeleton_context) if skeleton_context else 0,
                "knowledge_chars": len(knowledge_context) if knowledge_context else 0,
                "code_context_chars": len(assembled.prompt_context),
                "analysis_metrics": analyzed.analysis_metrics,
                "memotime_used": memotime_success if use_memotime else False,
                "memotime_diagnostics": memotime_diagnostics,
                "star_rag_used": star_rag_applied if should_route_temporal else False,
                "star_rag_diagnostics": star_rag_diagnostics,
                "star_rag_temporal_evidence_count": len(temporal_star_rag_evidence),
                "star_rag_temporal_routing_decision": temporal_route_reason,
                "structure_aware_star_rag_used": (
                    struct_star_rag_applied if should_route_star else False
                ),
                "structure_aware_star_rag_diagnostics": struct_star_rag_diagnostics,
                "star_rag_evidence_paths_count": len(struct_evidence_paths),
                "star_rag_routing_decision": route_reason,
                "evoreasoner_used": evoreasoner_applied if use_evoreasoner else False,
                "evoreasoner_diagnostics": evoreasoner_diagnostics,
                "proof_chains_count": len(proof_chains),
                "synthesis_gated": answer.debug_signals.get("is_abstention", False),
            }
        )

        return answer
