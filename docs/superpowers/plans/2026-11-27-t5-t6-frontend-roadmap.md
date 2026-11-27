# Track T5 / T6 Frontend Implementation Plan — Sinchana

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the complete Flutter Desktop UI layer for Track T5 (Decision Consistency Engine & CI Gate) and Track T6 (Structural Impact Analysis & Blast Radius Visualizer) conforming 1:1 to the Unotusk Warm Dark design system.

**Architecture:** Domain-Driven Riverpod architecture organized by feature modules (`features/knowledge`, `features/ci_gate`, `features/impact`). Implements isolated data repositories (`Dio`/`http`), asynchronous state notifiers (`AsyncNotifier` / `StateNotifier`), optimistic updates, custom canvas/Mermaid graph viewers with interactive click-to-code navigation, and zero-overflow desktop UI controls.

**Tech Stack:** Flutter 3.x (Desktop), Dart 3, `flutter_riverpod: ^2.5.1`, `dio: ^5.5.0+1`, `lucide_icons_flutter`, `google_fonts`, `flutter_test`.

**Spec:** `docs/SINCHANA_TASKS.md` & `docs/superpowers/specs/2026-11-24-t5-temporal-decision-consistency-engine-design.md`.

---

## Global Constraints

- **Design System Tokens:** Strict Warm Dark palette: `#181816` (background), `#22221F` (card surface), `#2D2D28` (borders), `#D97706` (primary amber accent), `#10B981` (pass green), `#EF4444` (block crimson red), `#F59E0B` (warning amber).
- **Typography:** Instrument Serif / Young Serif headers, Inter/Roboto body, JetBrains Mono / monospace code tokens.
- **Port & Routing Standards:** Target control plane at `http://10.0.0.34:28000` (or dynamically configured `controlPlaneUrl`). Dual-plane fallback handling for container data planes.
- **Desktop Constraints:** Zero layout overflows across resolutions from 1280x720 up to 4K. Custom scrollbars with zero clipping.
- **Quality Gates:** `flutter analyze app/` must pass with 0 errors and 0 warnings. All widget and unit tests must pass with 100% success rate.

---

## Review Focus (Corner Cases & Failure Modes)

1. **Empty State & Malformed JSON:** When the backend returns an empty constraint set or malformed violation objects, the UI must render a graceful empty/degraded placeholder without crashing with `TypeError`.
2. **Disconnected / Offline Backend:** When `apps/api` on port 28000 is unreachable, state notifiers must transition to `AsyncError` with an actionable retry button rather than an infinite loading skeleton.
3. **Circular Graph / Giant Blast Radius:** When T6 impact traversal returns 100+ nodes or cyclic dependencies, the graph layout must clamp max depth, prevent infinite physics loops, and maintain 60 FPS scrolling.
4. **Project Switching Cache Bleed:** Switching between different repositories must invalidate active providers immediately, resetting state so project A's constraints or violations never appear in project B.
5. **Code Snippet Line Wrap & Gutter Alignment:** Violation code diffs with long lines must horizontally scroll smoothly without breaking vertical line number gutter alignment.

---

## Implementation Tasks

### Task 1: Decision Management Interface (ADR Explorer & Constraint Compiler)

**Files:**
- Create: `app/lib/features/knowledge/domain/adr_model.dart`
- Create: `app/lib/features/knowledge/presentation/widgets/decision_management_view.dart`
- Create: `app/lib/features/knowledge/presentation/widgets/adr_constraint_modal.dart`
- Modify: `app/lib/features/workspace/presentation/tabs/knowledge_tab.dart`
- Test: `app/test/widget/decision_management_view_test.dart`

**Steps:**
- [ ] 1.1: Write failing widget test `app/test/widget/decision_management_view_test.dart` validating ADR list rendering, search filtering, and constraint modal opening.
- [ ] 1.2: Define data models in `adr_model.dart` representing `AdrRecord`, `AdrConstraint` (`FORBIDDEN_DEPENDENCY`, `REQUIRED_MEDIATOR`, `LAYER_BOUNDARY`, `PACKAGE_ENCAPSULATION`), `ConstraintPredicate`, and `AdrException`.
- [ ] 1.3: Build `adr_constraint_modal.dart` with constraint type picker, pattern regex inputs, rationale text field, and validation error messages.
- [ ] 1.4: Build `decision_management_view.dart` with status filter chips (`All`, `Active`, `Draft`, `Superseded`), metadata chips, and action buttons (`+ Add Constraint`, `Supersede`, `Add Waiver`).
- [ ] 1.5: Integrate `DecisionManagementView` into `knowledge_tab.dart` as an expandable sub-view or tab mode.
- [ ] 1.6: Run `flutter test app/test/widget/decision_management_view_test.dart` to verify all tests pass.
- [ ] 1.7: Commit changes: `feat(ui): implement ADR decision management view and constraint authoring modal`.

---

### Task 2: Constraint Validation Interface (CI Pre-Merge Gate)

**Files:**
- Create: `app/lib/features/ci_gate/domain/ci_validation_run.dart`
- Create: `app/lib/features/ci_gate/domain/violation_detail.dart`
- Create: `app/lib/features/ci_gate/presentation/ci_validation_screen.dart`
- Create: `app/lib/features/ci_gate/presentation/widgets/violation_detail_card.dart`
- Create: `app/lib/features/ci_gate/presentation/widgets/proof_path_diagram.dart`
- Test: `app/test/widget/ci_validation_screen_test.dart`

