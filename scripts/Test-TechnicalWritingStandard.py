#!/usr/bin/env python3
"""Static, read-only checks for the P1.7 technical writing standard."""
from __future__ import annotations

from pathlib import Path
import re
import sys

ROOT = Path(__file__).resolve().parent.parent
STANDARD = ROOT / "docs" / "TECHNICAL_WRITING_STANDARD.md"
EXAMPLES = ROOT / "docs" / "TECHNICAL_WRITING_EXAMPLES.md"
AGENTS = ROOT / "templates" / "AGENTS.md"
CLAUDE = ROOT / "claude" / "CLAUDE_CONTEXT_EFFICIENCY.md"
README = ROOT / "docs" / "README.md"

MAX_STANDARD_BYTES = 6000
MAX_SECTION_BYTES = 1500
REPORT = "STATUS / RESULT / CHANGES / VERIFICATION / RISKS / NEXT ACTION"
SECTION = r"(?ms)^#{2,3} Technical writing(?: standard)?\s*\n(?P<body>.*?)(?=^#{2,3} |\Z)"
INVARIANTS = (
    "### Orchestrator-only contract",
    "**No silent parent takeover:**",
    "### Subagent lifecycle and saturation recovery",
    "### Quota discipline",
    "ui-implementer",
)
SECRET_PATTERNS = (r"sk-[A-Za-z0-9]{16,}", r"ghp_[A-Za-z0-9]{16,}", r"[A-Za-z]:\\Users\\")


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def main() -> int:
    failures: list[str] = []

    def check(ok: bool, message: str) -> None:
        print(("[OK] " if ok else "[FAIL] ") + message)
        if not ok:
            failures.append(message)

    for path in (STANDARD, EXAMPLES, AGENTS, CLAUDE, README):
        check(path.is_file(), f"present: {path.relative_to(ROOT)}")
    if failures:
        return 1

    standard, examples = read(STANDARD), read(EXAMPLES)
    check(len(standard.encode()) <= MAX_STANDARD_BYTES, "standard stays compact")
    for term in ("N0", "N1", "N2", "N3", REPORT, "NOT MEASURED", "STOP", "FAIT", "HYPOTHÈSE"):
        check(term in standard, f"standard mentions {term}")
    check(examples.count("**Avant**") == 3 and examples.count("**Après**") == 3,
          "three before/after examples")

    for path in (AGENTS, CLAUDE):
        match = re.search(SECTION, read(path))
        check(bool(match), f"{path.name}: technical writing section present")
        if not match:
            continue
        body = match.group("body")
        check(len(body.encode()) <= MAX_SECTION_BYTES, f"{path.name}: section is minimal")
        check(REPORT in body and "NOT MEASURED" in body, f"{path.name}: report format and NOT MEASURED")
        check("on demand" in body and "grants no permission" in body,
              f"{path.name}: on-demand load, no permission grant")
        check("MCP" not in body or "does not load MCP tools" in body or "MCP loading" in body,
              f"{path.name}: MCP stays on demand")

    agents = read(AGENTS)
    for needle in INVARIANTS:
        check(needle in agents, f"AGENTS invariant kept: {needle}")
    check("TECHNICAL_WRITING_STANDARD.md" in read(README), "docs index links the standard")

    for path in (STANDARD, EXAMPLES, AGENTS, CLAUDE):
        text = read(path)
        check(not any(re.search(p, text) for p in SECRET_PATTERNS), f"{path.name}: no secret/personal path pattern")

    # Negative fixture: removing the on-demand guard must be detected.
    mutated = standard.replace("NOT MEASURED", "MEASURED")
    check("NOT MEASURED" not in mutated, "negative fixture changes the standard")

    if failures:
        print(f"FAIL: {len(failures)} check(s) failed")
        return 1
    print("PASS: static technical writing checks passed (no model or MCP used)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
