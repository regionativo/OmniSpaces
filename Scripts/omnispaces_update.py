#!/usr/bin/env python3
"""Bring a new OmniWM release into OmniSpaces.

    Scripts/omnispaces_update.py           merge the newest OmniWM release on a branch and check it
    Scripts/omnispaces_update.py v0.9.8    the same, for one release
    Scripts/omnispaces_update.py finish    move native-spaces to the checked update and tag it
    Scripts/omnispaces_update.py tag       tag native-spaces as the next OmniSpaces version

The update happens in a worktree of its own. native-spaces only changes with `finish`, and nothing
is ever pushed. New texts that say OmniWM are renamed to OmniSpaces in a commit of their own, and the
ones it isn't sure about are listed. After fixing a clash or a failure, run the first command again: it carries on.
"""

import argparse
import os
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

import omnispaces_wording

MAIN = "native-spaces"
RELEASE = re.compile(r"v(\d+(?:\.\d+)+)")
# Files that are OmniSpaces' own, whatever OmniWM does to its version.
OURS = ["README.md"]
RENAMED = "Say OmniSpaces in OmniWM's new texts"


class Stop(Exception):
    pass


def git(cwd, *args, check=True):
    result = subprocess.run(["git", "-C", str(cwd), *args], capture_output=True, text=True)
    if check and result.returncode:
        raise Stop(f"git {' '.join(args)} failed:\n{result.stderr.strip() or result.stdout.strip()}")
    return result.stdout.strip()


def succeeds(cwd, *args):
    return subprocess.run(["git", "-C", str(cwd), *args], capture_output=True).returncode == 0


def main_checkout(cwd):
    return Path(git(cwd, "worktree", "list", "--porcelain").splitlines()[0].removeprefix("worktree "))


def version_key(tag):
    return tuple(int(part) for part in RELEASE.fullmatch(tag)[1].split("."))


def releases(root, *args):
    return sorted((t for t in git(root, "tag", *args).splitlines() if RELEASE.fullmatch(t)), key=version_key)


def current_release(root, ref=MAIN):
    found = releases(root, "--merged", ref)
    if not found:
        raise Stop(f"No OmniWM release found in {ref}.")
    return found[-1]


def update_worktrees(root):
    found, path = {}, None
    for line in git(root, "worktree", "list", "--porcelain").splitlines():
        if line.startswith("worktree "):
            path = Path(line.removeprefix("worktree "))
        elif line.startswith("branch refs/heads/omniwm-"):
            found[line.removeprefix("branch refs/heads/")] = path
    return found


def shared_files(root, old, new):
    base = git(root, "merge-base", old, new)
    changed = [set(git(root, "diff", "--name-only", base, ref).splitlines()) for ref in (old, new)]
    return sorted(changed[0] & changed[1] - set(OURS))


def listed(paths):
    return "\n".join(f"  {path}" for path in paths)


def fetch(root):
    if not succeeds(root, "remote", "get-url", "upstream"):
        raise Stop("There is no `upstream` remote. Add it:\n"
                   "  git remote add upstream https://github.com/OmniNull/OmniWM.git")
    git(root, "fetch", "--quiet", "--tags", "upstream")
    if succeeds(root, "remote", "get-url", "origin"):
        git(root, "fetch", "--quiet", "origin")
        remote = f"origin/{MAIN}"
        if succeeds(root, "rev-parse", "--verify", remote) and not succeeds(
            root, "merge-base", "--is-ancestor", remote, MAIN
        ):
            raise Stop(f"{MAIN} is behind GitHub. In {root}, run `git pull --ff-only` first.")


