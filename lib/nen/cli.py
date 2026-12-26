# The commands, and the one place that turns what happened into an exit code.
import argparse
import json
import os
import shutil
import signal
import sys

from . import GREEN, UNVERIFIED, USAGE, CouldNot, evidence, settings, vow
from .repo import Repo, environment

VERBS = {"begin": "approve a spec's finish line for this branch, as a commit",
         "check": "run the approved finish line on the work in progress",
         "ready": "run it in a fresh checkout of the last commit, and file the result",
         "doctor": "say what this machine has and lacks",
         "commands": "list these commands"}


class Parser(argparse.ArgumentParser):
    def error(self, message):
        self.print_usage(sys.stderr)
        self.exit(USAGE, f"nen: {message}\n")


def parser():
    top = Parser(prog="nen", description="A vow, a check, one draft PR.",
                 epilog="Exit codes: 0 green, 1 red, 2 could not verify, 64 wrong usage.")
    verbs = top.add_subparsers(dest="verb", required=True, metavar="command")
    made = {name: verbs.add_parser(name, help=text, description=text) for name, text in VERBS.items()}
    begin = made["begin"]
    begin.add_argument("spec")
    begin.add_argument("--slice", help="the label of its block under `## Done is`, such as S1")
    begin.add_argument("--base", help="the commit the slice starts from (default: where the branch left main)")
    begin.add_argument("--reviewer", action="append", default=[], metavar="MODEL:EFFORT")
    begin.add_argument("--review-calls", type=int, default=0, metavar="N")
    begin.add_argument("--draft-pr", action="store_true", help="allow pushing, and one draft PR")
    for name in ("check", "ready"):
        made[name].add_argument("--json", action="store_true", help="print the record itself on stdout")
        made[name].add_argument("--again", action="store_true", help="run even when this tree is already green")
    return top


def say(text):
    print(text, file=sys.stderr, flush=True)


def begin(args):
    made = vow.approve(Repo(), args.spec, args.slice, args.base, args.reviewer, args.review_calls, args.draft_pr)
    print(f"approved {made.name} from {made.base[:12]}, in commit {made.commit[:12]}")
    for line in made.commands:
        print(f"  {line}")
    return GREEN


def differences(approval, text):
    """Notes on a finish line that is no longer the approved one."""
    try:
        now = vow.finish_line(text, approval.slice or None) if text is not None else ["nothing: the spec is gone"]
    except CouldNot as error:
        now = [str(error)]
    if now == approval.commands:
        return []
    return ["the finish line changed since it was approved, so this cannot be green",
            *(f"  approved: {line}" for line in approval.commands), *(f"  now: {line}" for line in now)]


def others(approval):
    """Approvals this branch holds besides the one that counts, so that replacing one is never silent."""
    notes = [f"this branch holds {len(approval.earlier) + 1} approvals, and the newest counts"] if approval.earlier else []
    for old in approval.earlier:
        if (old.name, old.commands) == (approval.name, approval.commands):
            notes.append(f"  {old.commit[:12]} {old.name}: the same finish line")
        else:
            notes += [f"  {old.commit[:12]} {old.name}: {line}" for line in old.commands]
    return notes


