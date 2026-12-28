#!/usr/bin/env python3
# OmniSpaces: builds and publishes a version people can download.
#
#   certificate BACKUP.p12   make the signing certificate, once
#   build                    dist/OmniSpaces-VERSION.zip and dist/omnispaces.rb, from the tagged commit
#   publish --notes FILE     put that build on GitHub Releases, then in the Homebrew tap
#
# The app is signed with our own certificate and not notarized by Apple. macOS ties permissions such
# as Accessibility to the certificate, so every version must be signed with the same one: if it is
# lost, everyone has to grant them again. Nothing leaves this Mac before `publish`.

import argparse
import getpass
import hashlib
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DIST = ROOT / "dist"
APP_NAME = "OmniSpaces"
BUNDLE_ID = "com.regionativo.omnispaces"
IDENTITY = os.environ.get("OMNISPACES_SIGNING_IDENTITY", "OmniSpaces")
REPOSITORY = "regionativo/OmniSpaces"
TAP = "regionativo/homebrew-tap"
TAG = re.compile(r"v(\d+\.\d+\.\d+-spaces\.\d+)")
CERTIFICATE_DAYS = 7300

CASK = '''cask "omnispaces" do
  version "{version}"
  sha256 "{sha256}"

  url "https://github.com/{repository}/releases/download/v#{{version}}/{app}-#{{version}}.zip"
  name "{app}"
  desc "Tiling window manager where every native Desktop is a workspace"
  homepage "https://github.com/{repository}"

  depends_on arch: :arm64
  depends_on macos: :golden_gate

  app "{app}.app"
  # Under a name of its own: OmniWM installs an omniwmctl too.
  binary "#{{appdir}}/{app}.app/Contents/MacOS/omniwmctl", target: "omnispacesctl"

  # The app is not notarized by Apple, so macOS would refuse to open it with this mark on.
  postflight_steps do
    run "/usr/bin/xattr", args: ["-dr", "com.apple.quarantine", "{{{{appdir}}}}/{app}.app"], must_succeed: false
  end

  uninstall quit: "{bundle_id}"

  zap trash: [
    "~/.config/omnispaces",
    "~/.local/state/omnispaces",
    "~/Library/Caches/{bundle_id}",
    "~/Library/Preferences/{bundle_id}.plist",
  ]

  caveats <<~EOS
    {app} is signed by its developer but not notarized by Apple. This cask removes
    the quarantine mark, so macOS opens it without a warning.
  EOS
end
'''


class ReleaseError(Exception):
    pass


def run(*command, **options):
    options.setdefault("cwd", ROOT)
    result = subprocess.run([str(part) for part in command], text=True, capture_output=True, **options)
    if result.returncode:
        raise ReleaseError(f"{command[0]} {command[1]} failed:\n{(result.stderr or result.stdout).strip()}")
    return result.stdout.strip()


def cask(version, sha256):
    return CASK.format(version=version, sha256=sha256, repository=REPOSITORY, app=APP_NAME, bundle_id=BUNDLE_ID)


def archive_path(version):
    return DIST / f"{APP_NAME}-{version}.zip"


def tagged_version():
    if run("git", "status", "--porcelain"):
        raise ReleaseError("there are uncommitted changes; a release is built from a commit")
    versions = [match[1] for tag in run("git", "tag", "--points-at", "HEAD").split() if (match := TAG.fullmatch(tag))]
    if len(versions) != 1:
        raise ReleaseError("this commit needs one tag such as v0.9.7-spaces.5")
    return versions[0]


def require_identity():
    if f'"{IDENTITY}"' not in run("security", "find-identity", "-v", "-p", "codesigning"):
        raise ReleaseError(f'no valid signing certificate named "{IDENTITY}"; make it once with the certificate command')


def verify_signature(app):
    run("codesign", "--verify", "--deep", "--strict", app)
    details = subprocess.run(["codesign", "-dvv", str(app)], text=True, capture_output=True).stderr.splitlines()
    for line in (f"Identifier={BUNDLE_ID}", f"Authority={IDENTITY}"):
        if line not in details:
            raise ReleaseError(f"the built app is not signed as expected: no {line}")


def build(trial):
    version = "0.0.0-spaces.0" if trial else tagged_version()
    require_identity()
    environment = {
        **os.environ,
        "OMNIWM_APP_NAME": APP_NAME,
        "OMNIWM_BUNDLE_ID": BUNDLE_ID,
        "OMNIWM_SIGNING_IDENTITY": IDENTITY,
        "PATH": f"{Path.home()}/.swiftly/bin:{os.environ['PATH']}",
    }
    subprocess.run([ROOT / "Scripts/package-app.sh", "release", "dev"], cwd=ROOT, env=environment, check=True)
    app, archive = DIST / f"{APP_NAME}.app", archive_path(version)
    verify_signature(app)
    archive.unlink(missing_ok=True)
    run("ditto", "-c", "-k", "--keepParent", app, archive)
    sha256 = hashlib.sha256(archive.read_bytes()).hexdigest()
    (DIST / "omnispaces.rb").write_text(cask(version, sha256))
    print(f"{archive}\n{DIST / 'omnispaces.rb'}\nNothing has been published.")


