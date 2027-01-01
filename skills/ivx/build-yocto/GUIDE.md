# Building the AGL image and the SDK with Yocto

The task: build `agl-ivi-demo-qt` (AGL Vimba 22.0.1) with the IVX layers, for the emulator (`qemux86-64`) and the bench board (`raspberrypi4-64`), and the public SDK for plugins. Owner: `ivx-image`, who alone builds images and bundles. One BitBake at a time on a machine.

Read first: `meta-ivx` `README.md` (what each recipe is for), IVX-PLT-003 in `ivx-docs` (image composition and OTA), and `security/GUIDE.md` (keys, signing: not repeated here).

Written from the setup of a new machine on 28 December 2026. Each step was run that day unless it says otherwise.

## The rules

- **An image is built by `ivx`'s `scripts/build-image`, from commits that are on the mains.** Not from a patched checkout, and not from a `conf/` somebody edited. The script refuses a changed layer, an uncommitted `ivx` checkout and Theia packages that differ from the recorded ones, and checks again when BitBake ends.
- **Two machines, two duties.** *The build machine* compiles and holds no key of any kind. *The signing machine* lays the test account's files into an image, for a unit of the lab alone, and signs bundles. Nothing with a key ever goes to the build machine.
- **No third-party source is fetched without the owner's yes.** `BB_NO_NETWORK = "1"` is set in the build; a missing source stops it and is listed.
- Free space: stop under 30 GB before a build; 100 GB for a new build machine. Pause while the load is over what the machine's other users need.

## A new build machine from zero

An x86-64 Ubuntu 22.04 with 28 threads, 31 GB of memory and 500 GB free was used.

### 1. Tools, from the distribution's own archive only

    sudo apt-get update
    sudo apt-get install -y --no-install-recommends chrpath diffstat gawk texinfo lz4 ninja-build zstd cpio file unzip wget \
        xz-utils socat debianutils iputils-ping rpm rpm2cpio build-essential git python3-venv python3-pip python3-pexpect \
        python3-git python3-jinja2 qemu-utils e2fsprogs acl locales

`cmake` and `protoc` must be there too. Look at `apt-get install --simulate` first: it must remove nothing. The same list installs unchanged on Ubuntu 24.04 (1 January 2027).

To run what it builds in the emulator (`emulator/GUIDE.md`), QEMU itself as well; `qemu-utils` alone has no `qemu-system-x86_64`:

    sudo apt-get install -y --no-install-recommends qemu-system-x86 qemu-utils ovmf swtpm

