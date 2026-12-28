import contextlib
import importlib.util
import io
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(SOURCE / "Scripts"))
SPEC = importlib.util.spec_from_file_location("omnispaces_update", SOURCE / "Scripts/omnispaces_update.py")
omnispaces_update = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(omnispaces_update)


class OmniSpacesUpdateTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        base = Path(temporary.name).resolve()
        self.upstream, self.fork = base / "upstream", base / "fork"
        self.upstream.mkdir()
        self.git(self.upstream, "init", "-q", "--initial-branch=main")
        self.identify(self.upstream)
        self.write(self.upstream, {"README.md": "OmniWM\n", "app.txt": "one\ntwo\nthree\nfour\nfive\n", ".gitignore": ".claude/\n.build/\n"})
        self.git(self.upstream, "tag", "v0.9.7")
        self.git(base, "clone", "-q", "-o", "upstream", str(self.upstream), str(self.fork))
        self.identify(self.fork)
        self.git(self.fork, "switch", "-q", "-c", "native-spaces")
        self.write(self.fork, {"README.md": "OmniSpaces, on OmniWM 0.9.7\n", "app.txt": "ONE\ntwo\nthree\nfour\nfive\n"})
        self.checks = patch.object(omnispaces_update, "run_checks", side_effect=self.fake_checks).start()
        self.addCleanup(patch.stopall)
        self.failures = []
        self.worktree = self.fork / ".claude/worktrees/omniwm-0.10.0"

    def git(self, cwd, *args):
        result = subprocess.run(["git", "-C", str(cwd), *args], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def identify(self, repo):
        for key, value in {"user.name": "Test", "user.email": "test@example.com", "commit.gpgsign": "false"}.items():
            self.git(repo, "config", key, value)

    def write(self, repo, files):
        for name, text in files.items():
            (repo / name).parent.mkdir(parents=True, exist_ok=True)
            (repo / name).write_text(text)
        self.git(repo, "add", *files)
        self.git(repo, "commit", "-q", "-m", "change")

    def release(self, tag, files):
        self.write(self.upstream, files)
        self.git(self.upstream, "tag", tag)

    def fake_checks(self, worktree):
        (worktree / ".build").mkdir(exist_ok=True)
        return self.failures

    def run_script(self, *args):
        here = os.getcwd()
        out = io.StringIO()
        os.chdir(self.fork)
        try:
            with contextlib.redirect_stdout(out), contextlib.redirect_stderr(out):
                code = omnispaces_update.main(list(args))
        finally:
            os.chdir(here)
        return code, out.getvalue()

    def test_nothing_to_do_without_a_new_release(self):
        self.write(self.upstream, {"app.txt": "unreleased\n"})
        self.git(self.upstream, "tag", "canary-20270101-1")

        code, out = self.run_script()

        self.assertEqual(code, 0)
        self.assertIn("already has OmniWM v0.9.7", out)
        self.checks.assert_not_called()

    def test_merges_the_newest_release_on_a_branch_and_leaves_native_spaces_alone(self):
        self.release("v0.9.8", {"new.txt": "8\n"})
        self.release("v0.10.0", {"README.md": "OmniWM, rewritten\n", "app.txt": "one\ntwo\nthree\nfour\nFIVE\n"})
        before = self.git(self.fork, "rev-parse", "native-spaces")

        code, out = self.run_script()

        self.assertEqual(code, 0, out)
        self.assertEqual((self.worktree / "app.txt").read_text(), "ONE\ntwo\nthree\nfour\nFIVE\n")
        self.assertEqual((self.worktree / "README.md").read_text(), "OmniSpaces, on OmniWM 0.9.7\n")
        self.assertEqual(self.git(self.fork, "rev-parse", "native-spaces"), before)
        self.assertIn("changed some of the same files (1)", out)
        self.assertIn("still say 0.9.7", out)

    def test_a_clash_stops_it_and_the_same_command_carries_on(self):
        self.release("v0.10.0", {"app.txt": "uno\ntwo\nthree\nfour\nfive\n", "README.md": "Other\n"})

        code, out = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn("Files that clash", out)
        self.assertIn("app.txt", out)
        self.checks.assert_not_called()

        self.git(self.worktree, "add", "app.txt")
        code, out = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn("Conflict markers", out)

        (self.worktree / "app.txt").write_text("BOTH\ntwo\nthree\nfour\nfive\n")
        self.git(self.worktree, "add", "app.txt")
        code, out = self.run_script()
        self.assertEqual(code, 0, out)
        self.assertEqual(len(self.git(self.worktree, "log", "-1", "--format=%P").split()), 2)

    def test_finish_moves_tags_and_cleans_up(self):
        self.release("v0.10.0", {"new.txt": "10\n"})
        self.run_script()
        head = self.git(self.worktree, "rev-parse", "HEAD")

        code, out = self.run_script("finish")

        self.assertEqual(code, 0, out)
        self.assertEqual(self.git(self.fork, "rev-parse", "native-spaces"), head)
        self.assertEqual(self.git(self.fork, "tag", "--points-at", "native-spaces"), "v0.10.0-spaces.1")
        self.assertFalse(self.worktree.exists())
        self.assertEqual(self.git(self.fork, "branch", "--list", "omniwm-*"), "")
        self.assertIn("already has OmniWM v0.10.0", self.run_script()[1])

    def test_finish_refuses_an_update_that_failed_or_changed_since(self):
        self.release("v0.10.0", {"new.txt": "10\n"})
        self.failures = ["tests"]
        code, out = self.run_script()
        self.assertEqual(code, 1)
        self.assertIn("Failed: tests", out)
        self.assertEqual(self.run_script("finish")[0], 1)

        self.failures = []
        self.assertEqual(self.run_script()[0], 0)
        self.write(self.worktree, {"late.txt": "x\n"})
        code, out = self.run_script("finish")
        self.assertEqual(code, 1)
        self.assertIn("has not passed its checks", out)

    def test_finish_refuses_when_native_spaces_moved_on(self):
        self.release("v0.10.0", {"new.txt": "10\n"})
        self.run_script()
        self.write(self.fork, {"fix.txt": "x\n"})

        code, out = self.run_script("finish")

        self.assertEqual(code, 1)
        self.assertIn("has moved on", out)

    def test_tags_count_up_for_each_change_on_the_same_release(self):
        self.assertIn("v0.9.7-spaces.1", self.run_script("tag")[1])
        self.assertIn("already tagged", self.run_script("tag")[1])
        self.write(self.fork, {"fix.txt": "x\n"})
        self.assertIn("v0.9.7-spaces.2", self.run_script("tag")[1])
        self.assertIn("already has OmniWM v0.9.7", self.run_script()[1])

    def test_stops_when_native_spaces_is_behind_github(self):
        origin = self.fork.parent / "origin"
        self.git(self.fork.parent, "clone", "-q", "--bare", str(self.fork), str(origin))
        self.git(self.fork, "remote", "add", "origin", str(origin))
        self.write(self.fork, {"fix.txt": "x\n"})
        self.git(self.fork, "push", "-q", "origin", "native-spaces")
        self.git(self.fork, "reset", "-q", "--hard", "HEAD~1")

        code, out = self.run_script()

        self.assertEqual(code, 1)
        self.assertIn("behind GitHub", out)

    def test_new_texts_are_renamed_and_doubtful_ones_listed(self):
        view, test = "Sources/OmniWM/UI/View.swift", "Tests/OmniWMTests/ViewTests.swift"
        self.write(self.fork, {"Sources/OmniWM/UI/Kept.swift": 'Text("Needs a newer OmniWM than this")\n'})
        self.release("v0.10.0", {
            view: "\n".join([
                "// \"OmniWM in a comment\"",
                'Text("Quit OmniWM. \\(names.joined(separator: ", ")) use OmniWM’s palette")',
                'let queue = DispatchQueue(label: "com.barut.OmniWM.view")',
                'let title = "OmniWM"',
                'Text("Needs OmniWM \\(minimum) or later")',
                'Text("Close this workspace")',
            ]) + "\n",
            "Sources/OmniWM/UI/Kept.swift": 'Text("Needs a newer OmniWM than this")\n',
            test: 'XCTAssertEqual(text, "Quit OmniWM.")\nlet other = "OmniWM elsewhere entirely"\n',
        })

        code, out = self.run_script()

        self.assertEqual(code, 0, out)
        lines = (self.worktree / view).read_text().splitlines()
        self.assertEqual(lines[0], '// "OmniWM in a comment"')
        self.assertEqual(lines[1], 'Text("Quit OmniSpaces. \\(names.joined(separator: ", ")) use OmniSpaces’ palette")')
        self.assertIn("com.barut.OmniWM.view", lines[2])
        self.assertEqual(lines[3:5], ['let title = "OmniWM"', 'Text("Needs OmniWM \\(minimum) or later")'])
        self.assertIn('"Quit OmniSpaces."', (self.worktree / test).read_text())
        self.assertIn('"OmniWM elsewhere entirely"', (self.worktree / test).read_text())
        self.assertIn("still say OmniWM (2)", out)
        self.assertIn("say workspace (1)", out)
        self.assertNotIn("newer OmniWM than this", out)
        self.assertEqual(self.git(self.worktree, "log", "-1", "--format=%s"), omnispaces_update.RENAMED)

        (self.worktree / view).write_text('Text("Quit OmniWM now")\n')
        self.git(self.worktree, "commit", "-qam", "Keep one on purpose")
        code, out = self.run_script()
        self.assertEqual(code, 0, out)
        self.assertIn("still say OmniWM (1)", out)
        self.assertIn("Quit OmniWM now", (self.worktree / view).read_text())

    def wording_clash(self, theirs):
        view = "Sources/OmniWM/UI/View.swift"
        original = 'Text("OmniWM moves this workspace")\nlet size = 1\n'
        self.release("v0.9.8", {view: original})
        self.git(self.fork, "fetch", "-q", "--tags", "upstream")
        self.git(self.fork, "merge", "-q", "v0.9.8")
        self.write(self.fork, {view: original.replace("OmniWM", "OmniSpaces").replace("workspace", "Desktop")})
        self.release("v0.10.0", {view: theirs})
        code, out = self.run_script()
        return code, out, (self.worktree / view).read_text()

    def test_a_clash_over_our_wording_settles_itself(self):
        code, out, text = self.wording_clash('Text("OmniWM moves this workspace")\nlet size = 2\n')

        self.assertEqual(code, 0, out)
        self.assertIn("only our wording differed (1)", out)
        self.assertEqual(text, 'Text("OmniSpaces moves this Desktop")\nlet size = 2\n')

    def test_a_clash_over_a_text_omniwm_removed_settles_as_theirs(self):
        code, out, text = self.wording_clash("let size = 2\n")

        self.assertEqual(code, 0, out)
        self.assertEqual(text, "let size = 2\n")


if __name__ == "__main__":
    unittest.main()
