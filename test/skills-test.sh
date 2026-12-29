#!/usr/bin/env bash
# The plugin: what a skill names exists, and what its hooks say to Claude Code. The wording is nobody's business here.
. "$(dirname "${BASH_SOURCE[0]}")/helpers.sh"

# unknown <file...>: each `nen ...` in code, there and in the hooks, that `nen commands` does not list with its options.
unknown() {
  "$NEN" commands > "$SCRATCH/commands"
  python3 - "$SCRATCH/commands" "$@" <<'P'
import re, sys
usage = {}
for line in open(sys.argv[1]):
    if m := re.match(r"nen ([a-z]+(?: [a-z]+)?)(.*)", line): usage[m[1]] = m[2]
seen = 0
for path in sys.argv[2:]:
    text = open(path).read()
    blocks = re.findall(r"^ *```[a-z]*\n(.*?)^ *```", text, re.S | re.M)
    spans = re.findall(r"`([^`\n]+)`", re.sub(r"^ *```.*?^ *```", "", text, flags=re.S | re.M))
    for one in "\n".join(blocks + spans).replace('/nen\\"', "/nen").splitlines() + re.findall(r'bin/(nen\\" [a-z ]+)', text):
        for words in re.findall(r"(?:^|[\s(/])nen(?:\\\")? +([a-z][^#|;)&]*)", one):
            verb = next((v for v in sorted(usage, key=len, reverse=True) if (words + " ").startswith(v + " ")), None)
            options = re.findall(r"--[a-z-]+", words); seen += 1
            if verb is None or [o for o in options if o not in usage[verb]]: print(f"{path}: nen {words}")
print("seen", seen)
P
}

skills() {
  local name file
  holds "there are three skills" test "$(cd "$ROOT/skills" && echo *)" = "chart handoff ship"
  for name in chart ship handoff; do
    file=$ROOT/skills/$name/SKILL.md
    holds "$name says when to use it" python3 - "$file" "$name" <<'P'
import re, sys
head, body = re.match(r"---\n(.*?)\n---\n(.+)", open(sys.argv[1]).read(), re.S).groups()
fields = dict(line.split(": ", 1) for line in head.splitlines())
assert set(fields) == {"name", "description"} and fields["name"] == sys.argv[2] and 40 < len(fields["description"]) <= 1024 and body.strip()
P
    out=$(unknown "$file"); holds "$name names only commands that exist: $out" test "$(wc -l <<<"$out")" -eq 1; holds "and names some" test "${out##*seen }" -gt 2
  done
  out=$(unknown "$ROOT/README.md" "$ROOT/hooks/hooks.json"); holds "so do the README and the hooks: $out" test "$(wc -l <<<"$out")" -eq 1
  printf 'Run `nen launch` or `nen draft --force`.\n\n```sh\ncd x && nen handoff burn\nnen check --again\n```\n' > "$SCRATCH/bad.md"; out=$(unknown "$SCRATCH/bad.md")
  for name in launch "draft --force" "handoff burn"; do says "one that does not exist is found" "nen $name"; done; says "one that does is not" "seen 4"; holds "nor named" test "$(wc -l <<<"$out")" -eq 4
}

