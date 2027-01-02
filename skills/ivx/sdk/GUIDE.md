# The SDK, a development machine, and a plugin's package

The task: build a plugin of the car on a machine of your own, check it and pack it, and know how it gets to a fleet's
depot and what is never done from that machine.

Written by `claudia`, 28 December 2026, from `ivx-hmi` main `6057246` (the plugin's build: `ec17d2a`) and `meta-ivx`'s `ivx-sdk` recipe (`dynamic-layers/qt6-layer/recipes-ivx/ivx-sdk/ivx-sdk.bb`,
branch `sdk-wip`). Each command carries its state: **run** (tried that day, with the image's own SDKs of 27 December for `emu` and `pi4`, AGL 22.0.1,
Qt 6.12.0, GCC 15.3.0). Since 28 December 2026 `ivx-sdk` has releases. A plugin's release from start to end is `ivx-docs`
`design/IVX-PLT/IVX_Plugin_Release_v0.1.md`; the rules are `security/GUIDE.md` (The SDK, development machines and a plugin's release); a plugin's own
parts are `plugin/GUIDE.md`.

## Which SDK

| SDK | what is in it | who may have it |
|---|---|---|
| `ivx-sdk`, a release of `ivx-dev/ivx-sdk` | the car's cross compiler, C library and Qt, and what a plugin may link, by a closed list: Theia's node (`TheiaNode` for CMake), nanopb, gRPC and protobuf, curl, nlohmann-json, SQLite, expat, Boost, sd-bus, PipeWire and GStreamer headers; on the host side CMake, Ninja, pkgconf, `protoc`, the nanopb generator and `artheia`. Its build refuses to pack anything of IVX, Nina or Theia's services, and any private key | everybody: it is public |
| the image's own (`bitbake IMAGE -c populate_sdk`) | the whole image | **nobody outside the build machine**: it holds the whole image |

One SDK per kind of board; the two are not interchangeable:

| target | board | setup script | rpm arch | `--machine` | the view's folder |
|---|---|---|---|---|---|
| `emu` | the emulator, `qemux86-64` | `environment-setup-corei7-64-agl-linux` | `corei7_64` | `x86_64` | `view/x86_64/` |
| `pi4` | the bench board, `raspberrypi4-64` | `environment-setup-aarch64-agl-linux` | `aarch64` | `aarch64` | `view/aarch64/` |

Both run on an x86-64 Linux host. The image's SDK unpacks to 6.1 GB for `emu` (a 1.3 GB installer); `ivx-sdk` is smaller.

## Getting it (run)

    TAG=...                                     # the release you build against; the one that belongs to your cars' software
    mkdir -p ~/ivx-sdk/dl && cd ~/ivx-sdk/dl
    gh release view "$TAG" -R ivx-dev/ivx-sdk   # its assets: an installer per board, and SHA256SUMS
    gh release download "$TAG" -R ivx-dev/ivx-sdk -p SHA256SUMS -p '*qemux86-64*.sh'
    sha256sum --check --ignore-missing SHA256SUMS

Without `gh`: `curl -fLO https://github.com/ivx-dev/ivx-sdk/releases/download/$TAG/FILE`, for each file. The check is
**run** (on the image's installer and a `SHA256SUMS` of it): it prints `FILE: OK` and exits 0. With no listed file
present it prints `no file was verified` and exits 1, so a pattern that matched nothing does not pass. A file whose sum
differs is deleted, not used.

Install (**run**, with the image's installer: 88 s, 6.1 GB) into a folder of your own, where it is to stay. The installer
writes that folder into its scripts, so a moved SDK is installed again:

    env -i HOME="$HOME" PATH=/usr/bin:/bin LANG=C.UTF-8 sh ./FILE.sh -y -d ~/ivx-sdk/$TAG/emu

## A development machine from zero

- An x86-64 Linux, with room for each SDK. The installer needs `python3`, `xz` and `file`. To pack, you need `rpmbuild`,
  `rpm2cpio` and `cpio` (Ubuntu's package `rpm`, plus `cpio`), `python3-yaml`. `mender-artifact` is the SDK's own, in its host
  tools (`package.sh` runs it by `in_sdk`): install none from Ubuntu (22.04 has 3.6, 24.04 has 3.9) or from Mender's apt
  source. For the sources: `git`, and `gh` for releases. For `nina-car`'s tests (`ci/test.sh`): Ubuntu's `webp`
  (`cwebp`, for a person's small picture) and Go at `core/go.mod`'s version, which Go's own toolchain download fetches
  (`GOTOOLCHAIN=auto`, the default).
- Nothing of a car's or a fleet's: no fleet key, no unit pack, no operator certificate, no test account's files
  (`security/GUIDE.md`).
- Use the SDK from a clean environment, every time. The two ways that were **run**:

      env -i HOME="$HOME" PATH=/usr/bin:/bin LANG=C.UTF-8 sh -c '. ~/ivx-sdk/TAG/emu/environment-setup-corei7-64-agl-linux && ...'
      # or, in a shell of its own:
      unset LD_LIBRARY_PATH; export PATH=/usr/bin:/bin LANG=C.UTF-8; . ~/ivx-sdk/TAG/emu/environment-setup-corei7-64-agl-linux

  The script also works under `sh -eu`. It sets the cross `CC`/`CXX`, and its `cmake` takes the SDK's toolchain file
  (`OEToolchainConfig.cmake`) by itself: no `-DCMAKE_TOOLCHAIN_FILE`.

## Building

**Run (the System UI side, IVX_THEIA=OFF):** `ivx-hmi` main with the image's SDK, both boards. The configure took 3 to 6 s
and the build about a minute each, at `ninja -j4`:

    git clone https://github.com/ivx-dev/ivx-hmi && cd ivx-hmi
    # in the SDK's environment, as above:
    cmake -S . -B ../build-emu -G Ninja -DCMAKE_BUILD_TYPE=Release -DIVX_THEIA=OFF -DCMAKE_INSTALL_PREFIX=/usr
    ninja -C ../build-emu -j4
    DESTDIR=$PWD/../stage-emu cmake --install ../build-emu

That gives `ivx-system-ui` (x86-64 or aarch64, the loader `/usr/lib/ld-linux-…`), `ivx-persona` and `ivx-audiod`. It
needs Qt WebEngine, Wayland, AGL's compositor protocols, libyaml and PipeWire: the image's SDK, which only the build
machine has. `ivx-sdk` is for plugins, and its list has no WebEngine, Wayland or libyaml.

**Run (a plugin, IVX_THEIA=ON), 28 December, with the trial `ivx-sdk` of both boards (ivx `378805a`, not yet
released):** a plugin's `CMakeLists.txt` takes `plugins/plugin.cmake` from the top of `ivx-hmi`'s tree. So a plugin is
built inside an `ivx-hmi` checkout (`ec17d2a` or later; for a release, the pinned tag), with its folder replaced by the
plugin's own source, through the entry point `IVX_PLUGIN_ALONE`: `plugins/common` and that one plugin, nothing of the
System UI. A plugin that uses the audio service (`USES ivxaudio`) also gets its messages from `audiod/node`, and only them.

    # in ivx-sdk's environment (environment-setup-corei7-64-agl-linux or -aarch64-agl-linux):
    cmake -S . -B ../build-weather -G Ninja -DCMAKE_BUILD_TYPE=Release -DIVX_THEIA=ON -DIVX_PLUGIN_ALONE=weather \
        -DCMAKE_INSTALL_PREFIX=/usr -DIVX_WEATHER_CONTACT=https://github.com/ivx-dev/ivx-plugin-weather
    ninja -C ../build-weather -j4
    DESTDIR=$PWD/../stage-emu cmake --install ../build-weather

All six plugins with a process (weather, feeds, google, web_radio, videos, fm_radio) built so for both boards, with no
warning; weather in 12 s. The entry point refuses, each with a sentence: a folder that is no plugin (`common`, a path,
nothing), `IVX_THEIA` off, and a prefix other than `/usr` (the SDK's toolchain leaves CMake's `/usr/local`, and the
plugin's tree file would then name `/usr/local/libexec/ivx/NAME/NAME`, where the car's supervisor finds nothing).

**Run (a plugin in its own repository that reads the Databroker), 2 January 2027, `ivx-sdk` tag `lock-84f97ea407af`
(Pi and emulator; earlier releases stop in gRPC's c-ares config, see below):** such a plugin's own `CMakeLists.txt`
takes `plugins/common` and `vehicle/link` from an `ivx-hmi` checkout given as `IVX_HMI`. Diagnostics 0.2.4 (`4aec83d`)
built so in a clean shell, with no other CMake option, protoc and the nanopb generator from the SDK:

    unset LD_LIBRARY_PATH                        # the SDK's script refuses to set up with it set
    . SDK/environment-setup-aarch64-agl-linux    # or -corei7-64-agl-linux
    cmake -S ivx-diagnostics-plugin -B build -G Ninja -DCMAKE_BUILD_TYPE=Release -DIVX_HMI=$PWD/ivx-hmi \
        -DCMAKE_INSTALL_PREFIX=/usr              # an empty build folder: an old one keeps the tools it found first
    ninja -C build -j4
    DESTDIR=$PWD/stage cmake --install build     # stage/usr/libexec/ivx/diagnostics/{diagnostics,standard.json}

With a release before `lock-84f97ea407af`, `find_package(gRPC)` stops: CMake made `/` a search prefix from `PATH`
and looked for c-ares' headers in `sysroot/include`. Use the newer release; do not set `CMAKE_PREFIX_PATH=/usr` to get
round it, which takes `protoc` and `protoc-gen-nanopb` from the build machine and gives headers that do not compile.

## Checking what was built (run)

    grep '^Qt6_DIR:' BUILD/CMakeCache.txt     # …/sysroots/corei7-64-agl-linux/usr/lib/cmake/Qt6 (aarch64-agl-linux for pi4): the TARGET's, under usr/lib
    find STAGE -type f -exec sh -c 'readelf -d "$1" | grep -q -E "RPATH|RUNPATH"' sh {} \; -print    # prints nothing
    file STAGE/usr/libexec/ivx/NAME/NAME     # x86-64 or ARM aarch64
    cat plugins/INTERFACE                    # the plugin interface it was built with (16 hex digits)

`ivx-hmi` sets `CMAKE_SKIP_RPATH`; a control binary with an RPATH was found by the second line. The number in
`plugins/INTERFACE` is what the package asks for (`ivx-plugin-interface = N`). A car with another System UI interface
is not offered it.

## Packing (run: first on the image's own weather package unpacked as a stage, then on the SDK's own build of weather, both boards)

`plugin.spec` (this folder) makes the rpm from a stage. It holds only the plugin's own paths
(`usr/share/ivx/plugins/NAME`, `usr/libexec/ivx/NAME`, `usr/lib/theia/tree.d/ivx-NAME.json`, and
`usr/lib/tmpfiles.d/ivx-plugin-NAME.conf` when there is one); anything else in the stage stops rpmbuild. It has no
scripts and no host-found dependencies, and its requirements are named by the car's package names:

    SOURCE_DATE_EPOCH=$(git log -1 --format=%ct) rpmbuild -bb plugin.spec --target corei7_64 --define "_topdir $PWD/rpm" \
        --define "stage $PWD/stage-emu" --define "plugin weather" --define "version 0.2.1" \
        --define "interface $(cat plugins/INTERFACE)" --define "needs ca-certificates"
    rpm -qp --requires rpm/RPMS/corei7_64/*.rpm     # ivx-plugin-interface = N, ivx-system-ui, qtbase >= 6.12.0, ca-certificates

Two runs gave the same SHA-256, also from the SDK's build (`--target aarch64` for the Pi). That trial SDK had no
rpmbuild of its own and ran the host's (4.17.0); the next one carries `nativesdk-rpm-build` (4.20.1). The SDK's own rpm (4.20.1, Yocto's) reads it (zstd), and the program in it is the
stage's, byte for byte. Then the package as the depot takes it, not signed yet:

    MENDER_ARTIFACT=mender-artifact python3 -B market/release.py plugin --machine x86_64 --qt 6.12.0 -o out rpm/RPMS/corei7_64/*.rpm
    mender-artifact read out/ivx-plugin-weather-0.2.1.x86_64.mender     # Signature: no signature; interface, machine, qt

Found while trying (for `ivx-hmi` `market/`, reported):
- an rpm whose file name has a `+` (Yocto's `0.1+git0+…`) makes `mender-artifact` refuse it, deep in a traceback. The
  spec's names (`NAME-X.Y.Z-r0.ARCH.rpm`) have none.
- the `.mender` is not the same from one run to the next: `mender-artifact` writes the time into it. The rpm is.

## Running it

- **In an emulator guest, by the update road only**: a package reaches a guest as a car takes it, in a bundle or from the
  depot, never copied in by hand (but for a tester's own throwaway guest, below). A bundle is made and signed by the image's maker alone, from `main`; who runs guest
  tests, and how, is `workflow/GUIDE.md` and `emulator/GUIDE.md`. Hand over the packages, not a build folder.
- **Never from a development machine**: signing anything (a package, a bundle); holding the release key, a
  unit pack or an operator certificate; installing in a car or on the bench board; a guest that is not yours.
- **A tester's own throwaway guest** (one started on the same machine, whose disk is deleted when it ends) is the one place a
  package may be laid by hand, unsigned, to see a change: never on a unit, a board or another's guest. Copy the rpm in and
  `rpm -U --oldpackage` it: the image's own package has a Yocto release (`r0.0.g…`) that sorts above the SDK's plain `r0` at the
  same version, so a plain `rpm -U` calls it older and refuses. `--oldpackage` allows only that step back in version order; the
  guest's digest check stays (no signature check is switched off). Then `systemctl restart ivx-system-ui`: the System UI reads a
  plugin's web files when it starts, so the page changes only then. Tried on 1 January 2027: edit to picture in about two minutes.

## A plugin's own repository, and its release

Two files of this folder go into a plugin's own repository:

| here | there |
|---|---|
| `package.sh` (executable) | `packaging/package.sh`, the same file in every repository |
| `plugin.spec` | `packaging/plugin.spec`, with the plugin's licence |

The repository's top `CMakeLists.txt` builds the plugin alone against an `ivx-hmi` checkout given as `-DIVX_HMI=FOLDER`: take
`ivx-plugin-search`'s as the example. The repository holds the source and its tests, and no package. A fleet builds the package on its own build
machine and publishes it to its own depot:

1. The version is raised in `plugin.yaml` and in the plugin's process, which must say the same. The commit is on `main`.
2. For each board: `package.sh`, with the installed SDK and `ivx-hmi` at the commit that `MODULE.bazel` names, so that it is what the tests ran with. It
   builds in a clean environment, makes the checks above and packs (the script is **run**; the line is in `ivx-plugin-search`'s `README.md`):

       packaging/package.sh SDK/environment-setup-corei7-64-agl-linux "$PWD" /path/to/ivx-hmi /path/to/build \
           search VERSION corei7_64 x86_64 "ca-certificates" /path/to/out

3. In a checkout of theia-depot (not run by this guide's writer; [theia-depot, `docs/depot.md`](https://github.com/perotheia/theia-depot/blob/main/docs/depot.md) has the settings it needs):

       tools/asset.py publish OUT/ivx-plugin-search-VERSION.x86_64.mender --source ivx-dev/ivx-plugin-search@COMMIT --trial UNIT

   It has the package signed with the fleet's release key, stores it, and offers it to the test unit named.
4. When it has run there, a person releases it: `tools/asset.py state plugin search VERSION x86_64 released`.

`package.sh` also sees to these, each learnt from a package that was wrong:
- `umask 022`: the car refuses a folder that a group may write.
- what `plugin.yaml` names under `system`, beyond services, folders and memory_mb, the package asks of the car by name
  (`ivx-plugin-key(system.address_families)`). A plugin of the supervisor without it is refused, as Weather 0.2.2 was. So a package runs on a test unit
  before it is released.
- no debug information (a program of 16 MB is 0.7 MB without), and no folder's name of the machine that built it (`-ffile-prefix-map`): two builds in
  different folders were the same rpm to the byte. Who needs the debug information builds the commit again with the same SDK.
- rights on the vehicle: `--scope=FILE` for each list the plugin's system package lays (`/etc/ivx/vehicle/NAME.scope`, not `NAME-set.scope`)
  makes the package ask for `ivx-plugin-rights(NAME.…)`, the word meta-ivx's `ivx-plugin-interface.bbclass` makes from the same files
  (navigation 0.4.7: `navigation.78f78eb6967c2320`, as the image's). A repository with a `*.scope` and no `--scope` is refused, so that no
  plugin is packed without its rights by mistake (1 January 2027).
  The system package must provide the same word: the units of today have an `ivx-hvac-system` without `ivx-plugin-rights(hvac.…)`,
  so they refuse the Climate package, as they should; the next image brings it (1 January 2027). `rpmlib(...)` words are rpm's own:
  never put them in the needs.
- one library search path is allowed: a RUNPATH of exactly `$ORIGIN`, the plugin's own view folder (a view and its items beside it,
  as the navigation's). Any other RUNPATH, a second entry, `$ORIGIN/..` or an RPATH is refused.
- the log as the image of that machine has it: for `x86_64`, the emulator alone, the script adds `-DIVX_PLUGIN_LOG=/var/log/ivx` and
  `-DIVX_PLUGIN_LOG_LIMIT=;max=1M;keep=4` (meta-ivx-emu's `IVX_LOG_FILES` and `IVX_LOG_LIMIT`), so the process logs through Theia to a file;
  for `aarch64` nothing, as the Pi keeps no log file yet. A `-DIVX_PLUGIN_LOG…` of the caller's wins.
- a repository with more than one plugin (`ivx-hvac-plugin`: climate and cabin): SOURCE is the plugin's folder in it (`plugins/hvac`);
  `packaging/`, the `*.scope` check and the commit's time come from the repository's top. The check names the lists it found and those
  taken, and refuses a list under another plugin's recipe (`…/ivx-plugin-OTHER/…`). The program may have a name of its own (cabin's is
  `cabin_management` in `libexec/ivx/cabin-management`): every program there must be for the machine, and there must be one.
- a new rpm tree each time: a failed rpmbuild leaves its BUILDROOT, and the next run packed what was left in it.
- libraries 0755 as in the image: CMake leaves out their execute bit on a Debian or Ubuntu build machine alone (`/etc/debian_version`,
  `CMAKE_INSTALL_SO_NO_EXE`), so the script sets it off; before, the same plugin had other modes from another machine.

**The SDK has to be as young as the car's software.** Theia's node is linked into the plugin: one built with an older SDK runs, but does not know what the
car's tree file asks of it (Search 0.1.0 took the limits of its log file for a part of the file's name). So a new car software brings a new `ivx-sdk`
release, and the plugin's next version is built with it.

`mender-artifact` comes from the SDK's host tools. The `.mender` differs from run to run (it holds the time); the rpm in it does not.

## What breaks (each was run)

| What you see | Why | Do |
|---|---|---|
| `Your environment is misconfigured, you probably need to 'unset LD_LIBRARY_PATH'`, then `cmake version 3.22` (the host's) | the shell had a library path: the script stops early and sets nothing | `unset LD_LIBRARY_PATH`, or `env -i` as above |
| CMake: `Imported target "Qt6::Core" includes non-existent path`, `Qt6_DIR` ends `…/agl-linux/lib/cmake/Qt6` | a long PATH (one with `/sbin` before `/usr/bin`) made CMake take Qt through the sysroot's `lib` link | `PATH=/usr/bin:/bin` before the script, and a new build folder |
| `Qt6_DIR` is in `x86_64-aglsdk-linux` (the SDK's own host side) | the folder's first configure ran without the script (the host's CMake stopped on `cmake_minimum_required`) | a new build folder |
| the configure ends with `Detected locale "C"` warnings | `env -i` leaves no locale | `LANG=C.UTF-8` |
| `find_package(TheiaNode)` fails | an SDK without Theia's node: the image's of 27 December | `ivx-sdk` |
| `mender-artifact`: `contains forbidden characters` | a `+` in an rpm's file name | the spec's names |
| `sha256sum: SHA256SUMS: no file was verified` | the download's pattern matched no asset | `gh release view TAG` for the names |
