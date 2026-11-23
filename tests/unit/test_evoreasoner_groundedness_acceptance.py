"""
EvoReasoner Groundedness and Strict Continuity Acceptance Tests (Phase 3.5).
Reference: arXiv:2509.15464 ("EvoReasoner: Temporal Reasoning with LLMs Augmented by Evolving Knowledge Graphs").

Verifies:
1. Known entity with valid multi-hop path (PaymentSvc -> StripeGw -> AuditLogger).
2. Known entity with no valid connected path (settings_modal -> explicit grounded no-result).
3. Unknown entity (NonExistentService -> explicit grounded no-result).
4. Query with multiple possible routes.
5. Query requiring temporal/evolution evidence.
"""

from __future__ import annotations

import uuid
from datetime import UTC, datetime

import pytest
from sqlalchemy.ext.asyncio import AsyncSession, async_sessionmaker, create_async_engine

from apps.api.src.db.base import Base
from apps.api.src.models.enums import (
    IntegrationProvider,
    IntegrationStatus,
    ProjectStatus,
)
from apps.api.src.models.evokg import EvoKGTriplet
from apps.api.src.models.integration import Integration
from apps.api.src.models.organization import Organization
from apps.api.src.models.project import Project
from apps.api.src.models.repository import Repository
from apps.api.src.models.snapshot import RepositorySnapshot
from apps.api.src.services.context_engine.memotime import TemporalIntentType
from apps.api.src.services.evoreasoner.aggregator import ProofChainAggregator
from apps.api.src.services.evoreasoner.beam_search import (
    EvoBeamSearchEngine,
    is_entity_grounded_in_query,
)
from apps.api.src.services.evoreasoner.planner import EvoRoutePlanner


@pytest.fixture
async def sqlite_session():
    """In-memory SQLite async test session fixture."""
    engine = create_async_engine("sqlite+aiosqlite:///:memory:", echo=False)
    async with engine.begin() as conn:
        await conn.run_sync(Base.metadata.create_all)

    async_session = async_sessionmaker(engine, expire_on_commit=False, class_=AsyncSession)
    async with async_session() as session:
        # Seed minimal org, project, repo, snapshot
        org = Organization(id=uuid.uuid4(), name="TestOrg", slug="test-org")
        project = Project(
            id=uuid.uuid4(),
            organization_id=org.id,
            name="TestProj",
            slug="test-proj",
            status=ProjectStatus.READY,
        )
        integ = Integration(
            id=uuid.uuid4(),
            project_id=project.id,
            provider=IntegrationProvider.GITHUB,
            status=IntegrationStatus.CONNECTED,
        )
        repo = Repository(
            id=uuid.uuid4(),
            project_id=project.id,
            integration_id=integ.id,
            external_id="ext-100",
            owner="acme",
            name="test-repo",
            full_name="acme/test-repo",
            default_branch="main",
            url="https://github.com/acme/test-repo",
        )
        snap = RepositorySnapshot(id=uuid.uuid4(), repository_id=repo.id, commit_sha="abc1234", branch="main")
        session.add_all([org, project, integ, repo, snap])
        await session.commit()
        yield session, repo.id, snap.id

    await engine.dispose()


def _make_triplet(
    repo_id: uuid.UUID,
    snapshot_id: uuid.UUID,
    subject: str,
    relation: str,
    object_id: str,
    *,
    branch: str = "main",
    confidence: float = 0.90,
    observation_time: datetime | None = None,
    supersedes_id: uuid.UUID | None = None,
    superseded_by_id: uuid.UUID | None = None,
    file_path: str | None = None,
) -> EvoKGTriplet:
    return EvoKGTriplet(
        id=uuid.uuid4(),
        repository_id=repo_id,
        snapshot_id=snapshot_id,
        branch=branch,
        subject_id=subject,
        relation=relation,
        object_id=object_id,
        file_path=file_path,
        is_exclusive=False,
        scope_key="default",
        observation_time=observation_time or datetime.now(UTC),
        supersedes_id=supersedes_id,
        superseded_by_id=superseded_by_id,
        confidence_score=confidence,
        confidence_level="HIGH" if confidence >= 0.8 else "UNCERTAIN",
        is_uncertain=confidence < 0.6,
        has_temporal_conflict=False,
        fingerprint=f"fp_{subject}_{relation}_{object_id}_{uuid.uuid4().hex[:6]}",
        provenance={"branch": branch},
    )


