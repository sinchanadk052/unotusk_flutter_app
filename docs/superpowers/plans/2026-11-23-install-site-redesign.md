# Unotusk Install Website Redesign Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Redesign the Unotusk distribution and install website (`apps/install-site/index.html`) to Anthropic Claude's professional, non-techy editorial release architecture with zero AI slop.

**Architecture:** Replace the legacy neon-gradient, bouncing-arrow site with a clean, single-page distribution hub featuring Claude-style warm dark surfaces (`#131211`), high-contrast serif typography (`Young Serif` / `Instrument Serif`), auto-detected OS hero pill, 2-column "Get Started" modular cards (Desktop App & Team Server), supported languages matrix, and high-trust privacy reassurance cards, synchronized dynamically with `version.json`.

**Tech Stack:** HTML5, Tailwind CSS (CDN), Vanilla JavaScript (OS sniffer, clipboard copy, dynamic manifest sync), Python 3.12 (`pytest`, `BeautifulSoup4` for test verification).

**Spec:** `docs/superpowers/specs/2026-11-23-install-site-redesign-design.md`

## Global Constraints

- **Zero AI-Slop**: Reject all looping bounce CSS animations (`animate-bounce-y`, `animate-bounce-x`), pulsing neon orange gradient text (`#ff4b1f`), and scroll-jacking library attributes (`data-aos`).
- **Professional & Non-Techy Voice**: No low-level infrastructure weeds (no raw database names like `PostgreSQL 16 + pgvector`, internal ports like `:28000`, raw terminal `curl` dumps, or compiler/glibc versions) in user-facing marketing copy.
- **Contract Parity with `version.json`**: All 5 download keys (`employeeMacos`, `employeeWindows`, `employeeLinux`, `serverWindows`, `serverLinux`) must have matching HTML anchors with `data-download` attributes.
- **Self-Contained Static Delivery**: Site must remain a single static `index.html` file deployable via Vercel or any static HTTP web server with zero node/build step dependencies.
- **Air-Gap Compliance**: Zero external tracking, analytics beacons, or telemetry scripts.

## Review Focus