**Steps:**
- [ ] 2.1: Write failing widget test `app/test/widget/ci_validation_screen_test.dart` verifying status pill colors (`PASS`, `BLOCK`, `REVIEW_REQUIRED`), violation expansion, and remediation text.
- [ ] 2.2: Define `CIValidationRun` and `ViolationDetail` domain models supporting `NEW_VIOLATION` vs `PRE_EXISTING_DEBT`, diff chunks, and proof paths.
- [ ] 2.3: Build `proof_path_diagram.dart` rendering the horizontal dependency node path (`source.py:line ──[edge]──> target.py`) with monospace chip badges.
- [ ] 2.4: Build `violation_detail_card.dart` featuring syntax-highlighted diff snippet, line number gutter, proof path diagram, and amber remediation advice card.
- [ ] 2.5: Build `ci_validation_screen.dart` featuring candidate commit header, status badge, summary metrics (new vs debt counts), and expandable violation list.
- [ ] 2.6: Run `flutter test app/test/widget/ci_validation_screen_test.dart` to verify tests pass.
- [ ] 2.7: Commit changes: `feat(ci-gate): implement CI pre-merge gate validation screen and violation drawer`.

---

### Task 3: T6 Impact Visualization (Interactive Multi-Hop Blast Radius)

**Files:**
- Create: `app/lib/features/impact/domain/blast_radius_node.dart`
- Create: `app/lib/features/impact/presentation/impact_graph_viewer.dart`
- Create: `app/lib/features/impact/presentation/widgets/blast_radius_controls.dart`
- Create: `app/lib/features/impact/presentation/widgets/impacted_symbol_inspector.dart`
- Modify: `app/lib/features/workspace/presentation/tabs/architecture_tab.dart`
- Test: `app/test/widget/impact_graph_viewer_test.dart`

**Steps:**
- [ ] 3.1: Write failing widget test `app/test/widget/impact_graph_viewer_test.dart` testing graph node tap selection, depth slider interaction, and hop distance coloring.
- [ ] 3.2: Define `BlastRadiusNode`, `ImpactEdge`, and `ImpactGraph` models with hop distance fields (`0` = Root Amber, `1` = Coral, `2` = Gold, `3+` = Slate).
- [ ] 3.3: Build `blast_radius_controls.dart` with 1–5 hop depth slider, breaking-changes toggle, and reset/zoom controls.
- [ ] 3.4: Build `impacted_symbol_inspector.dart` side drawer showing callers, referencing file lines, and exact code context of selected node.
- [ ] 3.5: Build `impact_graph_viewer.dart` with pan/zoom canvas, hop-colored circular/card nodes, smooth bezier edges, and node click handlers.
- [ ] 3.6: Integrate blast radius trigger into `architecture_tab.dart` allowing users to inspect blast radius for any selected component or file.
- [ ] 3.7: Run `flutter test app/test/widget/impact_graph_viewer_test.dart` to verify all tests pass.
- [ ] 3.8: Commit changes: `feat(impact): implement multi-hop blast radius visualizer and depth controls`.

---

### Task 4: Live Backend Integration (Riverpod Providers & REST Repositories)

**Files:**
- Create: `app/lib/features/knowledge/data/decision_repository.dart`
- Create: `app/lib/features/ci_gate/data/ci_gate_repository.dart`
- Create: `app/lib/features/impact/data/impact_repository.dart`
- Create: `app/lib/features/ci_gate/application/ci_gate_notifier.dart`
- Create: `app/lib/features/impact/application/impact_notifier.dart`
- Modify: `app/lib/features/workspace/presentation/workspace_controller.dart`
- Test: `app/test/unit/ci_gate_notifier_test.dart`
- Test: `app/test/unit/impact_notifier_test.dart`

**Steps:**
- [ ] 4.1: Write unit tests `app/test/unit/ci_gate_notifier_test.dart` and `impact_notifier_test.dart` with mock Dio client verifying loading, success, and error states.
- [ ] 4.2: Implement `DecisionRepository` querying `/api/v1/projects/{id}/knowledge` for ADRs and constraint definitions.
- [ ] 4.3: Implement `CIGateRepository` querying `/api/v1/projects/{id}/ci/validate-pr` and `/api/v1/projects/{id}/ci/runs`.
- [ ] 4.4: Implement `ImpactRepository` querying `/api/v1/projects/{id}/impact/blast-radius`.
- [ ] 4.5: Implement Riverpod notifiers (`CIGateNotifier`, `ImpactNotifier`) with automatic retry, optimistic cache updates, and project-switch disposal.
- [ ] 4.6: Run `flutter test app/test/unit/ci_gate_notifier_test.dart app/test/unit/impact_notifier_test.dart` to verify passes.
- [ ] 4.7: Commit changes: `feat(state): integrate Riverpod notifiers and REST repositories for T5 and T6`.

---

### Task 5: Frontend Regression, Integration Verification & Demo

**Files:**
- Create: `docs/reports/t5_t6_frontend_acceptance_report.md`
- Create directory: `docs/reports/t5_t6_frontend/screenshots/`

**Steps:**
- [ ] 5.1: Run `flutter analyze app/` and resolve any compiler warnings or lint issues (must achieve 0 errors, 0 warnings).
- [ ] 5.2: Run full test suite: `flutter test app/` ensuring all tests pass.
- [ ] 5.3: Verify against live backend cluster (`http://10.0.0.34:28000`) checking project switching across `DeployFlow`, `Expense Manager`, and `Benchmarks`.
- [ ] 5.4: Capture demonstration screenshots of:
  - ADR Explorer with active constraints
  - CI Gate Pre-Merge audit viewer displaying blocked PR and violation proof path
  - Multi-hop blast radius graph with depth slider and node inspection drawer
- [ ] 5.5: Generate comprehensive acceptance report in `docs/reports/t5_t6_frontend_acceptance_report.md`.
- [ ] 5.6: Commit changes: `docs(reports): add T5 and T6 frontend acceptance report and demo verification`.