def begin(root, ref):
    """Start or find the update for `ref`. Returns its worktree, or None when there is nothing to do."""
    fetch(root)
    if ref is None:
        ref = releases(root)[-1]
    if not succeeds(root, "rev-parse", "--verify", f"{ref}^{{commit}}"):
        raise Stop(f"OmniWM has no {ref}.")
    if succeeds(root, "merge-base", "--is-ancestor", ref, MAIN):
        print(f"Nothing to do: {MAIN} already has OmniWM {ref}.")
        return None

    release = RELEASE.fullmatch(ref)
    branch = "omniwm-" + (release[1] if release else re.sub(r"[^A-Za-z0-9.]+", "-", ref))
    existing = update_worktrees(root).get(branch)
    if existing:
        print(f"Carrying on with {branch} in {existing}")
        return existing
    if succeeds(root, "rev-parse", "--verify", f"refs/heads/{branch}"):
        raise Stop(f"There is a {branch} branch without a worktree. Look at it, then remove it or rename it.")

    old = current_release(root)
    print(f"OmniWM {old} -> {ref}, on branch {branch}. Commits: {git(root, 'rev-list', '--count', f'{old}..{ref}')}")
    both = shared_files(root, MAIN, ref)
    if both:
        print(f"\nOmniWM and OmniSpaces both changed some of the same files ({len(both)}). A merge without a clash can still "
              f"be wrong, so look at them:\n{listed(both)}")
    worktree = root / ".claude/worktrees" / branch
    git(root, "worktree", "add", "--quiet", "-b", branch, str(worktree), MAIN)
    merged = subprocess.run(
        ["git", "-C", str(worktree), "merge", "--no-ff", "--no-commit", "-m", f"Merge OmniWM {ref}", ref],
        capture_output=True, text=True,
    )
    if not succeeds(worktree, "rev-parse", "--verify", "MERGE_HEAD"):
        raise Stop(f"The merge did not start:\n{merged.stderr.strip() or merged.stdout.strip()}")
    git(worktree, "checkout", MAIN, "--", *OURS)
    settled = omnispaces_wording.settle_clashes(worktree)
    if settled:
        print(f"\nClashes settled because only our wording differed ({len(settled)}):\n{listed(settled)}")
    return worktree


def settle_merge(worktree):
    """Commit the merge once every clash is resolved."""
    if succeeds(worktree, "rev-parse", "--verify", "MERGE_HEAD"):
        clashes = git(worktree, "diff", "--name-only", "--diff-filter=U").splitlines()
        if clashes:
            raise Stop(f"Files that clash in {worktree}: {len(clashes)}\n{listed(clashes)}\n\n"
                       "Fix them, `git add` them there, and run the same command again.")
        markers = [line for line in git(worktree, "diff", "--cached", "--check", check=False).splitlines()
                   if "conflict marker" in line]
        if markers:
            raise Stop(f"Conflict markers are still in:\n{listed(markers)}")
        if git(worktree, "diff", "--name-only"):
            raise Stop(f"{worktree} has changes that are not added. `git add` them and run this again.")
        # The checks below cover what the pre-commit hook does, over the whole project.
        git(worktree, "commit", "--quiet", "--no-verify", "--no-edit")
        print("\nMerged.")
    if git(worktree, "status", "--porcelain"):
        raise Stop(f"{worktree} has uncommitted changes. Commit them there and run this again.")


def rename_new_texts(worktree):
    """Rename OmniWM in the texts this release adds, once, and list what needs a look."""
    rename, look, workspaces = omnispaces_wording.new_texts(worktree, MAIN)

    def shown(texts):
        return "\n".join(f"  {text.path}:{text.line}\n    {text.literal[:300]}" for text in texts)

    if rename and RENAMED not in git(worktree, "log", "--format=%s", f"{MAIN}..HEAD").splitlines():
        changed = omnispaces_wording.rename_texts(worktree, rename)
        git(worktree, "add", "--", *changed)
        git(worktree, "commit", "--quiet", "--no-verify", "-m", RENAMED)
        print(f"\nRenamed OmniWM to OmniSpaces in new texts ({len(rename)}), in a commit of its own:\n{shown(rename)}")
    elif rename:
        look = rename + look
    if look:
        print(f"\nNew texts that still say OmniWM ({len(look)}). Rename them if people see them:\n{shown(look)}")
    if workspaces:
        print(f"\nNew texts that say workspace ({len(workspaces)}). We say Desktop:\n{shown(workspaces)}")


def swift_path():
    return Path(os.environ.get("SWIFTLY_HOME_DIR", Path.home() / ".swiftly")) / "bin/swift"


def passed_marker(worktree):
    return worktree / ".build/omnispaces-update-passed"


