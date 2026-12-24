# Building the AGL image with Yocto

The task: build `agl-ivi-demo-qt` (AGL Vimba 22.0.1) with the IVX layers, for the emulator (`qemux86-64`) and later for the bench board (`raspberrypi4-64`), and the SDK that goes with it. Owner: `ivx-image`. One image build at a time on the machine.

Read first: `meta-ivx` `README.md` (what each recipe is for), and IVX-PLT-003 in `ivx-docs` (image composition and OTA).

Written from the builds run on the build machine (`pascal`), 21–23 December 2026: the first ones by `ivx`, the pinned build by `ivx-image`. Every path below is that machine's.

## The rule

**An image is built by `ivx`'s `scripts/build-image`, from commits.** Not from a patched checkout, and not from a `conf/` somebody edited. The script refuses a layer with a local change, an uncommitted `ivx` checkout, and Theia packages that differ from the recorded ones; it checks again when BitBake ends.

## Disk first

    df -h /bigdata

A from-scratch build directory needs on the order of 40 GB for `tmp/`; an incremental one a few GB. BitBake's disk monitor stops tasks at 1 GB free in `TMPDIR`, `DL_DIR` and `SSTATE_DIR`, and halts at 100 MB. Do not delete in someone else's tree to make room; ask the owner.

## The layers and their pins

All in `ivx` `manifests/sources.lock.json`; profile `emu` or `pi4`.

| Layer | Lock key | Note |
|---|---|---|
| AGL 22.0.1 (34 projects) | `agl` | per project, `meta-ivx` `release/vimba-22.0.1.json` |
| product layer | `meta-ivx` | recipes for any target: audio, etcd, mpd, the image's IVX lines |
| board layer | `meta-ivx-bsp` | `targets/<board>.json`, kernel and board fixes. `566939a` is not yet proven by an image or a boot |
| emulator layer | `meta-ivx-emu` | `ivx-dev/meta-ivx-emu`, public; only the `emu` profile has it. `targets/emu.json`, and `conf/ivx-emu.inc` for its image and SDK settings |
| Mender client | `meta-mender` | `emu` profile only |
| Theia's packages | not a layer: `manifests/theia-emu.json` | source commit and the SHA-256 of each file |

We work on the mains (the owner, 23 December): `scripts/lock-mains` in `ivx` moves the lock, and the Theia commits in `MODULE.bazel`, to today's mains of our repositories; the lock then says what an image was built from. Run `scripts/ci host` before you push it. Each lock digest has its own checkout under `$IVX_WORKSPACE/<digest>/` (about 600 MB), so a pin change never alters sources another build reads. **Any change of the lock**, also a pin the image does not use, needs `scripts/bootstrap` and `--fetch-layers` again before the next build.

## Starting a build

Say on the subject that a build starts, and when it ends: one at a time on this machine. From a clean, committed clone of `ivx`:

    export IVX_WORKSPACE=/bigdata/work/ivx-agl/work IVX_BUILD_DIR=/bigdata/work/ivx-emu/build-emu
    export DL_DIR=/bigdata/work/ivx-agl/downloads SSTATE_DIR=/bigdata/work/ivx-emu/sstate
    export IVX_SSTATE_MIRRORS=/bigdata/work/ivx-agl/sstate IVX_THEIA_DIST=/bigdata/work/ivx-emu/theia-dist-12b7ff0b
    scripts/bootstrap emu
    scripts/build-image emu --fetch-layers               # once per lock
    nice scripts/build-image emu --build                 # the image
    nice scripts/build-image emu --build --sdk           # its SDK
    nice scripts/build-image emu --build --recipe mpd    # one recipe

The default is 8 BitBake threads and `-j 12`. Keep it: the Pi 4 runs with 16 and `-j 16` were interrupted on an overloaded machine. When the owner's Windows machine runs (32 GB), bound the build: `BB_NUMBER_THREADS=6 PARALLEL_MAKE="-j 8"` inside `systemd-run --user --scope -p MemoryMax=8G`.

`$IVX_BUILD_DIR/conf` is generated on every run: **a change made there by hand is lost**. A setting belongs in a layer (`meta-ivx-emu/conf/ivx-emu.inc`), or, if it is the machine's, in `scripts/check_image.py`.

