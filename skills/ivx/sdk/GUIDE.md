# The SDK, a development machine, and a plugin's CI

The task: build a plugin of the car on a machine of your own, check it and pack it, as its repository's CI will on a tag; and know what is
never done from that machine.

Written by `claudia`, 28 December 2026, from `ivx-hmi` main `6057246` (the plugin's build: `ec17d2a`) and `meta-ivx`'s `ivx-sdk` recipe (`dynamic-layers/qt6-layer/recipes-ivx/ivx-sdk/ivx-sdk.bb`,
branch `sdk-wip`). Each command carries its state: **run** (tried that day, with the image's own SDKs of 27 December for `emu` and `pi4`, AGL 22.0.1,
Qt 6.12.0, GCC 15.3.0) or **not yet run** (it needs an `ivx-sdk` release, which does not exist yet). The design is `ivx-docs`
`design/IVX-PLT/IVX_Plugin_Release_v0.1.md`; the rules are `security/GUIDE.md` (The SDK, development machines and plugin CI); a plugin's own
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

## Getting it (not yet run: no release exists)

    TAG=...                                     # the release you build against; a plugin's CI pins it with the installer's sum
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
  `rpm2cpio` and `cpio` (Ubuntu's package `rpm`, plus `cpio`), `python3-yaml`, and `mender-artifact` (4.4 was tried; Ubuntu
  22.04 offers 3.6, which was not). For the sources: `git`, and `gh` for releases.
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
stage's, byte for byte. Then the package as the marketplace has it, unsigned:

    MENDER_ARTIFACT=mender-artifact python3 -B market/release.py plugin --machine x86_64 --qt 6.12.0 -o out rpm/RPMS/corei7_64/*.rpm
    mender-artifact read out/ivx-plugin-weather-0.2.1.x86_64.mender     # Signature: no signature; interface, machine, qt

Found while trying (for `ivx-hmi` `market/`, reported):
- an rpm whose file name has a `+` (Yocto's `0.1+git0+…`) makes `mender-artifact` refuse it, deep in a traceback. The
  spec's names (`NAME-X.Y.Z-r0.ARCH.rpm`) have none.
- the `.mender` is not the same from one run to the next: `mender-artifact` writes the time into it. The rpm is.

## Running it

- **In an emulator guest, by the update road only**: a package reaches a guest as a car takes it, in a bundle or from a
  listing, never copied in by hand. A bundle is made and signed by the image's maker alone, from `main`; who runs guest
  tests, and how, is `workflow/GUIDE.md` and `emulator/GUIDE.md`. Hand over the release (its packages and `SHA256SUMS`),
  not a build folder.
- **Never from a development machine**: signing anything (the listing, a package, a bundle); holding the release key, a
  unit pack or an operator certificate; installing in a car or on the bench board; a guest that is not yours.

## A plugin's CI (the template; not yet run as a whole)

`release.yml` (this folder) is `.github/workflows/release.yml` of a plugin's own repository, with `plugin.spec` as
`packaging/plugin.spec`. On a tag `vX.Y.Z` it:

1. takes the tagged commit, and `ivx-hmi` by its pinned tag, refusing it when the tag's commit is not the pinned one. The
   tag must be `plugin.yaml`'s version.
2. for each board: downloads that board's `ivx-sdk` installer of the pinned tag, checks it against the pinned SHA-256
   (`sha256sum --check --strict`), installs it, builds in a clean environment, runs the checks above, packs with
   `plugin.spec` and `release.py plugin`;
3. makes the GitHub Release `vX.Y.Z`: one package per board, and a `SHA256SUMS`.

It holds no secret but the job's own token (`contents: write`, for the release) and uses no third-party action. Moving
a pin (SDK tag and sums, `ivx-hmi` tag and commit) is a reviewed commit. The car believes the release only once a
signed listing names its sums. The listing is made with `release.py listing` and signed with the release key, apart,
never in a CI.

Open (not this guide's to decide): today's car checks each package's own signature (`market/README.md`), while the
design trusts a package through the listing's SHA-256 alone; where CI's `mender-artifact` comes from (the SDK's host tools
would be the place); and the `.mender` changing from run to run, against the rule that a second run gives the same sums.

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