**Ubuntu 24.04: BitBake needs user namespaces**, which 24.04 refuses to every unconfined program
(`kernel.apparmor_restrict_unprivileged_userns = 1`). Without them it stops before parsing: "User namespaces are not usable by
BitBake, possibly due to AppArmor." 22.04 has no such restriction. The mend is the owner's decision, made with sudo, never by the
agent: an AppArmor profile that gives user namespaces to this one BitBake alone, and the system-wide setting stays as it is (do not
set the sysctl to 0). `$I` written out in full, as AppArmor takes no variables:

    # /etc/apparmor.d/ivx-bitbake
    abi <abi/4.0>,
    include <tunables/global>

    profile ivx-bitbake $I/work/*/agl-tree/external/bitbake/bin/bitbake flags=(unconfined) {
      userns,
    }

    sudo install -m 0644 ivx-bitbake.apparmor /etc/apparmor.d/ivx-bitbake && sudo apparmor_parser -r /etc/apparmor.d/ivx-bitbake

The way back, when the machine builds no more images: `sudo apparmor_parser -R /etc/apparmor.d/ivx-bitbake && sudo rm
/etc/apparmor.d/ivx-bitbake`. The profile names the path of the lock's BitBake (`work/LOCK/agl-tree/external/bitbake`): a build from
another folder is refused again, which is meant. Not tried: the error was seen on a 24.04 machine (1 January 2027), but that
machine builds no image (its images are built elsewhere), so this profile was never installed or a build run with it.

### 2. The mark that this machine has no keys

    sudo install -d -m 0755 /etc/ivx && sudo install -m 0644 /dev/null /etc/ivx/keyless

With that file, `build-image` and the image's recipe refuse to work as soon as a key is named or found (below). The environment can say `IVX_KEYLESS=1` as well; it can't unsay the file.

### 3. Folders and sources

One folder with room, `$I` below: `downloads/` (third-party sources), `sstate/` and `sstate-agl/` (build caches), `work/` (the lock's sources), `build/`, `ivx-main/` and a checkout of each plugin that has a repository of its own.

    git clone https://github.com/ivx-dev/ivx $I/ivx-main          # and the public plugins' repositories
    git clone git@github.com:ivx-dev/NAME.git $I/NAME && chmod 700 $I/NAME      # the private ones, with this machine's own ssh key

The private plugins are named in a local JSON list (`IVX_PRIVATE_LAYERS`: path, commit, recipes, settings, packages). Each must stand at just that commit, on its main, unchanged. The list for the build machine has no `IVX_NINA_FILES`. What is in no repository (a car's own pictures, for example) is a private input: a folder of 0700, its files 0600, the sums compared on both sides, and written down in the machine's notes.

### 4. The caches, from a machine that has built before

Without them everything is compiled from nothing. Not tried on this machine.

- Copy by a list, not by folder: leave out what is of an image as a whole, of a private repository, or half fetched (`*.tmp`, `*_bad-checksum*`).
- For a start the newest two of each cached package are enough (30 GB, and 25 GB of sources). The rest can follow.
- `sstate/hashserv.db` belongs to it: BitBake's table of equal results. Without it most of the cache does not match. It is written while a build runs, so copy it by SQLite's own backup, not as a file.
- With one `rsync` over one lasting connection, at low priority. Many short connections look like an attack to a guarded machine.

### 5. Start

    export IVX_WORKSPACE=$I/work DL_DIR=$I/downloads SSTATE_DIR=$I/sstate IVX_SSTATE_MIRRORS=$I/sstate-agl
    export IVX_BUILD_DIR=$I/build/emu IVX_THEIA_DIST=$I/theia-dist-COMMIT IVX_PRIVATE_LAYERS=$I/bin/emu.json
    export BB_NUMBER_THREADS=4 PARALLEL_MAKE="-j 6 -l 16"      # for 31 GB of memory: see below
    cd $I/ivx-main && scripts/bootstrap emu --check
    nice -n 15 scripts/build-image emu --build                    # the image
    nice -n 15 scripts/build-image emu --build --recipe NAME      # one recipe

**Memory decides these two numbers, not the CPUs.** The first may run as many recipes at once, each with the second's compilers, and a compiler of our C++ (Qt, protobuf) takes about half a GB. So keep threads x jobs / 2 + 4 GB under what `free -g` calls available, and look before every start. With 8 x 12 a change that rebuilt every plugin at once ran about 67 compilers and used up 31 GB: the kernel ended programs of the machine's other users, and BitBake stood still until it was ended. `-l` does not prevent it, since the load is counted later than the compilers start. The sign while it runs: `No reply from server in 30s`.

Measured, the first emulator image on the new machine with the copied caches: 10 minutes; 97% of the cached parts matched, 12 programs were compiled there (the System UI, Nina's core and view, the plugins).

For the board: `pi4` in place of `emu`, `IVX_BENCH=1`, a build folder of its own, Theia's packages for aarch64, and `--development`.

The result is in `$IVX_BUILD_DIR/tmp/deploy/images/MACHINE/`: the disk, `….manifest` (every package) and `….sources.json` (every layer's commit, `ivx`'s own, Theia's sums, whether it was built without keys). An image without a `sources.json` was not built this way. **A new image replaces the last one there**: copy what you still need first. `$IVX_BUILD_DIR/conf` is generated on every run, so a change made there by hand is lost.

## No keys: three checks, and see them refuse

| Check | Where | It refuses when |
|---|---|---|
| 1 | `build-image`, before BitBake | an `IVX_NINA_…` setting other than the wake word is in the environment or the list of layers |
| 2 | the image's recipe, last step before the disk is made | a key is named to it, or a file is in Nina's `.config` |
| 3 | `build-image`, after BitBake | `tools/nina_account.py look` finds a file in Nina's `.config` on the finished disk; no `sources.json` is written |

On a new machine see each one refuse before you trust it, with a file that says "not a key":

1. Set `IVX_NINA_PROVISION` to a folder that is not there; then a list that has `IVX_NINA_FILES`.
2. A class in `$IVX_BUILD_DIR/classes/` that adds a function to `ROOTFS_POSTPROCESS_COMMAND` and makes the file, brought in with `--recipe "agl-ivi-demo-qt -R break.conf"` (`INHERIT += "…"`). Remove both after.
3. Write such a file with `debugfs` into the data partition of a copy of the finished disk, lay it beside the image as `….wic`, and run the build again.

All three were seen refusing on 28 December 2026.

## Is it the same as on another machine?

Build the same commit of `ivx` on both. Compare the package lists; then for each package its files, modes, owners and links; then its sums. The packages lie in `tmp/deploy/rpm/`; `rpm -qp --dump` gives the files.

On 28 December: 1,474 packages, all equal byte for byte, the 12 that the new machine compiled itself among them. The other packages came from the copied cache, so for them this shows a good copy, not a second compile. On the finished disks 13 of 15,260 entries differ, all made new for each image: the vehicle tokens and their key, the build's name, the boot partition's id, the package manager's history, NSS's own check sums and the update client's first record. In the boot partition only the root partition's id differs.

## The last step, on the signing machine

An image for a unit of the lab gets the test account's files there, not in the build:

    IVX_KEYED_DIRS=FOLDER tools/nina_account.py lay LIST SOURCE UNKEYED OUT

It writes the data partition alone and checks every byte outside it. The result is a secret: 0600, on that machine and the unit only. `tools/nina_account.py look IMAGE` says whether an image has such files. Bundles are packed and signed there too: `security/GUIDE.md`.

## The public SDK for plugins

`ivx-sdk` (`meta-ivx`, `dynamic-layers/qt6-layer/recipes-ivx/ivx-sdk/`): the image's compiler, C library and Qt, and what a plugin may link, by a closed list. How it is used: `sdk/GUIDE.md`.

    IVX_KEYLESS=1 scripts/build-image emu --build --recipe ivx-sdk      # with no IVX_PRIVATE_LAYERS

The installer and its two package lists are in `tmp/deploy/sdk/`.

- The image's own SDK (`populate_sdk` of the image) holds the whole image, private plugins too. **It is given to nobody.**
- The recipe refuses to pack a program of IVX, Nina or a plugin, a service of Theia's, the kernel, or a private key. GnuTLS's library has eight published self-test keys compiled in: known by their sums, in that library alone.
- A new entry goes by the package's name, not the recipe's (`capnproto-compiler`, `libsqlite3-dev`). Look in `tmp/pkgdata/MACHINE/runtime/` first: a wrong name is found only at the end.
- Before a release: install it in an empty folder and search every file for keys, tokens, certificates other than the public roots, private names and the build machine's paths; see the search find planted ones. The security owner's yes opens each release.
- Whoever publishes it owes the sources of its GPL and LGPL packages: OpenEmbedded's `archiver` class collects them (`--runall=deploy_archives`). It unpacks every source for a while: more than 10 GB on top of the 1.6 GB that stay.

## The layers and their pins

All in `ivx` `manifests/sources.lock.json`.

| Layer | Lock key | Note |
|---|---|---|
| AGL 22.0.1 (34 projects) | `agl` | per project, `meta-ivx` `release/vimba-22.0.1.json` |
| product layer | `meta-ivx` | recipes for any target, and the SDK |
| board layer | `meta-ivx-bsp` | `targets/<board>.json`, kernel and board fixes |
| emulator and bench layer | `meta-ivx-emu` | Theia, the update client, the security zone, the car's stand-ins; the `emu` profile, and `pi4` with `IVX_BENCH=1` |
| Mender client | `meta-mender` | with the layer above |
| Theia's packages | not a layer: `manifests/theia-<target>.json` | source commit and the SHA-256 of each file |

A lock's sources are laid under `$IVX_WORKSPACE/<digest>/` (about 700 MB); a pin change never alters what another build reads. `scripts/bootstrap` and `--fetch-layers` lay them anew. Any change of the lock needs Bazel's lock file renewed with it.

## The System UI and the audio service

`meta-ivx` `dynamic-layers/qt6-layer/recipes-ivx/ivx-hmi/` builds `ivx-hmi` through its own `CMakeLists.txt`, with the image's compiler and libraries. Bazel's output is for the workstation (an Ubuntu sysroot, x86-64 only) and does not go into the image.

- **To move it**: `scripts/lock-mains`. `build-image` puts the lock's commit in place of `SRCREV` for `ivx-hmi`, `ivx-plugin-tool`, `theia-node` and `artheia-native` (`check_image.py`, `OWN`). The `SRCREV` in the recipes is only for a build without `ivx`; keep it on a commit that builds.
- It is built with `-DIVX_THEIA=ON`: `theia-node` brings Theia's runtime as static libraries and a CMake package, `artheia-native` the generator, for the build machine only.
- `ivx-plugin-web-radio` is the radio: `/usr/share/ivx/plugins/web-radio` (view, `nina/`) and `/usr/libexec/ivx/web-radio` (its process). A further plugin: `ivx_plugin(...)` in `ivx-hmi` `plugins/plugin.cmake`, a package here with `INSANE_SKIP` `libdir` for its view, and a group of its own in `meta-ivx-emu` `theia-rig/files/plugins.json`.
- Packages: `ivx-system-ui`, `ivx-audiod` (in the image), `ivx-persona` (a test helper, in no image). Each program is one command line; the System UI's environment is `/etc/ivx/system-ui.env`. Keep it so: both are to move under Theia's supervisor (IVX-PLT-002 §4).
- `IVX_AUDIO_BACKEND=service`. With `pipewire` the System UI would be a second writer beside `ivx-audiod`.
- The configure step stops if agl-compositor's protocol files are not found: without them the System UI would build and run, but as an ordinary window.
- `[buildpaths]` from `do_package_qa` on a `-dbg` package: something was compiled from `${UNPACKDIR}`, which BitBake's prefix maps do not cover. Map it (`DEBUG_PREFIX_MAP`); do not silence the check.
- For a quick compile of a plugin without BitBake, use the public SDK (`sdk/GUIDE.md`).

## Who may talk to the Databroker

Each image has a key of its own, made when it is put together and never kept (`meta-ivx` `scripts/mint-vehicle-tokens`). A package that needs the Databroker brings `/etc/ivx/vehicle/NAME.scope`; the image has `NAME.token` in its place, readable by root only. Nothing can be minted for an image later, and AGL's published tokens are refused. To try a scope no package brings yet, mint it under a test key with the same script and put that key's public half into a private guest (`subj cat s-63459f43 steps/step4/tokens-guest.py`).

## Theia in the image

The image takes Theia's own RPMs unchanged from a folder for one commit (`rpm/`, `ota/`, `manifest/`), named by `IVX_THEIA_DIST` and held against `manifests/theia-<target>.json`; `meta-ivx-emu/recipes-theia/` unpacks them. Development certificates are not copied. The plugins' groups are added by `theia-rig`. After changing a file there, update the manifest in the same step, or the build refuses.

## A Go program (Nina's core)

`meta-ivx` `recipes-nina/nina-car-core`. The Go modules are pinned by SHA-256 in `nina-car-core-go-mods.inc`, which BitBake writes: `bitbake -c update_modules nina-car-core` after `SRCREV` moves. In the `-licenses.inc` beside it name each `spdx=Unknown` by hand; the next run keeps it.

- Her build tags are `grpc,nosherpa` (`NINA_TAGS`). A tag goes into `GOBUILDFLAGS` (the compiler) **and** `GO_INSTALL` (`update_modules`). With it in `GO_INSTALL` alone she builds, and ends at once in the image: "gRPC is not in this build". Without `nosherpa` she needs two ready-made speech libraries that the car does not use.
- `GO_DYNLINK = ""`, or the image gets Go's own shared library too.
- A package with a private library that another of its files needs by a versioned name: `SKIP_FILEDEPS`, or dnf refuses it in `do_rootfs`.

## Adding or changing a recipe

1. Write it in your clone of the layer that owns it (`meta-ivx` for product, `meta-ivx-bsp` for a board, `meta-ivx-emu` for the emulator only). If it goes into the image, add it to the image bbappend there.
2. Commit it, move the layer's pin in a clone of `ivx`, commit that (push after it builds), and run `scripts/build-image emu --build --recipe <recipe>`: it must build alone. Then the image, and check its manifest.
3. For quick tries before a commit, use a throwaway build directory of your own with your clones in `bblayers.conf`, its own `SSTATE_DIR`, and the shared sstate as a mirror only. Never the shared directories.
4. AGL sometimes takes something away with `:remove`, which no `+=` in a later layer gives back (mpd's `curl`). Check what the package links (`rpm -qpR`), not only that it builds.
5. Removing or renaming a recipe: look for its `.bbappend` in the other layers first. BitBake refuses to parse an append without a recipe. Move both pins in one commit.
6. On the emulator, check it is there and running (`emulator/GUIDE.md`).

## What broke, and what it was

| What you see | Why | Do |
|---|---|---|
| "When reparsing … the basehash value changed" on the image's tasks | a layer was edited while the build ran | touch no layer that a build reads |
| a package is "neither a recipe nor a generated package" at the very end | a package list names the recipe | look the name up in `pkgdata` |
| `do_fetch` fails with `NetworkAccess` | the source is not in `downloads/` | run with `-k` to see all that are missing, then ask the owner for just those |
| "User namespaces are not usable by BitBake, possibly due to AppArmor" | Ubuntu 24.04 refuses user namespaces | the owner installs the `ivx-bitbake` profile (step 1; not tried yet) |
| "…/recipe-sysroot/etc/group doesn't exist" | a user without a fixed number | static tables (`USERADD_*_TABLES`) |
| `[buildpaths]` from `do_package_qa` | something was compiled outside the prefix maps | map it (`DEBUG_PREFIX_MAP`); don't silence the check |
| a loop that waits for BitBake never ends, or a start says "another build runs" | `pgrep -f` finds the shell that has the pattern in its own command | write `bitbak[e]`, or put the loop in a file |
| the disk fills up over weeks | `tmp/cache/bb_cache.dat.*`: one of half a GB for each changed setting | only the newest is read; the others can go |
| a kernel in the SDK | `systemd` recommends modules of it | `PACKAGE_EXCLUDE` |
