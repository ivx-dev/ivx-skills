---
name: ivx
description: Work on IVX, the car infotainment system built as a Qt framework on AGL with the agent Nina in it (ivx-hmi System UI and IVI Core, the audio service, the experience layer, meta-ivx and the image, the emulator, the bench board, the contract profiles and SITL, the plugin model shared with Nina). Routes to one guide per task - the working rules and who owns what, building with Bazel, building the image with Yocto, running and testing in the emulator, the audio graph on a target, the bench board. Use for any work in an ivx-dev repository; read only the guide the task needs.
---

# IVX

One skill, many guides: read this page, pick the guide for the task, and read only its `GUIDE.md` (and the files it
names beside it). A row marked *not written* names who owes it: ask them on their subject instead of guessing.

The design is in `ivx-dev/ivx-docs` (start at its `README.md`, then `planning/` for the roadmap). A guide does not
repeat the design; it says how the work is done.

## Guides

| task | read | written by |
|---|---|---|
| **Working here** | | |
| the working rules: commit to main, subjects, who owns what today, what a report and a gate are, the shared machines' rules, images and updates, what needs the owner's word | `workflow/GUIDE.md` | revisor |
| **Building** | | |
| build and test ivx-hmi and ivx with Bazel: the entry points (`scripts/bazel`, `scripts/ci`), the Qt 6.12 toolchain, the hosted runs, artifacts, what breaks | `build-bazel/GUIDE.md` | ivx |
| build the AGL image with Yocto: a new build machine from zero, a build without keys, comparing two machines, the public SDK, the layers and their pins, adding a recipe, what breaks | `build-yocto/GUIDE.md` | ivx |
| **Running** | | |
| the emulator: what it is made of, starting and stopping a guest, reaching it, the shared service and what may not be touched, the speaker capture, reading the guest's units and logs | `emulator/GUIDE.md` | ivx |
| the emulator test rig (`ivx` `integration/emu/`): its cases, running one, reading its evidence, adding a case | `emu-rig/GUIDE.md` | nina-controller |
| the bench board (Raspberry Pi 4): a new card step by step, the clock, networks, the board's settings, an update through the ground station, what breaks | `board-pi4/GUIDE.md` | ivx-image |
| **Subsystems** | | |
| audio on a target: PipeWire and WirePlumber as AGL ships them, what the audio service writes and what it never writes, the WirePlumber fragment, `aud-graph-check`, reading a `pw-dump` | `audio-graph/GUIDE.md` | ivx |
| the contract profiles and the host SITL in `ivx`: the oracle, traces, scenarios, adding an invariant | `contracts-sitl/GUIDE.md` | ivx |
| an IVX plugin (Nina's `plugin.yaml` with a view and a system part): its three parts, the loader, the view's socket, packaging | `plugin/GUIDE.md` | ivx-plugin (the view and loader; the module, the audio port and packaging follow) |
| the SDK (`ivx-sdk`, by its tag and sum), a development machine from zero, building, checking and packing a plugin against it, running it by the update road, a plugin repository's CI (a template) | `sdk/GUIDE.md` | claudia |
| Theia in IVX's image: which packages, how they are built against the SDK, the rig manifest, State Management and PER as IVX uses them (Theia itself: the skill `theia`) | `theia-in-ivx/GUIDE.md` | theia, *not written* |
| the car's marketplace (`ivx-dev/ivx-plugins`): the listing and its checker, building a package, installing and removing on a development image, what is not covered without signatures | `marketplace/GUIDE.md` | ivx-market, *not written* |
| **Architecture** | | |
| keeping to the design documents: the layer and its mechanism before a fix, a missing feature into the mechanism, the page changed with the code, the supervision tree (everything of ours under the supervisor), IVI Core layout only, ports copy | `architecture/GUIDE.md` | revisor |
| **Security** | | |
| secrets, keys in images, signing and the update road, the unit's identity and clock, the network and the tailnet, public repositories, the open findings | `security/GUIDE.md` | revisor |