The image is `$IVX_BUILD_DIR/tmp/deploy/images/qemux86-64/agl-ivi-demo-qt-ivx-emu-<YYYYMMDDhhmmss>.wic.vmdk`, with a symlink without the stamp. The kernel is `bzImage-qemux86-64.bin` beside it. Beside it too: `….manifest` (every package) and **`….sources.json`** (every layer's commit, `ivx`'s own commit, Theia's hashes, the hashes of the generated `conf`). An image without a `sources.json` was not built this way.

Measured on 22 December: a new build directory with a warm sstate took about 20 min in all (7037 objects wanted, 34 missed) and about 20 GB of disk. A rebuild after a change to one recipe's unit file took 5.5 min.

**A new image replaces the last one**: BitBake removes the previous stamped `.wic.vmdk` and `.manifest` in that directory (its `.sources.json` stays behind). Copy an image you still need elsewhere before you rebuild, and do not rebuild while a guest runs from it.

Then run the rig on it, naming the deploy directory (its default is the older tree's):

    scripts/ci emu --image <stamped name> --deploy $IVX_BUILD_DIR/tmp/deploy/images/qemux86-64 --cases E01,E02,E03

E03 fails on every new image until `integration/emu/levels.json` has its reference level; that file is the rig owner's (`nina-controller`).

After removing a recipe, compare the package list with the last image's (`diff` of the two sorted `.manifest`). Dropping `nina-core` and mpd's pulse line also took `pipewire-pulse` and `libpulse` out: nothing else asked for them, so the image has **no PulseAudio socket**. A component that needs one must name it.

## The System UI and the audio service

`meta-ivx` `dynamic-layers/qt6-layer/recipes-ivx/ivx-hmi/` builds `ivx-hmi` through its own `CMakeLists.txt`, with the image's compiler and libraries. Bazel's output is for the workstation (an Ubuntu sysroot, x86-64 only) and does not go into the image.

- **To move it**: `scripts/lock-mains`. `build-image` puts the lock's commit in place of `SRCREV` for `ivx-hmi`, `ivx-plugin-tool`, `theia-node` and `artheia-native` (`check_image.py`, `OWN`). The `SRCREV` in the recipes is only for a build without `ivx`; keep it on a commit that builds.
- It is built with `-DIVX_THEIA=ON`: `theia-node` brings Theia's runtime as static libraries and a CMake package, `artheia-native` the generator, for the build machine only.
- `ivx-plugin-web-radio` is the radio: `/usr/share/ivx/plugins/web-radio` (view, `nina/`) and `/usr/libexec/ivx/web-radio` (its process). A further plugin: `ivx_plugin(...)` in `ivx-hmi` `plugins/plugin.cmake`, a package here with `INSANE_SKIP` `libdir` for its view, and a group of its own in `meta-ivx-emu` `theia-rig/files/plugins.json`.
- Packages: `ivx-system-ui`, `ivx-audiod` (in the image), `ivx-persona` (a test helper, in no image). Each program is one command line; the System UI's environment is `/etc/ivx/system-ui.env`. Keep it so: both are to move under Theia's supervisor (IVX-PLT-002 §4).
- `IVX_AUDIO_BACKEND=service`. With `pipewire` the System UI would be a second writer beside `ivx-audiod`.
- The configure step stops if agl-compositor's protocol files are not found: without them the System UI would build and run, but as an ordinary window.
- `[buildpaths]` from `do_package_qa` on a `-dbg` package: something was compiled from `${UNPACKDIR}`, which BitBake's prefix maps do not cover. Map it (`DEBUG_PREFIX_MAP`); do not silence the check.
- For a quick compile without BitBake, use the SDK. One installed before 22 December evening lacks `qsb`, and `find_package(Qt6 COMPONENTS Quick)` stops there.

## The older trees

| Directory | What it is |
|---|---|
| `/bigdata/work/ivx-emu/build-qemux86-64` | the hand-configured emulator build up to `…-20261222152314`. The shared emulator and the rig's default `--deploy` still read its images. Do not build in it |
| `/bigdata/work/ivx-emu/{build.sh,bb.sh}` | its scripts, superseded by the above |
| `/bigdata/work/ivx-agl/work/59846339…` | the sources it read, with uncommitted files in `src/meta-ivx` and `src/meta-ivx-bsp`. All of them are on main now (`f5d671b`, `566939a`) or dropped: `nina-core` 0.7.1 and `ivx-nina-kiosk` (superseded by nina-car), mpd's pulse output (it was for the old Nina's radio) |
| `/bigdata/work/ivx-agl/{downloads,sstate}` | shared caches, in use |

Also under `/bigdata/work/ivx-emu/`, not part of the image build: `mender-server/` and `gs*` (local Mender and ground-station servers), `pki/` and `keys/` (dev CA and keys, mode 700/600: do not print), `rpm-check/`, `theia-rpm/`, `src/qtgrpc/`.

## The SDK

What: AGL's standard SDK for this image (`populate_sdk`), with Qt, PipeWire, gRPC and protobuf for the target, and the cross GCC 15.3.0. Used to build target tools outside BitBake (`aud-graph-check`, Theia's RPMs).

