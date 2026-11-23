# E3 Technical Report: Unsupervised Confidence Scoring for Sparse Software Projects
## Stage 1.1: Metric Integrity, Data Provenance, and Reproducibility Audit

**Track:** AI-PIE Code Lane Research Proof of Concept (E3 Stage 1.1)  
**Research Paper:** *Comparison of Unsupervised Metrics for Evaluating Judicial Decision Extraction* — [arXiv:2510.01792](https://arxiv.org/abs/2510.01792)  
**Repository:** `Techteam-zephvion/install-unotusk`  
**Execution Context:** Real Code Lane Pipeline (`E1` Generative Extraction $\rightarrow$ `E2` Ontology Induction $\rightarrow$ `E3` Confidence Scoring)  
**Audit Checkpoint:** `d1b2759e53e68c27e56f16386038f3b129b52062`  
**Stage Gate Verdict:** `E3 METRICS CORRECTED — PIPELINE VERIFIED`

---

## 1. Executive Summary & Audit Purpose

The objective of **E3 Stage 1.1** is to perform a rigorous mathematical, empirical, and architectural audit of the newly implemented E3 sparse-project confidence scoring engine. In early-stage or enterprise codebase intelligence, projects frequently suffer from **history sparsity**—limited code changes, few commits, single-file diffs, or incomplete source code coverage.

Rather than relying on ungrounded model probabilities or penalizing a project simply because it has fewer commits, E3 adapts the unsupervised metric evaluation framework of **arXiv:2510.01792** to software engineering artifacts. This audit resolves:
1. **Mathematical Inconsistencies:** Aligns the implemented continuous Sparsity Index formula with published values and resolves weight normalization across item-level assessments.
2. **Data Provenance:** Delineates synthetic benchmark scenarios (`load_e1_dataset`) from genuine `install-unotusk` internal repository self-evaluation (`d3398aa` $\rightarrow$ `507c25f`), correcting previous conversational misclassifications.
3. **Count Reconciliations:** Grounds the 38 vs 39 event count discrepancy and the 43 vs 13 concept induction counts in exact scenario filtering and extraction behaviors.
4. **Reproducibility:** Re-evaluates all evidence budgets and ablation studies with bit-for-bit reproducible scripts.

---

## 2. Methodology Mapping: Legal Extraction (arXiv:2510.01792) $\rightarrow$ Code Lane

The reference paper examines unsupervised metric families for evaluating information extraction when human reference annotations are scarce. In E3, these metric families are adapted to software source code changes and architectural proposals:

| Reference Research Metric (arXiv:2510.01792) | Legal Domain Formulation | Code Lane Domain Adaptation |
| :--- | :--- | :--- |
| **Citation Coverage / Completeness** | Proportion and syntactic validity of statutory/case citations | Completeness and validity of `file_path`, line numbers (`start_line`, `end_line`), `diff_snippet`, and `grounded_tokens`. |
| **Term Frequency Coherence** | TF-IDF / lexical alignment between extracted elements and ruling | Alignment between extracted symbol identifiers (e.g. `BearerTokenAuth`) and tokens in source diffs and commit messages. |
| **Intra-Block Semantic Coherence** | Consistency of evidence within a single legal holding | Semantic harmony between entity types and naming conventions (e.g. `CLASS` vs `FUNCTION`), and relation type argument compatibility. |
| **Structural Consistency** | Adherence to legal decision hierarchical structure | Absence of circular relationships (`SPECIALIZES`, `COMPOSED_OF`), absence of self-parenting in candidate taxonomies. |
| **Redundancy Penalty** | Penalty for duplicate rulings across text blocks | Detection and penalization of duplicate facts extracted from the identical diff hunk without independent corroboration. |
| **Corroboration / Inter-Block Support** | Multi-paragraph affirmation of legal principles | Verification across independent files or independent commits; single observations receive valid baseline scores without artificial sparsity penalties. |
| **Contradiction Detection** | Incompatible legal dispositions | Identification of conflicting relationships (e.g. mutual `REPLACES` or incompatible temporal validity). |
| **Keyword Pseudo-Ground-Truth Proxy** | Unsupervised F1 proxy measuring key legal term overlap | Extraction of declared code identifiers from diff headers (`def`, `class`, `import`) to compute heuristic pseudo-precision, pseudo-recall, and pseudo-F1. |
| **Evidence Sufficiency / Sparsity** | Decoupled text corpus volume assessment | Normalized continuous multi-dimensional index measuring project evidence volume across commits, files, and changed lines. |

> [!IMPORTANT]
> Domain Exclusions: Legal-specific metrics from the paper (such as *Legal Term Density*, *Statutory Citation Ratio*, and court hierarchy weights) have been omitted as they possess no meaningful equivalent in source code intelligence.

---

## 3. Mathematical Formulation & Scoring Engine

### 3.1 Composite Confidence Formula

The normalized heuristic confidence score $C(f) \in [0.0, 1.0]$ for a fact or proposal $f$ is computed through a linear combination of grounded quality signals modulated by redundancy and contradiction penalties:

$$C(f) = \max\left(0.0, \min\left(1.0, \left( \sum_{m \in M_{\text{active}}} w_m \cdot S_m(f) \right) \cdot (1 - P_{\text{red}}(f)) - P_{\text{contra}}(f) \right)\right)$$

### 3.2 Base Metric Weights ($w_m$, Normalized to $\sum_{m \in M_{\text{active}}} w_m = 1.0$)
The default weight distribution across quality signals is:
- **Provenance Completeness ($w_{\text{prov}} = 0.30$):**
  $$S_{\text{prov}} = 0.35 \cdot \mathbb{I}_{\text{valid\_path}} + 0.25 \cdot \mathbb{I}_{\text{valid\_lines}} + 0.25 \cdot \mathbb{I}_{\text{diff\_present}} + 0.15 \cdot \mathbb{I}_{\text{tokens\_grounded}}$$
- **Term Frequency Coherence ($w_{\text{tf}} = 0.25$):**
  Jaccard sub-token overlap between identifier tokens and the diff vocabulary. Exact substring match yields $1.0$.
- **Intra-Block Coherence ($w_{\text{intra}} = 0.20$):**
  Evaluates naming syntax conformance (e.g., PascalCase for `CLASS`, snake_case for `FUNCTION`, route format for `API`).
- **Structural Consistency ($w_{\text{struct}} = 0.15$):**
  $1.0$ minus cycle/hierarchy penalties ($0.40$ for circular directed edges, $0.25$ for self-referencing links).
- **Corroboration Score ($w_{\text{corrob}} = 0.10$):**
  $0.50$ for single verified observation; $0.80$ for $\ge 2$ independent files/commits; $1.00$ for $\ge 3$ independent sources.

### 3.3 Dynamic Normalization Across Evaluation Item Types
Different item types possess different active signal subsets. The engine dynamically normalizes weights over active signals:
1. **Entities & Concepts:** Use all 5 quality metrics ($\sum w_m = 1.0$). Redundancy penalty $P_{\text{red}} \le 0.60$ is applied multiplicatively via $(1 - P_{\text{red}})$.
2. **Relations:** Use all 5 quality metrics ($\sum w_m = 1.0$). Contradiction penalty $P_{\text{contra}} \le 0.60$ is subtracted directly.
3. **Events:** Only provenance, term coherence, and intra-block coherence are meaningful. Weights are normalized across the 3 active signals ($0.30/0.75 = 0.400$, $0.25/0.75 = 0.333$, $0.20/0.75 = 0.267$).
4. **Candidate Relations:** Weights are normalized across provenance ($0.30$), structural consistency ($0.15$), and corroboration ($0.10$). No arbitrary scalar constant is added.

### 3.4 Continuous Sparsity Index Formulation

To decouple direct evidence reliability from project history volume, E3 computes a multi-dimensional **Evidence Sufficiency** metric $E_{\text{suff}} \in [0.0, 1.0]$ and its inverse **Sparsity Index** $S_{\text{index}} \in [0.0, 1.0]$:

$$E_{\text{suff}} = 0.35 \cdot \min\left(\frac{C}{5}, 1.0\right) + 0.35 \cdot \min\left(\frac{F}{10}, 1.0\right) + 0.30 \cdot \min\left(\frac{L}{200}, 1.0\right)$$

$$S_{\text{index}} = \max\left(0.0, \min\left(1.0, 1.0 - E_{\text{suff}}\right)\right)$$

Where:
- $C$ = Number of evaluated Git commits (saturation bound: 5).
- $F$ = Number of distinct source files modified (saturation bound: 10).
- $L$ = Total changed lines (added + deleted lines, saturation bound: 200).

### 3.5 Categorical Thresholds:
- **`ABUNDANT`**: $S_{\text{index}} \le 0.20$ ($E_{\text{suff}} \ge 0.80$)
- **`MODERATE`**: $0.20 < S_{\text{index}} \le 0.50$ ($0.50 \le E_{\text{suff}} < 0.80$)
- **`SPARSE`**: $0.50 < S_{\text{index}} \le 0.90$ ($0.10 \le E_{\text{suff}} < 0.50$)
- **`CRITICALLY_INSUFFICIENT`**: $S_{\text{index}} > 0.90$ or $C = 0$ ($E_{\text{suff}} < 0.10$)

**Fact-Level Confidence Categories:**
- **`HIGH`**: $C(f) \ge 0.75$
- **`MEDIUM`**: $0.50 \le C(f) < 0.75$
- **`LOW`**: $0.25 \le C(f) < 0.50$
- **`INSUFFICIENT_EVIDENCE`**: $C(f) < 0.25$ or abstention triggered.
- **Abstention Gate:** Triggered if provenance completeness $S_{\text{prov}} < 0.20$ or if unresolved reciprocal contradictions exist.

---

## 4. Empirical Evaluation: Controlled Evidence Budgets

### 4.1 Controlled Downsampling on Synthetic Benchmark Scenarios (`load_e1_dataset`)
Evaluated across controlled commit budgets ($k \in \{1, 2, 3, 5, 10\}$) using the 40 E1 benchmark scenarios:

| Budget | Commits ($C$) | Files ($F$) | Lines ($L$) | Facts | Concepts | Sufficiency | Sparsity Index | Overall Conf | Level | Abstention | Pseudo-F1 |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **1 commit** | 1 | 1 | 2 | 3 | 2 | **SPARSE** | **0.8920** | **0.8120** | `HIGH` | 0.0% | 0.6667 |
| **2 commits** | 2 | 2 | 5 | 10 | 6 | **SPARSE** | **0.7825** | **0.7944** | `HIGH` | 0.0% | 0.7273 |
| **3 commits** | 3 | 3 | 9 | 14 | 8 | **SPARSE** | **0.6715** | **0.7939** | `HIGH` | 0.0% | 0.6667 |
| **5 commits** | 5 | 5 | 15 | 23 | 13 | **MODERATE** | **0.4525** | **0.7576** | `HIGH` | 22.2% | 0.6667 |
| **10 commits**| 10 | 9 | 28 | 38 | 18 | **MODERATE** | **0.2930** | **0.7577** | `HIGH` | 20.7% | 0.6667 |

### 4.2 Genuine Repository History Self-Evaluation (`install-unotusk`)
To test the pipeline against real, multi-file software engineering changes, genuine commits were selected from the active repository history:
1. `d3398aa`: Auto-provision recovery and atom fact extraction refinements (10 files, 312 lines).
2. `bc28e14`: Persistent verified experience memory (7 files, 924 lines).
3. `45fc412`: Graph traversal optimization (3 files, 175 lines).
4. `e304752`: Historical retrieval and temporal intent handling (2 files, 45 lines).
5. `507c25f`: Proof confidence hardening and temporal integrity (1 file, 18 lines).

*Designation: AI-PIE Internal Repository Self-Evaluation (Not External Client Validation).*

| Budget | Commits ($C$) | Files ($F$) | Lines ($L$) | Facts | Concepts | Sufficiency | Sparsity Index | Overall Conf | Level | Abstention | Pseudo-F1 |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **1 commit** | 1 | 10 | 312 | 66 | 19 | **MODERATE** | **0.2800** | **0.7527** | `HIGH` | 0.0% | 0.3956 |
| **2 commits** | 2 | 17 | 1236 | 166 | 49 | **MODERATE** | **0.2100** | **0.7569** | `HIGH` | 0.0% | 0.4872 |
| **3 commits** | 3 | 20 | 1411 | 213 | 58 | **ABUNDANT** | **0.1400** | **0.7525** | `HIGH` | 0.0% | 0.5088 |
| **5 commits** | 5 | 23 | 1474 | 232 | 60 | **ABUNDANT** | **0.0000** | **0.7448** | `MEDIUM`| 0.0% | 0.5119 |

*Empirical Insights:*
- In a real codebase commit with 10 files and 312 changed lines, evidence sufficiency reaches `MODERATE` ($S_{\text{index}} = 0.28$) even at $k=1$, because file and line thresholds saturate.
- In both datasets, direct fact confidence remains stable between $0.74$ and $0.81$, confirming that fact-level credibility is effectively decoupled from commit count.

---

## 5. Controlled Metric Ablation Analysis

Ablation experiments were reproduced over a 5-commit scenario to determine the isolated contribution of each metric under weight re-normalization:

| Configuration | Overall Score | Score $\Delta$ | Confidence Level | Abstention Rate | Key Mechanistic Finding |
| :--- | :---: | :---: | :---: | :---: | :--- |
| **Baseline (All Active)** | **0.7576** | — | `HIGH` | 22.2% | Multi-signal baseline with full structural checks |
| **Without Provenance Completeness** | **0.8484** | **+0.0908** | `HIGH` | 22.2% | Removing provenance shifts weight to high-scoring syntax metrics, artificially inflating confidence on unverified claims. |
| **Without TF Coherence** | **0.6998** | **-0.0578** | `MEDIUM` | 22.2% | Removing lexical diff-alignment depresses overall grounding. |
| **Without Intra-Block Coherence** | **0.7299** | **-0.0277** | `MEDIUM` | 22.2% | Syntax & naming check provides consistent positive signal. |
| **Without Structural Consistency** | **0.7315** | **-0.0261** | `MEDIUM` | **5.56%** | Disabling structural consistency prevents cycle and conflict detection, causing abstentions to drop precipitously from 22.2% to 5.56%. |
| **Without Corroboration Score** | **0.7850** | **+0.0274** | `HIGH` | 22.2% | Single-observation facts have a baseline corroboration of 0.50. Removing corroboration shifts weight to higher-scoring metrics ($0.85\text{--}1.0$), increasing the mean score. |

---

## 6. Discrepancy Reconciliation & Interface Resolution

### 6.1 E1 and E2 Interface Resolution
The Stage 1 chat summary contained inadvertent documentation references to non-existent classes (`E1ExtractionBatch`, `E1Provenance`, `OntologyInductionEngine`). Runtime inspection confirms that E3 directly imports and consumes the canonical implementation:
- **E1 Schemas:** `E1ExtractionResult`, `E1SourceEvidence`, `E1Entity`, `E1Relation`, `E1Event` from `experiments.e1_generative_ie.schema`.
- **E1 Extractor:** `E1Extractor` from `experiments.e1_generative_ie.extractor`.
- **E2 Schemas:** `CandidateConcept`, `CandidateRelation`, `OntologyProposal`, `EvidenceProvenance` from `experiments.e2_ontology_guided_extraction.schema`.
- **E2 Inducer:** `OntologyInducer` from `experiments.e2_ontology_guided_extraction.ontology_inducer`.

### 6.2 Event Count Reconciliation (38 vs 39 Events)
- The E1 evaluation corpus (`load_e1_dataset()`) contains **38 expected events** in its draft annotations across 40 scenarios. Scenario `dev_10_ambiguous_scalar_commit` explicitly defines 0 expected events.
- When `E1Extractor.extract_m1_generative_ie()` runs in deterministic offline mode, it synthesizes 1 heuristic event (`BEHAVIOR_CHANGED`) for the modified function in `dev_10`, yielding **39 extracted events**.
- Therefore, 38 refers to the human draft annotations, while 39 refers to the genuine M1 extractor output consumed by E3.

### 6.3 Concept and Proposal Count Reconciliation (43 vs 13 Concepts)
- When `OntologyInducer` processes all 40 scenarios (94 entities, 11 relations), it induces **43 candidate concepts and 1 candidate relation**.
- When `OntologyInducer` processes the 5-commit budget ($k=5$, 14 entities, 4 relations), it induces **13 candidate concepts and 0 candidate relations**.
- The earlier conversational mention of "9 concepts and 8 relationships" was an ungrounded artifact of a preliminary scratch run and has been removed from all official records.

---

## 7. Verification & Test Suite Summary

- **E3 Test Suite (`tests/unit/test_e3_sparse_confidence.py`):** **16 passed in 3.15s** (100% pass rate).
  - *Unit Tests (10):* Direct evidence, single-commit sparse decoupling, missing provenance abstention, redundancy penalty, corroboration scoring, contradiction detection, hierarchy/cycle violations, keyword pseudo-F1, deterministic repeatability, event weight normalization.
  - *Integration Tests (2):* JSON serialization/reload round-trip, candidate relation weight normalization.
  - *End-to-End Pipeline Tests (4):* Synthetic pipeline integration ($k=2$), exact sparsity formula verification, keyword pseudo-F1 project aggregation, real repository commit pipeline (`d3398aa`).
- **Full Project Pytest Suite (`tests/unit/`):** **636 passed, 2 skipped** (0 regressions).
- **Ruff Linter:** `0 errors` (`All checks passed!`).

---

## 8. Limitations & Scope Compliance

1. **Heuristic Confidence vs. Statistical Calibration:**
   Scores represent evidence-grounded heuristic signals $[0.0, 1.0]$. They are not Bayesian posterior probabilities and cannot be treated as human agreement rates without double-annotated gold standards.
2. **Temporal Consistency Approximation:**
   Temporal contradictions (`REPLACES`, `SUPERSEDES`) are evaluated through static structural graph heuristics rather than interval-calculus simulation of timestamp deltas.
3. **Internal Self-Evaluation Context:**
   The real repository evaluation was conducted on `install-unotusk` commits as an internal self-assessment. External client project validation remains pending.
4. **Scope Safety:**
   - E1 source remains untouched.
   - E2 source remains untouched.
   - T1–T4 remain untouched.
   - V1 ontology remains immutable.
   - Code Lane only; no Decision Lane, no migrations, no Flutter modifications.

---

## 9. Stage Gate Verdict

### `E3 METRICS CORRECTED — PIPELINE VERIFIED`

All mathematical, empirical, and architectural audit items for E3 Stage 1.1 are verified and corrected. In accordance with protocol, execution is stopped here without initiating E3 Stage 2 or production integration.
