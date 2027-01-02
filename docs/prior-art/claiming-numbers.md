# Prior art: claiming a number or a task through git

Looked at on 2027-01-02, for the question whether `nen spec new` should claim its number on the remote, so that only one session can
have it. Nothing was built. Why is at the end.

**Read** means that the page itself was fetched and read by a model. **Search result only** means that nobody opened the page: what stands here is what a
search engine's summary said, and it may be wrong.

## How others do it

| Who | What they do | Seen |
| --- | --- | --- |
| [action-lock](https://github.com/dnd-it/action-lock), a GitHub Action, archived | Creates `refs/locks/<name>` through GitHub's API. If the ref exists the call answers 422, and it tries again until a time limit. A lock older than 600 s by default, by the date of its commit, is removed and taken. | Read |
| [Building a C compiler with parallel agents](https://www.anthropic.com/engineering/building-c-compiler) | An agent takes a task by pushing a text file in `current_tasks/`. When two want the same one, git makes the second pick another. The agent removes the file when it is done. Nothing is said about abandoned ones. | Read |
| [A preprint by the author of grite](https://arxiv.org/html/2606.19616) | Leases with a time limit under `refs/grite/locks`. In its simulation with 32 agents, duplicate work fell from 0.78 to 0.64 with locks alone, and to 0.00 with locks and shared state. The agents were synthetic, not real models. | Read |
| [grite's lock manager](https://docs.rs/crate/libgrite-git/0.5.3/source/src/lock_manager.rs) | The code for such leases. | Search result only |
| [lazyspec's leases](https://docs.rs/crate/lazyspec/0.8.0/source/src/engine/lease.rs) | Leases under `refs/lazyspec/leases/`, pushed on the condition that the ref does not exist yet. | Search result only |
| [App::karr::Lock](https://metacpan.org/pod/App::karr::Lock) | Locks under `refs/karr-local/`, with a time limit, never pushed. So they hold within one clone. | Search result only |
| [Log4brains](https://thomvaill.github.io/log4brains/adr/adr/20201016-use-the-adr-slug-as-its-unique-id/) | Gives up numbers for decision records: the name in words is the id, because numbers collide between branches. | Search result only |
| [Thunderbird's decision records](https://source-docs.thunderbird.net/en/latest/adr/README.html) | The first one committed keeps the number, and the other one is renumbered. | Search result only |

## What a Claude Code cloud session may push

- Its proxy "rejects branch deletions and pushes of anything other than a branch, such as a tag. It doesn't limit which branches a push
  can update." [Cloud environments](https://code.claude.com/docs/en/cloud-environments), "Push restrictions". Read.
- So one ref for each claim, outside `refs/heads`, does not work there, and a claim that is a branch cannot be removed from there.

## What git does

Tried with git 2.43 on local repositories, not on GitHub.

- Two clones that push the **same commit** to a new ref are both told that it worked, even with an empty `--force-with-lease`. A claim
  has to be a commit that nobody else can have made.
- With a commit of its own each, an empty `--force-with-lease=<ref>:` refuses the second.
- Without deleting or a ref for each claim: one shared branch, where each claim is a commit on top of the last one, pushed without force. Git takes only one of two
  such pushes, and the other fetches and takes the next number. Twelve clones at once got twelve numbers. Without it all twelve took the same one.

## Why it was not built

- The simpler rival: fetch every branch before taking a number, and push the draft as soon as it has one. In the two real collisions whose times
  were looked at, the sessions' first commits were about 2 and 12 hours apart, so it would probably have caught both.
- It does not help two sessions that take a number within moments of each other. Neither of those two was such a case.
- The shared branch would have added a setting that older versions of Nen refuse, a branch that stays for good, and answers for a lost connection.
- Claims on issues were left out. They would block real work, so they need an end and somebody who clears them, and there was only one incident to
  go by.

**Look again** when two specs get the same number although the draft was pushed at once. For issues: when at least 3 of the next 200 closed
pull requests were thrown away as duplicates and had named their issue before their first commit.
