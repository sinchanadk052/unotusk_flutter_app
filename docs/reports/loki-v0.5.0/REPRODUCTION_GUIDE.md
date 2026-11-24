# Loki v0.5.0 — End-to-End Benchmark Reproduction Guide

**Purpose:** Comprehensive guide enabling any engineer or auditor to independently reproduce every benchmark result.

## 1. Prerequisites & Environment Setup
```bash
# 1. Clone repository at release commit
git clone https://github.com/Techteam-zephvion/install-unotusk.git
cd install-unotusk
git checkout release/0.5.0-loki

# 2. Start reference backend stack
docker compose up -d

# 3. Verify health
curl -f http://localhost:28000/health/ready
```

## 2. Running Benchmarks
- **Indexing:** `python3 scripts/benchmarks/run_indexing.py --repo pallets/flask`
- **Retrieval:** `pytest tests/integration/test_atom_multisignal_retrieval_e2e.py`
- **Citations:** `pytest tests/security/test_ast_citation_verifier.py`
- **Concurrency:** `locust -f tests/load/locustfile.py --headless -u 20 -r 2 -t 10m`
