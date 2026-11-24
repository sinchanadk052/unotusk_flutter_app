# Loki v0.5.0 — AST & Knowledge Graph Accuracy Report

**Owner:** Sinchana (`dev/Sinchana`)  
**Auditor:** Benaka (`dev/Benaka`)  

## 1. Polyglot AST Parsing Accuracy (8 Supported Languages)

| Language | Test Corpus | Parser Success (%) | Function Extraction (%) | Class Extraction (%) | Import F1 (%) | Symbol Resolution F1 (%) |
|---|---|---|---|---|---|---|
| Python | `django`, `fastapi` | | | | | |
| TypeScript | `vscode`, `nest` | | | | | |
| JavaScript | `express` | | | | | |
| Go | Standard fixtures | | | | | |
| Rust | Standard fixtures | | | | | |
| Java | Standard fixtures | | | | | |
| C# | Standard fixtures | | | | | |
| C | `linux (subsystem)` | | | | | |

## 2. Tarjan SCC Cyclic Dependency Detection
- Detection Correctness vs Reference (NetworkX): 100% [ ]
- Test on `pallets/flask` circular imports: PASS [ ]
- Synthetic circular graph stress suite (100 cycles): PASS [ ]