def test_is_entity_grounded_in_query_logic():
    """Test helper entity grounding matching against symbol suffixes and qualified names."""
    # 1. Exact match
    assert is_entity_grounded_in_query("PaymentSvc", "PaymentSvc")
    assert is_entity_grounded_in_query("PaymentSvc_v0", "PaymentSvc")

    # 2. Qualified symbol match
    assert is_entity_grounded_in_query("services/pay.py::PaymentSvc", "PaymentSvc")
    assert is_entity_grounded_in_query("services/pay.py::PaymentSvc_v1", "PaymentSvc")

    # 3. Unrelated symbol rejection (settings_modal must NOT match run_incremental_ingestion)
    assert not is_entity_grounded_in_query("app/lib/settings_modal.dart::run_incremental_ingestion", "settings_modal")
    assert not is_entity_grounded_in_query("services/ingest.py::run_incremental_ingestion", "settings_modal")


@pytest.mark.asyncio
async def test_case_1_known_entity_valid_multihop_path(sqlite_session):
    """Case 1: Known entity with valid multi-hop path (PaymentSvc -> StripeGw -> AuditLogger)."""
    session, repo_id, snap_id = sqlite_session

    t1 = _make_triplet(
        repo_id=repo_id,
        snapshot_id=snap_id,
        subject="PaymentSvc",
        relation="CALLS",
        object_id="StripeGw",
        confidence=0.95,
    )
    t2 = _make_triplet(
        repo_id=repo_id,
        snapshot_id=snap_id,
        subject="StripeGw",
        relation="CALLS",
        object_id="AuditLogger",
        confidence=0.92,
    )
    session.add_all([t1, t2])
    await session.commit()

    query = "How does PaymentSvc call AuditLogger?"
    plan = EvoRoutePlanner.generate_multi_route_plan(
        query_text=query,
        seed_entities=["PaymentSvc"],
    )
    assert len(plan.selected_routes) > 0

    search_res = await EvoBeamSearchEngine.search_paths(
        session=session,
        plan=plan,
        repository_id=repo_id,
        branch="main",
        grounded_entities=["PaymentSvc"],
    )
    assert len(search_res.paths) > 0

    agg_res = ProofChainAggregator.aggregate_paths(
        paths=search_res.paths,
        query_text=query,
        temporal_intent=plan.temporal_intent,
        repository_id=repo_id,
        branch="main",
    )
    assert len(agg_res.chains) > 0
    first_chain = agg_res.chains[0]
    assert first_chain.source_entity == "PaymentSvc"


@pytest.mark.asyncio
async def test_case_2_known_entity_no_valid_path_abstention(sqlite_session):
    """Case 2: Known entity with no valid connected path (settings_modal -> explicit grounded no-result)."""
    session, repo_id, snap_id = sqlite_session

    # Ingest triplets that happen to have a settings_modal.dart file path in metadata
    t_unrelated = _make_triplet(
        repo_id=repo_id,
        snapshot_id=snap_id,
        subject="services/ingestion.py::run_incremental_ingestion",
        relation="CALLS",
        object_id="widgets/icon.dart::Icon",
        file_path="app/lib/screens/settings_modal.dart",
        confidence=0.88,
    )
    session.add(t_unrelated)
    await session.commit()

    query = "How did settings_modal evolve and what CALLS relationships were added?"
    plan = EvoRoutePlanner.generate_multi_route_plan(
        query_text=query,
        seed_entities=["settings_modal"],
    )

    search_res = await EvoBeamSearchEngine.search_paths(
        session=session,
        plan=plan,
        repository_id=repo_id,
        branch="main",
        grounded_entities=["settings_modal"],
    )
    # Must NOT return paths because run_incremental_ingestion is not settings_modal
    assert len(search_res.paths) == 0