# event <name> <session> <transcript> [reply] [more JSON]: an event of Claude Code, as its hook gets it.
event() { python3 -c 'import json,os,sys; print(json.dumps({"hook_event_name": sys.argv[1], "session_id": sys.argv[2], "transcript_path": sys.argv[3], "cwd": os.getcwd(), "last_assistant_message": sys.argv[4], **json.loads(sys.argv[5])}))' "$1" "$2" "$3" "${4-}" "${5:-{\}}"; }
# tell <the same>: what nen answers it, in $out, with its exit code.
tell() { out=$(event "$@" | "$NEN" hook 2>&1); }
field() { python3 -c 'import json,sys; d=json.loads(sys.argv[1]); print(eval(sys.argv[2]))' "$out" "$1" 2>&1; }
# spoke <tokens> [more JSON]: the model's answer, as the transcript keeps it.
spoke() { python3 -c 'import json,sys; print(json.dumps({"type": "assistant", "isSidechain": False, "message": {"model": "claude-opus-5-6", "usage": {"input_tokens": 1, "cache_creation_input_tokens": 9, "cache_read_input_tokens": int(sys.argv[1]) - 15, "output_tokens": 5}}, **json.loads(sys.argv[2])}, separators=(",", ":")))' "$1" "${2:-{\}}" >> "$log"; }
quiet() { if [ -z "$out" ]; then pass; else fail "$1: it says $out"; fi; }

manifests() {
  holds "the manifests agree" python3 - "$ROOT" <<'P'
import json, os, sys
root = sys.argv[1]; load = lambda p: json.load(open(f"{root}/{p}"))
shop, plugin, hooks = load(".claude-plugin/marketplace.json"), load(".claude-plugin/plugin.json"), load("hooks/hooks.json")["hooks"]
assert [p["name"] for p in shop["plugins"]] == [plugin["name"]] == ["nen"] and shop["plugins"][0]["source"] == "./"
assert set(hooks) == {"UserPromptSubmit", "PostToolUse", "Stop"}
P
  git init -q "$SCRATCH/x" && cd "$SCRATCH/x" || exit 1; base_toml > nen.toml; log=$SCRATCH/none
  # As Claude Code runs them. An exit of 2 would throw the prompt away, or keep the turn from ending.
  run_hook() { out=$(event "$@" | CLAUDE_PLUGIN_ROOT=$ROOT sh -c "$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["hooks"][sys.argv[2]][0]["hooks"][0]["command"])' "$ROOT/hooks/hooks.json" "$1")" 2>&1); }
  run_hook UserPromptSubmit one "$log"; holds "a prompt goes through" test $? -eq 0; quiet "with nothing to say"
  run_hook UserPromptSubmit one ""; holds "a doubt at a prompt is shown and stops nothing" test $? -eq 1; says "with its reason" "nen: could not verify"
  run_hook Stop one "$log"; holds "a turn may end" test $? -eq 0
  run_hook Stop "" "$log"; holds "a doubt at its end is shown too" test $? -eq 1; says "with its reason" "nen: could not verify"
  run_hook PostToolUse one ""; holds "after a tool it waits for the next prompt" test $? -eq 0; quiet "and says nothing"
  # Claude Code hands over a socket, which has no name to open.
  event UserPromptSubmit one "" > "$SCRATCH/event"
  out=$(python3 - "$NEN" "$SCRATCH/event" <<'P'
import socket, subprocess, sys
a, b = socket.socketpair(); a.sendall(open(sys.argv[2], "rb").read()); a.shutdown(socket.SHUT_WR)
print(subprocess.run([sys.argv[1], "hook"], stdin=b, capture_output=True, text=True).stderr)
P
  ); says "an event that comes through a socket is read" "names no transcript"
}

