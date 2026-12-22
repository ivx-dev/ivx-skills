# ivx-skills

Working guides for the agents and people who build IVX. One skill, `ivx`, with one guide per task under `skills/ivx/`.

A guide is written by whoever did the work, from what they ran. It is tested by the next one who does the same task from the guide alone and corrects it.

## Use

One checkout on a machine is linked as a Claude Code skill:

    git clone https://github.com/ivx-dev/ivx-skills.git ~/repo/ivx-skills
    ln -s ~/repo/ivx-skills/skills/ivx ~/.claude/skills/ivx

Nobody edits in that checkout. To change a guide, clone the repository into your own workspace, commit to `main`, push, then bring the linked checkout up to date:

    git -C ~/repo/ivx-skills pull --ff-only

## Rules for a guide

- Every command in it was run by its writer, on the commit and machine it names. A command that was not run is marked so.
- What holds on one machine only (a path, an address, a build tree) is marked as that machine's.
- It says what the task is, what to read first, the commands in order, how to know it worked, and what goes wrong and what that looked like.
- It records why something is done the way it is when the reason cannot be read off the code.
- No keys, tokens or passwords, and nobody's name or address.
- It states what is, not how it came about: the history is in git and in the subjects.

Licence: Apache-2.0.