def run_checks(worktree):
    """Build, test and check the style. Returns the names of the checks that failed."""
    logs = worktree / ".build/omnispaces-update"
    logs.mkdir(parents=True, exist_ok=True)
    env = {**os.environ, "PATH": os.pathsep.join([
        str(worktree / ".cache/flake-tools/bin"), "/nix/var/nix/profiles/default/bin", str(swift_path().parent),
        os.environ["PATH"],
    ])}

    if subprocess.run([str(swift_path()), "--version"], cwd=worktree, env=env, capture_output=True).returncode:
        raise Stop(f"This release needs another Swift toolchain. Run `cd {worktree} && swiftly install`, "
                   "then run this again.")

    def start(name, command, extra=None):
        log = open(logs / f"{name}.log", "w")
        return name, time.monotonic(), subprocess.Popen(
            command, cwd=worktree, env={**env, **(extra or {})}, stdout=log, stderr=subprocess.STDOUT
        )

    def report(name, since, process):
        code = process.returncode
        print(f"  {'ok    ' if code == 0 else 'FAILED'} {name}, {time.monotonic() - since:.0f} s", flush=True)
        if code:
            tail = (logs / f"{name}.log").read_text(errors="replace").splitlines()[-4:]
            print("\n".join(f"         {line[:400]}" for line in tail))
            print(f"         log: {logs / name}.log")
        return code == 0

    def finish_all(running):
        failed = []
        while running:
            for check in [check for check in running if check[2].poll() is not None]:
                running.remove(check)
                if not report(*check):
                    failed.append(check[0])
            time.sleep(0.2)
        return failed

    print("\nChecking:", flush=True)
    if finish_all([start("setup", ["make", "setup"])]):
        return ["setup"]
    # The fish tests read the user's fish config, so give them an empty one.
    with tempfile.TemporaryDirectory() as config:
        return finish_all([
            start("tests", ["make", "test-shards"], {"XDG_CONFIG_HOME": config}),
            start("format", ["make", "format-check"]),
            start("lint", ["make", "lint"]),
        ])


def update(root, ref):
    worktree = begin(root, ref)
    if worktree is None:
        return 0
    settle_merge(worktree)
    rename_new_texts(worktree)
    failed = run_checks(worktree)
    if failed:
        raise Stop(f"Failed: {', '.join(failed)}. Fix it in {worktree}, commit there, and run this again.")
    passed_marker(worktree).write_text(git(worktree, "rev-parse", "HEAD"))

    print(f"\nReady to try. {MAIN} has not changed.\n"
          f"  1. Install it:  make -C {worktree} dev-install\n"
          "  2. Try it: switch, add and reorder Desktops, drag a window, go full screen.\n"
          "  3. Happy with it:  Scripts/omnispaces_update.py finish")
    old, new = current_release(root), current_release(root, git(worktree, "rev-parse", "HEAD"))
    if old != new and old.removeprefix("v") in (worktree / "README.md").read_text():
        print(f"\nREADME.md and its header image still say {old.removeprefix('v')}.")
    return 0


def tag_version(root):
    release = current_release(root)
    taken = git(root, "tag", "--list", f"{release}-spaces.*").splitlines()
    here = [t for t in git(root, "tag", "--points-at", MAIN).splitlines() if t in taken]
    if here:
        print(f"{MAIN} is already tagged {here[0]}.")
        return here[0]
    number = max((int(t.rsplit(".", 1)[1]) for t in taken), default=0) + 1
    tag = f"{release}-spaces.{number}"
    git(root, "tag", "-a", tag, "-m", f"OmniSpaces {number}, on OmniWM {release}", MAIN)
    print(f"Tagged {MAIN} as {tag}.")
    return tag


def finish(root):
    found = update_worktrees(root)
    if len(found) != 1:
        raise Stop("There is no update to finish." if not found else f"More than one update:\n{listed(found)}")
    (branch, worktree), = found.items()
    head = git(worktree, "rev-parse", "HEAD")
    marker = passed_marker(worktree)
    if git(worktree, "status", "--porcelain") or not marker.exists() or marker.read_text() != head:
        raise Stop(f"{branch} has not passed its checks as it is now. Run Scripts/omnispaces_update.py first.")
    if git(root, "branch", "--show-current") != MAIN or git(root, "status", "--porcelain"):
        raise Stop(f"{root} must be on {MAIN} with nothing uncommitted.")
    if not succeeds(root, "merge-base", "--is-ancestor", MAIN, head):
        raise Stop(f"{MAIN} has moved on since. In {worktree}, run `git merge {MAIN}`, then check it again.")
    git(root, "merge", "--quiet", "--ff-only", branch)
    print(f"{MAIN} is now at {head[:9]}.")
    tag = tag_version(root)
    git(root, "worktree", "remove", str(worktree))
    git(root, "branch", "--quiet", "-d", branch)
    print(f"Removed {branch} and its worktree.\n\nTo publish:  git push origin {MAIN} {tag}")
    return 0


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("what", nargs="?", help="a release such as v0.9.8, `finish` or `tag`")
    what = parser.parse_args(argv).what
    try:
        root = main_checkout(Path.cwd())
        if what == "finish":
            return finish(root)
        if what == "tag":
            tag = tag_version(root)
            print(f"To publish:  git push origin {MAIN} {tag}")
            return 0
        return update(root, what)
    except Stop as stop:
        sys.stdout.flush()
        print(f"\n{stop}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
