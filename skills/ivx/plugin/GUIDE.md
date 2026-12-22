# An IVX plugin

The task: give a Nina plugin a view in the car, and see it load. A plugin has up to three parts: the module (WASM, in a plugin host of its own), the view (a Qt library in the System UI), and a system part the image provides. The model is IVX-HMI §19 in `ivx-docs`.

**Written so far: the view, its loader and the installer, on the host and in an emulator guest set up by hand; sound, the same.** Not yet: the module and its host (nina-controller), packaging in the image.

Read first: `ivx-hmi` `ivi-core/README.md`: the installed layout, every key of `plugin.yaml` that IVX reads, the platform's service table, the view library, what Core expects of the plugin host. `ivi-core/PluginModel.h` has the rules of the `model` object the QML gets.

## Make a view

1. Copy `plugins/web-radio/` in `ivx-hmi`, a complete view: `Panel.qml` (full), `Card.qml` (Home), a `qmldir`, one C++ file with the plugin metadata, `CMakeLists.txt`, `BUILD.bazel`. Its test is `tests/web-radio/ui.cpp`.
2. Draw `model.state` and nothing else. Show `model.available === false` as "may be old", not as "stopped": the module can still be playing.
3. List each route the view calls in `view.ui`. `/ui/state` and `/ui/events` are Core's.
4. An answer to a call does not change `state`; the event of the change does. Show the control as pending until then. A refusal brings no event: show it from the answer, also while something plays, and take it away after a while.
5. Draw names and messages with `textFormat: Text.PlainText`: they come from outside.
6. A state the view does not know gets no words of its own: a later module may send one.

## See it load

    scripts/bazel test --lockfile_mode=error //tests/plugin/...
    ivx-system-ui --plugins DIR --services DIR --sockets DIR        # defaults: the image's directories

`plugin_ui_test` leaves two screenshots in its test outputs and in `reports/system-ui/`. Without a real plugin host, use `tests/plugin/fake_host.cpp`: it listens on a socket and does what its stdin says (`state JSON`, `event JSON`, `answer 409 JSON`, `on /ui/stations 200 JSON`, `mode close`, `drop`, …). It is built as `//tests/plugin:fake_host`.

A plugin is read from two roots, the image's and, on a development image, `/var/lib/ivx/plugins` (`--installed DIR --platform FILE`); a name the image has is the image's. `ivi-core/README.md` has `/etc/ivx/platform.yaml`.

Core prints why a plugin was skipped or refused on stderr, one line each. One that loads and then fails has its reason in `Registry::error()`.

## Build it for a target, and install it

    unset LD_LIBRARY_PATH; export PATH=/usr/bin; . SDK/environment-setup-corei7-64-agl-linux
    export QT_RCC_SOURCE_DATE_OVERRIDE=$(git log -1 --format=%ct)
    cmake -S plugins/web-radio -B DIR -G Ninja -DCMAKE_BUILD_TYPE=Release && ninja -C DIR && $STRIP DIR/libweb-radio-view.so
    grep Qt6_DIR DIR/CMakeCache.txt      # must be in the TARGET's sysroot, under usr/lib
    readelf -d DIR/libweb-radio-view.so | grep -E "RPATH|RUNPATH"     # must print nothing

Use a new folder after a configure that failed. With these settings two folders give the same bytes.

`plugin-tool/` in `ivx-hmi` is `ivx-plugin`, the installer for development images: `list`, `install NAME[@VERSION]`, `remove NAME`, `verify`. It is built like the view, with `-S plugin-tool`. `--base URL` takes a listing from a folder of your own (`marketplace.json`, and `packages/NAME/VERSION/PATH` beside it). It restarts nothing: the audio service, the plugin's host and the System UI read a change when they start.

## Make a sound

The module never touches the graph. Its host asks `ivx-audiod` for focus on `/run/ivx/audio.sock`, and the system part (mpd) makes the sound. The messages, and what a client does on each event, are in `ivx-hmi` `audiod/README.md`. In `plugin.yaml`: `needs: [audio-focus/1]`, and the system part with the role the platform's table gives it (`Music`).

Without a supervisor and without sound, test against the same port on the simulated backend:

    scripts/bazel build --lockfile_mode=error //audiod:audiod
    ivx-audiod-fixture --socket DIR/audio.sock --plugins DIR --services DIR      # commands on stdin: play mpd.service, prompt, call, end, take, volume

The client's first packet there is `{"op": "Hello", "client": NAME}`; the product has no such thing and knows a caller by its process. The System UI joins with `IVX_AUDIO_BACKEND=service IVX_AUDIO_SOCKET=DIR/audio.sock`.

A test that drives two channels at once (a socket and a stdin) needs a control with one of them slowed: six local repeats missed a race that the hosted machine hit in one run. Repeat with `--runs_per_test=60 --jobs=16`.

## What breaks

| What you see | Why | Do |
|---|---|---|
| CMake: `Imported target "Qt6::Core" includes non-existent path …/include/QtCore` | CMake found Qt through the sysroot's `lib` link instead of `usr/lib`; seen with a long PATH of the build machine, gone with `/usr/bin` alone | `export PATH=/usr/bin` before the SDK's script, and a new build folder |
| the SDK build works, but `Qt6_DIR` is in the SDK's own (`x86_64-aglsdk-linux`) sysroot | the folder's first configure ran without the SDK's script; the toolchain file is read only then | a new build folder |
| `ivx-plugin`: `cannot read platform.yaml` | the image does not say it allows installing | a development image; `/etc/ivx/platform.yaml` is the image's |
| refused: `view.library belongs to another plugin` | the library's metadata names another plugin | `{"plugin": NAME}` must be the manifest's name |
| refused: `needs audio-focus/1, which this device does not offer` | the System UI runs without the audio service | `IVX_AUDIO_BACKEND=service` |
| failed: `No module named "X.View" found` | the library has no `qmldir` under `/qt/qml/X/View/` | check the resource prefix; one `qt_add_resources` name per library |
| the view shows the state it read first and never changes, though calls are answered | the events are not `{"kind", "data"}` with the whole state as `data` | `data: {"kind":"radio_state","data":{...}}`, as `nina-plugin-host` sends it |
| the radio is `stopped` after a prompt that paused it | the module reported the intent `paused` on the service's own pause: that means the person paused, and `resume` is false | report `paused` only for the person |
| a press after the host's restart does nothing for up to 5 s | the System UI tries again at 0.25 s, doubling to 5 s; the view is marked as old until then | wait; before `ivx-hmi` `d3a543b` a host away for more than 8 s was never found again |
| the view stays at `connecting`, then `away`, though the host runs | the host sends the headers of `/ui/events` only with the first event | the host must flush them at once |
| the card is not on Home | its region has no free slot: `media` has one, and the lowest `order` gets it | another region, or a lower `order` |
| the port answers `Refused`, `UnknownApp` | the process is not in `nina-plugin@NAME.service`, or the service refused the plugin when it started | the service's stderr says `not used: plugin NAME: why` |
| `UnknownStream` on `RegisterStream` | the part is not in the plugin's manifest or not in `/etc/ivx/services.d` | both are read when `ivx-audiod` starts: restart it after a change |
| the card or panel does not load: `Cannot assign a value to a signal` | a QML property named `on` and a capital (`onAccent`) is read as a signal handler | another name |
| the launcher says `NAME: failed` | the view's QML or library did not load; the plugin itself may still play | `Registry::error()` has the reason; a press tries again |
