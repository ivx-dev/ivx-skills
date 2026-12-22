# The contract profiles and the host SITL

The task: change or check IVX's native control contract (IVX-API-001's profiles in `ivx-docs`), run the host and
native SITL in `ivx` that hold the code to it, read their traces, and add an invariant or a scenario so that breaking
it fails a test. Running the same binaries on the emulator is `emu-rig/GUIDE.md` (case E07); building with Bazel in
general is `build-bazel/GUIDE.md`.

Read first: `ivx-docs` `architecture/interfaces/v0.2/README.md` (the rulings D1–D10, D4a, D6a and what each changed),
`ivx` `sitl/native/README.md` (what runs, the cases, the scenarios, the transport table) and `ivx`
`integration/README.md` (the eight host traces).

Written by `ivx` from what it ran on the build machine (`pascal`), 22 December 2026: `ivx-docs` at `8749f23`
(profile v0.2 as locked, `4158d2d`), `ivx` at `d623acd`. Paths in it are that machine's.

## Three layers, three checks

| Layer | Where | Run | What it proves |
|---|---|---|---|
| The contract profile: the model (`package.art`, `component.art`), its lock, the Python oracle and one regression test per ruling | `ivx-docs` `architecture/interfaces/v0.2/` | `check.sh` there | The rulings hold in the model and in the oracle, and each one is needed (mutations) |
| The host replay: the eight M0 traces through the attention simulator | `ivx` `integration/` with `ivx-hmi` `experience/attention/replay.py` | `scripts/ci host` | The expected M0 traces, unchanged since G0 |
| The native SITL: the five generated nodes on Theia threads in one process, the integrated scenarios with doubles | `ivx` `sitl/native/` | `scripts/ci sitl` | The C++ follows the profile over an ordered, lossless in-process channel |

Nothing in the three shows TIPC between processes, pg broadcast, real-time behaviour, a real radio or AGL on the
board. Say so in a report that cites them.

## The contract profile (`ivx-docs`)

v0.1 is frozen: its lock digest is pinned by G0 evidence, and `check.sh` keeps checking it. v0.2 is v0.1 with the
rulings applied. Profile changes are ivx-controller's decision on a subject; by its ruling there is no v0.3 in M0, and
the audio and vehicle messages wait for M1 (`provisional.hh` below).

`ivx`'s `scripts/ci host` runs it (and v0.1's) at the locked `ivx-docs` revision, as the checks `protocol` and
`protocol-v0.2`. To run it on an `ivx-docs` checkout you are changing, use the locked Artheia (`d210760`) and the
integration work area's Python, which has `protobuf` (`protoc` is the system's). With `W` the work area
(`IVX_WORKSPACE`, default `../.ivx-work` beside `ivx`), from the `ivx-docs` root:

    A=$(ls -d "$W"/*/src/artheia | head -1)          # every bootstrap's copy is the locked d210760
    E=$(ls -d "$W"/env-*/bin | head -1)
    PATH=$E:$PATH PYTHONPATH=$A sh architecture/interfaces/v0.2/check.sh

From the `ivx-docs` root: exit 0 in 9 s, "Ran 31 tests … OK", 26 mutations killed, "14 of 14 v0.1 defects
reproduced", "IVX-API-001 v0.2: all checks passed". It stops at the first failure; the README lists its six steps.

A ruling is five things, and a change that leaves one out is not done:
1. the model change in `package.art` or `component.art`, and the regenerated `contract.lock` (the diff in `check.sh`
   fails until it is committed);
2. the oracle change in `test_protocol.py`;
3. a regression test named `test_dN_…` that fails without it;
4. an entry in `mutate.py` (name, test, original text, mutated text) that reverts it and must be killed;
5. a row in the README's table; where the model itself can be checked, a function in `rulings.py`, which must fail on
   v0.1's graph (`v01_check.py`).

An amendment to a profile already in use (D4a, D6a) is recorded in the README in place, with its date and who
confirmed it. A question about what Theia's transport does goes to theia on s-e6ae0573; D4a was confirmed from its
dispatch code that way.

## Moving the pin into `ivx`

`ivx` takes `ivx-docs` from `manifests/sources.lock.json` (the `ivx-docs` sha; the Bazel extension reads it by
`lock_key`). The profile directory is named in three places: `bazel/overlays/ivx_docs.BUILD` (`API = …`),
`sitl/BUILD.bazel` and `sitl/native/BUILD.bazel` (its `contract.lock`). `//sitl:source_lock_test` checks that the
lock and the Bazel pins agree, and the native build asserts the 17 dispatch IDs against the lock. A contract change
then usually needs `handlers.cc`, the write-once `impl/*_state.hh`, `main.cc` and `mutate.py`, in one commit
(`ac0a5bc` is a worked example). `ivx-hmi` does not read `ivx-docs` itself: it pins `ivx` (`git_override` in its
`MODULE.bazel`), so it sees the change when that pin moves.

## The host replay (`scripts/ci host`)

    cd ivx && IVX_WORKSPACE=<work dir> nice scripts/ci host

Exit 0 in 26 s with a warm work area. It bootstraps the locked sources, runs the host checks (the workspace's and
the rig's unit tests, both profiles' `check.sh`, the L8 policy and its fuzz test) and replays the eight traces in `integration/scenarios/m0.json` against `integration/expected/m0.json`.
Each run writes `reports/runs/<run_id>/host.json` and `traces.jsonl`; `reports/traces.jsonl` mirrors the last one.

`reports/traces.jsonl` is `b0dc1b37…` and has not changed since G0: the replay still drives the v0.1 oracle. A
change that moves it is a change to G0 evidence; say so on s-0706371c (trace invariants) before pushing it.

