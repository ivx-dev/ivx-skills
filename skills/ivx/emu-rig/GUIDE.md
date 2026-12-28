# The emulator test rig

The task: run IVX system test cases against a named image build on the emulator (or against the bench board), read
what each case left behind, and add a case. The rig is `ivx` `integration/emu/` (`run.py`, `targets.py`,
`evidence.py`, `results.py`, `cases/`), called as `scripts/ci emu`. Its subject is s-223d3b6a (ivx-sitl-emu); a case
to add goes there. The emulator itself (QEMU, the panel, the shared instance) is `emulator/GUIDE.md`.

Read first: `ivx` `integration/emu/README.md` (what a run does, the four statuses, the evidence tree, the cases) and
`integration/emu/PORTS.md` (the rig's port slots, apart from the shared instance's).

Written by `nina-controller` from what it ran on the build machine (`pascal`), 22 December 2026, `ivx` at `d623acd`;
kept by `claudia` since 28 December, who runs the rig and the guests now.
Paths in it are that machine's. A first run from this page alone, by `ivx-image` the same evening, worked as written.

## Before the first run

The rig runs only on the build machine: it needs KVM and the image builds. It is not part of GitHub CI.

`ivx` is public, so where this machine keeps the builds is never in it. Put them in the ignored
`integration/emu/local.env` (or the environment, which wins):

    IVX_DEPLOY=<the emulator build's deploy directory>       # holds <image>.wic.vmdk and the kernel beside it
    IVX_ARTIFACTS=<the built tools' directory>               # artifacts/ivx-hmi/<commit>/<name> and <name>.sha256

`ivxemu` (the emulator's library the rig boots with) is in `integration/emu/ivxemu/`; its own places (`IVXEMU_HOME`
or `IVXEMU_VM`…) are read the same way, see `emulator/GUIDE.md`. With either unset, a VM run is NOT_RUN and says
which variable is missing. Nothing is guessed.

The rig's own logic has unit tests that need no VM. Run them after any change to the rig:

    cd ivx/integration/emu && python3 -m pytest -q tests      # 334 passed, 17 skipped, 64 s (0eecf1d, 28 December)

## Running cases