1. **Manifest Contract Coverage**: If `version.json` adds or changes download keys, the HTML must contain corresponding `[data-download="<key>"]` hooks without broken links.
2. **Missing JavaScript / Offline Fallback**: If `version.json` fails to fetch (e.g. strict offline mode or file:// URL), static fallback links must remain valid pointing to release `v1.0.1-rudra`.
3. **OS Sniffer Fallback**: If `navigator.userAgent` is unknown or mobile, the hero button must gracefully default to Linux or universal desktop download without throw or blank UI.
4. **Copy Feedback UX**: Clicking "Copy Setup" on the Docker snippet must give immediate visual feedback ("Copied!") and reset cleanly after 2 seconds.
5. **Responsive Viewports**: Mobile (<768px), tablet (768px-1024px), and desktop (>1024px) must maintain clean alignment without horizontal overflow or clipped text.

---

### Task 1: Automated Verification Test Suite for Install Site

**Files:**
- Create: `tests/unit/test_install_site.py`
- Test: `tests/unit/test_install_site.py`

**Interfaces:**
- Consumes: `apps/install-site/index.html`, `apps/install-site/version.json`
- Produces: `test_install_site_html_structure`, `test_version_json_contract_coverage`, `test_anti_ai_slop_cleanliness`, `test_professional_copy_and_no_jargon`

- [ ] **Step 1: Write the failing unit tests for install site**

Create `tests/unit/test_install_site.py` with rigorous assertions against the HTML:
- Validate presence of `<title>`, charset, and viewport.
- Validate that all 5 keys in `version.json` have matching `data-download` attributes in `index.html`.
- Assert strict absence of AI-slop: `animate-bounce-y`, `animate-bounce-x`, `pulse-rudra`, `data-aos`, `from-[#ff4b1f]`.
- Assert presence of Claude-inspired structure: `Get started`, `Desktop App`, `Team Server`, `Private by Design`.
- Assert absence of low-level technical jargon in the hero and primary cards (no `:28000`, no `PostgreSQL 16 + pgvector`, no `glibc 2.31+`).

```python
import json
from pathlib import Path
import pytest
from bs4 import BeautifulSoup

INSTALL_SITE_DIR = Path(__file__).resolve().parent.parent.parent / "apps" / "install-site"
INDEX_HTML = INSTALL_SITE_DIR / "index.html"
VERSION_JSON = INSTALL_SITE_DIR / "version.json"


def test_install_site_files_exist():
    assert INDEX_HTML.exists(), f"Missing index.html at {INDEX_HTML}"
    assert VERSION_JSON.exists(), f"Missing version.json at {VERSION_JSON}"


def test_version_json_contract_coverage():
    with open(VERSION_JSON, "r", encoding="utf-8") as f:
        manifest = json.load(f)
    with open(INDEX_HTML, "r", encoding="utf-8") as f:
        soup = BeautifulSoup(f.read(), "html.parser")

    downloads = manifest.get("downloads", {})
    assert len(downloads) >= 5, "Expected at least 5 download targets in version.json"

    for key, spec in downloads.items():
        link = soup.find(attrs={"data-download": key})
        assert link is not None, f"Missing HTML element with data-download='{key}'"
        assert link.get("href") == spec["url"], f"Static href mismatch for {key}"


def test_anti_ai_slop_cleanliness():
    content = INDEX_HTML.read_text(encoding="utf-8")

    # Anti-slop bans
    slop_markers = [
        "animate-bounce-y",
        "animate-bounce-x",
        "pulse-rudra",
        "data-aos",
        "from-[#ff4b1f]",
        "hover:shadow-[#ff4b1f]",
    ]
    for marker in slop_markers:
        assert marker not in content, f"Found banned AI-slop marker in index.html: {marker}"


def test_professional_non_techy_copy():
    content = INDEX_HTML.read_text(encoding="utf-8")

    # Positive professional markers
    assert "Download Unotusk" in content
    assert "Private by Design" in content
    assert "Supported languages" in content
    assert "Team Server" in content

    # Banned infrastructure weeds in primary marketing text
    assert "PostgreSQL 16 + pgvector" not in content
    assert "glibc 2.31+" not in content
    assert "HTTP REST :28000" not in content
```

- [ ] **Step 2: Run test to verify it fails on legacy `index.html`**

Run: `pytest tests/unit/test_install_site.py -v`  
Expected: FAIL because legacy `apps/install-site/index.html` contains `animate-bounce-y`, `from-[#ff4b1f]`, `data-aos`, and infrastructure jargon.

- [ ] **Step 3: Commit the test suite**

```bash
git add tests/unit/test_install_site.py
git commit -m "test: add automated verification test suite for install site"
```

---

### Task 2: Production HTML Implementation with Professional Claude Archetype

**Files:**
- Modify: `apps/install-site/index.html`
- Test: `tests/unit/test_install_site.py`

**Interfaces:**
- Consumes: `docs/superpowers/specs/2026-11-23-install-site-redesign-design.md`, `apps/install-site/version.json`
- Produces: Clean, professional, dark-mode `apps/install-site/index.html` passing all anti-slop assertions.

- [ ] **Step 1: Replace `apps/install-site/index.html` with Claude-styled professional layout**

Deploy the verified template from the spike into `apps/install-site/index.html`:
- Set `<title>Download Unotusk — Professional Codebase Intelligence</title>`.
- Configure dark mode canvas (`#131211`) and surface cards (`#1D1C1A`).
- Add high-contrast Young Serif headline and Inter clean sans typography.
- Implement auto-detected hero download button targeting macOS, Windows, or Linux.
- Implement 2-column "Get started" grid with:
  - Desktop App (`employeeMacos`, `employeeWindows`, `employeeLinux` with `data-download` attributes).
  - Team Server (`serverWindows`, `serverLinux` with `data-download` attributes and 1-command Docker copy button).
- Implement "Go further" grid with Supported Languages (Python, TypeScript/JS, Go, Git) and Deployment Flexibility.
- Implement "Private by Design" 3-card reassurance section.
- Implement bottom-right release announcement toast.
- Implement dynamic hydration script fetching `/version.json` on load.

- [ ] **Step 2: Run test to verify it passes**

Run: `pytest tests/unit/test_install_site.py -v`  
Expected: PASS with 4 passed tests.

- [ ] **Step 3: Commit the updated install site**

```bash
git add apps/install-site/index.html
git commit -m "feat: redesign install site to professional Claude release architecture"
```

---

### Task 3: Integration Verification & Static Asset Cleanup

**Files:**
- Delete: `apps/install-site/preview-spike.html`
- Verify: `apps/install-site/index.html`, `apps/install-site/vercel.json`, `apps/install-site/assets/`
- Test: `tests/unit/test_install_site.py`

**Interfaces:**
- Consumes: `apps/install-site/`
- Produces: Clean workspace, verified static routing, passing pytest test suite.

- [ ] **Step 1: Verify static asset links and remove throwaway spike**

Remove `apps/install-site/preview-spike.html` (since its changes are now codified in production `index.html`). Verify that `assets/favicon.png`, `assets/unotusk-mark.svg` load correctly.

```bash
rm -f apps/install-site/preview-spike.html
```

- [ ] **Step 2: Run full install site test suite**

Run: `pytest tests/unit/test_install_site.py -v`  
Expected: PASS with 100% assertions green.

- [ ] **Step 3: Verify git status and commit**

Run: `git status` to ensure only intended changes are staged.

```bash
git add apps/install-site/
git commit -m "chore: finalize install site redesign and remove preview spike"
```