context_caps() {
  git init -q "$SCRATCH/x" && cd "$SCRATCH/x" || exit 1; base_toml > nen.toml; log=$SCRATCH/log
  tell UserPromptSubmit s "$log"; holds "before the first answer there is nothing to count" test $? -eq 0; quiet "and nothing to say"
  tell PostToolUse s "$log"; holds "after a tool there has to be a transcript" test $? -eq 2
  echo '{"type":"user","message":{"content":"say \"assistant\""}}' > "$log"; spoke 249999; tell PostToolUse s "$log"; holds "under the soft cap" test $? -eq 0; quiet "nothing is said"
  spoke 250000; tell PostToolUse s "$log" "" '{"agent_id":"a1"}'; quiet "a subagent does not hear of it"
  tell PostToolUse s "$log"; holds "the soft cap is told, to the person and the model" test "$(field '"250000" in d["systemMessage"] and d["systemMessage"] in d["hookSpecificOutput"]["additionalContext"] and d["hookSpecificOutput"]["hookEventName"]')" = PostToolUse
  tell PostToolUse s "$log"; quiet "once"
  tell PostToolUse other "$log"; says "each session hears of it" 250000
  spoke 900000 '{"isSidechain":true}'; tell PostToolUse s "$log"; quiet "a subagent's answer is not counted"
  spoke 325000; spoke 15 '{"message":{"model":"<synthetic>","usage":{"input_tokens":0}}}'; tell UserPromptSubmit s "$log"; holds "the hard cap is told, whatever Claude Code itself wrote after it" test "$(field '"325000" in d["systemMessage"] and d["hookSpecificOutput"]["hookEventName"]')" = UserPromptSubmit
  local n; for n in $(seq 2100); do echo '{"type":"progress"}'; done >> "$log"; tell PostToolUse s "$log"; quiet "a long stretch without an answer is no shorter conversation"
  cp "$log" "$log.far"; for n in $(seq 50); do spoke 9 '{"isSidechain":true}'; done; tell PostToolUse s "$log"; holds "nor is one that only subagents spoke in" test $? -eq 2; mv "$log.far" "$log"
  spoke 325000; tell PostToolUse s "$log"; quiet "and the same cap is not told twice"
  spoke 20000; tell PostToolUse s "$log"; quiet "a conversation that was made shorter"
  spoke 260000; tell PostToolUse s "$log"; says "hears of the soft cap again" 250000
  with_toml 'context_soft = "10"' 'context_hard = "300000"'; tell PostToolUse mine "$log"; says "the caps are those of nen.toml" "soft cap of 10"
  with_toml 'context_soft = "325001"'; tell PostToolUse mine "$log"; holds "a soft cap above the hard one does not read" test $? -eq 2
  rm nen.toml; mkdir "$SCRATCH/plain"; cd "$SCRATCH/plain" || exit 1; tell PostToolUse plain "$log"; says "outside a repository the defaults hold" 250000
  echo '{"type":"assistant","message":{"model":"claude-opus-5-6","tokens":7}}' > "$log"; tell UserPromptSubmit s "$log"; holds "a transcript of another form" test $? -eq 2; says "is not taken for a short one" "not watched"
  : > "$log"; spoke 15 '{"message":{"model":"<synthetic>","usage":{"input_tokens":0}}}'; tell UserPromptSubmit s "$log"; holds "one without any answer of a model yet" test $? -eq 0; quiet "is no doubt"
  spoke 5; tell SessionStart s "$log"; holds "an event that nobody asked about" test $? -eq 2
  out=$(echo '[]' | "$NEN" hook 2>&1); holds "no event at all" test $? -eq 2
  out=$(event PostToolUse s "$log" | env -u HOME -u XDG_STATE_HOME "$NEN" hook 2>&1); holds "no place for a state" test $? -eq 2
}

