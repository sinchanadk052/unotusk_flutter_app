# Track T5 / T6 Frontend Task Roadmap — Sinchana

**Developer Owner:** Sinchana (`dev/Sinchana`)  
**Workspace:** `/home/devils/PRO/Unotusk-MVP`  
**Corporate Entity:** Unotusk Pvt. Ltd.  
**Focus Domain:** Desktop Client UI/UX, Decision Management, Interactive Visualizations & Live Client-Server Integration  

---

## Executive Overview

This document outlines the authoritative engineering tasks allocated exclusively to **Sinchana**. Sinchana owns the user-facing interface, Flutter presentation layer, reactive state providers, and interactive graph visualizations for **Track T5 (Decision Consistency Engine)** and **Track T6 (Structural Impact Analysis)**. Sinchana transforms complex backend graph reasoning and constraint validations into an intuitive, polished desktop experience conforming 1:1 to the Unotusk Warm Dark Figma design system.

---

## Master Task Checklist

- [ ] **Task 1: Decision management interface**
- [ ] **Task 2: Constraint validation interface**
- [ ] **Task 3: T6 impact visualization**
- [ ] **Task 4: Live backend integration**
- [ ] **Task 5: Frontend regression and demo**

---

## Detailed Task Specifications

### Task 1: Decision Management Interface

- **Status:** `[ ] Pending`
- **Objective:** Build a rich, interactive Architectural Decision Records (ADRs) management interface inside the Flutter Desktop Client (`app/`).
- **Scope & Methodology:**
  1. Extend the Knowledge workspace tab (`KnowledgeTab`) or add a dedicated `DecisionManagementView`.
  2. Implement features:
     - **ADR Explorer & Filter:** Browse approved, draft, and superseded ADRs with metadata tags, author, and creation timestamp.
     - **Structured Constraint Compiler UI:** An authoring modal allowing architects to attach formal machine-evaluable constraints (`FORBIDDEN_DEPENDENCY`, `REQUIRED_MEDIATOR`, `LAYER_BOUNDARY`, `PACKAGE_ENCAPSULATION`) to any ADR.
     - **Temporal Supersession & Exception Management:** Visual controls to mark an ADR superseded by another decision or grant time-bounded waivers (`KnowledgeCategory.EXCEPTION`).
  3. Design System Invariants:
     - Warm Dark aesthetic (`#181816` background, `#22221F` card surfaces, `#D97706` amber accents).
     - Instrument Serif / Young Serif headers, with monospace code chips for file and package patterns.
- **Deliverables:**
  - `app/lib/features/knowledge/presentation/widgets/decision_management_view.dart` (Decision management view).
  - `app/lib/features/knowledge/presentation/widgets/adr_constraint_modal.dart` (Constraint authoring modal).
  - `app/test/widget/decision_management_view_test.dart` (Widget tests).
- **Definition of Done:**
  - Users can view, create, edit constraints, and manage temporal supersession states directly from the desktop UI with zero layout overflows.

---

### Task 2: Constraint Validation Interface

- **Status:** `[ ] Pending`
- **Objective:** Create the interactive CI pre-merge gate audit viewer and candidate PR validation dashboard.
- **Scope & Methodology:**
  1. Build a dedicated pre-merge verification dashboard displaying recent CI validation runs:
     - Clear outcome pills: `PASS` (Emerald Green), `BLOCK` (Crimson Red), `REVIEW_REQUIRED` (Amber), `NO_APPLICABLE_CONSTRAINTS` (Slate Grey).
     - Split view: Target branch vs. Candidate PR commit details.
  2. Implement an expandable violation drawer:
     - Displays violated ADR title and formal rule predicate.
     - Renders highlighted diff code snippets with line numbers gutter.
     - Visualizes the dependency proof path:
       `payments/refund.py:42 ──[forbidden import]──> db.execute`
     - Prominently displays actionable automated remediation advice.
  3. Distinguish between newly introduced violations (`NEW_VIOLATION`) and informational pre-existing debt (`PRE_EXISTING_DEBT`).