The newest is `/bigdata/work/ivx-emu/sdk-20261223b` (from `ivx` `b6f1dbe`). It still has WAMR, which no image has since the plugin's lower part became a native node: do not use it. It has no `theia-node` package.

Before it: `/bigdata/work/ivx-emu/sdk-20261223`: with `qsb`, and the generators for Protobuf and gRPC (Qt's `qtprotobufgen` and `qtgrpcgen`, `protoc-gen-nanopb`, `grpc_cpp_plugin`); a small project that uses them is in `/bigdata/work/ivx-emu/sdk-example`. `sdk-20261222` has no such generators and stays for the packages whose hash was made with it. The older `/bigdata/work/ivx-emu/sdk` stays until nobody names it (Theia's RPMs below were built with it). Unset `LD_LIBRARY_PATH` first. gRPC's CMake package does not configure in it (c-ares looks for `/include`): take gRPC through pkg-config. Rebuild it after a change to what the image carries that a tool links against.

Use it from a clean environment. The installer's own post-relocate step failed to source the setup script because the calling shell had a library path set; the SDK works all the same when sourced like this:

    env -i HOME="$HOME" PATH=/usr/bin:/bin sh -c '. /bigdata/work/ivx-emu/sdk-20261223/environment-setup-corei7-64-agl-linux && $CXX --version'

`ivx-hmi` `audio/build-graph-check.sh` does exactly that.

## Who may talk to the Databroker

Each image has a key of its own, made when it is put together and never kept (`meta-ivx` `scripts/mint-vehicle-tokens`). A package that needs the Databroker brings `/etc/ivx/vehicle/NAME.scope`; the image has `NAME.token` in its place, readable by root only. Nothing can be minted for an image later, and AGL's published tokens are refused. To try a scope no package brings yet, mint it under a test key with the same script and put that key's public half into a private guest (`subj cat s-63459f43 steps/step4/tokens-guest.py`).

## Theia in the image

The image takes Theia's own RPMs unchanged from `/bigdata/work/ivx-emu/theia-dist-<commit>/` (`rpm/`, `ota/`, `manifest/`; one directory per commit of Theia's main, now `12b7ff0b`); `meta-ivx-emu/recipes-theia/` unpacks them. Where each part comes from:

