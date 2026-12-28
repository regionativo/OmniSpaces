import contextlib
import hashlib
import importlib.util
import io
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location("omnispaces_release", SOURCE / "Scripts/omnispaces_release.py")
release = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(release)

VERSION = "0.9.7-spaces.5"


class OmniSpacesReleaseTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.base = Path(temporary.name).resolve()
        self.root, self.tap = self.base / "fork", self.base / "tap"
        for repository in (self.root, self.tap):
            repository.mkdir()
            self.git(repository, "init", "-q", "--initial-branch=main")
            for key, value in {"user.name": "Test", "user.email": "test@example.com", "commit.gpgsign": "false"}.items():
                self.git(repository, "config", key, value)
            (repository / ".gitignore").write_text("dist/\n")
            self.git(repository, "add", ".")
            self.git(repository, "commit", "-q", "-m", "start")
        self.git(self.tap, "config", "receive.denyCurrentBranch", "updateInstead")
        self.git(self.root, "remote", "add", "origin", str(self.root))
        self.dist = self.root / "dist"
        self.dist.mkdir()
        for name, value in {"ROOT": self.root, "DIST": self.dist}.items():
            patcher = patch.object(release, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        self.github = []
        self.identities = '1) ABC "OmniSpaces"'
        real_run = release.run

        def fake_run(*command, **options):
            if command[0] == "gh":
                self.github.append(command[1:3])
                if command[1:3] == ("repo", "clone"):
                    self.git(self.base, "clone", "-q", str(self.tap), str(command[4]))
                    for key, value in {"user.name": "Test", "user.email": "test@example.com", "commit.gpgsign": "false"}.items():
                        self.git(command[4], "config", key, value)
                return ""
            if command[0] == "security":
                return self.identities
            return real_run(*command, **{"cwd": self.root, **options})

        patcher = patch.object(release, "run", side_effect=fake_run)
        patcher.start()
        self.addCleanup(patcher.stop)

    def git(self, cwd, *arguments):
        result = subprocess.run(["git", "-C", str(cwd), *arguments], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        return result.stdout.strip()

    def tag(self):
        self.git(self.root, "tag", "-a", f"v{VERSION}", "-m", "OmniSpaces 5")

    def built(self):
        archive = self.dist / f"OmniSpaces-{VERSION}.zip"
        archive.write_bytes(b"app")
        (self.dist / "omnispaces.rb").write_text(release.cask(VERSION, hashlib.sha256(b"app").hexdigest()))
        return archive

    def publish(self):
        with contextlib.redirect_stdout(io.StringIO()) as output:
            release.publish(self.root / "notes.md")
        return output.getvalue()

    def test_a_release_needs_a_clean_tagged_commit(self):
        with self.assertRaisesRegex(release.ReleaseError, "needs one tag"):
            release.tagged_version()
        self.tag()
        self.assertEqual(release.tagged_version(), VERSION)
        (self.root / "change").write_text("x")
        with self.assertRaisesRegex(release.ReleaseError, "uncommitted"):
            release.tagged_version()

    def test_building_stops_without_the_certificate(self):
        self.identities = '1) ABC "OmniSpaces Other"'
        with patch.object(release.subprocess, "run") as package, self.assertRaisesRegex(release.ReleaseError, "certificate"):
            release.build(trial=True)
        package.assert_not_called()

    def test_the_recipe_is_valid_and_keeps_clear_of_omniwm(self):
        recipe = release.cask(VERSION, "a" * 64)
        self.assertIn(f'version "{VERSION}"', recipe)
        self.assertIn("releases/download/v#{version}/OmniSpaces-#{version}.zip", recipe)
        self.assertIn('"{{appdir}}/OmniSpaces.app"', recipe)
        self.assertIn('target: "omnispacesctl"', recipe)
        checked = subprocess.run(["/usr/bin/ruby", "-c"], input=recipe, capture_output=True, text=True)
        self.assertEqual(checked.returncode, 0, checked.stderr)

    def test_publishing_puts_the_recipe_in_the_tap(self):
        self.tag()
        self.built()
        self.assertIn("brew install --cask regionativo/homebrew-tap/omnispaces", self.publish())
        self.assertEqual(self.github, [("repo", "clone"), ("release", "create")])
        self.assertEqual((self.tap / "Casks/omnispaces.rb").read_text(), (self.dist / "omnispaces.rb").read_text())

    def test_nothing_is_published_from_a_changed_or_unpushed_build(self):
        self.tag()
        with self.assertRaisesRegex(release.ReleaseError, "run build first"):
            self.publish()
        archive = self.built()
        archive.write_bytes(b"other")
        with self.assertRaisesRegex(release.ReleaseError, "do not match"):
            self.publish()
        self.built()
        empty = self.base / "empty.git"
        self.git(self.base, "init", "-q", "--bare", str(empty))
        self.git(self.root, "remote", "set-url", "origin", str(empty))
        with self.assertRaisesRegex(release.ReleaseError, "push the tag"):
            self.publish()
        self.assertEqual(self.github, [])

    def test_an_existing_certificate_is_never_replaced(self):
        with self.assertRaisesRegex(release.ReleaseError, "keep using it"):
            release.make_certificate(self.base / "backup.p12")


if __name__ == "__main__":
    unittest.main()
