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


def test_install_site_html_structure():
    with open(INDEX_HTML, "r", encoding="utf-8") as f:
        soup = BeautifulSoup(f.read(), "html.parser")

    assert soup.title is not None and len(soup.title.text.strip()) > 0
    charset = soup.find("meta", attrs={"charset": True})
    assert charset is not None, "Missing charset meta tag"
    viewport = soup.find("meta", attrs={"name": "viewport"})
    assert viewport is not None and "width=device-width" in viewport.get("content", ""), "Missing valid viewport meta tag"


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


# Alias for interface compatibility with specification
test_professional_copy_and_no_jargon = test_professional_non_techy_copy
