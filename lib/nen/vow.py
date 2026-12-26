# The finish line, and the approval that binds a branch to it.
import re
import subprocess
from dataclasses import dataclass, field
from datetime import datetime, timezone
from pathlib import Path

from . import CouldNot, settings
from .evidence import digest

FENCE = re.compile(r"^(`{3,})[^`]*$")


def finish_line(text, slice_name=None):
    """The commands under `## Done is`: the fenced block straight after the slice's label, or the only
    block when no slice is named. Anything that does not read that way is refused, never guessed at."""
    label = f"{slice_name}:" if slice_name else None
    inside, fence, sections, armed, blocks, block = False, None, 0, label is None, [], []
    for line in text.splitlines():
        if fence:
            if line.strip().startswith(fence) and not line.strip().strip("`"):
                fence = None
                if inside and armed:
                    blocks.append(block)
                    armed = label is None
            else:
                block.append(line)
            continue
        opened = FENCE.match(line)
        if opened:
            fence, block = opened.group(1), []
        elif line.startswith("## "):
            inside = line[3:].strip().lower() == "done is"
            sections += inside
            armed = label is None
        elif inside and label and line.strip():
            armed = line.strip() == label
    where = f"the block after `{label}`" if label else "the block"
    if fence:
        raise CouldNot("the spec has a code block that never ends")
    if sections != 1:
        raise CouldNot(f"the spec needs one `## Done is` section, and has {sections}")
    if len(blocks) != 1:
        raise CouldNot(f"`## Done is` needs {where} exactly once, and has it {len(blocks)} times")
    commands = [line.strip() for line in blocks[0] if line.strip() and not line.strip().startswith("#")]
    if not commands:
        raise CouldNot(f"{where} under `## Done is` holds no command")
    for command in commands:
        parsed = subprocess.run(["bash", "-n", "-c", command], capture_output=True, text=True)
        if parsed.returncode or parsed.stderr or command.endswith("\\"):
            raise CouldNot(f"this finish line is not one whole command: {command}")
    return commands


@dataclass
class Vow:
    spec: str
    slice: str
    base: str
    commands: list
    commit: str
    prepare: str
    branch: str
    earlier: list = field(default_factory=list)

    @property
    def name(self):
        return f"{self.spec}#{self.slice}" if self.slice else self.spec


def trailers(message):
    pairs = (line.split(": ", 1) for line in message.splitlines() if line.startswith("Nen-") and ": " in line)
    return {name: value for name, value in pairs}


def approve(repo, spec, slice_name, base, reviewers, calls, draft_pr):
    branch = repo.branch()
    path = (Path.cwd() / spec).resolve()
    try:
        name = path.relative_to(repo.root.resolve()).as_posix()
    except ValueError:
        raise CouldNot(f"{spec} is outside this repository")
    committed = repo.show("HEAD", name)
    if committed is None or name in repo.dirty():
        raise CouldNot(f"commit {name} first: what is approved has to be in git")
    commands = finish_line(committed, slice_name)
    settings.parse(repo.show("HEAD", "nen.toml") or "")
    main = repo.main()
    named = base or (main and repo.git("merge-base", main, "HEAD"))
    start = repo.commit(named) if named else None
    if not start:
        raise CouldNot(f"the base {named} is not a commit here" if named else "there is no main branch, so name a --base")
    if not repo.holds(start):
        raise CouldNot(f"this branch does not contain the base {named}")
    now = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M:%S UTC")
    mark = f"**Approved** — {slice_name + ', ' if slice_name else ''}{now}"
    lines = committed.split("\n")
    # Only above the first section or code block, where the mark cannot land inside a finish line.
    top = lines[:next((i for i, line in enumerate(lines) if line.startswith(("## ", "```"))), 0)]
    after = next((i for i, line in enumerate(top) if line.startswith("**Status**")), None)
    if after is None:
        after = next((i for i, line in enumerate(top) if line.startswith("# ")), -1)
        mark = f"\n{mark}\n" if after >= 0 else f"{mark}\n"
    lines.insert(after + 1, mark)
    path.write_bytes("\n".join(lines).encode("utf-8", "surrogateescape"))
    full = f"{name}#{slice_name}" if slice_name else name
    message = "\n".join([f"nen: approve {full}", "", f"Nen-Slice: {full}", f"Nen-Branch: {branch}", f"Nen-Base: {start}",
                         f"Nen-Finish: {digest(commands)}", *(f"Nen-Reviewer: {one}" for one in reviewers),
                         f"Nen-Review-Calls: {calls}", f"Nen-Draft-PR: {'yes' if draft_pr else 'no'}"])
    try:
        repo.git("commit", "--quiet", "--message", message, "--only", "--", name)
    except CouldNot:
        path.write_bytes(committed.encode("utf-8", "surrogateescape"))
        raise
    return current(repo)


def current(repo):
    """The newest approval of this branch, with every other one it holds, whatever branch or slice they name.
    One that has reached the main branch belongs to a finished slice."""
    branch, main = repo.branch(), repo.main()
    spent = ["--not", main] if main and main != branch else []
    log = repo.git("log", "-z", "--topo-order", "--format=%H%n%B", "--grep=^Nen-Slice: ", "HEAD", *spent)
    found = []
    for entry in filter(None, log.split("\0")):
        commit, message = entry.split("\n", 1)
        about = trailers(message)
        spec, _, slice_name = about["Nen-Slice"].partition("#")
        commands = finish_line(repo.show(commit, spec) or "", slice_name or None)
        if digest(commands) != about.get("Nen-Finish"):
            raise CouldNot(f"the approval {commit[:12]} does not match the finish line in its own commit")
        prepare = settings.parse(repo.show(commit, "nen.toml") or "").prepare
        found.append(Vow(spec, slice_name, about.get("Nen-Base", ""), commands, commit, prepare, about.get("Nen-Branch")))
    vow = next((one for one in found if one.branch == branch), None)
    if not vow:
        if repo.git("rev-parse", "--is-shallow-repository") == "true":
            raise CouldNot("this clone is shallow and shows no approval: run `git fetch --unshallow`, then try again")
        raise CouldNot(f"nothing is approved on branch {branch}: run `nen begin <spec>`")
    vow.earlier = [one for one in found if one is not vow]
    if not repo.commit(vow.base) or not repo.holds(vow.base):
        raise CouldNot(f"the approved base {vow.base[:12]} is not part of this branch, or is out of sight in a shallow "
                       "clone, which `git fetch --unshallow` mends")
    return vow