kickoff_check() {
  git init -q -b main "$SCRATCH/x" && cd "$SCRATCH/x" || exit 1; log=$SCRATCH/none; echo /handoff/ > .gitignore
  git config user.name t; git config user.email t@example.invalid; commit start
  write() { CLAUDE_CODE_SESSION_ID=$1 "$NEN" handoff "${@:2}" 2>&1; }
  local first second text
  first=$(printf 'where it\n```sh\nstands\n```\n' | write s create --title "The parser" --details -)
  tell Stop other "$log" done; quiet "another session's reply is its own affair"
  tell Stop s "$log" "all done" '{"agent_id":"a1"}'; quiet "and so is a subagent's"
  tell Stop s "$log" "all done"; holds "a reply without the kickoff does not pass" test "$(field 'd["decision"]')" = block; says "it names the handoff" "$first"
  # What it says to run is what makes the next reply pass.
  text=$(eval "$(python3 -c 'import json,re,sys; print(re.search(r"`(nen [^`]+)`", json.loads(sys.argv[1])["reason"])[1])' "$out" | sed "s|^nen|'$NEN'|")")
  tell Stop s "$log" "Here it is:"$'\n\n````\n'"$text"$'\n````\n' '{"stop_hook_active":true}'; quiet "one with it does"
  tell Stop s "$log" "and on"; quiet "after which it is not asked for again"

  second=$(write s update --next "the next step"); text=$("$NEN" handoff kickoff)
  tell Stop s "$log" "$(sed '$d' <<<"$text")"; says "one that was cut short does not pass" '"block"'
  tell Stop s "$log" "$(sed 1d <<<"$text")"; says "nor one that lost its first line" '"block"'
  tell Stop s "$log" "$(sed 2,7d <<<"$text")"; says "nor one that lost what is between it and the handoff" '"block"'
  tell Stop s "$log" "$(grep -v '^Written on' <<<"$text")"; says "or a line of that" '"block"'
  tell Stop s "$log" "$(sed 's/where it/where  it/' <<<"$text")" '{"stop_hook_active":true}'; holds "the second time the person is told" test "$(field '"decision" not in d and d["systemMessage"].count("'"$second"'")')" = 1
  tell Stop s "$log" "all done"; quiet "and it ends there"

  write s update --next a >/dev/null; sleep 1; write s update --next b >/dev/null; tell Stop s "$log" "$("$NEN" handoff kickoff)"; quiet "of two versions, the newest is enough"
  write s update --next c >/dev/null; write s update --done >/dev/null; tell Stop s "$log" "all done"; quiet "one that is done needs none"
  first=$(echo x | write s create --title Gone --details -); rm "$first"; tell Stop s "$log" "all done"; quiet "nor does one that is gone"
  first=$(echo x | write s create --title Theirs --details -); write other update "$first" --next theirs >/dev/null; tell Stop s "$log" "all done"; quiet "nor one that another session took on"
  echo x | write s create --title Broken --details - >/dev/null; echo broken > handoff/20260101T000000Z-x.md; tell Stop s "$log" "all done"; says "one that cannot be told is not passed over" "could not tell"; rm handoff/20260101T000000Z-x.md
  mkdir "$SCRATCH/y"; first=$(echo x | write s create --title Elsewhere --details -); cd "$SCRATCH/y" || exit 1; tell Stop s "$log" "all done"; says "a handoff in another folder than the session's counts" "$first"
  # Two are owed: one is missing, and one cannot be told.
  git init -q "$SCRATCH/z"; cd "$SCRATCH/z" || exit 1; echo /handoff/ > .gitignore; second=$(echo x | write s create --title Doubtful --details -); echo broken > handoff/20260101T000000Z-x.md
  cd "$SCRATCH/x" || exit 1; echo x | write s create --title Missing --details - >/dev/null; text=$("$NEN" handoff kickoff "$(ls handoff/*-missing.md)"); tell Stop s "$log" "all done"; says "the missing one is asked for" '"block"'
  tell Stop s "$log" "$text" '{"stop_hook_active":true}'; holds "and the person hears of the doubtful one" test "$(field '"could not tell" in d["systemMessage"] and "'"$second"'" in d["systemMessage"]')" = True
  tell Stop s "$log" "all done"; quiet "once"
  out=$(echo x | CLAUDE_CODE_SESSION_ID=s XDG_STATE_HOME=/dev/null "$NEN" handoff create --title Unwatched --details - 2>&1); holds "a handoff is written also where no state can be" test $? -eq 0; says "and that nothing will check is said" "nothing will check"
}

"$NEN" commands >/dev/null || { echo "nen does not build or start" >&2; exit 1; }
[ $# -gt 0 ] || set -- skills manifests context_caps kickoff_check
together "$@"
done_testing