def operate(args):
    """check and ready: where they run differs, what an answer means does not."""
    repo = Repo()
    approval, commit = vow.current(repo), repo.commit("HEAD")
    env = environment(NEN_BRANCH=approval.branch, NEN_BASE=approval.base)
    place = evidence.Checkout(repo, commit) if args.verb == "ready" else evidence.Here(repo)
    with place as folder:
        tree, config = place.tree(), settings.load(folder)
        try:
            text = (folder / approval.spec).read_bytes().decode("utf-8", "surrogateescape")
        except OSError:
            text = None
        changed, notes = differences(approval, text), others(approval)
        name = evidence.key(args.verb, tree, approval.base, approval.commands, config.prepare, commit)
        old = evidence.read(repo, name)
        if args.verb == "ready":
            if config.prepare != approval.prepare:
                changed += ["prepare changed since it was approved, so this cannot be green",
                            f"  approved: {approval.prepare or 'nothing'}", f"  now: {config.prepare or 'nothing'}"]
            missing = [] if config.prepare else repo.submodules(commit)
            if missing:
                raise CouldNot(f"a fresh checkout has no submodules ({', '.join(missing)}): "
                               'approve a prepare in nen.toml, such as "git submodule update --init"')
            untested = repo.dirty()
            if untested:
                notes += ["not tested, because it is not committed:", *(f"  {path}" for path in untested)]
        if old and old["answer"] == "green" and not changed and not args.again:
            return finish(args, {**old, "notes": notes}, f"already green for this tree since {old['at']}; --again runs it again")
        results = []
        if args.verb == "ready" and config.prepare:
            results = evidence.run_all([config.prepare], folder, env, config.limit, say)
        if results and results[0]["answer"] != GREEN:
            results[0].update(answer=UNVERIFIED, why=f"prepare failed, so nothing was tested: {results[0]['why']}")
        else:
            results += evidence.run_all(approval.commands, folder, env, config.limit, say)
        moved = place.moved(tree)
    if moved:
        notes += ["files changed while it ran, so the result belongs to no one state of them:", *(f"  {path}" for path in moved)]
    answer = evidence.worst([one["answer"] for one in results] + [UNVERIFIED] * bool(changed or moved))
    record = evidence.record(name, old, args.verb, approval, tree, commit, config, results, changed + notes, answer)
    evidence.write(repo, record)
    return finish(args, record)


def finish(args, record, last=None):
    if args.json:
        print(json.dumps(record, sort_keys=True))
    else:
        for one in record["results"]:
            print(f"{'✓' if one['answer'] == GREEN else '✗'} {one['command']}  ({one['why']}, {one['seconds']:g} s)")
        for note in record["notes"]:
            print(note)
        for old in record["before"]:
            print(f"the same commit was {old['answer']} before, at {old['at']}")
        if last:
            print(last)
        print(f"{record['answer']}: {record['operation']} of {record['slice']}, commit {record['commit'][:12]}, tree {record['tree'][:12]}")
    return next(code for code, name in evidence.NAMES.items() if name == record["answer"])


def doctor(_):
    print(f"python  ok       {sys.version.split()[0]}")
    missing = [name for name in ("git", "bash", "ps") if not shutil.which(name)]
    for name in ("git", "bash", "ps"):
        print(f"{name:7} {'missing' if name in missing else 'ok':8} {shutil.which(name) or ''}")
    if "git" not in missing:
        try:
            repo = Repo()
            settings.load(repo.root)
            print(f"here    ok       {repo.root}")
        except CouldNot as error:
            print(f"here    no       {error}")
    print(f"nen     ok       {evidence.version()}")
    return UNVERIFIED if missing else GREEN


def commands(_):
    for name, text in VERBS.items():
        print(f"nen {name:9} {text}")
    return GREEN


def main():
    def stopped(number, _):
        for sign in signals:
            signal.signal(sign, signal.SIG_IGN)
        raise evidence.Stopped(signal.Signals(number).name)

    for stream in (sys.stdout, sys.stderr):
        stream.reconfigure(errors="backslashreplace")
    signals = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP, signal.SIGQUIT)
    for sign in signals:
        signal.signal(sign, stopped)
    try:
        args = parser().parse_args()
        run = {"begin": begin, "check": operate, "ready": operate, "doctor": doctor, "commands": commands}[args.verb]
        code = run(args)
        sys.stdout.flush()
        return code
    except CouldNot as error:
        say(f"nen: could not verify: {error}")
    except evidence.Stopped as error:
        say(f"nen: could not verify: stopped by {error}")
    except BrokenPipeError:
        os.dup2(os.open(os.devnull, os.O_WRONLY), sys.stdout.fileno())
    except Exception as error:
        say(f"nen: could not verify, because nen itself failed: {type(error).__name__}: {error}")
    return UNVERIFIED