def publish(notes):
    version = tagged_version()
    tag, archive = f"v{version}", archive_path(version)
    if not archive.is_file():
        raise ReleaseError(f"{archive.name} is missing; run build first")
    recipe = cask(version, hashlib.sha256(archive.read_bytes()).hexdigest())
    if (DIST / "omnispaces.rb").read_text() != recipe:
        raise ReleaseError("the build and its Homebrew recipe do not match; run build again")
    remote = run("git", "ls-remote", "origin", f"refs/tags/{tag}^{{}}").split()
    if not remote or remote[0] != run("git", "rev-parse", "HEAD"):
        raise ReleaseError(f"{tag} on GitHub is not this commit; push the tag first")
    with tempfile.TemporaryDirectory() as temporary:
        tap = Path(temporary) / "tap"
        # Before the release goes up, so a missing tap leaves nothing half done.
        run("gh", "repo", "clone", TAP, tap)
        run("gh", "release", "create", tag, archive, "--repo", REPOSITORY, "--verify-tag",
            "--title", f"{APP_NAME} {version}", "--notes-file", notes.resolve())
        (tap / "Casks").mkdir(exist_ok=True)
        (tap / "Casks/omnispaces.rb").write_text(recipe)
        run("git", "add", "Casks/omnispaces.rb", cwd=tap)
        run("git", "commit", "-m", f"omnispaces {version}", cwd=tap)
        run("git", "push", "origin", "HEAD", cwd=tap)
    print(f"Published {version}. Install: brew install --cask {TAP.replace('homebrew-', '')}/omnispaces")


def make_certificate(backup):
    if f'"{IDENTITY}"' in run("security", "find-identity", "-p", "codesigning"):
        raise ReleaseError(f'a certificate named "{IDENTITY}" exists already; keep using it')
    if backup.exists():
        raise ReleaseError(f"{backup} exists already")
    password = getpass.getpass("Password for the backup file: ")
    if len(password) < 8 or password != getpass.getpass("Again: "):
        raise ReleaseError("the passwords must match and have at least 8 characters")
    with tempfile.TemporaryDirectory() as temporary:
        key, certificate, config = (Path(temporary) / name for name in ("key.pem", "certificate.pem", "config"))
        config.write_text(
            f"[req]\ndistinguished_name=name\nx509_extensions=usage\nprompt=no\n[name]\nCN={IDENTITY}\n"
            "[usage]\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\n"
            "extendedKeyUsage=critical,codeSigning\n"
        )
        # macOS's own openssl: `security` cannot read the files newer ones write.
        openssl = "/usr/bin/openssl"
        run(openssl, "req", "-x509", "-newkey", "rsa:2048", "-nodes", "-sha256", "-days", CERTIFICATE_DAYS,
            "-config", config, "-keyout", key, "-out", certificate)
        secret = {**os.environ, "OMNISPACES_P12_PASSWORD": password}
        os.umask(0o077)
        run(openssl, "pkcs12", "-export", "-inkey", key, "-in", certificate, "-name", IDENTITY,
            "-out", backup, "-passout", "env:OMNISPACES_P12_PASSWORD", env=secret)
        keychain = run("security", "login-keychain").strip().strip('"')
        run("security", "import", key, "-k", keychain, "-T", "/usr/bin/codesign")
        run("security", "import", certificate, "-k", keychain)
        print("macOS now asks for your password, to trust the certificate for signing code.")
        run("security", "add-trusted-cert", "-r", "trustRoot", "-p", "codeSign", "-k", keychain, certificate)
    require_identity()
    print(f'Made "{IDENTITY}". Keep {backup} and its password somewhere safe, outside any repository.')


def main():
    parser = argparse.ArgumentParser(description="Build and publish a version of OmniSpaces.")
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("certificate", help="make the signing certificate, once").add_argument("backup", type=Path)
    building = commands.add_parser("build", help="build the download and its Homebrew recipe")
    building.add_argument("--trial", action="store_true", help="from any commit, as version 0.0.0-spaces.0")
    commands.add_parser("publish", help="publish the build").add_argument("--notes", type=Path, required=True)
    arguments = parser.parse_args()
    try:
        if arguments.command == "certificate":
            make_certificate(arguments.backup.expanduser())
        elif arguments.command == "build":
            build(arguments.trial)
        else:
            publish(arguments.notes)
    except (ReleaseError, subprocess.CalledProcessError) as error:
        sys.exit(f"omnispaces-release: {error}")


if __name__ == "__main__":
    main()
