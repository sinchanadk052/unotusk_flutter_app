# Loki v0.5.0 — Documented System Limitations

**Compiler:** Dhanush (`dev/Dhanush`)  
**Status:** Approved for Release Notes  

## 1. Language-Specific Limitations
- **JavaScript/TypeScript:** Dynamic runtime `eval()` and reflective property access cannot be statically resolved by Tree-sitter.
- **Python:** Highly dynamic runtime monkey-patching and dynamic `importlib` imports are flagged as `[INFERRED]`.
- **C/C++:** Heavy macro-metaprogramming may result in fallback window chunking if preprocessor macros obscure syntax trees.

## 2. Scale & Environment Boundaries
- Monorepos exceeding 1.5M LOC require memory allocation of at least 8 GB RAM for worker background tasks.
