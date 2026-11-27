# Design Specification: Track T5 — Temporal Decision Consistency Engine (TDCE) & Pre-Merge CI Validation Gate

**Date:** 2026-11-24  
**Status:** PROPOSED (Pending Human Partner Approval)  
**Target Release:** Loki v0.5.1 / V0.6.0  
**Scope:** Track T5 Core Engine, REST Validation API, Platform-Agnostic CI Client, GitHub Action Adapter, and Acceptance Test Suite  

---

## 1. Intent & Purpose

Unotusk has achieved robust Level 1–4 intelligence (Structural AST parsing, ATOM temporal decomposition, EvoKG relational graph reasoning, and 9 proactive risk analyzers). However, conventional codebase intelligence only answers queries retrospectively.

The goal of **Track T5 — Temporal Decision Consistency Engine (TDCE)** is to elevate Unotusk to **Level 5: Architectural Decision Intelligence**. Instead of merely describing what exists or what broke in the past, Unotusk acts as an **active pre-merge architectural guardian**: mathematically validating whether a proposed software change ($\Delta G$) violates active historical Architectural Decision Records (ADRs) or engineering constraints ($C_t$) before the code is merged into production ($G_t \oplus \Delta G \models C_t$).

The initial implementation targets **Approach A (Lightweight GitHub Action + REST API)** while establishing the direct architectural foundation for **Approach C (Platform-Agnostic CLI: `unotusk ci check`)**. Approach B (public inbound GitHub App webhooks) is explicitly deferred.

---

## 2. Goals, Non-Goals & Anti-Goals

