"""Keeps the names OmniSpaces shows, OmniSpaces and Desktop, through a merge of OmniWM.

Used by omnispaces_update.py. A text counts as new when native-spaces does not have it, so what still
says OmniWM there on purpose needs no list here.
"""

import re
import subprocess
import tempfile
from collections import namedtuple
from pathlib import Path

SOURCES = ["Sources/OmniWM/*.swift", "Sources/OmniWM/ShellDefault/*.luau"]
TESTS = "Tests/OmniWMTests"

# A string literal, with whatever is interpolated into it.
LITERAL = re.compile(r'"(?:[^"\\\n]|\\\((?:[^()\n]|\((?:[^()\n]|\([^()\n]*\))*\))*\)|\\[^(\n])*"')
# The app's name as a word: not OmniWMSettings, com.barut.OmniWM, OmniWM.app or OmniWM-Thread.
NAME = re.compile(r"(?<![\w./-])OmniWM(?![\w/]|\.\w|-[A-Z\d\\])")
WORKSPACE = re.compile(r"\b[Ww]orkspaces?\b")
# Texts about OmniWM itself: its versions, its community and its copies.
ABOUT_OMNIWM = re.compile(r"(?:needs|this|at|version of|another|copy of) OmniWM\b|OmniWM \\\(|OmniWM Update", re.I)
# Reports, identifiers and the updater, which the fork hides.
INTERNAL_FILES = re.compile(r"/Diagnostics/(?!DiagnosticsIssue)|/(?:App)?(?:Self)?Updat|/GitHubRelease|/LaunchConflict|/AppThemeBuiltIns|/AppThemeChange\.")
INTERNAL_LINES = re.compile(r"HTTPHeaderField|userAgent|\blabel:|\.name = |Notification\.Name|\bLog\.|\blog\.|[lL]ogger|fatalError|precondition|assert")
# Where a new "workspace" is probably on screen. Elsewhere it is mostly logs and script errors.
SHOWN = re.compile(r"/UI/|/Core/Input/|/Core/WindowSwitcher/|/ShellDefault/")

Text = namedtuple("Text", "path line literal")


def git(cwd, *args):
    result = subprocess.run(["git", "-C", str(cwd), *args], capture_output=True, text=True)
    if result.returncode not in (0, 1):
        raise RuntimeError(f"git {' '.join(args)} failed:\n{result.stderr}")
    return result.stdout


def is_comment(line):
    return line.lstrip().startswith(("//", "--"))


def is_prose(literal):
    """Whether someone reads this, going by the text alone. `"OmniWM"` could be a title or an id."""
    fixed = re.sub(r"\\\(.*\)", "", literal[1:-1])
    return " " in fixed.strip() and not re.search(r"\w=|https?:|==", fixed)


def renamed(literal):
    literal = NAME.sub("OmniSpaces", literal)
    return re.sub(r"\bOmniSpaces([’'])s\b", r"OmniSpaces\1", literal)


def known_literals(worktree, main):
    lines = git(worktree, "grep", "-h", "-E", "OmniWM|[Ww]orkspace", main, "--", *SOURCES).splitlines()
    return {literal for line in lines if not is_comment(line) for literal in LITERAL.findall(line)}, set(lines)


def new_texts(worktree, main):
    """New texts with OmniWM's name to rename and to look at, and new ones that say workspace."""
    known, known_lines = known_literals(worktree, main)
    rename, look, workspaces = [], [], []
    for path in git(worktree, "ls-files", "--", *SOURCES).splitlines():
        multiline = False
        for number, line in enumerate((worktree / path).read_text().splitlines(), 1):
            inside, multiline = multiline, multiline ^ (line.count('"""') % 2 == 1)
            if is_comment(line):
                continue
            if inside:
                # Generated files, scripts and long messages: too mixed to rename unseen.
                if NAME.search(line) and line not in known_lines:
                    look.append(Text(path, number, line.strip()))
                continue
            for literal in LITERAL.findall(line):
                if literal in known:
                    continue
                if NAME.search(literal):
                    ours = (is_prose(literal) and not ABOUT_OMNIWM.search(literal)
                            and not INTERNAL_FILES.search(path) and not INTERNAL_LINES.search(line))
                    (rename if ours else look).append(Text(path, number, literal))
                if WORKSPACE.search(literal) and is_prose(literal) and SHOWN.search(path):
                    workspaces.append(Text(path, number, literal))
    return rename, look, workspaces


def rename_texts(worktree, texts):
    """Rename these texts, and the tests that quote them. Returns the files that changed."""
    lines = {}
    for text in texts:
        lines.setdefault(text.path, {}).setdefault(text.line, set()).add(text.literal)
    changed = []
    for path, found in lines.items():
        file = worktree / path
        content = file.read_text().splitlines(keepends=True)
        for number, literals in found.items():
            content[number - 1] = LITERAL.sub(
                lambda match: renamed(match[0]) if match[0] in literals else match[0], content[number - 1]
            )
        file.write_text("".join(content))
        changed.append(path)

    whole = {text.literal[1:-1] for text in texts}

    def quoted(match):
        inner = match[0][1:-1]
        quotes = NAME.search(inner) and is_prose(match[0]) and any(inner in text or text in inner for text in whole)
        return renamed(match[0]) if quotes else match[0]

    for path in git(worktree, "grep", "-l", "OmniWM", "--", f"{TESTS}/*.swift").splitlines():
        file = worktree / path
        before = file.read_text()
        after = LITERAL.sub(quoted, before)
        if after != before:
            file.write_text(after)
            changed.append(path)
    return changed


def same_text(literal):
    """The literal without the names, so OmniWM's wording and ours compare equal."""
    text = re.sub(r"omni(?:wm|spaces)(?:[’']s?)?", "<app>", literal.lower())
    return re.sub(r"workspace|desktop", "<desktop>", text)


def reword_like(text, base, ours):
    """Put our wording into a version of the file from OmniWM, going by what we did to `base`."""
    base_literals, our_literals = set(LITERAL.findall(base)), set(LITERAL.findall(ours))
    wording = {}
    for literal in our_literals - base_literals:
        wording.setdefault(same_text(literal), set()).add(literal)
    replace = {}
    for literal in base_literals - our_literals:
        candidates = wording.get(same_text(literal), set())
        if len(candidates) == 1:
            replace[literal] = next(iter(candidates))
    return LITERAL.sub(lambda match: replace.get(match[0], match[0]), text)


def settle_clashes(worktree):
    """Merge clashing files again as if OmniWM had our wording. Returns the files that then merged."""
    settled = []
    for path in git(worktree, "diff", "--name-only", "--diff-filter=U").splitlines():
        versions = []
        for stage in (1, 2, 3):
            shown = subprocess.run(["git", "-C", str(worktree), "show", f":{stage}:{path}"], capture_output=True)
            try:
                versions.append(shown.stdout.decode() if shown.returncode == 0 else None)
            except UnicodeDecodeError:
                versions.append(None)
        if None in versions:
            continue
        base, ours, theirs = versions
        with tempfile.TemporaryDirectory() as directory:
            files = [Path(directory) / name for name in ("ours", "base", "theirs")]
            for file, text in zip(files, (ours, reword_like(base, base, ours), reword_like(theirs, base, ours))):
                file.write_bytes(text.encode())
            merged = subprocess.run(["git", "merge-file", "-p", *map(str, files)], capture_output=True)
        if merged.returncode == 0:
            (worktree / path).write_bytes(merged.stdout)
            git(worktree, "add", "--", path)
            settled.append(path)
    return settled
