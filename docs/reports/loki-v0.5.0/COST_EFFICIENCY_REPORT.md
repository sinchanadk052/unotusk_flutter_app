# Loki v0.5.0 — Cost Efficiency & Token Economics Report

**Owner:** Saavan (`dev/Saavan`)  
**Auditor:** Dhanush (`dev/Dhanush`)  
**Model Baseline:** Groq (`llama-3.1-8b-instant`) + Local Embeddings  

## 1. Cost Per Query & Indexing Targets

| Metric | Target Limit | Measured Value | Status |
|---|---|---|---|
| Context Token Reduction vs Naive RAG | ≥ 50% | | |
| Average Query Cost (INR) | ≤ ₹1.00 | | |
| P95 Query Cost (INR) | ≤ ₹3.00 | | |
| Indexing Cost per 100K LOC (INR) | ≤ ₹50.00 | | |
| Unnecessary Repeated Embedding Calls | 0 | | |
| Unchanged Embedding Reuse | ≥ 99% | | |