### 2.1 Goals
1. **Platform-Independent Decision Engine:** Implement the T5 TDCE core in `apps/api/src/services/decision_engine/` completely decoupled from GitHub, GitLab, or any CI platform.
2. **Deterministic Constraint Compilation:** Convert approved, active ADRs and constraints stored in `project_knowledge` into formal, machine-evaluable architectural rules (Forbidden Dependencies, Required Mediators, Layer Boundaries, Encapsulation Invariants).
3. **Candidate Architecture Simulation ($G' = G_t \oplus \Delta G$):** Synthesize the prospective architecture by applying Git diff mutations to the base AST graph without altering the primary database snapshot.
4. **Pre-Existing Debt vs. New Violation Discrimination:** Distinguish between violations that already existed in the base commit $G_t$ versus violations newly introduced by $\Delta G$.
5. **Exception & Supersession Awareness:** Respect temporal validity intervals, supersession links (tombstoning superseded ADRs), and approved scoped exceptions (`KnowledgeCategory.EXCEPTION`).
6. **Platform-Agnostic REST Validation API:** Provide `POST /api/v1/projects/{project_id}/ci/validate-pr` authenticated via scoped, revocable CI tokens.
7. **Lightweight CI Client & GitHub Action Adapter:** Provide a standalone Python CLI client (`scripts/ci/unotusk_ci_client.py`) and a GitHub Action wrapper (`.github/actions/unotusk-gate/action.yml`).
8. **Dual Enforcement Modes:** Support `advisory` (default during onboarding) and `enforced` (blocks PR merges on confirmed deterministic violations).
9. **Approach C Foundation:** Ensure the engine interface directly powers `unotusk ci check --base <sha> --head <sha>`.

### 2.2 Non-Goals
- **Code Generation or Auto-Refactoring:** T5 is strictly a read-only analysis and validation gate; it never mutates source code.
- **Ordinary Syntax / Style Linting:** Traditional linting is left to Ruff/ESLint.
- **Inbound Webhook App Integration (Approach B):** Deferred to avoid requiring public ingress into private customer networks.
- **Third-Party SaaS Dependencies:** Zero external databases or paid cloud APIs.

### 2.3 Anti-Goals
- **No False Compliance on Failure:** In enforced mode, engine timeouts, unreachable servers, or stale evidence must fail-closed, never silently passing.
- **No Blocking on Speculation:** LLM-inferred or advisory risks must never block a PR; only approved deterministic constraints may trigger an automated `BLOCK`.
- **No Blind Trust of CI Evidence:** The server must independently verify commit SHAs, merge bases, and diffs from its own bare Git mirror (`/var/data/repos/`).
- **No Customer Code Execution:** Static AST and dependency analysis only—never execute customer code or binaries.

---

## 3. Approaches Considered & Selected Architecture

### 3.1 Approaches Evaluated
1. **Approach A: Lightweight GitHub Action + REST API (SELECTED):**  
   The GitHub runner invokes a lightweight client that sends commit SHAs to the Unotusk API server. Unotusk computes the verification server-side and returns the verdict. The action fails CI on `BLOCK` and posts a Markdown PR summary.  
   *Trade-offs:* Minimal footprint in customer repo (10-line YAML), works with private/self-hosted runners, requires zero public firewall openings.
2. **Approach B: Server-Side GitHub App with Checks API (DEFERRED):**  
   Unotusk receives GitHub webhooks directly and calls GitHub Checks API.  
   *Trade-offs:* Requires public inbound webhook access to the customer's Unotusk server and GitHub App key management. Deferred.
3. **Approach C: Platform-Agnostic CLI Runner (`unotusk ci check`) (FOUNDATION ESTABLISHED):**  
   A standalone CLI executed inside the CI runner or locally as a pre-push hook.  
   *Trade-offs:* The T5 engine will be built with a core evaluation service that Approach C's CLI can directly import, enabling future offline/local pre-push checks with zero engine changes.

---

## 4. Mathematical Model & Decision Engine Architecture (Track T5)

### 4.1 Formal Formulation & Baseline Graph Sourcing
Let the baseline repository architecture at base commit $t$ be a directed multigraph:
$$G_t = (V_t, E_t)$$
where $V_t$ is the set of semantic AST symbols (modules, classes, functions) and $E_t$ is the set of typed relational edges (imports, calls, inherits, instantiates).

**Baseline Graph ($G_t$) Sourcing & Synchronization:**
1. **Indexed Snapshot Loading:** $G_t$ is initialized from the latest indexed `RepositorySnapshot` ($G_{\text{base\_snap}}$) for the repository in PostgreSQL.
2. **In-Memory Incremental Delta Catch-up:** If the pull request's `base_sha` is ahead of $G_{\text{base\_snap}}$ (e.g. `main` moved forward since last scheduled index), the server derives delta hunks between `snapshot.commit_sha` and `base_sha` using `git diff-tree -r -p` on the local mirror. Utilizing Unotusk's $O(\Delta)$ incremental parser (`delta_indexing.py`), it applies symbol and edge deltas in-memory (<100ms) to reconstruct the exact $G_t$ without writing an ephemeral full snapshot to the database.
3. **Unindexed Repository Fail-Closed:** If the repository has never been indexed (zero snapshots in DB) or `base_sha` cannot be reached from the mirror, the engine returns `ENGINE_ERROR` with:
   `"Repository baseline has not been ingested. Run initial ingestion before enabling pre-merge gate."`
   (Fails-closed with Exit 1 in `enforced` mode; logs an advisory warning in `advisory` mode). This maintains sub-second (<350ms) synchronous CI execution without triggering multi-minute background indexing jobs.

Let a proposed pull request modification be represented as an architectural delta:
$$\Delta G = (\Delta V^+, \Delta V^-, \Delta E^+, \Delta E^-)$$
derived from the Git diff between base commit $t$ and candidate head commit $t'$:
- $\Delta V^+, \Delta V^-$: Added and deleted AST symbols.
- $\Delta E^+, \Delta E^-$: Added and deleted dependency edges.

The prospective candidate architecture is simulated as:
$$G' = G_t \oplus \Delta G = (V_t \cup \Delta V^+ \setminus \Delta V^-, \; E_t \cup \Delta E^+ \setminus \Delta E^-)$$

Let $C_t = \{c_1, c_2, \ldots, c_n\}$ be the set of active, non-superseded engineering constraints defined in the project's knowledge base. The engine evaluates:
$$\forall c_i \in C_t, \quad G' \models c_i$$

### 4.2 Constraint Taxonomy, Authoring & Compilation Schemas
Approved ADRs in `project_knowledge` are compiled into deterministic constraint evaluators. Constraints are authored either via structured JSON/API or compiled from validated ADRs into `project_knowledge.knowledge_metadata["constraint_spec"]`. ADRs without confirmed, compiled `constraint_spec` objects remain `advisory_only` and cannot issue an automated `BLOCK`.

| Constraint Type | Formal Predicate | Target Behavioral Invariant |
|---|---|---|
| **`FORBIDDEN_DEPENDENCY`** | $\forall (u, v) \in E', \; u \in S \implies v \notin T$ | Source module matching pattern must never import or call target symbol. |
| **`REQUIRED_MEDIATOR`** | $\forall (u, w) \in E', \; u \in S \land w \in T \implies \exists v \in M : (u, v) \in E' \land (v, w) \in E'$ | All communication between source and target must pass through an authorized mediator. |
| **`LAYER_BOUNDARY`** | $\forall (u, v) \in E', \; \text{layer}(u) > \text{layer}(v) \implies \text{violation}$ | Strict architectural layering (e.g. Domain cannot import from Presentation or Infrastructure). |
| **`PACKAGE_ENCAPSULATION`** | $\forall (u, v) \in E', \; \text{pkg}(u) \neq \text{pkg}(v) \implies v \in \text{public}(v)$ | Private package internals (e.g. `_internal/**`) cannot be referenced from external packages. |
| **`EXCEPTION`** | $c_i \text{ waived for } u \in \text{scope} \text{ until } t_{\text{expiry}}$ | Scoped, time-bounded waiver for a specific file or module against constraint $c_i$. |

#### Complete Constraint Specification Schemas:
1. **Forbidden Dependency:**
   ```json
   {
     "type": "FORBIDDEN_DEPENDENCY",
     "source_pattern": "payments/**",
     "forbidden_target": "db.execute",
     "severity": "CRITICAL",
     "enforceable": true
   }
   ```
2. **Required Mediator:**
   ```json
   {
     "type": "REQUIRED_MEDIATOR",
     "source_pattern": "payments/**",
     "target_pattern": "db.*",
     "required_mediator": "services.auth.authorize_transaction",
     "severity": "CRITICAL",
     "enforceable": true
   }
   ```
3. **Layer Boundary Invariant:**
   ```json
   {
     "type": "LAYER_BOUNDARY",
     "layers": ["domain", "application", "infrastructure", "interfaces"],
     "strict_ordering": true,
     "forbidden_imports": {
       "domain": ["interfaces", "infrastructure", "apps.api.src.api.*"]
     },
     "severity": "HIGH",
     "enforceable": true
   }
   ```
4. **Package Encapsulation:**
   ```json
   {
     "type": "PACKAGE_ENCAPSULATION",
     "package_root": "services/auth",
     "private_pattern": "services/auth/_internal/**",
     "allowed_importers": ["services/auth/**"],
     "severity": "HIGH",
     "enforceable": true
   }
   ```
5. **Approved Exception Waiver:**
   ```json
   {
     "type": "EXCEPTION",
     "constraint_id": "c_centralized_auth_01",
     "scope_pattern": "scripts/legacy_migration.py",
     "valid_until": "2026-12-31T23:59:59Z",
     "approved_by": "lead_architect",
     "justification": "One-time legacy DB migration script"
   }
   ```

### 4.3 Static AST Symbol Resolution Depth & Scope
To ensure deterministic, sub-second execution (<350ms) and zero false positives:
- **In Scope:**
  1. Direct and aliased module imports (`import foo.bar as fb`, `from foo.bar import baz`).
  2. Syntactic and qualified call expressions within modified hunks (`db.execute()`, `auth.authorize()`, `payment_gateway.charge()`).
  3. Class inheritance and interface implementations (`class RefundHandler(BaseController)`).
  4. Module-scope symbol resolution for identifiers defined within the file or explicitly imported.
- **Explicit Non-Goal:** Inter-procedural, flow-sensitive taint tracking and dynamic points-to analysis across unedited third-party libraries. Track T5 validates structural architectural contracts and explicit dependency boundaries.

### 4.4 Pre-Existing Debt vs. New Violations (Including Deletion Invariants)
Constraint checking is scoped to the files modified by the PR ($\Delta \text{Files}$) and their 1-hop dependency neighborhood:
1. **Mathematical Invariant for Newly Introduced Violations:**
   $$\text{Violation Introduced} \iff (G' \not\models c_i) \land (G_t \models c_i)$$
   A violation is classified as **`NEW_VIOLATION`** (triggering `BLOCK` in enforced mode) if and only if the constraint was satisfied in the base architecture $G_t$ but is violated in the prospective architecture $G'$. This robust formulation correctly catches:
   - **Additive Violations:** Adding a new forbidden dependency edge ($\Delta E^+$).
   - **Subtractive / Deletion Violations:** Removing a mandatory mediator, authorization check, or encapsulation boundary ($\Delta E^-$ or $\Delta V^-$) that causes an unmediated path in $G'$.
2. **Pre-Existing Debt Classification:**
   If $G_t \not\models c_i$ and $G' \not\models c_i$, and the set of violating paths in the modified file was already present in $G_t$, the violation is classified as **`PRE_EXISTING_DEBT`** (Reported as informational advisory notes; does **not** fail the candidate PR).

---

## 5. System Architecture & Component Design

```mermaid
flowchart TD
    subgraph CIEnvironment ["CI/CD Pipeline (GitHub Runner / Self-Hosted)"]
        PRTrigger["PR Event: pull_request (opened, synchronize)"] --> Action["Unotusk CI Action (.github/actions/unotusk-gate)"]
        Action --> Client["Python CI Client (scripts/ci/unotusk_ci_client.py)"]
    end

    subgraph UnotuskServer ["Unotusk Control Plane (apps/api/ :28000)"]
        APIEndpoint["REST Endpoint: POST /api/v1/projects/{id}/ci/validate-pr"]
        AuthGuard["CI Token Auth Guard (Bearer unotusk_ci_...)"]
        
        subgraph EngineCore ["T5: Temporal Decision Consistency Engine (TDCE)"]
            RepoVerifier["Git Mirror Verifier & Diff Extractor (/var/data/repos/)"]
            ADRCompiler["Decision & Constraint Compiler (project_knowledge)"]
            GraphSimulator["Candidate Graph Simulator (G' = G_t ⊕ ΔG)"]
            RuleChecker["Deterministic Constraint Checker"]
            VerdictSynthesizer["Verdict & Evidence Synthesizer"]
        end
    end

    Client -->|HTTP POST with UNOTUSK_CI_TOKEN| APIEndpoint
    APIEndpoint --> AuthGuard
    AuthGuard --> RepoVerifier
    RepoVerifier --> GraphSimulator
    ADRCompiler --> RuleChecker
    GraphSimulator --> RuleChecker
    RuleChecker --> VerdictSynthesizer
    VerdictSynthesizer -->|JSON Verdict & Markdown Summary| Client
    Client -->|Exit 0 or Exit 1 + PR Summary| Action
```

---

## 6. Detailed Component Specifications

### 6.1 Database & Security Architecture

#### 1. Scoped CI Credentials Table (`ci_tokens`)
To satisfy Mandatory Requirement 8, introduce a dedicated `ci_tokens` table managed by project owners:
- `id`: UUID (Primary Key)
- `project_id`: UUID (Foreign Key `projects.id`)
- `token_hash`: String (SHA-256 hash of secret token `unotusk_ci_<random64>`)
- `name`: String (e.g. "GitHub Actions - main repo")
- `enforcement_mode`: String (`advisory` or `enforced`, default `advisory`)
- `expires_at`: Timestamp (Optional expiration)
- `last_used_at`: Timestamp
- `is_revoked`: Boolean (default `false`)

#### 2. Project Knowledge Constraint Extensions
Extend `project_knowledge.knowledge_metadata` to support structured constraint compilation:
```json
{
  "constraint_spec": {
    "version": "1.0",
    "type": "FORBIDDEN_DEPENDENCY",
    "source_pattern": "payments/**",
    "forbidden_target": "db.execute",
    "mediator_required": "services.auth.authorize_transaction",
    "severity": "CRITICAL",
    "enforceable": true
  },
  "temporal_validity": {
    "valid_from": "2026-01-15T00:00:00Z",
    "valid_to": null,
    "superseded_by": null
  }
}
```

### 6.2 REST API Specification

**Endpoint:** `POST /api/v1/projects/{project_id}/ci/validate-pr`  
**Authentication:** `Authorization: Bearer unotusk_ci_<token>`  

#### Request Body (`CIRunnerValidationRequest`):
```json
{
  "base_sha": "a1b2c3d4e5f6...",
  "head_sha": "f6e5d4c3b2a1...",
  "pr_number": 142,
  "repository_id": "optional-uuid-of-specific-repo",
  "repo_name": "owner/repo",
  "branch_name": "feature/refund-api",
  "author": "engineer@company.com",
  "changed_files_hint": ["payments/refund.py"],
  "git_bundle_base64": null
}
```

#### Multi-Repository & Git Transport Verification Inside Server:
1. **Repository Resolution & Scoping:**
   - The server verifies `project_id` matches the CI token's authorized scope.
   - If `repository_id` is supplied, it is resolved directly under `project_id`.
   - If `repo_name` is supplied (defaulting to `${{ github.repository }}` in CI), the server matches against `Repository.full_name` or `Repository.name` under `project_id`.
   - If omitted and the project has exactly one repository, that repository is automatically selected. If ambiguous, returns `ENGINE_ERROR: "Multiple repositories found in project; specify repository_id or repo_name"`.
2. **Local Mirror Resolution (`repos_base / repo_slug`):**
   - The mirror directory is resolved at `os.getenv("UNOTUSK_REPOS_DIR", "/var/data/repos") / repo_slug` (matching Unotusk's established mirror naming `full_name.replace("/", "_")`).
3. **Commit Verification & Git Transport:**
   - Server checks if `head_sha` exists locally via `git cat-file -e head_sha^{commit}`.
   - **Connected Network Path:** If `head_sha` is missing locally, the server uses the repository's configured `Integration` access token to execute `git fetch origin head_sha` (or `git fetch origin pull/{pr_number}/head`).
   - **Air-Gapped / Isolated Runner Path:** If the server has no outbound internet access to the git forge, the CI client can supply a cryptographic commit bundle via `git_bundle_base64` (`git bundle create - <base_sha>..<head_sha>`). The server verifies and unbundles this directly into the bare mirror before inspection, preventing spoofed diff injection while operating in 100% private enclaves.
   - Verify `base_sha` and `head_sha` exist and calculate the exact `merge-base`.
4. **Diff Extraction:**
   - Execute `git diff-tree -r -p base_sha head_sha` inside the verified local mirror to extract authoritative file diffs independently of any client hints.
5. **Candidate Graph Simulation:**
   - Parse modified AST hunks using Tree-sitter, apply delta $\Delta G$ to baseline $G_t$, and construct prospective architecture $G'$.
6. **Constraint Evaluation:**
   - Evaluate all active, non-superseded constraints $C_t$ against touched files and their 1-hop neighborhood.
7. **Verdict Determination:**
   - Compute logical and enforcement outcomes.

#### Response Body (`CIValidationResult`):
```json
{
  "logical_verdict": "BLOCK",
  "enforcement_verdict": "BLOCK",
  "enforcement_mode": "enforced",
  "project_id": "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d",
  "base_sha": "a1b2c3d4",
  "head_sha": "f6e5d4c3",
  "violations": [
    {
      "adr_id": "ADR-014",
      "constraint_id": "c_centralized_auth_01",
      "constraint_version": "1.0",
      "temporal_applicability": "Active since 2026-01-15",
      "rule_type": "FORBIDDEN_DEPENDENCY",
      "source_file": "payments/refund.py",
      "line_range": "42-48",
      "candidate_commit_sha": "f6e5d4c3",
      "dependency_proof_path": ["payments/refund.py:42", "db.execute"],
      "explanation": "Proposed refund endpoint calls db.execute directly, bypassing the mandatory authorization service.",
      "suggested_remediation": "Route transaction through services.auth.authorize_transaction() before database execution.",
      "is_pre_existing": false
    }
  ],
  "advisory_findings": [],
  "pre_existing_debt": [],
  "summary_markdown": "### 🛑 UNOTUSK Architectural Gate: BLOCK\n\n**1 Architectural Decision Violated:**\n- **ADR-014 (Centralized Transaction Authorization):** `payments/refund.py:42-48`\n\n*Recommendation: Do not merge until reviewed.*",
  "execution_time_ms": 342
}
```

### 6.3 Five Explicit Outcomes (Mandatory Requirement 9)

| Outcome | Condition | Enforced Mode Action | Advisory Mode Action |
|---|---|---|---|
| **`PASS`** | All active constraints $C_t$ satisfied; zero new violations. | Exit 0 (Green Check) | Exit 0 (Green Check) |
| **`BLOCK`** | One or more proven deterministic violations in new code. | **Exit 1 (Fails CI)** | Exit 0 (Warning Comment) |
| **`REVIEW_REQUIRED`** | Inferred violations, ambiguous heuristics, or pre-existing debt touched. | Exit 0 (Advisory Warning) | Exit 0 (Advisory Warning) |
| **`NO_APPLICABLE_CONSTRAINTS`** | Changed files do not intersect with any active architectural boundaries. | Exit 0 (Fast Pass) | Exit 0 (Fast Pass) |
| **`ENGINE_ERROR`** | Server unreachable, git mirror corruption, or malformed diff. | **Exit 1 (Fail-Closed)** | Exit 0 (Diagnostic Notice) |

---

## 7. Client & GitHub Action Design

### 7.1 Reusable Python Client (`scripts/ci/unotusk_ci_client.py`)
- Standard Python 3 standard library only (`urllib.request`, `json`, `os`, `sys`, `argparse`, `subprocess`).
- Arguments: `--server-url`, `--token`, `--project-id`, `--repo-name`, `--base-sha`, `--head-sha`, `--pr-number`, `--bundle`.
- Reads environment variables `UNOTUSK_SERVER_URL`, `UNOTUSK_CI_TOKEN`, `GITHUB_REPOSITORY`, `GITHUB_BASE_REF`, `GITHUB_SHA`.
- Automatically sets `$GITHUB_STEP_SUMMARY` if running in GitHub Actions.
- Exits with `0` on `PASS` / `NO_APPLICABLE_CONSTRAINTS` (and on `REVIEW_REQUIRED` / `BLOCK` if mode is `advisory`). Exits with `1` on `BLOCK` or `ENGINE_ERROR` in enforced mode.

### 7.2 GitHub Action Adapter (`.github/actions/unotusk-gate/action.yml`)
```yaml
name: 'Unotusk Architectural Decision Gate'
description: 'Enforces architectural decision records (ADRs) and boundary invariants pre-merge.'
inputs:
  server_url:
    description: 'URL of the Unotusk Control Plane (e.g. http://unotusk.internal:28000)'
    required: true
  ci_token:
    description: 'Scoped Unotusk CI authentication token'
    required: true
  project_id:
    description: 'Target Unotusk Project UUID'
    required: true
  repo_name:
    description: 'Repository name or slug (defaults to github.repository)'
    required: false
    default: ${{ github.repository }}

runs:
  using: 'composite'
  steps:
    - name: Run Unotusk Architectural Verification
      shell: bash
      run: |
        python3 scripts/ci/unotusk_ci_client.py \
          --server-url "${{ inputs.server_url }}" \
          --token "${{ inputs.ci_token }}" \
          --project-id "${{ inputs.project_id }}" \
          --repo-name "${{ inputs.repo_name }}" \
          --base-sha "${{ github.event.pull_request.base.sha }}" \
          --head-sha "${{ github.event.pull_request.head.sha }}" \
          --pr-number "${{ github.event.pull_request.number }}"
```

### 7.3 Foundation for Approach C (`unotusk ci check`)
Because `DecisionConsistencyEngine` is a pure server-side class, the future CLI command:
```bash
unotusk ci check --base BASE_SHA --head HEAD_SHA
```
simply imports `DecisionConsistencyEngine` directly and executes against the local repository without network overhead.

---

## 8. Acceptance Scenarios & Test Suite

The verification harness will prove all 10 mandated scenarios:

| Scenario | Test Case Implementation | Expected Outcome |
|---|---|---|
| **1. Compliant PR** | PR adds helper function conforming to existing module structure. | `PASS` (Exit 0) |
| **2. Violating PR (Enforced)** | PR introduces direct database call in `payments/` violating ADR-014. | `BLOCK` (Exit 1) |
| **3. Superseded ADR** | PR violates an ADR marked `SUPERSEDED` by a newer decision. | `PASS` (Superseded rule ignored) |
| **4. Approved Exception** | PR violates rule but matches an active `KnowledgeCategory.EXCEPTION`. | `PASS` (Exception noted in logs) |
| **5. Pre-Existing Violation** | Base commit already contained violation; PR edits unrelated function. | `PASS` (Debt tracked, no new block) |
| **6. Missing Evidence** | PR touches unknown binary format or unparseable dynamic dispatch. | `REVIEW_REQUIRED` (Exit 0) |
| **7. Server Unavailable** | CI client targets invalid server port or stopped container. | `ENGINE_ERROR` (Exit 1 in enforced mode) |
| **8. Unauthorized Cross-Project** | Token for Project A attempts validation on Project B. | `403 Forbidden` |
| **9. Malicious PR Tampering** | PR client sends spoofed `changed_files` list to bypass check. | Server re-derives diff from Git mirror; detects and blocks. |
| **10. Existing Regression Suite** | Execute all 910+ existing tests in `tests/`. | **100% PASS (Zero regressions)** |

---

## 9. Rollout & Phased Deployment Plan

1. **Phase 1: Deterministic Engine Core (Track T5)**
   - Database migrations for `ci_tokens` and constraint metadata.
   - Core `DecisionConsistencyEngine` & `ADRConstraintCompiler`.
   - Unit tests covering graph simulation and rule checking.
2. **Phase 2: REST API & CI Client**
   - Implement `POST /api/v1/projects/{project_id}/ci/validate-pr` and auth dependencies.
   - Implement `scripts/ci/unotusk_ci_client.py`.
   - Implement composite GitHub Action `.github/actions/unotusk-gate/action.yml`.
3. **Phase 3: Integration & Acceptance Scenarios**
   - Implement automated end-to-end test suite (`tests/integration/test_decision_consistency_gate.py`) covering all 10 acceptance scenarios.
4. **Phase 4: Customer Documentation & Advisory Onboarding**
   - Run in default `advisory` mode.
   - Document branch protection setup, self-hosted runner configuration, and audit reports.

---

## 10. Approval Request

Please review this design specification. Once approved, we will transition to `superpowers:writing-plans` to generate and execute the detailed implementation plan.
