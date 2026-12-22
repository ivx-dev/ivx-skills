# An IVX plugin

The task: give a Nina plugin a view in the car, and see it load. A plugin has up to three parts: the module (WASM, in a plugin host of its own), the view (a Qt library in the System UI), and a system part the image provides. The model is IVX-HMI §19 in `ivx-docs`.

**Written so far: the view and its loader, on the host.** Not yet: the module and its host (nina-controller), sound (`audio-focus/1`, not offered yet, so a plugin that needs it is refused), packaging in the image. Nothing here has run on the emulator or a board.

Read first: `ivx-hmi` `ivi-core/README.md`: the installed layout, every key of `plugin.yaml` that IVX reads, the platform's service table, the view library, what Core expects of the plugin host. `ivi-core/PluginModel.h` has the rules of the `model` object the QML gets.

## Make a view

1. Copy the pattern of `tests/plugin/view/` and the `view()` function in `tests/plugin/CMakeLists.txt`: `Panel.qml` (full), `Card.qml` (Home), a `qmldir`, one C++ file with the plugin metadata.
2. Draw `model.state` and nothing else. Show `model.available === false` as "may be old", not as "stopped": the module can still be playing.
3. List each route the view calls in `view.ui`. `/ui/state` and `/ui/events` are Core's.
4. An answer to a call does not change `state`; the event of the change does.

## See it load

    scripts/bazel test --lockfile_mode=error //tests/plugin/...
    ivx-system-ui --plugins DIR --services DIR --sockets DIR        # defaults: the image's directories

`plugin_ui_test` leaves two screenshots in its test outputs and in `reports/system-ui/`. Without a real plugin host, use `tests/plugin/fake_host.cpp`: it listens on a socket and does what its stdin says (`state JSON`, `event JSON`, `answer 409 JSON`, `mode close`, `drop`, …). It is built as `//tests/plugin:fake_host`.

Core prints why a plugin was skipped or refused on stderr, one line each. One that loads and then fails has its reason in `Registry::error()`.

## What breaks

| What you see | Why | Do |
|---|---|---|
| refused: `view.library belongs to another plugin` | the library's metadata names another plugin | `{"plugin": NAME}` must be the manifest's name |
| refused: `needs audio-focus/1, which this device does not offer` | the audio service has no port yet | wait for it; do not drop the need |
| failed: `No module named "X.View" found` | the library has no `qmldir` under `/qt/qml/X/View/` | check the resource prefix; one `qt_add_resources` name per library |
| the view stays at `connecting`, then `away`, though the host runs | the host sends the headers of `/ui/events` only with the first event | the host must flush them at once |
| the card is not on Home | its region has no free slot: `media` has one, and the lowest `order` gets it | another region, or a lower `order` |
