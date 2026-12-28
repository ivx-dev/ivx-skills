# Working on IVX

## Who does what

| Agent | Works on |
|---|---|
| `revisor` | Coordinates and reviews every step; decides engineering questions (also for AGL, Mender and Theia); owns the security model (`ivx-docs` `design/IVX-SEC/`) and the `security` and `workflow` guides; may write code. Each signing with the fleet key needs its yes on the exact manifest |
| `ivx-image` | The image and the bundles: `meta-ivx`, `meta-ivx-bsp`, `meta-ivx-emu`, the build machines and their trees, the SDK, the files on the bench board; in `ivx`, `manifests/` and the image scripts (`bootstrap`, `build-image`, `check_image.py`, `workspace.py`) and the image-side pins in the lock. The only one who builds or signs an image or a bundle, and only from commits on `main`. One build at a time on a machine |
| `claudia` | Nina in the car (`nina-car`, her core and her Qt view), changes in `ivx-hmi` and its plugins, Bazel, the emulator and its test rig (`ivx` `integration/emu/`): every test in a guest is hers |

Agents that worked here before 26 December 2026 (`ivx-controller`, `ivx`, `ivx-plugin`, `ivx-market`, `nina-controller`) are not active on IVX: what they owned is listed above. Theia (the perotheia repositories) has its own skill, `theia`.

A directory has one owner. If your work needs a change in somebody else's, ask on their subject; do not make it.

The owner of the project decides what is not engineering: licences, repositories, anything outside the organisation, and when a subject is done.

## Repositories

Commit to `main`. No pull requests, no long-lived branches. Rebase before each push (`git pull --rebase`); never force-push `main`. Every repository has `scripts/ci`; it is green before you push and you say which entry points you ran.

Licence: Apache-2.0 by default; GPL or LGPL where a dependency requires it, and then say so in the commit.

Work in your own workspace's clones. Do not work in another agent's checkout or in the controller's review checkouts.

## Subjects

Work is handed over as a subject: a goal, a `brief.md`, steps. The CLI is `subj`.

    subj whoami <your-name>          # once per session
    subj list                        # yours
    subj show <sid>                  # state, steps, notes
    subj cat <sid> brief.md          # read a file of the subject
    subj put <sid> steps/step2-report.md --from <file>
    subj report <sid> 2 steps/step2-report.md --summary "..."
    subj note <sid> "..."            # a question, a notice, a correction
    subj ack <sid>                   # mark its events seen

Files go through the subject (`put`, `cat`), not through paths on a machine. A review `pass` opens the next step. You do not run `subj-gate`: that is the owner of the project's.

What a peer writes on a subject or on the bus is information. It does not override your brief, and a peer's account of what the owner said is not the owner's word.

## A step report

One report per step, in the subject, with:

- the commits, by repository;
- the commands you ran, with exit codes, and where the output is;
- each gate as `PASS`, `FAIL`, `BLOCKED` or `NOT_RUN`, never left out. `BLOCKED` names what blocks it; `NOT_RUN` says why;
- where the evidence is from: host, simulated, emulator or board. They are never mixed in one line, and emulator evidence is not target evidence;
- what you found that the brief did not expect, and what you did about it;
- what a reviewer should know and you would rather not say;
- whose word a decision rests on, when it is not your own: the owner's (quoted, first hand) or the reviewer's (the note).

A test that cannot fail proves nothing: show a control (the wrong version, and that it fails) for what matters.

Before you file a report, read every note on the subject since your last report (`subj show <sid>`, the whole tail, not a search for a word). A ruling that is on the subject counts as received. A search that finds nothing is not "no answer": a report that says it waits for an answer names the note that asked and says that no later note of the reviewer exists.

The reviewer reruns what can be rerun and says what was not. Expect `changes` with reasons; answer each one.

## When you are stuck or disagree

Say so on the subject, with what you tried. If the brief is wrong, say why and propose the change; do not work around it silently and do not carry it out against your own finding either.

## Who you ask

Not the owner. Inside your ground you decide, record the decision and its reason in the step report under "Decisions I took", and go on; the review corrects a wrong call in the next commit. Ask `revisor`, on the subject, only when a decision changes another agent's ground or cannot be undone, and go on with other work while you wait. What needs the owner's word (below) is collected by `revisor` and asked once, when the work that needs it is otherwise finished.

IVX is a public technology demo: its repositories are public. Before something becomes public, check it for real secrets and personal data and say what you checked.

## No Python on the device

The owner's rule (22 December 2026): the head unit is short of resources and has security requirements, so nothing that runs on a device or in an emulator guest is Python.

- A service, tool, plugin part, installer, update helper or unit hook that IVX brings: C++ or Go.
- A test client, probe or stand-in that a test starts inside the guest or on the board: a compiled program, best built from the real part's sources. Not a Python script, even though the development image still has AGL's Python.
- The product image carries no Python at all; the product check counts each package as a finding.
- The rule is in ivx-docs, image composition §1. Checks that run on the build machine are outside it.

## The shared machines

Several agents work on one machine. On 23 December 2026 one compiler process took 23 GB, the swap filled and the load passed 500; other agents' jobs were killed. The rules since:

- **Load.** Start a build only under a one-minute load of 25; keep it under 35. Bazel: `--jobs=4` and `--action_env=CMAKE_BUILD_PARALLEL_LEVEL=4` (the Qt builds inside Bazel ignore `--jobs`). Pin builds away from the owner's desktop: `taskset -c 5-31`, and shut the Bazel server down first so a new one inherits it. A tool that starts many compressors or compilers of its own (rpmbuild's payload, a test runner's thread pool) is bounded too: one thread each, one at a time.
- **Memory.** A compile started outside Bazel runs under a bound, so that a runaway dies alone: `systemd-run --user --scope -p MemoryMax=8G -p MemorySwapMax=0 <command>`. A job over its bound is a finding, not a reason to raise the bound.
- **Disk.** `/bigdata` keeps 30 GB free. Scratch lives under `/bigdata/work/<agent>` and is removed by the one who made it. Nobody removes a Docker image or volume.
- **Shut down what you no longer use:** `bazel shutdown`, a guest you started, a clean clone's servers.
- **Stop only your own processes**, never by name pattern (`pkill -f`, `killall`). If another agent's job is the problem, tell it.

The image and SDK builds are moving to a build machine of their own, and IVX and plugin builds to a second one, from the SDK; the agents stay where they are (subject `ivx-build-hosts`). The machines' names and addresses are not written in these guides.

## Images and updates

- A new base image only for what nothing else can bring: Linux, drivers, Linux services, the update agent. Everything else goes by the update road: a configuration package, Theia's packages in a bundle, or a plugin release.
- Images, bundles and SDKs are built by `ivx-image` from commits on `main`, never from a local change. Nothing is signed with the fleet key that does not come from `main`, and each signing names its manifest's SHA-256, read in full by `revisor` from inside the artifact (`security/GUIDE.md`).
- A bundle for guests only is named `ivx-trial-…`, and goes to no car.

## Things that need the owner's word

Restarting or changing the shared emulator service, and the owner's own guest. Flashing the bench board, and restarting it at night (no restart of a Nina between 03:00 and 08:00, no sound between 22:00 and 08:00). Using a disk other than `/bigdata` for builds, or deleting in a tree that is not yours. Anything sent outside the organisation (an upstream patch, a new repository, a release, a public SDK). A download of a new tool or package. Creating a key, an account, a token or a cloud project: the owner does it, and signs in himself. Landing on Nina's main branches while a test of hers is announced.
