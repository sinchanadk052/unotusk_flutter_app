# BENCHMARK & AUDIT REPRODUCTION GUIDE: UNOTUSK LOKI v0.5.0

- **Document Version:** 1.0.0
- **Release:** Loki `v0.5.0`
- **Audience:** Auditors, Peer Reviewers, QA Engineers
- **Author:** Dhanush (`dev/Dhanush`, QA & Performance Lead)

---

## 1. Prerequisites & Environment Setup

### 1.1 Reference Hardware Specification
- **CPU:** 4 vCPU (x86_64 or ARM64)
- **RAM:** 8 GB minimum (16 GB recommended)
- **Disk:** 50 GB SSD
- **Operating System:** Ubuntu 22.04 LTS, macOS Sonoma, or Windows 11 with WSL2 / Docker Desktop

### 1.2 Required Software Runtimes
- **Docker & Docker Compose:** Docker Engine v24.0+ and Compose v2.20+
- **Python:** Python 3.12 or 3.13
- **Flutter SDK:** Flutter 3.24+ (channel stable)
- **Git:** Git 2.40+

---

## 2. Quick-Start Local Deployment

```bash
# 1. Clone repository and switch to release audit branch
git checkout dev/Dhanush

# 2. Configure environment
# Copy .env.example to .env if not already created
# Verify POSTGRES_PORT=5432

# 3. Start Control Plane and PostgreSQL infrastructure
docker compose up -d

# 4. Initialize Python virtual environment
cd apps/api
python -m venv .venv
source .venv/bin/activate  # Or on Windows: .venv\Scripts\activate
pip install -r requirements.txt
pip install -r requirements-dev.txt
cd ../..
```

---

## 3. Step-by-Step Benchmark & Audit Execution

### 3.1 Automated Test Suites (Unit, API, Security)
Execute the complete 41-test suite validating multi-tenant isolation, data plane security, and citation verification:
```powershell
apps\api\.venv\Scripts\pytest tests/ -v
```

Run the Flutter secret sanitization test suite:
```powershell
cd setup_app
flutter test test/unit/secret_sanitizer_test.dart test/unit/security_sanitizer_test.dart
cd ..
```

---

### 3.2 Task D-1: Single-User Baseline Latency Benchmark
Measure baseline TTFT and end-to-end response latency across 50 questions:
```powershell
apps\api\.venv\Scripts\python.exe scripts/benchmarks/load_test_ask.py `
  --target-url http://localhost:28110 `
  --project-id benchmarks `
  --users 1 `
  --queries 50 `
  --output docs/reports/loki-v0.5.0/raw_results/baseline_single_user.json
```

---

### 3.3 Task D-3: Concurrency Stress Test Suite (5, 10, 20 Users)
Execute the multi-tier concurrent load suite:
```powershell
apps\api\.venv\Scripts\python.exe scripts/benchmarks/run_concurrency_stress.py `
  --target-url http://localhost:28110 `
  --project-id benchmarks `
  --output docs/reports/loki-v0.5.0/raw_results/concurrency_results.json
```

---

### 3.4 Task D-4: Security & Penetration Audit Suite
Execute the multi-tenant IDOR, data plane quarantine, secret sanitization, and 20 prompt injection penetration tests:
```powershell
apps\api\.venv\Scripts\python.exe scripts/benchmarks/run_security_audit.py `
  --target-url http://localhost:28110 `
  --project-id benchmarks `
  --output docs/reports/loki-v0.5.0/raw_results/security_audit_results.json
```

---

### 3.5 Task D-9: Adversarial AST Citation Verifier Audit
Verify that 100% of synthetically tampered citations are excised or stripped by the AST citation gate:
```powershell
apps\api\.venv\Scripts\python.exe scripts/benchmarks/run_adversarial_citation_audit.py `
  --output docs/reports/loki-v0.5.0/raw_results/citation_adversarial_audit.json
```

---

### 3.6 Task D-5: Competitive Benchmarking Suite
Compare Unotusk Multi-Signal Atom Grounding against Naive Vector RAG and Cursor/Claude Code:
```powershell
apps\api\.venv\Scripts\python.exe scripts/benchmarks/run_competitive_benchmark.py `
  --output docs/reports/loki-v0.5.0/raw_results/competitive_benchmark_results.json
```

---

### 3.7 Task D-2: 48-Hour Continuous Soak Telemetry (Scheduled for Tomorrow)
Run the background telemetry daemon and query loop for 48 continuous hours (execution starts tomorrow):
```powershell
apps\api\.venv\Scripts\python.exe scripts/benchmarks/monitor_soak.py `
  --interval 60 `
  --output docs/reports/loki-v0.5.0/raw_results/soak_48h_telemetry.csv
```

---

## 4. Expected Output Files & Verification Locations

When all completed reproduction commands have completed, verify that all raw result files exist:
- `docs/reports/loki-v0.5.0/raw_results/baseline_single_user.json`
- `docs/reports/loki-v0.5.0/raw_results/concurrency_results.json`
- `docs/reports/loki-v0.5.0/raw_results/security_audit_results.json`
- `docs/reports/loki-v0.5.0/raw_results/citation_adversarial_audit.json`
- `docs/reports/loki-v0.5.0/raw_results/competitive_benchmark_results.json`
*(Note: `soak_48h_telemetry.csv` and `soak_query_log.csv` will be generated during tomorrow's 48-hour continuous soak test).*
