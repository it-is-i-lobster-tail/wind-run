#!/usr/bin/env python3
"""Ties each FAQ answer to the code it explains, and says which answers to review after that code changes.

A bookkeeping tool for whoever changes the app. The FAQ in the app never mentions any of this.

docs/faq/faq-code.json lists, for every question in the FAQ, the code it explains and a fingerprint of that code
from when the answer was last checked. A reference is a file, `path`, or one declaration in it, `path#Name` or
`path#Outer.Inner` (a type, function, property or case, with its body). When the code changes, its fingerprint
no longer matches and the answer is "stale": read the answer in WindRun/Features/Settings/FAQ/, change it if the
app now works differently (and retake its screenshot if the screen changed), then stamp it.

    python3 scripts/faq/faq_code.py check              # stale, missing or broken entries; exits 1 if any
    python3 scripts/faq/faq_code.py stamp "Question?"  # after reviewing an answer, record its code as checked
    python3 scripts/faq/faq_code.py stamp --stale      # every stale entry, once all are reviewed
    python3 scripts/faq/faq_code.py stamp --all        # every entry (only after reviewing them all)
    python3 scripts/faq/faq_code.py refs "Question?"   # the code an answer explains
    python3 scripts/faq/faq_code.py which PATH         # the answers that explain a file
"""

from __future__ import annotations

import hashlib
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MANIFEST = ROOT / "docs" / "faq" / "faq-code.json"
FAQ_SOURCES = [
    ROOT / "WindRun" / "Features" / "Settings" / "FAQ" / "FAQ.swift",
    ROOT / "WindRun" / "Features" / "Settings" / "FAQ" / "FAQ+Controls.swift",
]
DECLARATION = r"(?:struct|class|enum|actor|extension|protocol|func|var|let|case|init|typealias|subscript)"


class RefError(Exception):
    pass


def faq_questions() -> list[str]:
    """Every question in the FAQ's source, in file order."""
    questions = []
    for path in FAQ_SOURCES:
        text = path.read_text(encoding="utf-8")
        for match in re.finditer(r'question:\s*"((?:[^"\\]|\\.)*)"', text):
            questions.append(match.group(1).replace('\\"', '"').replace("\\\\", "\\"))
    return questions


def skip_string(text: str, i: int) -> int:
    """The index after the string literal starting at text[i]."""
    if text.startswith('"""', i):
        end = text.find('"""', i + 3)
        return len(text) if end < 0 else end + 3
    i += 1
    depth = 0  # inside \( ... )
    while i < len(text):
        c = text[i]
        if c == "\\" and depth == 0:
            if text.startswith("\\(", i):
                depth = 1
                i += 2
                continue
            i += 2
            continue
        if depth:
            if c == "(":
                depth += 1
            elif c == ")":
                depth -= 1
            elif c == '"':
                i = skip_string(text, i)
                continue
        elif c == '"' or c == "\n":
            return i + 1
        i += 1
    return i


def block_end(text: str, start: int) -> int:
    """Where the declaration starting at `start` ends: its closing brace, or the end of its line when it has
    no body."""
    i, brackets, braces = start, 0, 0
    while i < len(text):
        c = text[i]
        if text.startswith("//", i):
            nl = text.find("\n", i)
            i = len(text) if nl < 0 else nl
            continue
        if text.startswith("/*", i):
            end = text.find("*/", i + 2)
            i = len(text) if end < 0 else end + 2
            continue
        if c == '"':
            i = skip_string(text, i)
            continue
        if c in "([":
            brackets += 1
        elif c in ")]":
            brackets -= 1
        elif c == "{":
            braces += 1
        elif c == "}":
            braces -= 1
            if braces == 0:
                return i + 1
            if braces < 0:
                return i
        elif c == "\n" and braces == 0 and brackets <= 0:
            # A declaration whose body opens on the next line, like a long `where` clause, carries on.
            rest = text[i + 1:].lstrip(" \t")
            if not rest.startswith(("{", "where", "->", ".", "&&", "||", "?", ":")):
                return i
        i += 1
    return len(text)