- **Deliverables:**
  - `app/lib/features/ci_gate/presentation/ci_validation_screen.dart` (Validation dashboard).
  - `app/lib/features/ci_gate/presentation/widgets/violation_detail_card.dart` (Violation detail widget).
  - `app/test/widget/ci_validation_screen_test.dart` (Widget tests).
- **Definition of Done:**
  - Accurately renders violation diffs, proof chains, and remediation recommendations with smooth animations and zero UI stutter.

---

### Task 3: T6 Impact Visualization

- **Status:** `[ ] Pending`
- **Objective:** Build an interactive, multi-hop architectural blast radius visualizer mapping downstream affected files, modules, and symbols.
- **Scope & Methodology:**
  1. Integrate with the Mermaid 2.0 rendering engine or a custom canvas graph visualizer inside the `ArchitectureTab`:
     - Highlight the root modified symbol/file in vibrant amber.
     - Color-code downstream impacted nodes by hop distance (Direct 1-Hop = Coral, 2-Hop = Gold, 3+ Hop = Slate).
     - Allow interactive node selection: clicking any node displays its exact referencing source code lines and proof path.
  2. Implement blast radius depth controls (slider for 1 to 5 hops) and filter controls (show breaking changes only vs. all references).
  3. Support full zoom, pan, and SVG/PNG graph export for engineering review meetings.
- **Deliverables:**
  - `app/lib/features/impact/presentation/impact_graph_viewer.dart` (Interactive impact visualizer).
  - `app/lib/features/impact/presentation/widgets/blast_radius_controls.dart` (Control slider and filters).
  - `app/test/widget/impact_graph_viewer_test.dart` (Widget tests).
- **Definition of Done:**
  - Renders multi-hop graphs with 50+ nodes smoothly (60 FPS); interactive click-to-code navigation functions seamlessly.

---

### Task 4: Live Backend Integration

- **Status:** `[ ] Pending`
- **Objective:** Connect all frontend decision and impact views to live backend REST endpoints via Riverpod state management.
- **Scope & Methodology:**
  1. Implement client services and Riverpod state notifiers:
     - `DecisionService` querying `/api/v1/projects/{id}/knowledge` and `/api/v1/projects/{id}/ci/*`.
     - `ImpactService` querying Benaka's `/api/v1/projects/{id}/impact/*` endpoints.
  2. Enforce optimistic UI updates, loading skeletons, and robust error handling with automatic retry on transient network drops.
  3. Ensure seamless multi-project switching: switching projects invalidates stale providers and repopulates graphs with zero cache bleed.
- **Deliverables:**
  - `app/lib/features/ci_gate/data/ci_gate_repository.dart` (CI gate API client).
  - `app/lib/features/impact/data/impact_repository.dart` (Impact API client).
  - `app/lib/features/ci_gate/application/ci_gate_notifier.dart` (Riverpod notifier).
  - `app/lib/features/impact/application/impact_notifier.dart` (Riverpod notifier).
- **Definition of Done:**
  - Full end-to-end communication verified against running `apps/api` container on port 28000 with 100% typed data deserialization.

---

### Task 5: Frontend Regression and Demo

- **Status:** `[ ] Pending`
- **Objective:** Execute full frontend regression test suite, verify zero linting/analyzer errors, and capture end-to-end video/screenshot demonstrations.
- **Scope & Methodology:**
  1. Run `flutter analyze app/` ensuring **0 warnings, 0 errors**.
  2. Run `flutter test app/` ensuring all 120+ desktop client tests pass with 100% success rate.
  3. Record comprehensive end-to-end workflow screenshots and demo clips:
     - ADR constraint configuration.
     - Blocked PR violation alert in CI audit viewer.
     - Interactive multi-hop blast radius graph exploration.
- **Deliverables:**
  - `docs/reports/t5_t6_frontend_acceptance_report.md` (Frontend validation report).
  - Demo media archived in `docs/reports/t5_t6_frontend/screenshots/`.
- **Definition of Done:**
  - `flutter analyze app/` returns clean; all widget tests pass; demo walkthrough captured and documented.

---

*Authored by the Unotusk Architecture & Planning Team · Branch: `dev/Sinchana`*