## The native SITL (`scripts/ci sitl`)

    cd ivx && IVX_WORKSPACE=<work dir> nice scripts/ci sitl
    scripts/bazel run //sitl/native:stack            # one run, its trace on stdout
    scripts/bazel run //sitl/native:scenarios        # the integrated scenarios
    scripts/bazel build //sitl/native:scaffold       # the whole generated tree, under bazel-bin/sitl/native/scaffold

`scripts/ci sitl` exits 0 in 3 s warm. It checks the lock, builds `stack` and `scenarios` with the pinned GCC 15.3.0
(and fails on any other compiler in `.comment`, a dynamic libstdc++, a Python or Qt dependency, or a loader other
than `/lib64/ld-linux-x86-64.so.2`), runs `//sitl:host` (the lock checks, the L8 policy tests and `oracle_test`,
which runs `ivx-docs`' oracle against the Bazel-generated descriptors and fails on any count but 31), `stack_test` and `scenario_test`, then runs each copied ELF
twice with an empty environment through the SDK's loader and compares the two outputs byte for byte. It keeps:

| File | Today | Last line |
|---|---|---|
| `reports/sitl/trace.jsonl` | 48 lines, `7e522eda…` | `{"result":"PASS","scope":"native-local"}` |
| `reports/sitl/scenarios.jsonl` | 21 lines, `50e21543…` | `{"result":"PASS","scope":"integrated-host","run":"S01 S02 S05 S06"}` |
| `reports/sitl/elf.txt` | the ELF's dynamic section, compilers and loader | |

A trace line is a case header (`{"case":"handoff"}`) or a stage with the values it checked
(`{"stage":"effect","request":1001,…}`). No hash is checked in CI: the run compares itself with itself. When a trace
changes on purpose, post its new sha256 and line count on s-0706371c, saying which lines are new and that the old ones
are unchanged.

What is generated and what is ours: gen-fc, gen-routing and the codec come out of Bazel and are never written into
the tree. Ours are `handlers.cc` (the five nodes' behaviour), `impl/*_state.hh` (their state, write-once), `fixture.hh`,
`rig.hh` (the rig the two drivers share: barriers, `check`, `counts`, `withdraw`), `main.cc` (the protocol cases) and
`scenarios.cc` (the scenarios and their doubles). The doubles only deliver input and read; none sets a node's state.

### The scenarios and their doubles

`scenarios.cc` runs IVX-IMP v0.2 §5.0: S01, S02, S05 and S06 PASS; S03, S04, S07 and S08 print NOT_RUN with the
milestone from `integration/m0-audit.md`. `scripts/ci sitl` fails if any of the eight lines is missing.

- Nina's double speaks her own panel stream, `nina/panel.proto` from fsttm-live, unchanged (a genrule checks its
  sha256 `49064afd…`). `nina/panel.options` bounds it for nanopb; `Element.switch` is a C keyword and is skipped
  (`FT_IGNORE`). A new revision of her schema is taken only after `ivx-docs` `research/nina/automotive-split.md` has
  audited it.
- S05 (audio) and S06 (vehicle) use `provisional.hh`: hand-written messages that follow the v0.2 rulings, named
  provisional, to be lifted into the profile in M1. `provisional.hh` checks at compile time that every route to the
  gateway is a read or a subscription (IVX-VEH is read-only).

## Adding an invariant

1. If it is a rule of the contract, it starts in `ivx-docs` as a ruling (above), not in `ivx`.
2. In `ivx`, a protocol case is a function in `main.cc`, called from `main()` before the PASS line; a scenario rule
   goes into its scenario in `scenarios.cc`. Print a case header and one stage line per thing checked; use `check()`
   (it aborts with the message) and `rig.counts()`; reach a node's state only through `read()` after a barrier.
3. Add the mutation that breaks it to `sitl/native/mutate.py`: `(name, file, old text, new text, test)`, with the test
   `stack_test` for the cases or `scenario_test` for the scenarios. `old` must occur exactly once.
4. Run `python3 sitl/native/mutate.py` from the `ivx` root with `IVX_WORKSPACE` set. It builds once per mutation and
   restores each file. Every mutation must be killed. A mutation that breaks the build counts as caught, and the log
   gives the compiler's error. On 22 December: 36 of 36 killed in 64 s with a warm cache. It is not in CI; run it before each step
   report and give its result in the report.
5. A mutation that survives means the test does not look at the rule. Strengthen the test, not the mutation (S01's
   receipt check and S06's reverse-speed row were made that way).
6. Write the case or the rule into `sitl/native/README.md`, and post the new trace hash on s-0706371c.

## What breaks

- `-Werror` with `-Wextra -Wpedantic`: aggregate-initialised doubles trip `-Wmissing-field-initializers` (give them
  constructors), and `snprintf` into a short array trips `-Wformat-truncation` (VSS paths need 64 bytes).
- nanopb: `<Msg>_fields` is a macro for `&<Msg>_msg`; for the field count use `<Msg>_msg.field_count`. A field named
  with a C keyword needs `FT_IGNORE` in the options file.
- A proto that imports `google/protobuf/empty.proto` needs it from the pinned protoc archive
  (`@protoc_linux_x86_64//:include/google/protobuf/empty.proto`) and its own `.pb.c`.
- `check.sh` with the system's Python fails on `import artheia` or `protobuf`: use the work area's environment and
  the locked Artheia, as above.
- The lock: `--lockfile_mode=error` everywhere. A new Bazel dependency fails until `MODULE.bazel.lock` is regenerated
  and committed with it (`build-bazel/GUIDE.md`).
- On an AGL image the binaries need the target's loader, `/usr/lib/ld-linux-x86-64.so.2`, not `/lib64`, which the
  image does not have; E07 runs them through it.
