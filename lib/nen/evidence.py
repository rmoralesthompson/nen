# Running a finish line, and the records of what came of it.
import fcntl
import hashlib
import json
import os
import platform
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timezone
from pathlib import Path

from . import GREEN, RED, UNVERIFIED, CouldNot
from .repo import Snapshots, run

GRACE = 5.0
NAMES = {GREEN: "green", RED: "red", UNVERIFIED: "could not verify"}
# What the shell reports for a program it could not start, and for one ended by INT, KILL or TERM.
NOT_STARTED, ENDED = (126, 127), (130, 137, 143)
CHECKOUT = "nen-ready-"


class Stopped(BaseException):
    """A signal asked nen to stop. Not an Exception, so nothing but the clean-up handles it."""


def digest(value):
    return hashlib.sha256(json.dumps(value, sort_keys=True).encode("utf-8", "surrogateescape")).hexdigest()


def version():
    """The version, and a digest of the code itself: a changed nen does not vouch for an older one's results."""
    home = Path(__file__).resolve().parents[2]
    files = [home / "bin" / "nen", *sorted((home / "lib").rglob("*.py"))]
    return f"{(home / 'VERSION').read_text().strip()}+{digest([hashlib.sha256(f.read_bytes()).hexdigest() for f in files])[:12]}"


def key(operation, tree, base, commands, prepare, commit):
    machine = [platform.system(), platform.machine()]
    return digest([operation, tree, base, commands, prepare, commit, version(), machine])


def read(repo, name):
    try:
        record = json.loads((repo.state / "evidence" / f"{name}.json").read_text())
    except (OSError, ValueError):
        return None
    return record if isinstance(record, dict) and record.get("key") == name else None


def write(repo, record):
    folder = repo.state / "evidence"
    folder.mkdir(parents=True, exist_ok=True)
    handle, scratch = tempfile.mkstemp(dir=folder, prefix=".new-")
    with os.fdopen(handle, "w") as out:
        json.dump(record, out, indent=1, sort_keys=True)
    os.replace(scratch, folder / f"{record['key']}.json")


def group_alive(group):
    """Whether the group has a member that can still run. A signal probe alone would count a zombie."""
    try:
        listed = subprocess.run(["ps", "-A", "-o", "pgid=,stat="], capture_output=True, text=True, timeout=5)
        if listed.returncode == 0:
            rows = (line.split() for line in listed.stdout.splitlines())
            return any(len(row) > 1 and row[0] == str(group) and row[1][0] != "Z" for row in rows)
    except (OSError, subprocess.SubprocessError):
        pass
    try:
        os.killpg(group, 0)
    except OSError:
        return False
    return True


def stop(child):
    """TERM to the whole group, a short grace for all of it, then KILL."""
    end = time.monotonic() + GRACE
    for sign in (signal.SIGTERM, signal.SIGKILL):
        try:
            os.killpg(child.pid, sign)
        except OSError:
            pass
        while child.poll() is None or group_alive(child.pid):
            if time.monotonic() > end:
                break
            time.sleep(0.05)
        end = time.monotonic() + GRACE


def command(line, cwd, env, limit):
    """Runs one line and returns (answer, why). Its output goes to stderr, so stdout stays nen's own."""
    try:
        child = subprocess.Popen(["bash", "-euo", "pipefail", "-c", line], cwd=cwd, env=env, stdin=subprocess.DEVNULL,
                                 stdout=sys.stderr.fileno(), start_new_session=True)
    except OSError as error:
        return UNVERIFIED, f"bash did not start: {error}"
    try:
        code = child.wait(timeout=limit)
    except subprocess.TimeoutExpired:
        return UNVERIFIED, f"it passed its limit of {limit:g} s"
    finally:
        # Also after a normal end: whatever it left in the background must not outlive the run.
        if child.returncode is None or group_alive(child.pid):
            stop(child)
    if code == 0:
        return GREEN, "passed"
    if code in NOT_STARTED:
        return UNVERIFIED, f"exit {code}: a program is missing or cannot be run"
    if code < 0 or code in ENDED:
        return UNVERIFIED, f"exit {code}: something stopped it"
    return RED, f"exit {code}"


