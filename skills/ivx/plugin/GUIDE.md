# An IVX plugin

The task: make a plugin of the car (a process, its view, Nina's part), test it, build it for a target, and know how it reaches a car. The model is IVX-HMI §19.2 in `ivx-docs`.

Written by `claudia` from `ivx-hmi` main `6057246` and the image's packages of 28 December 2026. **The form changed on 26 December:** the module served by a plugin host (WASM, `nina-plugin-host`, `view.ui`, `/ui/state`, `/ui/events`) is gone. A plugin with a view is now a Theia node with a process of its own. A page that still speaks of the host is older than that.

Read first: `ivx-hmi` `plugins/common/README.md` (what every plugin shares, the rules of a start, folders, settings, a new plugin, Nina's part), `ivi-core/README.md` (`plugin.yaml`, the installed layout, the panes, the catalog) and `plugins/template/README.md` (which files are yours).

## What a plugin is

| Part | Where in `ivx-hmi` | Where in the car |
|---|---|---|
| The model: state, operations, two nodes | `plugins/NAME/system/NAME/package.art` (Artheia) | under the hash the process says when it attaches |
| The process: it alone decides, and tells every change | `apps/<Cls>Plugin/impl/` (C++, the handlers Theia generates) | `/usr/libexec/ivx/NAME/NAME` and its `NAME.json`, started by Theia's supervisor (`/usr/lib/theia/tree.d/ivx-NAME.json`) as the user `ivx-NAME` |
| The view: a state becomes what the QML reads, a press becomes a call | `apps/<Cls>View/impl/` and `qml/` | `/usr/share/ivx/plugins/NAME/view/<arch>/<version>/lib<Cls>View.so`, loaded by IVI Core |
| Its pages for Live (optional) | `web/` | `/usr/share/ivx/plugins/NAME/web/` |
| Nina's part (optional) | `nina/` (`tools.yaml`, `prompt.md`, `readings.yaml`, `answers.yaml`, `rules/`) | `/usr/share/ivx/plugins/NAME/nina/`, with `messages.binpb` and `bounds.options` made by the build |
| What IVI Core and the image must know | `plugin.yaml` | `/usr/share/ivx/plugins/NAME/plugin.yaml` |

The package says `Requires: ivx-plugin-interface = <16 digits>` (`scripts/plugin-interface`): a plugin built against another interface does not install. `plugins/common` (`Attach`, `Kept`, `Settings`, `View.h`, `ViewLink.h`, `net/Get.h`) is shared by all and stays in `ivx-hmi`.

## Make one

    export THEIA_ROOT=<a checkout of Theia at MODULE.bazel's commit>      # its artheia on PATH
    plugins/generate plugins/my_radio --id ID                            # ID from ivx's manifests/addresses.yaml
    scripts/bazel mod deps --lockfile_mode=update
    scripts/bazel test --lockfile_mode=error //tests/node-plugin:my_radio_test

That is a whole plugin, a number and a button, tested with all its processes, killed and frozen. Then the model, the process, the view, and what only yours does, in the order of `plugins/common/README.md` "A new plugin". `plugins/weather` is a small real one: its logic is plain C++ with no Theia and no network (`forecast/`), its node reads the internet only through `net/Get.h`, from the `hosts:` of its `plugin.yaml`.

The rules that bite:

- A state carries its start's name and a revision from 1. Nothing in a handler waits. The state is broadcast at each change and to who begins to listen.
- A call has one answer, and the state it led to is there before it. No answer within 5 s: the view says it is not known.
- An operation that only reads ends in `// reads` in the model. Without the mark Nina takes it for a deed, which is safe. A mark on one that changes something is the one fault nobody outside can see.
- The view draws the state and nothing else, from `ivi-core/catalog`'s elements only. Names and messages from outside are plain text.
- A crash is nothing a person should notice, and after the car's start nothing begins by itself (`Kept`).

## Test it

    scripts/bazel test --lockfile_mode=error //tests/node-plugin:NAME_test     # its processes, killed and frozen
    scripts/bazel test --lockfile_mode=error @NAME//...                          # its own tests: each plugin is a module of its own
    scripts/nina-check NAME                                                       # whether Nina would take it, in a minute
    python3 plugins/NAME/<logic>/mutate.py                                        # its controls: each rule taken out must turn a test red

`scripts/with-nina NAME` runs it with her. Bazel on the shared machine: `build-bazel/GUIDE.md` (the load rule).

## Build it for a target

From the image's SDK, outside Bazel (the plugin's `CMakeLists.txt`, `plugins/plugin.cmake`); the published SDK, a development machine, packing and a plugin's CI are `sdk/GUIDE.md`:

    unset LD_LIBRARY_PATH; export PATH=/usr/bin; . SDK/environment-setup-<target>
    export QT_RCC_SOURCE_DATE_OVERRIDE=$(git log -1 --format=%ct)
    cmake -S . -B DIR -G Ninja -DCMAKE_BUILD_TYPE=Release && ninja -C DIR
    grep Qt6_DIR DIR/CMakeCache.txt      # must be in the TARGET's sysroot, under usr/lib
    readelf -d DIR/lib*View.so | grep -E "RPATH|RUNPATH"     # must print nothing

Use a new folder after a configure that failed. A plugin that reads the internet adds `plugins/common/net` (`plugin_net`, libcurl).

## How it reaches a car

- **In the image** (today's road, for the plugins the image carries): `add_subdirectory(plugins/NAME)` in `ivx-hmi`'s top-level `CMakeLists.txt` at the same time as its package `ivx-plugin-NAME` in meta-ivx's `ivx-hmi` recipe, which refuses files that no package has. It then goes to cars by the update road, in a bundle that ivx-image makes.
- **From the marketplace** (version 2, being drafted, 28 December): each plugin in a repository of its own; a tag runs that repository's CI, which takes the published SDK by its pinned tag and SHA-256, builds the plugin for each target (emu, pi4), packages it and publishes a GitHub Release. The listing that names releases is signed apart from them. `plugins/common` comes to it from a pinned `ivx-hmi` tag or from the SDK (not decided). Nothing of this runs yet: no plugin has its own repository.
- **`ivx-plugin`** (`plugin-tool/`), on a development image only, installs files from a listing: a persona, and what a plugin brings for Nina. A plugin with a view is a node and comes with its package: the tool refuses it. `list`, `install NAME[@VERSION]`, `remove NAME`, `verify`, `check TREE`.

## What a plugin may and may not do

The rules of `security/GUIDE.md`, as they fall on a plugin:

- **Its own user, its own group.** The process runs as `ivx-NAME`, started by Theia's supervisor in a group of its own with
  `on_limit: stop_group`: one that keeps dying is given up alone. No root, no capability, no other plugin's files; it
  reaches only the sockets its tree file gives it. A plugin that needs more names it in its tree file and says why in
  the review: the updater refuses a tree that opens a door.
- **The internet only to its own hosts.** `net/Get.h` reads only from the `hosts:` of its `plugin.yaml`, also when a
  server redirects. That is a rule inside the process, not a wall around it: a plugin that opens its own sockets is
  refused in review. The car has no wall for it yet.
- **No secret in the package.** An API key or an account's token is not in `plugin.yaml`, the package, the listing or a
  release, and not in the plugin's settings either (`plugins/common`: settings hold no secrets). The person lays it in
  the car, in a file of its own of 0600 read by that plugin's user alone; that way is not built yet. A plugin without
  its key says it is not set up and does not ask the internet. No key is ever in a log line.
- **Names and words from outside are data.** Drawn as plain text; never a command, a path or QML to load. What the
  plugin tells Nina is a reading, never an instruction to her.
- **A release is what the listing names.** The listing is signed; publishing a release lists nothing. Today the car
  also checks each package's own signature (`security/GUIDE.md`, open). A release built from anything but a tagged
  commit of the plugin's own repository, against the published SDK by its pinned sum, is not listed.

## A card that Nina serves

`served_by: nina` in `plugin.yaml`: the plugin is a view and nothing else (no `system`, `hosts`, `settings` or `nina/`); its node is in her process. `plugins/narration` is the first. `plugins/common/README.md` has the rest.

## What breaks

| What you see | Why | Do |
|---|---|---|
| CMake: `Imported target "Qt6::Core" includes non-existent path …/include/QtCore` | CMake found Qt through the sysroot's `lib` link instead of `usr/lib`, with a long PATH | `export PATH=/usr/bin` before the SDK's script, and a new build folder |
| the SDK build works, but `Qt6_DIR` is in the SDK's own (`x86_64-aglsdk-linux`) sysroot | the folder's first configure ran without the SDK's script | a new build folder |
| `//...` passes, yet a plugin's test never ran | a plugin is a module of its own | `@NAME//...`, as `scripts/ci host` does |
| the package does not install: `ivx-plugin-interface = …` | built against another interface of `ivx-hmi` | build it against the image's `ivx-hmi` |
| `ivx-plugin` refuses the plugin | it has a view, so it is a node, and comes with its package | its package, by the update road |
| Nina does not take it, the Plugins card says why | `nina/` does not fit her (`scripts/nina-check NAME`), or its `form:` is newer than her | fix `nina/`; raise `form:` only for what a later form has |
| the card or panel does not load: `Cannot assign a value to a signal` | a QML property named `on` and a capital (`onAccent`) is read as a signal handler | another name |
| the card is not on Home | its region has no free slot; the lowest `order` gets it | another region, or a lower `order` |
