# Design Spec: Unotusk Distribution Website Redesign (Professional & Non-Techy)

**Date:** 2026-11-23  
**Topic:** Redesign Unotusk Install Website to Claude-Inspired Professional, Non-Techy Editorial Archetype  
**Status:** Approved by Human Partner (Pending Final Review of Refined Copy)  

---

## 1. Intent & Why
The install site must speak directly to engineering leaders, architects, and developers without sounding like a dense devops manual or cheap marketing hype. 

Following human partner feedback ("make it professional and non-techy"), the design removes all low-level infrastructure weeds (no raw database ports, no curl healthcheck outputs, no compiler/glibc versions). Instead, it adopts Anthropic Claude’s calm, human, dignified voice: focusing on business value, software architecture understanding, and absolute data privacy.

---

## 2. Goals, Non-Goals, and Anti-Goals

### Goals
- **Professional, High-Trust Editorial Voice**: Clear, non-technical, human-friendly language modeled on `claude.com/download`.
- **Streamlined 2-Column "Get Started" Layout**:
  - **Desktop App**: macOS, Windows, Linux client downloads for daily developer workflows.
  - **Team Server**: Windows Server and Linux host setup packages, plus 1-click Docker deployment for DevOps.
- **"Go Further" Capabilities**:
  - **Supported Languages**: Python, TypeScript/JavaScript, Go, and Git history.
  - **Deployment Flexibility**: Individual workstations, internal office LANs, private clouds, and air-gapped perimeters.
- **Privacy by Design**: Prominent, reassuring privacy section (No cloud egress, No AI model training, Verified source code citations).
- **Automated Workstation Detection**: Detects visitor OS and highlights the recommended client download button directly in the hero.
- **Dynamic Download Sync**: Continues live hydration from `version.json` for all distribution packages.

### Non-Goals
- Do not expose internal port numbers (:28000), database tables, or low-level API schema details on the public landing page.
- Do not build a complex multi-page web app; keep the site self-contained, light, and fast to load.

### Anti-Goals
- No "tech-bro" buzzwords or AI-slop tropes (no glowing neon gradients, no bouncing arrows, no pulsing drop shadows).
- No terminal jargon walls or raw JSON dumps in the primary view.

---

## 3. Visual & Component Architecture

1. **Top Masthead**: Unotusk logotype, minimal navigation (Desktop App, Team Server, Supported Languages, Privacy & Security, Documentation), and quick action CTA pill.
2. **Sub-bar**: Clean breadcrumb (`Download / Version 1.0`) and green status indicator (`100% Private to Your Organization`).
3. **Hero**:
   - Title: `Download Unotusk`
   - Subtitle: `Search, understand, and build across your company's code — powered by intelligence that stays completely on your network.`
   - Dynamic Hero Pill: Auto-detects visitor OS (`Download for Linux / macOS / Windows`).
4. **Get Started Grid**:
   - **Desktop App Card**: Individual OS download rows (`.dmg`, `.msi`, `.tar.gz`) with clean right-aligned `[Download]` pills, plus enterprise managed install links.
   - **Team Server Card**: Windows and Linux setup packages, plus Docker deployment copy button.
   - **Full-Width Banner**: "Private Engineering Intelligence — Enterprise Ready".
5. **Go Further Grid**:
   - **Supported Languages Card**: Clean list of daily engineering languages.
   - **Deployment Flexibility Card**: Workstations, Office LAN, Private Cloud, Air-Gapped.
6. **Privacy by Design**:
   - 3 high-dignity reassurance cards: No Cloud Egress, No Model Training, Verified Citations.
7. **Footer**: Clean copyright, documentation, GitHub, and support links.
8. **Toast**: Subtle, non-intrusive update notice.
