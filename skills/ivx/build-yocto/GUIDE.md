# Building the AGL image with Yocto

The task: build `agl-ivi-demo-qt` (AGL Vimba 22.0.1) with the IVX layers, for the emulator (`qemux86-64`) and later for the bench board (`raspberrypi4-64`), and the SDK that goes with it. Owner: `ivx-image`. One image build at a time on the machine.

Read first: `meta-ivx` `README.md` (what each recipe is for), and IVX-PLT-003 in `ivx-docs` (image composition and OTA).

Written by `ivx` from the builds it ran on the build machine (`pascal`), 21–22 December 2026. Every path below is that machine's.

## Disk first

`/bigdata` held 20 GB free (98 % used) on 22 December. An incremental image build needs a few GB in `tmp/`. A from-scratch build of the emulator tree needs on the order of 60 GB (41 GB `tmp`, 18 GB `sstate`, measured). Check before you start:

    df -h /bigdata

BitBake's disk monitor stops tasks at 1 GB free in `TMPDIR`, `DL_DIR` and `SSTATE_DIR`, and halts at 100 MB. Do not delete in someone else's tree to make room; ask the owner.

## The layers and their pins

| Layer | Where the build reads it | Pinned by |
|---|---|---|
| AGL 22.0.1 (oe-core, meta-agl, meta-agl-demo, meta-qt6, meta-openembedded, meta-flutter, meta-selinux, …) | `/bigdata/work/ivx-agl/work/59846339…/agl-tree` | the `ivx` source lock that produced that work directory (key `agl`, AGL-repo `afc93a6`); per project, `meta-ivx` `release/vimba-22.0.1.json` (34 projects, all checked on 22 December: at their pin and clean) |
| `meta-ivx` (product layer) | `/bigdata/work/ivx-agl/work/59846339…/src/meta-ivx` | `4861c76` **plus uncommitted files**, see below |
| `meta-ivx-bsp` (board layer) | `…/src/meta-ivx-bsp` | `5885132` plus an uncommitted `layer.conf` change and a `dynamic-layers/raspberrypi` (libpisp, kernel `tipc.cfg`) |
| `meta-ivx-emu` (emulator layer) | `/bigdata/work/ivx-emu/meta-ivx-emu` | local git, **no remote**; head `fdc3c6d` |
| `meta-mender-core` | `/bigdata/work/ivx-emu/layers/meta-mender` | a shallow clone of branch `wrynose` at `d26bb90` (that branch's head on 22 December, no tag); recorded in no repository |

`59846339…` is the digest of an older `ivx` `manifests/sources.lock.json`. The directory was made by `ivx`'s `scripts/bootstrap pi4` with `IVX_WORKSPACE=/bigdata/work/ivx-agl/work`. It does **not** follow `ivx` main: the current lock is a different digest, and the image reads this one.

### Why the build's `meta-ivx` differs from `main`

The image is built from the work directory's `meta-ivx` checkout, not from a clone of `ivx-dev/meta-ivx` main. Changes were copied into that checkout by hand to build them before (or instead of) committing:

| In the build tree, uncommitted | What it is | Where it belongs |
|---|---|---|
| `conf/layer.conf` (+`BBFILES` for `recipes-*`, `BBFILES_DYNAMIC` for `agldemo` and `openembedded-layer`) | lets the layer carry recipes and dynamic bbappends | on main since `98aff5d` (for `agldemo`); the `openembedded-layer` line is not |
| `recipes-hmi/ivx-nina-kiosk` | Nina in kiosk mode (QtWebEngine). Superseded: her view is the native nina-car window | not to go to main as it is |
| `recipes-nina/nina-core` (0.7.1) | Nina's core | not on main |
| `recipes-support/ivx-etcd`, `dynamic-layers/openembedded-layer/…/etcd-cpp-apiv3_%.bbappend` | the single local etcd for Theia PER | not on main |
| `dynamic-layers/agldemo/recipes-multimedia/musicpd/mpd_0.24.%.bbappend` | mpd for the radio | not on main |
| `dynamic-layers/agldemo/recipes-platform/images/agl-ivi-demo-qt.bbappend` | adds `nina-core ivx-nina-kiosk ivx-etcd etcd-cpp-apiv3 grpc protobuf nanopb-runtime kernel-module-tipc` and `wireplumber-config-ivx-aud` | the last line is on main (`98aff5d`); the rest is not |
| `recipes-multimedia/wireplumber/…`, `dynamic-layers/agldemo/recipes-demo/agl-service-audiomixer/…` | the audio service's WirePlumber fragment and hook; audiomixer disabled | byte-equal to main `98aff5d` |

The emulator build removes `ivx-nina-kiosk` in `local.conf` (`IMAGE_INSTALL:remove`), so the kiosk recipe is parsed but not installed. Sorting this tree out is an item of M0 close step 5 (`s-5d76309d`); until then, a change to `meta-ivx` reaches the image only by being copied into this checkout.

**The copy step, as it was done for the WirePlumber fragment** (meta-ivx `98aff5d`): commit and push in your own clone of `meta-ivx`, then copy the new files to the same paths under `…/59846339…/src/meta-ivx/`, and for an image line append it to the build tree's `dynamic-layers/agldemo/recipes-platform/images/agl-ivi-demo-qt.bbappend` instead of replacing that file. Then compare (`cmp`) each copied file with your commit; a reviewer will.

## The two build trees

| Directory | What it is |
|---|---|
| `/bigdata/work/ivx-emu/` | **The emulator image.** `build.sh`, `bb.sh`, `build-qemux86-64/` (conf, `tmp/` 41 GB), `sstate/` (18 GB), `meta-ivx-emu/`, `layers/meta-mender`, `sdk/` (installed SDK, 5.5 GB), `theia-dist/` (Theia's RPMs the image takes), `artifacts/` (built tools), `emu/` (the emulator itself, see `emulator/GUIDE.md`), `build-N.log` (history) |
| `/bigdata/work/ivx-agl/` | **The Pi 4 attempt and the shared caches.** `downloads/` (35 GB, `DL_DIR` for both trees), `sstate/` (2.3 GB; a local sstate mirror for the emulator tree), `work/59846339…/` (agl-tree, src, and `agl-tree/build-pi4.HXLDW7/`), `run-build.sh`, `full.sh`, `bb.sh`, logs |

Also under `/bigdata/work/ivx-emu/`, not part of the image build: `mender-server/` and `gs*` (local Mender and ground-station servers), `pki/` and `keys/` (dev CA and keys, mode 700/600: do not print), `rpm-check/`, `theia-rpm/`, `src/qtgrpc/`.

## Starting a build (emulator)

    nice /bigdata/work/ivx-emu/build.sh > /bigdata/work/ivx-emu/build-16.log 2>&1

`build.sh` sets the environment (shared `DL_DIR`, the tree's own `SSTATE_DIR`, sstate mirrors: the local `/bigdata/work/ivx-agl/sstate` then AGL's public Vimba mirror, `rm_work`, `BB_NUMBER_THREADS=8`, `PARALLEL_MAKE=-j 12`). On first use it runs `aglsetup.sh -m qemux86-64 … agl-demo agl-prhash-public`, adds the three IVX layers and appends to `local.conf`. Then it runs `bitbake agl-ivi-demo-qt`. It prints `start …` and `image exit <rc> …` and lists the `.wic*` files. Number the log after the last `build-N.log`.

One recipe, or any BitBake command, in the same environment:

    /bigdata/work/ivx-emu/bb.sh <recipe>            # e.g. bb.sh wireplumber-config-ivx-aud

How it worked: `image exit 0`, and a new `build-qemux86-64/tmp/deploy/images/qemux86-64/agl-ivi-demo-qt-ivx-emu-<YYYYMMDDhhmmss>.wic.vmdk` (about 1.6 GB), with the symlink `agl-ivi-demo-qt-ivx-emu.wic.vmdk` pointing to it. The kernel is `bzImage-qemux86-64.bin` in the same directory. To see that a package is in it, read `…/images/qemux86-64/agl-ivi-demo-qt-*.manifest`.

Times measured: the first build of the tree took 1 h 40 min (most from AGL's sstate mirror). An image rebuild after a recipe change takes 3–7 min (`build-12` to `build-15`).

`local.conf` additions that matter (in the tree, not in any repository): `IMAGE_INSTALL:remove = "ivx-nina-kiosk"`, `BB_PRESSURE_MAX_MEMORY = "20000"`, `SDKIMAGE_FEATURES = "dev-pkgs"`, the SDK's extra host and target tasks (protobuf and gRPC compilers; grpc, protobuf, abseil, openssl, c-ares, re2, zlib, nftables, nanopb dev packages), `THEIA_DIST`, `require conf/ivx-emu-mender.inc`, `IMAGE_ROOTFS_EXTRA_SPACE = "1048576"`, and `meta-mender-core` in `bblayers.conf`.

**`build.sh` alone does not recreate this build directory.** Of the settings above it writes only the first two (and `BB_HASHSERVE_DB_DIR`). The rest was added to `conf/` by hand on 21 December, and `build.sh` leaves an existing `conf/` alone. Keep `conf/` until the configuration comes from a repository (`s-63459f43` step 2).

**Do not edit a layer while a build runs.** `meta-ivx-emu` is read in place, and a changed file ends the build with "the basehash value changed" (`build-1`, below).

**The log does not say that a layer is dirty.** It prints each layer's commit only, so `build-15.log` names `meta-ivx` `4861c76` and nothing of the uncommitted files. Run `git status` in the layers yourself and note it with the image.

Keep the thread counts. The Pi 4 runs with 16 threads and `-j 16` were interrupted while the machine was overloaded (below).

## The SDK

What: AGL's standard SDK for this image (`populate_sdk`), with Qt, PipeWire, gRPC and protobuf for the target, and the cross GCC 15.3.0. Used to build target tools outside BitBake (`aud-graph-check`, Theia's RPMs).

Produced with `bb.sh agl-ivi-demo-qt -c populate_sdk` (`sdk-1.log`); the installer lands in `build-qemux86-64/tmp/deploy/sdk/agl-glibc-x86_64-agl-ivi-demo-qt-corei7-64-qemux86-64-toolchain-22.0.1.sh` (1.2 GB). Installed at `/bigdata/work/ivx-emu/sdk` by running that installer (`sdk-install.log`). Its `version-*` file reads AGL 22.0.1, metadata `0f03c732`.

Use it from a clean environment. The installer's own post-relocate step failed to source the setup script (in `sdk-install.log`, "Failed to source … with status 1") because the calling shell had a library path set; the SDK works all the same when sourced like this:

    env -i HOME="$HOME" PATH=/usr/bin:/bin sh -c '. /bigdata/work/ivx-emu/sdk/environment-setup-corei7-64-agl-linux && $CXX --version'

`ivx-hmi` `audio/build-graph-check.sh` does exactly that. Rebuild the SDK after a change to what the image carries that a tool links against.

## Theia in the image

The image takes Theia's own RPMs unchanged from `/bigdata/work/ivx-emu/theia-dist/rpm/` (`theia-runtime`, `theia-services` 0.3.2), plus `ota/` and `manifest/`. They were built in a theia checkout with `bazel build --config=agl //packaging/theia:rpms` against this SDK (`theia-agl-1.log`, `theia-agl-2.log`). The recipes in `meta-ivx-emu/recipes-theia/` unpack them (`theia-dist.inc`). The checkout is `/bigdata/work/ivx-emu/theia-rpm`, branch `target/agl` at `8271ece`: five commits that were not on `origin` on 22 December. The packages are x86_64 only.

## Adding or changing a recipe

1. Write it in your clone of the layer that owns it (`meta-ivx` for product, `meta-ivx-bsp` for a board, `meta-ivx-emu` for the emulator only). Commit.
2. Get it into the tree the build reads: `meta-ivx-emu` is read in place; for `meta-ivx`, the copy step above.
3. `bb.sh <recipe>`: it must build alone.
4. If it goes into the image, add it to the image bbappend, then `build.sh` and check the manifest.
5. Removing or renaming a recipe: look for its `.bbappend` in the other layers first (`meta-ivx-emu` appends to `nina-core` and `ivx-etcd` of `meta-ivx`). BitBake refuses to parse an append without a recipe.
6. On the emulator, check it is there and running (`emulator/GUIDE.md`).

## What broke, by log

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
- 21 December: `bb-nina.log` failed in `libpisp` `do_compile` (`meta-raspberrypi`). A `libpisp_%.bbappend` and a kernel `tipc.cfg` exist uncommitted in the build tree's `meta-ivx-bsp/dynamic-layers/raspberrypi/`; whether they fix the build is **not known**: the only later run that reached libpisp's compile (`probe.log`) was stopped before it ended.
- No image or SDK for the board exists on this machine.
- That build directory's `tmp` holds 66 GB without having finished an image, so a Pi 4 build does not fit in what `/bigdata` has free (20 GB).

## Not known

- Whether a clean clone of the pushed layers at their current heads reproduces the emulator image. It cannot today: `meta-ivx-emu` has no remote, and part of `meta-ivx` is uncommitted (above).
- Whether the libpisp fix is enough for a Pi 4 build.