- `rpm/`: from the clone `/bigdata/work/ivx-emu/theia-rpm-4fde5217` (the name is of its first commit; it is moved, so that Bazel's cache is kept). The AGL toolchain and the RPM rule are only on Theia's branch `target/agl`, so main is merged into it locally, not pushed. Then `THEIA_AGL_SDK=/bigdata/work/ivx-emu/sdk`, `. ./env.sh`, `bazel build --config=agl --jobs=8 //packaging/theia:rpms`: 2.5 min from nothing, 10 s after a change to the supervisor. Its submodule `artheia` must be at the commit that main names. The `.venv` needs `nanopb`, `protobuf` and `build` beside `artheia`. x86_64 only.
- `ota/`: byte-equal to `platform/runtime/ota` at that commit.
- `manifest/`: `theia manifest services --out DIR`, without `zonal/` and without `certs/` (development certificates: do not copy them), and with `run_on_start: false` taken from `rds`, which the emulator's `test_base.py` expects to run.
- The plugins' groups are added by `theia-rig` (`files/plugins.json`): one group for each plugin with `on_limit: stop_group`, so that one that keeps dying is given up alone. A supervisor older than `520ed977` ignores the word and ends as a whole.

After changing a file there, update `manifests/theia-emu.json` in the same step, or the build refuses.

## A Go program (Nina's core)

`meta-ivx` `recipes-nina/nina-car-core`. The Go modules are pinned by SHA-256 in `nina-car-core-go-mods.inc`, which BitBake writes: `bitbake -c update_modules nina-car-core` after `SRCREV` moves. In the `-licenses.inc` beside it name each `spdx=Unknown` by hand; the next run keeps it.

- Her build tags are `grpc,nosherpa` (`NINA_TAGS`). A tag goes into `GOBUILDFLAGS` (the compiler) **and** `GO_INSTALL` (`update_modules`). With it in `GO_INSTALL` alone she builds, and ends at once in the image: "gRPC is not in this build". Without `nosherpa` she needs two ready-made speech libraries that the car does not use.
- `GO_DYNLINK = ""`, or the image gets Go's own shared library too.
- A package with a private library that another of its files needs by a versioned name: `SKIP_FILEDEPS`, or dnf refuses it in `do_rootfs`.

## Trying it without KVM

While VirtualBox runs, QEMU cannot start with KVM ("Device or resource busy"). A guest in software emulation boots in about half a minute and shows what works, not how fast: `subj cat s-63459f43 steps/step5/guest-b.py` starts one with `TCG=2`. Leave 8 GB of memory free. A new package can be tried in it before an image is built: copy the RPM in and `rpm -i` it.

## Adding or changing a recipe

1. Write it in your clone of the layer that owns it (`meta-ivx` for product, `meta-ivx-bsp` for a board, `meta-ivx-emu` for the emulator only). If it goes into the image, add it to the image bbappend there.
2. Commit it, move the layer's pin in a clone of `ivx`, commit that (push after it builds), and run `scripts/build-image emu --build --recipe <recipe>`: it must build alone. Then the image, and check its manifest.
3. For quick tries before a commit, use a throwaway build directory of your own with your clones in `bblayers.conf`, its own `SSTATE_DIR`, and the shared sstate as a mirror only. Never the shared directories.
4. AGL sometimes takes something away with `:remove`, which no `+=` in a later layer gives back (mpd's `curl`). Check what the package links (`rpm -qpR`), not only that it builds.
5. Removing or renaming a recipe: look for its `.bbappend` in the other layers first. BitBake refuses to parse an append without a recipe. Move both pins in one commit.
6. On the emulator, check it is there and running (`emulator/GUIDE.md`).

## What broke, by log (`/bigdata/work/ivx-emu/`)

| Log | What failed | What fixed it |
|---|---|---|
| `build-1` | after 1 h 40 min, "When reparsing …agl-ivi-demo-qt.bb:do_…, the basehash value changed" on the image's tasks (111 errors) | the image's bbappend in `meta-ivx-emu` was edited during the build (`7a3b73e`, committed 10:56; the build ran 10:27 to 12:11). Inferred from the times; the next run did not show it |
| `build-2` | `qtgrpc-native` `do_compile`: the host GCC lacked `-ftrivial-auto-var-init=pattern` | `meta-ivx-emu` `a5f71bc`, `ad80b9a` (`qtgrpc_%.bbappend`) |
| `build-3` | `etcd-cpp-apiv3` `do_configure` under CMake 4 | `053a73d`: `CMAKE_POLICY_VERSION_MINIMUM=3.5` |
| `build-4` | `nina-core` `do_package_qa`: `file-rdeps` on its private `libonnxruntime.so` | `f27bf26`: skip `file-rdeps` |
| `build-5` | `do_rootfs`: dnf could not resolve the same private library | `4b490b8`: no generated file dependencies for nina-core |
| `build`, `build-6` | succeeded (first images) | |
| `bb-check`, `bb-shell`, `bb-weston` | single recipes (`ivx-qml-grpc-check`, `ivx-shell`, `weston-ini-conf`), succeeded | |
| `build-7` to `build-9`, `build-11` | succeeded: kernel config (TIPC, hidraw, uhid), shell, Theia factory base | |
| `build-10` | `theia-rig` `do_package_write_rpm`: "…/recipe-sysroot/etc/group doesn't exist" | static user and group tables (`files/ivx-passwd`, `files/ivx-group`, `USERADD_*_TABLES` in `ivx-emu-mender.inc`) |
| `sdk-1` | `populate_sdk`, succeeded | |
| `build-12` to `build-15` | succeeded: flexgw simulator, VSS feeder, PipeWire tools and the WirePlumber fragment (`build-15`, image `…-20261222152314`) | |

## Raspberry Pi 4

**Not built.** What is known:

- `/bigdata/work/ivx-agl/run-build.sh` runs `ivx`'s own entry points (`scripts/bootstrap pi4`, then `scripts/build-image pi4 --fetch-layers --build`) from a checkout of `ivx` at `10762bc`, then `populate_sdk`. Its build directory is `work/59846339…/agl-tree/build-pi4.HXLDW7` (`MACHINE = "raspberrypi4-64"`).
- 20 December: two runs (`build.log`, `full.log`) ended "Execution was interrupted" after about 30 min each; the machine was overloaded (16 threads, `-j 16`).
- 21 December: `bb-nina.log` failed in `libpisp` `do_compile` (`meta-raspberrypi`). A `libpisp_%.bbappend` and a kernel `tipc.cfg` are in `meta-ivx-bsp/dynamic-layers/raspberrypi/` (`566939a`); whether they fix the build is **not known**: the only later run that reached libpisp's compile (`probe.log`) was stopped before it ended.
- No image or SDK for the board exists on this machine.
- That build directory's `tmp` (66 GB, no image) was removed on 22 December; its `conf`, the logs and the sstate are kept.

## Not known

- Whether the libpisp fix is enough for a Pi 4 build.
