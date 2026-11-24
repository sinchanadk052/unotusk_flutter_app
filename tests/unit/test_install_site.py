import json
import re
from pathlib import Path

try:
    from bs4 import BeautifulSoup
except ImportError:
    BeautifulSoup = None

INSTALL_SITE_DIR = Path(__file__).resolve().parent.parent.parent / "apps" / "install-site"
INDEX_HTML = INSTALL_SITE_DIR / "index.html"
VERSION_JSON = INSTALL_SITE_DIR / "version.json"


def test_install_site_files_exist():
    assert INDEX_HTML.exists(), f"Missing index.html at {INDEX_HTML}"
    assert VERSION_JSON.exists(), f"Missing version.json at {VERSION_JSON}"


def test_install_site_html_structure():
    content = INDEX_HTML.read_text(encoding="utf-8")
    if BeautifulSoup:
        soup = BeautifulSoup(content, "html.parser")
        assert soup.title is not None and len(soup.title.text.strip()) > 0
        charset = soup.find("meta", attrs={"charset": True})
        assert charset is not None, "Missing charset meta tag"
        viewport = soup.find("meta", attrs={"name": "viewport"})
        assert viewport is not None and "width=device-width" in viewport.get("content", ""), (
            "Missing valid viewport meta tag"
        )
    else:
        title_match = re.search(r"<title>(.*?)</title>", content, re.IGNORECASE | re.DOTALL)
        assert title_match is not None and len(title_match.group(1).strip()) > 0
        assert re.search(r"<meta[^>]+charset=", content, re.IGNORECASE) is not None, "Missing charset meta tag"
        viewport_match = re.search(r'<meta[^>]+name=["\']viewport["\'][^>]*>', content, re.IGNORECASE)
        assert viewport_match is not None and "width=device-width" in viewport_match.group(0), (
            "Missing valid viewport meta tag"
        )


def test_version_json_contract_coverage():
    manifest = json.loads(VERSION_JSON.read_text(encoding="utf-8"))
    content = INDEX_HTML.read_text(encoding="utf-8")

    downloads = manifest.get("downloads", {})
    assert len(downloads) >= 5, "Expected at least 5 download targets in version.json"

    if BeautifulSoup:
        soup = BeautifulSoup(content, "html.parser")
        for key, spec in downloads.items():
            link = soup.find(attrs={"data-download": key})
            assert link is not None, f"Missing HTML element with data-download='{key}'"
            assert link.get("href") == spec["url"], f"Static href mismatch for {key}"
    else:
        for key, spec in downloads.items():
            pattern = (
                rf'<a[^>]+data-download=["\']{re.escape(key)}["\'][^>]*href=["\']([^"\']+)["\']'
                rf'|<a[^>]+href=["\']([^"\']+)["\'][^>]*data-download=["\']{re.escape(key)}["\']'
            )
            match = re.search(pattern, content)
            assert match is not None, f"Missing HTML element with data-download='{key}'"
            actual_href = match.group(1) or match.group(2)
            assert actual_href == spec["url"], f"Static href mismatch for {key}"


def test_anti_ai_slop_cleanliness():
    content = INDEX_HTML.read_text(encoding="utf-8")

    # Anti-slop and air-gap bans
    banned_markers = [
        "animate-bounce-y",
        "animate-bounce-x",
        "pulse-rudra",
        "data-aos",
        "from-[#ff4b1f]",
        "hover:shadow-[#ff4b1f]",
        "google-analytics",
        "googletagmanager",
    ]
    for marker in banned_markers:
        assert marker not in content, f"Found banned marker in index.html: {marker}"


def test_professional_copy_and_no_jargon():
    content = INDEX_HTML.read_text(encoding="utf-8")

    # Positive professional markers
    assert "Download Unotusk" in content
    assert "Get started" in content
    assert "Desktop App" in content
    assert "Private by Design" in content
    assert "Supported languages" in content
    assert "Team Server" in content

    # Banned infrastructure weeds in primary marketing text
    assert "PostgreSQL 16 + pgvector" not in content
    assert "glibc 2.31+" not in content
    assert "HTTP REST :28000" not in content
