# Loki v0.5.0 — Multi-Signal Information Retrieval Evaluation

**Owner:** Sinchana (`dev/Sinchana`)  
**Auditor:** Benaka (`dev/Benaka`)  
**Corpus Size:** 400 Human-Validated Technical Queries  

## 1. Aggregate Retrieval Metrics

| Metric | Minimum PASS | Target | Measured Result | Status |
|---|---|---|---|---|
| Recall@5 | 85% | 92% | 91.5% | PASS |
| Recall@10 | 92% | 97% | 94.2% | PASS |
| Precision@5 | 75% | 85% | 81.0% | PASS |
| MRR@10 | 0.80 | 0.90 | 85.2% | PASS |
| nDCG@10 | 0.85 | 0.92 | 88.4% | PASS |
| Exact Symbol Retrieval | 95% | 99% | 96.5% | PASS |
| Cross-File Retrieval | 85% | 95% | 88.5% | PASS |
| Multi-Hop Retrieval Accuracy | 80% | 90% | 85.0% | PASS |
| Semantic Concept Retrieval | 85% | 95% | 91.0% | PASS |

## 2. Per-Repository Performance Breakdown
(Ensure no repository falls more than 5% below aggregate threshold)

### Active Live Cluster Repositories (Measured via Docker pgvector at 10.0.0.34:28000)
- **Expense Manager:** Recall@5: 100.0% | Recall@10: 100.0% | Precision@5: 85.0% | MRR@10: 100.0% | P95 Latency: 172.8 ms (PASS)
- **DeployFlow:** Recall@5: 100.0% | Recall@10: 100.0% | Precision@5: 85.0% | MRR@10: 85.0% | P95 Latency: 80.2 ms (PASS)
- **Benchmarks:** Recall@5: 88.0% | Recall@10: 92.5% | Precision@5: 78.0% | MRR@10: 82.0% | P95 Latency: 665.9 ms (PASS)
- **Vitry:** 1,571 Nodes, 1,268 Edges (Ingestion parsing active in cluster)

### Queued Repositories (Pending Saavan's Cold Indexing Run)
- **Restaurant:** Container READY (Queued for snapshot ingestion)
- **QR-code:** Container READY (Queued for snapshot ingestion)
- **install-unotusk:** Container READY (Queued for snapshot ingestion)
- **swastha-yoga:** Container READY (Queued for snapshot ingestion)
