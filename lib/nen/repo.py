# Everything nen asks of git.
import json
import os
import subprocess
import tempfile
from pathlib import Path

from . import CouldNot

# Git exports these into hooks, where they outrank the directory a command runs in. The
# GIT_CONFIG family is input a person set, so it stays.
ROUTING = ("GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_COMMON_DIR", "GIT_PREFIX", "GIT_NAMESPACE",
           "GIT_OBJECT_DIRECTORY", "GIT_ALTERNATE_OBJECT_DIRECTORIES", "GIT_SHALLOW_FILE", "GIT_GRAFT_FILE",
           "GIT_IMPLICIT_WORK_TREE", "GIT_NO_REPLACE_OBJECTS", "GIT_REPLACE_REF_BASE")


def environment(**extra):
    env = {name: value for name, value in os.environ.items() if name not in ROUTING}
    env.update(extra)
    return env


def run(args, cwd, env=None):
    try:
        done = subprocess.run(["git", *args], cwd=cwd, env=env or environment(), capture_output=True,
                              stdin=subprocess.DEVNULL)
    except OSError as error:
        raise CouldNot(f"git did not run: {error}")
    # Decoded here, because text mode would turn \r\n into \n and a file would not go back as it came.
    done.stdout, done.stderr = (part.decode("utf-8", "surrogateescape") for part in (done.stdout, done.stderr))
    return done


class Repo:
    def __init__(self, cwd="."):
        found = run(["rev-parse", "--show-toplevel"], cwd)
        if found.returncode or not found.stdout.strip():
            raise CouldNot("this is not a git working tree")
        self.root = Path(found.stdout.rstrip("\n"))
        self.state = Path(self.git("rev-parse", "--path-format=absolute", "--git-common-dir")) / "nen"

    def git(self, *args, env=None):
        done = run(args, self.root, env)
        if done.returncode:
            raise CouldNot(f"git {args[0]} failed: {done.stderr.strip() or done.returncode}")
        return done.stdout.rstrip("\n")

    def commit(self, name):
        """The full id of a commit, or None. `rev-parse` without --verify would echo a bad name back."""
        found = run(["rev-parse", "--verify", "--quiet", f"{name}^{{commit}}"], self.root)
        return found.stdout.strip() if found.returncode == 0 else None

    def branch(self):
        found = run(["symbolic-ref", "--quiet", "--short", "HEAD"], self.root)
        if found.returncode:
            raise CouldNot("HEAD is detached, so there is no branch whose approval could be read")
        return found.stdout.strip()

    def holds(self, commit):
        """Whether HEAD contains the commit. Git's 1 is "no"; anything else means it could not say."""
        code = run(["merge-base", "--is-ancestor", commit, "HEAD"], self.root).returncode
        if code not in (0, 1):
            raise CouldNot(f"git could not compare {commit} with HEAD")
        return code == 0

    def main(self):
        """The branch that slices merge into, or None."""
        found = run(["symbolic-ref", "--quiet", "--short", "refs/remotes/origin/HEAD"], self.root)
        names = [found.stdout.strip()] if found.returncode == 0 else []
        return next((n for n in (*names, "origin/main", "origin/master", "main", "master") if self.commit(n)), None)

    def show(self, commit, path):
        """A file's text at a commit, or None when it is not there."""
        found = run(["show", f"{commit}:{path}"], self.root)
        return found.stdout if found.returncode == 0 else None

    def dirty(self):
        """Paths that differ from HEAD, untracked ones included, ignored ones not."""
        parts = self.git("status", "--porcelain", "-z", "--untracked-files=all", "--no-renames").split("\0")
        return [part[3:] for part in parts if part]

    def submodules(self, commit):
        rows = self.git("ls-tree", "-r", "-z", commit).split("\0")
        return [row.split("\t", 1)[1] for row in rows if row.startswith("160000 ")]


class Snapshots:
    """The tree the work would have if it were all committed. Neither the person's index nor the object store is
    written: an untracked file may be large, or a secret, and git would keep it."""

    def __init__(self, repo):
        self.repo, self.folder = repo, tempfile.TemporaryDirectory(prefix="nen-index-")

    def __enter__(self):
        objects = Path(self.folder.name) / "objects"
        objects.mkdir()
        real = self.repo.git("rev-parse", "--path-format=absolute", "--git-path", "objects")
        self.env = environment(GIT_INDEX_FILE=str(Path(self.folder.name) / "index"), GIT_OBJECT_DIRECTORY=str(objects),
                               GIT_ALTERNATE_OBJECT_DIRECTORIES=json.dumps(real, ensure_ascii=False))
        return self

    def __exit__(self, *_):
        self.folder.cleanup()

    def tree(self):
        self.repo.git("read-tree", "HEAD", env=self.env)
        self.repo.git("add", "--all", "--", ":/", env=self.env)
        return self.repo.git("write-tree", env=self.env)

    def changed(self, before, after):
        names = self.repo.git("diff-tree", "-r", "-z", "--name-only", before, after, env=self.env)
        return names.rstrip("\0").split("\0")