@pytest.mark.asyncio
async def test_case_3_unknown_entity_abstention(sqlite_session):
    """Case 3: Unknown entity (NonExistentService -> explicit grounded no-result)."""
    session, repo_id, snap_id = sqlite_session

    query = "What does NonExistentService call?"
    plan = EvoRoutePlanner.generate_multi_route_plan(
        query_text=query,
        seed_entities=["NonExistentService"],
    )

    search_res = await EvoBeamSearchEngine.search_paths(
        session=session,
        plan=plan,
        repository_id=repo_id,
        branch="main",
        grounded_entities=["NonExistentService"],
    )
    assert len(search_res.paths) == 0


@pytest.mark.asyncio
async def test_case_4_multiple_possible_routes(sqlite_session):
    """Case 4: Query with multiple possible routes evaluated and pruned deterministically."""
    session, repo_id, snap_id = sqlite_session

    t_caller = _make_triplet(
        repo_id=repo_id,
        snapshot_id=snap_id,
        subject="LoginController",
        relation="CALLS",
        object_id="AuthManager",
        confidence=0.92,
    )
    t_val = _make_triplet(
        repo_id=repo_id,
        snapshot_id=snap_id,
        subject="AuthManager",
        relation="VALIDATES",
        object_id="TokenValidator",
        confidence=0.90,
    )
    t_mut = _make_triplet(
        repo_id=repo_id,
        snapshot_id=snap_id,
        subject="TokenValidator",
        relation="MUTATES",
        object_id="UserSession",
        confidence=0.88,
    )
    session.add_all([t_caller, t_val, t_mut])
    await session.commit()

    query = "How does AuthManager validate tokens and reference user sessions?"
    plan = EvoRoutePlanner.generate_multi_route_plan(
        query_text=query,
        seed_entities=["AuthManager"],
    )
    assert len(plan.selected_routes) >= 2

    search_res = await EvoBeamSearchEngine.search_paths(
        session=session,
        plan=plan,
        repository_id=repo_id,
        branch="main",
        grounded_entities=["AuthManager"],
    )
    assert len(search_res.paths) >= 1


@pytest.mark.asyncio
async def test_case_5_temporal_evolution_evidence(sqlite_session):
    """Case 5: Query requiring temporal/evolution evidence across supersession."""
    session, repo_id, snap_id = sqlite_session

    old_id = uuid.uuid4()
    new_id = uuid.uuid4()
    t_old = _make_triplet(
        repo_id=repo_id,
        snapshot_id=snap_id,
        subject="BillingService",
        relation="CALLS",
        object_id="LegacyStripeClient",
        confidence=0.88,
        observation_time=datetime(2025, 1, 1, tzinfo=UTC),
        superseded_by_id=new_id,
    )
    t_old.id = old_id

    t_new = _make_triplet(
        repo_id=repo_id,
        snapshot_id=snap_id,
        subject="BillingService",
        relation="CALLS",
        object_id="ModernStripeClient",
        confidence=0.95,
        observation_time=datetime(2026, 1, 1, tzinfo=UTC),
        supersedes_id=old_id,
    )
    t_new.id = new_id

    session.add_all([t_old, t_new])
    await session.commit()

    query = "How did BillingService evolve across releases?"
    plan = EvoRoutePlanner.generate_multi_route_plan(
        query_text=query,
        seed_entities=["BillingService"],
    )
    assert plan.temporal_intent in (TemporalIntentType.EVOLUTION, TemporalIntentType.HISTORICAL)

    search_res = await EvoBeamSearchEngine.search_paths(
        session=session,
        plan=plan,
        repository_id=repo_id,
        branch="main",
        grounded_entities=["BillingService"],
    )
    assert len(search_res.paths) >= 1
