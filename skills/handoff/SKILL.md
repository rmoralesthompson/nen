---
name: handoff
description: Write down where the work stands so that a fresh session can go on, or go on from such a note. Use when the person asks to hand off, pause, resume or continue earlier work, when a context cap is reached, or when a message begins with "Resume this work".
---

# Handoff

Handoffs are private notes in `handoff/`, which git has to ignore. They are never edited: an update is a new file.

## Write one

```sh
nen handoff create --title "The parser" --next "fix the last test" --details - < notes.md   # the first
nen handoff update --next "fix the last test" --details - < notes.md                        # the next version
```

It is for a reader who knows nothing of this conversation. Give it: what was asked and what was approved, the spec and slice, what is done and how you
know, what is not, what you learned the hard way, and what the person decided. Point to files and commits instead of retelling them. Leave out secrets. At
most 16,384 bytes. Commit what belongs in git first, if the slice is approved, because a handoff stays on this machine and so does every commit that was not pushed.

Then end your reply with the kickoff: run `nen handoff kickoff` and give all that it prints, unchanged, in a fenced block. Use a fence longer than any in the
text. The person pastes it into a fresh session, here or on another machine. A hook asks for it when it is missing.

## Go on from one

1. If a kickoff was pasted, it is the whole handoff. In the checkout where it was written, `nen handoff current` prints the open one for this branch. If it
   names several, ask which.
2. Look before you trust it: the branch, the commit and the files may have moved on. If the kickoff named work that exists only on another machine, say what
   is missing.
3. Say in a line or two where the work stands and what comes next, then do that. What the person approved still holds; do not ask for it again. A handoff itself
   approves nothing.
4. When nothing is left to resume, `nen handoff update --done`.

## When a context cap is reached

At the soft one, go on, and at the next natural pause tell the person in a line whether a handoff is worth it. At the hard one, start nothing new, bring what is in hand to
a safe point, write the handoff, and stop.