From the `ivx` checkout:

    ls -t "$IVX_DEPLOY"/*.wic.vmdk                                     # which builds there are
    scripts/ci emu --image agl-ivi-demo-qt-ivx-emu-20261222152314 --cases E01,E05,E06 --boots 1

Run as written above on `d623acd`: 14 s in all, exit 0.

    boot 1 E01 PASS
    boot 1 E05 BLOCKED ivx-hmi System UI not in the image (looked for binary ivx-system-ui, unit *system-ui*.service, …)
    boot 1 E06 BLOCKED nina-car-core and nina-car not in the image (looked for binary nina-car-core, …)
    reports/emu/20261222T192428Z-agl-ivi-demo-qt-ivx-emu-20261222152314

- **`--image NAME`** is a build's name. A short name that links to a stamped build is recorded as the stamped one.
  An image that doesn't resolve makes every case NOT_RUN.
- **`--boots N`** (default 3): PASS means N boots in a row passed. One boot is for trying a case; a step report uses
  the default.
- **`--cases`**: E01 to E18 (`cases/e01_boot.py` to `e18_slice.py`), see README's table. Each boot is a fresh VM on a throwaway overlay, so cases can't leak
  into each other across boots.
- **`--artifact NAME=PATH@COMMIT`**: a tool a case needs (`aud-graph-check` for E02 to E04, `scenarios` for E07).
  Without it the rig takes the newest `artifacts/ivx-hmi/<commit>/NAME` whose `.sha256` matches, and the case is
  NOT_RUN when there is none. The tool is copied into the guest's `/tmp/ivx-sitl/` and checked there by its hash.
- **`--target board:USER@HOST`** runs the same cases on the bench board (E03 is VM-only; E04 is the board's). Who
  owns the board and how to reach it: `board-pi4/GUIDE.md`.
- **`--prepare "shell line"`** alters the target after each boot, before the cases. It's only for showing that a case
  can go red. It is recorded in `run.json`, and the run's folder ends in `-ALTERED`.

Exit 0 only when every case is PASS or BLOCKED.

## How to know it worked, and reading the evidence

`reports/emu/<stamp>-<image>/` (git-ignored). Start from:

1. `run.json`: which image (vmdk, kernel and its sha256), which commits (runner, emulator), which artifacts (path,
   sha256, commit), `--prepare`, the summary.
2. `<case>/result.json`: the status, with the counts and the first reason.
3. `<case>/boot-<n>/outcome.json`: each check, with its detail.
4. `<case>/boot-<n>/commands.jsonl`: every command, `where` host or target, argv, exit code, seconds. When a check
   surprises you, the command that produced it is here.

Then the case's own files: `target-journal.txt`, `target-pw-dump.json` and `host-speaker.wav` for sound cases, and
`host-screen.png` for screen cases. The `host-` and `target-` prefixes say which side produced a file.

A step report puts on the subject: `run.json`, every `result.json`, and one boot's full evidence for each case.

## Adding a case

A module in `cases/` with `ID`, `TITLE`, `TARGETS` (`{"vm"}`, `{"board"}` or both), `NEEDS` (artifact names),
`SOUND`, `SCREEN` and `run(ctx) -> Outcome`. Register it in `cases/__init__.py` (`MODULES`, `ORDER`). Model it on
`e01_boot.py`, the shortest:

- It reaches the target only through `ctx.target.ssh(ctx.rec, cmd)`, `put`, `get`. The recorder `ctx.rec` writes
  `commands.jsonl`; a command run any other way leaves no evidence, and the case is not checkable.
- Its artifacts are `ctx.artifacts[name]`, a path in the target, already checked by hash.
- It returns `Outcome.of([check(name, ok, detail), …])`, with `blocked=` when what it needs is absent. That absence is
  **looked for**, with `cases/absence.py` `look(ctx, binaries=…, unit_patterns=…, paths=…)`, and the result says what
  was looked for (E05, E06). "Not found" is never assumed.
- Then a unit test in `integration/emu/tests/` for its logic on recorded output, a VM run with `--boots 1`, and a
  `--prepare` run that turns it red. Then send it on s-223d3b6a.

## What goes wrong

| What you see | Why | What to do |
|---|---|---|
| Every case NOT_RUN, "where the image builds are is not set: IVX_DEPLOY …" | `local.env` missing in this checkout (it's ignored by git, so a fresh clone has none) | Write it as above |
| Every case NOT_RUN, "image … not found as …", or "no kernel beside the image" | the build's name is wrong, or the build was cleaned | `ls -t "$IVX_DEPLOY"/*.wic.vmdk` |
| E02 to E04 NOT_RUN, artifact missing | no `aud-graph-check` whose `.sha256` matches under `IVX_ARTIFACTS`, or the build is another machine's (E04 needs aarch64) | Pass `--artifact NAME=PATH@COMMIT`, or ask its owner (ivx-plugin) for the build |
| A FAIL you want to look into | — | The last failing boot's disk is kept in `reports/emu/last-failed-overlay/` (`FROM` names its run). Boot it read-only, never over the shared instance |
| NOT_RUN, "no free slot of … (PORTS.md)" | other rig runs hold every slot | Wait for them, or see `PORTS.md`. Never stop `ivxemu.service`: it is shared, and the rig never touches it |
| NOT_RUN, `FileNotFoundError … vm-events.jsonl` | two runs started in the same second share a run directory, and one removes the other's | Start them a second or more apart |
| E03 FAILs on some boots, "prompt granted by AUD", levels 0.0000 | from `…-20261222192532` on the image's own `ivx-audiod` writes volumes too | Until the case stops it itself: `--prepare 'systemctl stop ivx-audiod'` |

Why it's built this way:

- **No path of this machine in `ivx`:** the repository is public.
- **Host keys off for the guest:** the emulator's guest is a throwaway on 127.0.0.1; images from 24 December on take
  root only with the emulator's key (`IVXEMU_SSH_KEY`), older ones with no password. The board keeps normal host-key
  checking.
- **PASS needs N boots in a row:** a check that passes once in three is a flake, and is reported as FAIL with its
  counts.
