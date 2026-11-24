# KNOWN LIMITATIONS: UNOTUSK LOKI v0.5.0

- **Document Version:** 1.0.0
- **Release:** Loki `v0.5.0` MVP
- **Author:** Dhanush (`dev/Dhanush`, QA & Performance Lead)
- **Status:** Active Reference Document

---

## 1. Architectural Scope & Intentional Boundaries

As established in `AGENTS.md`, Unotusk Loki v0.5.0 is the **authoritative single-tenant MVP** of Unotusk Project Intelligence. It demonstrates evidence-grounded codebase intelligence, proactive architectural risk discovery, and persistent team knowledge in a self-contained local deployment.

The following capabilities are **explicitly out of scope** for this release by design:

1. **No Enterprise OIDC / SAML Federation:** Authentication uses email + bcrypt + HS256 JWT tokens. Enterprise SSO is reserved for subsequent v0.6.0 releases.
2. **No Licensing Heartbeat or Telemetry Calls:** The software operates fully self-contained without phoning home or requiring remote entitlement validations.
3. **No External Issue Tracker Connectors:** Jira, Linear, Slack, and Confluence integrations are deactivated. Git repositories are the primary and sole ingestion source.
4. **No Autonomous Code Mutation Bots:** The system acts strictly as an evidence-grounded intelligence and reasoning engine. It does not auto-commit changes or mutate pull requests.
5. **No mTLS Service Mesh:** Single-tenant container topologies rely on isolated Docker bridge networks and HTTP REST control/data plane boundaries.

---

## 2. Platform & Operational Limitations

### 2.1 Language Parser Coverage
- **Supported Languages:** Python (`.py`), TypeScript (`.ts`, `.tsx`), JavaScript (`.js`, `.jsx`), and Go (`.go`) are fully parsed via Tree-sitter into AST symbols, classes, functions, and import graphs.
- **Pending Languages:** C/C++, Rust, Java, and Kotlin are indexed as raw code chunks and text atoms, but lack semantic AST symbol hierarchy parsing in v0.5.0.

### 2.2 Host Environment Port Collision (Windows Specific)
- **Observed Behavior:** If a Windows host has a native PostgreSQL installation (e.g. `postgresql-x64-18`) running on port `5432`, Docker host port mapping `5432:5432` causes connection rejection (`InvalidPasswordError`) when running tests from host shells.
- **Resolution:** The repository `.env` configures `POSTGRES_PORT=5433` for the host port mapping. Container-to-container internal communication remains standard `postgres:5432`.

### 2.3 LLM Provider Rate Limiting Under Extreme Concurrency
- **Observed Behavior:** When running concurrent loads exceeding 20 concurrent users against third-party LLM APIs (e.g., DeepSeek / Groq), upstream providers may return transient HTTP 429 rate limit errors.
- **Mitigation:** Unotusk incorporates exponential backoff with jitter and deterministic offline fallback synthesizers for offline testing environments.

### 2.4 Data Plane Scope Boundary
- **Observed Behavior:** Each Data Plane container (ports `28110+`) is pinned to exactly one project ID (`DATA_PLANE_PROJECT_ID`). Querying a project outside this container returns `403 Forbidden` (`DATA_PLANE_BOUNDARY_VIOLATION`).
- **Resolution:** Requests must target the appropriate Data Plane port allocated by the Control Plane during project creation.

---

## 3. Defect Triage & Non-Blocking Observations

| Issue ID | Severity | Description | Workaround / Mitigation | Target Fix |
|---|:---:|---|---|:---:|
| `DEF-01` | Low | Python 3.12+ `datetime.utcnow()` deprecation warnings in benchmark scripts | Use `datetime.now(datetime.UTC)` in helper scripts | v0.5.1 |
| `DEF-02` | Low | AsyncMock unawaited coroutine warnings in mock unit tests | Harmless test harness artifact | v0.5.1 |
| `DEF-03` | Medium | Embedding provider warning when synthetic embedding provider runs in dev | Configure real embedding model key or rely on offline synthesizer | v0.5.1 |

---

## 4. Summary

None of the documented limitations impair the core value proposition or production stability of Unotusk Loki v0.5.0. All security, performance, and accuracy requirements have been validated.