def declarations(text: str, name: str, start: int, end: int) -> list[tuple[int, int]]:
    """Every declaration named `name` between start and end, such as a type and its extensions."""
    pattern = re.compile(r"(?m)^[ \t]*(?:[@\w()]+[ \t]+)*" + DECLARATION + r"[ \t]+" + re.escape(name) + r"\b")
    return [(match.start(), min(block_end(text, match.start()), end)) for match in pattern.finditer(text, start, end)]


def resolve(ref: str) -> str:
    """The code a reference points at. `Outer.Inner` looks for Inner in every declaration of Outer, so a member
    in an extension is found too."""
    path, _, symbol = ref.partition("#")
    file = ROOT / path
    if not file.is_file():
        raise RefError(f"no file {path}")
    text = file.read_text(encoding="utf-8")
    if not symbol:
        return text
    scopes = [(0, len(text))]
    for name in symbol.split("."):
        scopes = [found for start, end in scopes for found in declarations(text, name, start, end)]
        if not scopes:
            raise RefError(f"no declaration named {symbol}")
    start, end = scopes[0]
    return text[start:end]


def fingerprint(ref: str) -> str:
    code = "\n".join(line.rstrip() for line in resolve(ref).strip().splitlines())
    return hashlib.sha256(code.encode("utf-8")).hexdigest()[:16]


def load() -> dict:
    return json.loads(MANIFEST.read_text(encoding="utf-8"))


def save(manifest: dict) -> None:
    MANIFEST.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def problems(manifest: dict) -> tuple[dict[str, list[str]], list[str]]:
    """Stale entries with the references that changed, and everything else wrong."""
    entries = manifest["entries"]
    questions = faq_questions()
    stale: dict[str, list[str]] = {}
    errors = []
    for question in questions:
        if question not in entries:
            errors.append(f"No code listed for “{question}”. Add it to {MANIFEST.relative_to(ROOT)}.")
    for question, entry in entries.items():
        if question not in questions:
            errors.append(f"“{question}” isn't in the FAQ any more. Rename or remove it in {MANIFEST.relative_to(ROOT)}.")
            continue
        if not entry["code"]:
            errors.append(f"“{question}” lists no code.")
        for ref, stamp in entry["code"].items():
            try:
                now = fingerprint(ref)
            except RefError as error:
                errors.append(f"“{question}”: {ref}: {error}. The code moved or was renamed: point the entry at it again.")
                continue
            if now != stamp:
                stale.setdefault(question, []).append(ref)
    return stale, errors


def check() -> int:
    manifest = load()
    stale, errors = problems(manifest)
    for error in errors:
        print(f"::error file={MANIFEST.relative_to(ROOT)}::{error}" if "--github" in sys.argv else f"error: {error}")
    for question, refs in stale.items():
        line = f"Stale FAQ answer: “{question}”. Its code changed: {', '.join(refs)}. Review the answer, then run: python3 scripts/faq/faq_code.py stamp \"{question}\""
        print(f"::error file=WindRun/Features/Settings/FAQ/FAQ.swift::{line}" if "--github" in sys.argv else line)
    total = len(manifest["entries"])
    if not stale and not errors:
        print(f"All {total} FAQ answers match their code.")
        return 0
    print(f"\n{len(stale)} of {total} answers are stale, {len(errors)} problems.")
    return 1


def stamp(args: list[str]) -> int:
    manifest = load()
    entries = manifest["entries"]
    if args == ["--all"]:
        chosen = list(entries)
    elif args == ["--stale"]:
        chosen = list(problems(manifest)[0])
    else:
        chosen = args
    for question in chosen:
        if question not in entries:
            print(f"error: no entry “{question}”")
            return 1
        for ref in entries[question]["code"]:
            entries[question]["code"][ref] = fingerprint(ref)
        print(f"Stamped “{question}”.")
    save(manifest)
    return 0


def main() -> int:
    command = sys.argv[1] if len(sys.argv) > 1 else "check"
    args = [a for a in sys.argv[2:] if a != "--github"]
    if command == "check":
        return check()
    if command == "stamp":
        return stamp(args)
    if command == "refs":
        for ref in load()["entries"][args[0]]["code"]:
            print(ref)
        return 0
    if command == "which":
        for question, entry in load()["entries"].items():
            if any(ref.split("#")[0] == args[0] for ref in entry["code"]):
                print(question)
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main())