def run_all(commands, cwd, env, limit, say):
    results = []
    for line in commands:
        say(f"▸ {line}")
        started = time.monotonic()
        answer, why = command(line, cwd, env, limit)
        results.append({"command": line, "answer": answer, "why": why, "seconds": round(time.monotonic() - started, 1)})
    return results


def worst(answers):
    """Red outranks "could not verify", which outranks green. Nothing at all is not green."""
    answers = list(answers)
    return RED if RED in answers else UNVERIFIED if UNVERIFIED in answers or not answers else GREEN


class Here:
    """The working copy as it stands."""

    def __init__(self, repo):
        self.repo, self.shots = repo, Snapshots(repo)

    def __enter__(self):
        self.shots.__enter__()
        return self.repo.root

    def __exit__(self, *_):
        self.shots.__exit__()

    def tree(self):
        return self.shots.tree()

    def moved(self, tree):
        now = self.shots.tree()
        return [] if now == tree else self.shots.changed(tree, now)


class Checkout:
    """A detached worktree of one commit, in a temporary folder. The folder's lock is held while nen lives,
    so the next run can tell a checkout that was abandoned from one in use, and clear it."""

    def __init__(self, repo, commit):
        self.repo, self.commit, self.folder, self.path, self.lock = repo, commit, None, None, None

    def __enter__(self):
        self.sweep()
        self.folder = Path(tempfile.mkdtemp(prefix=CHECKOUT))
        try:
            self.lock = open(self.folder / "lock", "w")
            fcntl.flock(self.lock, fcntl.LOCK_EX)
            path = self.path = self.folder / self.repo.root.name
            # Without the repository's hooks: a post-checkout hook is not part of what is tested.
            # And whole, even when the person's own working copy is sparse.
            whole = ("-c", "core.sparseCheckout=false")
            self.repo.git("-c", "core.hooksPath=/dev/null", *whole, "worktree", "add", "--quiet", "--detach", str(path), self.commit)
            seen = run([*whole, "status", "--porcelain"], path)
            if seen.returncode or seen.stdout:
                raise CouldNot(f"the fresh checkout is not what was committed: {seen.stdout.strip() or seen.stderr.strip()}")
        except BaseException:
            self.__exit__()
            raise
        return path

    def tree(self):
        return self.repo.git("rev-parse", f"{self.commit}^{{tree}}")

    def moved(self, _):
        """Commands may leave what they like in a checkout that is thrown away."""
        return []

    def __exit__(self, *_):
        self.remove(self.path)
        self.lock.close()

    def remove(self, path):
        # Only this one. `git worktree prune` would also drop a person's worktree on a disk that is not mounted.
        shutil.rmtree(path.parent, ignore_errors=True)
        run(["worktree", "remove", "--force", str(path)], self.repo.root)

    def sweep(self):
        for line in self.repo.git("worktree", "list", "--porcelain", "-z").split("\0"):
            path = Path(line.removeprefix("worktree "))
            folder = path.parent
            if not line.startswith("worktree ") or not folder.name.startswith(CHECKOUT):
                continue
            try:
                with open(folder / "lock") as lock:
                    fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
                    self.remove(path)
            except FileNotFoundError:
                self.remove(path)
            except BlockingIOError:
                pass


def before(old):
    """How the same thing answered on earlier runs, other than green."""
    if not old:
        return []
    return old["before"] + ([{"answer": old["answer"], "at": old["at"]}] if old["answer"] != "green" else [])


def record(name, old, operation, vow, tree, commit, settings, results, notes, answer):
    return {"key": name, "operation": operation, "before": before(old),
            "slice": vow.name, "tree": tree, "commit": commit, "base": vow.base, "commands": vow.commands,
            "prepare": settings.prepare, "nen": version(), "results": results, "notes": notes,
            "answer": NAMES[answer],
            "at": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")}
