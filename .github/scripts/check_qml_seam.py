#!/usr/bin/env python3
"""Check the QML desktop-port seam.

The shell's QML must ask the desktop port rather than name a compositor or
shell out to compositor tools. Existing coupling is recorded in
`.github/ci-baselines/qml-seam.txt`; a budget may only shrink.
"""

from __future__ import annotations

import argparse
import re
import sys
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHELL_DIR = ROOT / "shell"
BASELINE = ROOT / ".github" / "ci-baselines" / "qml-seam.txt"

RULES: dict[str, re.Pattern[str]] = {
    "compositor-singleton": re.compile(r"\b(?:Kwin|Hypr)\.[A-Za-z_]\w*"),
    "desktop-ipc": re.compile(r"\b(?:qdbus6|kreadconfig6|kwriteconfig6)\b"),
    "hyprland-import": re.compile(r"^\s*import\s+Quickshell\.Hyprland\b", re.MULTILINE),
    "compositor-env": re.compile(r"\b(?:HYPRLAND_INSTANCE_SIGNATURE|XDG_CURRENT_DESKTOP)\b"),
}

BLOCK_COMMENT_RE = re.compile(r"/\*.*?\*/", re.DOTALL)
LINE_COMMENT_RE = re.compile(r"//[^\n]*")

REASONS = {
    "compositor-singleton": "retire: pre-existing compositor singleton use; shrink as clusters move behind the port",
    "desktop-ipc": "retire: pre-existing compositor IPC in QML; move behind the port adapter",
    "hyprland-import": "retire: pre-existing Hyprland import; drop with the KDE port",
    "compositor-env": "retire: pre-existing compositor environment branch; replace with a port capability",
}


@dataclass(frozen=True)
class Entry:
    rule: str
    path: str
    count: int
    disposition: str
    reason: str


def strip_comments(text: str) -> str:
    """Blank out comments while preserving newlines and line numbers."""

    def blank(match: re.Match[str]) -> str:
        return re.sub(r"[^\n]", " ", match.group(0))

    return LINE_COMMENT_RE.sub("", BLOCK_COMMENT_RE.sub(blank, text))


def scan_text(text: str) -> dict[str, list[int]]:
    code = strip_comments(text)
    found: dict[str, list[int]] = {}
    for rule, pattern in RULES.items():
        lines = [code.count("\n", 0, match.start()) + 1 for match in pattern.finditer(code)]
        if lines:
            found[rule] = lines
    return found


def scan_shell(shell_dir: Path) -> dict[tuple[str, str], list[int]]:
    base = ROOT if shell_dir.resolve() == SHELL_DIR.resolve() else shell_dir.parent
    found: dict[tuple[str, str], list[int]] = {}
    for path in sorted(shell_dir.rglob("*.qml")):
        rel = path.relative_to(base).as_posix()
        for rule, lines in scan_text(path.read_text(encoding="utf-8", errors="replace")).items():
            found[(rule, rel)] = lines
    return found


def display_path(path: Path) -> str:
    try:
        return path.relative_to(ROOT).as_posix()
    except ValueError:
        return path.as_posix()


def load_baseline(path: Path) -> dict[tuple[str, str], Entry]:
    entries: dict[tuple[str, str], Entry] = {}
    if not path.exists():
        return entries
    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        parts = [part.strip() for part in line.split("|")]
        if len(parts) != 5:
            raise SystemExit(f"{path}: malformed baseline line: {raw!r}")
        rule, rel, count_text, disposition, reason = parts
        try:
            count = int(count_text)
        except ValueError:
            if disposition != "adapter":
                raise SystemExit(f"{path}: bad count for {rel}: {count_text!r}") from None
            count = 0
        entries[(rule, rel)] = Entry(rule, rel, count, disposition, reason)
    return entries


def format_baseline(entries: dict[tuple[str, str], Entry]) -> str:
    lines = [
        "# QML seam baseline",
        "# rule | file | count | disposition | reason",
        "# disposition: retire (budget may only shrink) or adapter (exempt)",
    ]
    for key in sorted(entries):
        entry = entries[key]
        count = "*" if entry.disposition == "adapter" else str(entry.count)
        lines.append(f"{entry.rule} | {entry.path} | {count} | {entry.disposition} | {entry.reason}")
    return "\n".join(lines) + "\n"


def check(shell_dir: Path, baseline_path: Path) -> list[str]:
    actual = scan_shell(shell_dir)
    entries = load_baseline(baseline_path)
    failures: list[str] = []
    for (rule, rel), lines in sorted(actual.items()):
        entry = entries.get((rule, rel))
        if entry is None:
            failures.append(
                f"{rel}:{lines[0]}: [{rule}] undeclared compositor use ({len(lines)}). "
                "Ask the desktop port, or declare the file in "
                f"{display_path(baseline_path)} with a reason."
            )
            continue
        if entry.disposition == "adapter":
            continue
        if len(lines) > entry.count:
            failures.append(
                f"{rel}:{lines[0]}: [{rule}] usage grew from {entry.count} to {len(lines)}. "
                "Use the desktop port or shrink the retired surface."
            )
    return failures


def update(shell_dir: Path, baseline_path: Path) -> dict[tuple[str, str], Entry]:
    actual = scan_shell(shell_dir)
    entries = load_baseline(baseline_path)
    updated: dict[tuple[str, str], Entry] = {}
    for (rule, rel), lines in sorted(actual.items()):
        old = entries.get((rule, rel))
        if old is not None and old.disposition == "adapter":
            updated[(rule, rel)] = old
            continue
        updated[(rule, rel)] = Entry(
            rule,
            rel,
            len(lines),
            "retire",
            old.reason if old is not None else REASONS[rule],
        )
    baseline_path.parent.mkdir(parents=True, exist_ok=True)
    baseline_path.write_text(format_baseline(updated), encoding="utf-8")
    return updated


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--shell-root", type=Path, default=SHELL_DIR)
    parser.add_argument("--baseline", type=Path, default=BASELINE)
    parser.add_argument("--update", action="store_true", help="rewrite the baseline from the current tree")
    args = parser.parse_args(argv)

    if args.update:
        update(args.shell_root, args.baseline)
        print(f"Updated {args.baseline}")
        return 0

    failures = check(args.shell_root, args.baseline)
    if failures:
        print("QML seam violations:", file=sys.stderr)
        for failure in failures:
            print(f"  {failure}", file=sys.stderr)
        return 1

    actual = scan_shell(args.shell_root)
    total = sum(len(lines) for lines in actual.values())
    print(f"QML seam baseline OK ({total} retired sites)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
