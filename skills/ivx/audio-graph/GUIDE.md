# Audio on a target: the graph the audio service drives

The task: understand and change how the IVX audio service (AUD, `ivx-hmi` `audio/`) acts on PipeWire and WirePlumber as AGL 22.0.1 ships them, and measure it on the emulator image. Owner: `ivx-plugin` (`ivx-hmi` `audio/`). The policy itself is IVX-AUD in `ivx-docs` (§6 reference rules, §8 grant order, §19 the PipeWire backend and its measured result in §19.5). The code is described in `ivx-hmi` `audio/README.md`; this guide does not repeat it.

Written by `ivx` from AUD-EXP-P07 (subject `s-7f499522`, steps 3–4), run on the emulator image `agl-ivi-demo-qt-ivx-emu-20261222152314` on 22 December 2026. Emulator evidence only: nothing here was run on the board.

## The graph as AGL ships it

Read from the guest (`systemctl list-units`, `wpctl status`, `pw-dump`):

- **PipeWire 1.6.8, WirePlumber 0.5.14.** One system PipeWire (`pipewire.service`, sockets in `/run/pipewire`: `pipewire-0`, `pipewire-0-manager`). Clients connect with `PIPEWIRE_RUNTIME_DIR=/run/pipewire`.
- **Four WirePlumber instances**, each its own unit and process: `wireplumber@audio`, `wireplumber@bluetooth`, `wireplumber@policy`, `wireplumber@video-capture`. Linking and the role policy run in `wireplumber@policy`; our fragment goes into its `policy` profile.
- **Eight role loopbacks**, made by `wireplumber@policy`. Each is a pair: `input.loopback.sink.role.<role>` (an `Audio/Sink` that streams link to) and `output.loopback.sink.role.<role>` (a `Stream/Output/Audio` that plays into the real sink). Both carry `node.link-group`. A stream without a `media.role` gets `Multimedia`, and `target.object` cannot move it.
- **An EQ filter chain** (`eq-sink`, `eq-output-stream`), also with a link group.
- **The real sink**, on the emulator: `alsa_output.pci-0000_00_03.0.analog-stereo` ("Built-in Audio Analog Stereo", the HDA card; `priority.session` 1009, volume 0.40 after boot). It is the metadata `default.audio.sink`.

AGL's role policy (`meta-agl/meta-pipewire/…/wireplumber-policy-config-agl/50-AGL-media-role-nodes.conf`), what happens to the **lower-priority** roles when a role plays:

| Role | Priority | Lower-priority action |
|---|---|---|
| multimedia | 25 | mix |
| speech-low | 30 | cork |
| custom-low | 35 | cork |
| navigation | 50 | duck |
| speech-high | 60 | cork |
| custom-high | 65 | cork |
| communication | 75 | cork |
| emergency | 99 | cork |

Same priority: mix, everywhere. Without our fragment, WirePlumber itself would cork or duck streams on the loopbacks, and AUD would be a second writer on the same sound. Measured with the fragment removed: `output.loopback.sink.role.multimedia` goes to `volume 0.2` as soon as a Navigation stream exists, muted or not, and stays there while it exists. The radio plays at a fifth of its level, and every ratio against that reference still looks right.

## What AUD writes, and what it never writes

AUD writes, through `audio/PipeWire.cpp`:

- `Props.volume` (the duck gain) and `Props.mute` on application streams (`Stream/Output/Audio` without a link group);
- `Props.volume` and `Props.mute` on the master: the default sink.

On a sound device's sink the mute is written with `Props.softMute` (`ivx-hmi` `af875cf`). The device gives its node the whole volume as `channelVolumes` and the part left for software as `softVolumes`; a write of `mute` alone makes PipeWire 1.6.8 apply `channelVolumes` instead, and the device's volume counts twice from then on. Measured on the recorded card: after mute and unmute ×0.058 instead of ×0.900. `wpctl` and `pw-dump` show nothing of it: only the recorded sound does.

It **never writes `channelVolumes`**: that is the application's own volume. PipeWire multiplies them, so a stream at its own 0.5 ducked by AUD to 0.25 plays at 0.125 of the reference (measured: ×0.126 on the sink monitor, ×0.125 in QEMU's WAV). Writing `channelVolumes` would overwrite what the user or the app set.

It **never writes the plumbing**: no loopback, filter chain or other node with `node.link-group`. The first image run muted all eight loopbacks and the EQ as unbound streams, and nothing was audible. That is why `PipeWire.cpp` treats a link-group node as plumbing: never a stream, and never the master unless it is the named default. A host test (`PW-…` in `audio/pipewire_test.cpp`) and a mutation keep it so.

A write counts only when it is read back: the backend confirms from the `Props` param that comes back, and a change nobody asked for is reported as `observed()` (a second writer). Grant order (IVX-AUD §8): the ducks and mutes are confirmed, then the new stream is unmuted, then that unmute is confirmed, and only then is the lease active. P07 measured the duck confirmed at 2.042 s and the prompt's unmute at 2.047 s.

## Node identity

- **`object.serial`, not the `id`.** PipeWire's global `id` (what `pw-dump` shows as `"id"` and `wpctl` lists) is reused after a node goes away. AUD, its events and `aud-graph-check`'s `events.txt` name nodes by `object.serial`. The same stream is `id 159` in a dump and `node=178` in the events. Do not compare one with the other.
- **The pid is `pipewire.sec.pid`**, set by the PipeWire server from the socket. It is a property of the **client** object, not of the node: follow the node's `client.id`. `application.process.id` is what the client claims, and AUD does not use it to bind a stream to a client.
- **Unbound streams are muted.** A stream AUD cannot bind to a lease (by token and pid) stays muted.

- **Through `pipewire-pulse` that pid is the pulse server's**, not the application's; the application's own appears only as a claim (`application.process.id`). An application whose stream AUD must bind needs a native PipeWire output.

## mpd in the graph

Measured in the guest with mpd 0.24.9 as a transient unit, output `type "pipewire"`, `mixer_type "none"`, playing a WAV file:

- `pipewire.sec.pid` is the unit's `MainPID`; `media.role` is `Music`; the node is `mpd.<output name>`. It carries no `ivx.aud.stream` token.
- `pause 1` makes the node idle, `pause 0` and `next` (same format) keep it: the same serial.
- `stop` destroys the node; the next `play` makes a new one, with a new serial, muted by the hook.
- With no mixer, `setvol` is refused and `volume` and `channelVolumes` stay 1.0.

Not measured: a format change between tracks, a network stream.

Through `ivx-audiod` on the emulator image `…-20261222173253` (one boot, mpd in a unit of its own, its node read with `pw-dump`): muted until the plugin's unit has focus, then unmuted; muted when that client is killed; still playing while `ivx-audiod` is down, muted when it is back until somebody asks again; a new node after `stop` and `play` is unmuted under the same lease. The kernel there (6.18) has `SO_PEERPIDFD`. The image has no `pw-cat` or `pw-play`: use mpd, or a client of your own.

`pw-dump` lists a second object with mpd's name and `Stream/Output/Audio`, without `params` or `state`: skip what has no `Props`.

## The WirePlumber fragment and hook

`meta-ivx` `recipes-multimedia/wireplumber/wireplumber-config-ivx-aud` (main `98aff5d`) installs two files:

- `/etc/wireplumber/wireplumber.conf.d/60-ivx-aud.conf`:
  - every `~loopback.sink.role.*` gets `mix` for lower and same priority, so WirePlumber takes no focus action;
  - `node.stream.restore-props = false`, so a restored volume or mute is never a second writer (AGL's profiles are already stateless; this says it again);
  - the hook, required in the `policy` profile.
- `/usr/share/wireplumber/scripts/ivx/mute-new-streams.lua`: on `node-added` for `Stream/Output/Audio`, it sets `Props mute=true` unless the node has a link group or `media.role` `Loopback`. An application that plays before asking is not heard. Checked with no AUD running: a plain stream was muted within 10 ms (`aud-graph-check --hook-check`).
  - **The hook comes late.** It mutes milliseconds after the node appears, and once 0.275 s after. Until `ivx-hmi` `8331b9f` AUD had by then unmuted a granted stream, and the hook silenced it again until AUD put it back: 10 of 12 runs with the hook, 0 of 12 without it, 0 of 12 with `restore-props = true` and no hook (so WirePlumber's restore is not the writer). Since `8331b9f` AUD is told of a stream only when that mute is on the graph, and `aud-graph-check` fails on a mute by the hook that is not the stream's first change. In one guest: 16 of 16 runs PASS, 16 of 16 FAIL with the wait taken out.
  - To see it write, change its `Log.info` to `Log.warning` in the guest and restart `wireplumber@policy`; the lines are in the journal. Debug logging of PipeWire and WirePlumber slows the guest so much that the tool's level checks fail.

`meta-ivx` also disables `agl-service-audiomixer` (`SYSTEMD_AUTO_ENABLE = "disable"`), the other writer on volumes. Check on the guest: `systemctl is-enabled agl-service-audiomixer` → `disabled`; `is-active` → `inactive` (exit 3).

To change the fragment: edit in your clone of `meta-ivx`, copy into the build tree, rebuild the image (`build-yocto/GUIDE.md`), boot a private guest (`emulator/GUIDE.md`), run `aud-graph-check`.

## `aud-graph-check`

`ivx-hmi` `audio/graph_check.cpp`: the policy core and the PipeWire backend in one process on the target, with two tone streams of its own. Radio is 440 Hz, `Music`; the prompt is 880 Hz, `Navigation`. A Goertzel meter reads the default sink's monitor in blocks of 50 ms (whole cycles of both tones, so neither leaks into the other's level), a second connection watches every change, and `pw-dump` runs before, during and after. It prints a PASS line per check.

Its second-writer check covers the two streams, the master and the sixteen role loopback nodes: one that is not at volume 1.0 and unmuted, at any time in the run, fails the check and is named. The rig's E03 counts nine PASS lines, so a new condition goes into an existing check, or E03 changes with it.

Build it with the image's SDK, from a clean commit:

    audio/build-graph-check.sh /bigdata/work/ivx-emu/sdk /bigdata/work/ivx-emu/artifacts

This writes `/bigdata/work/ivx-emu/artifacts/ivx-hmi/<commit>/aud-graph-check` with a `.sha256` and `BUILDINFO`. It is reproducible: at `3277fcd` the sha256 was `cc913669…`, the same as the hand-built file; at `2de55b2` it is `d6249693…`. The SDK decides the machine: with an aarch64 SDK the files go to `<commit>/aarch64/`. No AGL aarch64 SDK exists yet, so that branch was only tried with a stand-in compiler. `//audio:graph_check` builds it on the host too (Bazel), which only shows that it compiles.

The quickest run is the test rig, from a clone of `ivx`. It boots its own guest, installs the newest artifact and keeps the evidence under `reports/emu/`; two runs side by side take separate slots:

    scripts/ci emu --image agl-ivi-demo-qt-ivx-emu-20261222152314 --cases E02,E03 --boots 3
    # the control: without the fragment both must fail, E03 naming the loopback
    scripts/ci emu --image agl-ivi-demo-qt-ivx-emu-20261222152314 --cases E02,E03 --boots 1 \
        --prepare "mv /etc/wireplumber/wireplumber.conf.d/60-ivx-aud.conf /root/ && systemctl restart 'wireplumber@*' && sleep 3"

`--prepare` runs any shell line in the guest and keeps its output, so it also serves for a probe of the graph.

By hand, on a private guest (`emulator/GUIDE.md`), copy it in and run:

    scp -P <port> -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null aud-graph-check root@127.0.0.1:/tmp/aud-graph-check
    # in the guest:
    mkdir -p /tmp/aud-p07
    PIPEWIRE_RUNTIME_DIR=/run/pipewire /tmp/aud-graph-check --out /tmp/aud-p07
    PIPEWIRE_RUNTIME_DIR=/run/pipewire /tmp/aud-graph-check --hook-check

Exit 0: every check passed; 1: a check failed; 2: it could not run (no PipeWire, or `DIR` missing or not writable). `--out DIR` leaves `events.txt` (every AUD command and graph change, by serial), `levels.csv`, `summary.txt` and `before.json`, `during.json`, `after.json` (pw-dumps). Copy them out with `scp -r`. How it passed: nine PASS lines, the same on three boots:

    reference   0.5000 / 0.0000
    own 0.5     0.2500 / 0.0000  (x0.500)
    ducked      0.0625 / 0.5000  (x0.125)
    restored    0.2500 / 0.0000  (x0.500)

Measured from outside the guest as well: with `VmConfig.audio="wav"`, the guest's sink is QEMU's HDA card, whose output is `<run_dir>/speaker.wav` on the host. The medians there were ×0.500, ×0.125, ×0.500, and the prompt sounds only while granted.

## Reading a `pw-dump`

`pw-dump` (in `pipewire-tools`, in the emulator image) prints a JSON array of objects. For nodes, look at:

- `info.props`: `object.serial`, `node.name`, `media.class`, `media.role`, `node.link-group`, `client.id` (the client object with that `id` has `pipewire.sec.pid`);
- `info.params.Props[0]`: `volume`, `mute`, `channelVolumes`.

A short reader:

```python
import json
for o in json.load(open("during.json")):
    if o["type"].endswith("Node"):
        p = o["info"]["props"]
        props = (o["info"].get("params", {}).get("Props") or [{}])[0]
        print(o["id"], p.get("object.serial"), p.get("node.name"), p.get("media.class"),
              p.get("node.link-group"), props.get("volume"), props.get("mute"), props.get("channelVolumes"))
```

In P07's `during.json`: the radio stream at `volume 0.25`, `channelVolumes [0.5, 0.5]`; the prompt with `mute False`; every loopback, the EQ and the sink unchanged at 1.0. `pw-cat` is not in the image, despite the image bbappend's comment; `pw-record` was not checked.

## aud-graph-check beside ivx-audiod

The tool is a policy of its own. On an image that runs `ivx-audiod` (from `20261222192532`) the two mute and unmute the same streams: stop the service first (`systemctl stop ivx-audiod`), and start it again after.

From `ivx-hmi` `b2a8284` the tool says so: `FAIL no second writer`, with the line of the other's write. Before, it took every value AUD had ever written for AUD's and passed. Measured on that image: 3 of 3 runs fail beside the service, 3 of 3 pass 9 of 9 checks without it. The line `the hook's mute, once per new stream` in the summary is expected: the session manager's hook can come after AUD's first unmute.

## Open: a stream working against AUD

IVX-AUD §19.5. Measured on the emulator image `20261222152314` with `aud-graph-check --own-client` (`ivx-hmi` `d055193`), twice in one guest with the same result. Levels are on the sink's monitor, against the stream's own full level:

| The stream's client | Enforced | While it writes | 1 s after it stops | AUD reports degraded |
|---|---|---|---|---|
| 1. raises its `channelVolumes` to 4.0 while ducked | ×0.250 | ×1.000 | ×1.000 | yes, from `ivx-hmi` `f28bd94` |
| 2. without focus, writes its mute back every 100 ms | ×0.000 | ×1.000 | ×1.000 | yes |
| 3. ducked, writes its `Props.volume` back every 100 ms | ×0.250 | ×1.000 | ×1.000 | yes |

So AUD's writes on an application's own stream bind only a client that lets them. The remedy needs a point the client cannot write. What an ordinary client may write was measured on image `20261222183500` (PipeWire 1.6.8, WirePlumber 0.5.14), a process of user `agl-driver` on the socket `pipewire-0`:

| It writes | As shipped | With socket access and `rx` for that socket |
|---|---|---|
| another client's stream (mute) | done | refused |
| a role loopback (mute) | done | refused |
| the hardware sink (mute) | done | refused |
| destroys another stream's link | done, one of its two channels stays unlinked | **done as well** |
| its own stream, after the manager muted and ducked it | done | **done as well** |
| its own stream with `target.object` set to the hardware sink | linked past the role loopback | **the same** |

- As shipped every client that reaches the socket is `unrestricted`: `access.socket` is commented out in `pipewire.conf`, which leaves the legacy mode. The socket's file mode is the only gate: a user in neither `pipewire` nor root is refused.
- `rx` was given with `access.socket = { pipewire-0 = "default", pipewire-0-manager = "unrestricted" }` in `module-access` and a WirePlumber `access.rules` entry matching `pipewire.sec.socket = "pipewire-0"` with `default_permissions = "rx"`. mpd still played. Under it a manager must use `pipewire-0-manager` (`PIPEWIRE_REMOTE`), whose file only user `pipewire` and root can open.
- So permissions protect the sink, the loopbacks and other clients' streams. They do not take a client's own stream from it, nor keep it on its role loopback.
- `pw-dump` run as the user in question lists its permissions on every object. `pw-cli` as root took the ordinary socket: set `PIPEWIRE_REMOTE`, or a refused write looks like one that had no effect.
- Not measured: finer permissions than `rx`, refusing `target.object` in WirePlumber, who relinks after a destroyed link.

- The restriction is three pieces that go in together: a `pipewire.conf.d` fragment (`access.socket`), a `wireplumber.conf.d` fragment (`access.rules`), and `Environment=PIPEWIRE_REMOTE=pipewire-0-manager` in `ivx-audiod.service`. Without the third the service stays active and its writes are refused. `aud-graph-check` needs the same variable then, and user `pipewire` or root.
- `aud-access-check` tries the first three rows from inside the guest and undoes what it did: run it as the user in question, `--stream NODE.NAME`; exit 0 all refused, 1 one was done, 2 not measured. `--list` prints every stream and sink with volume, mute and own volume.

    PIPEWIRE_RUNTIME_DIR=/run/pipewire ./aud-graph-check --own-client --out DIR   # DIR must exist; exit 0 = all three measured

A late hook mute after AUD's unmute is undone once and degrades nothing: a host test in `//audio:policy_test`.

## Levels and failures with real clients

Clients of the audio service in a guest: `ivx-audiod-client` (`ivx-hmi` `audiod/`) in a transient unit named `nina-plugin@NAME.service`, with an installed manifest and an entry in `/etc/ivx/services.d`. It sends the requests given as arguments and prints every packet; no Python in the guest.

    systemd-run --unit=nina-plugin@navi -p User=agl-driver ivx-audiod-client --for 14 \
        '{"op":"RegisterStream","stream":"speech"}' '{"op":"RequestFocus","stream":"speech","mode":"GAIN_TRANSIENT_MAY_DUCK","durationMs":14000}'

- QEMU writes the card's WAV only while the card plays. To find a phase in it, note the file's size on the host at each step (the guest fetches a URL, the host writes down the size); a step in which nothing plays has no samples, and what follows it is the next sound.
- The image's mpd up to `20261222192532` picks its MP3 decoder by the ending `.mp3` alone. A test server that redirects `NAME.mp3` to the station's address plays it.

Later, with the radio work: out-of-process clients (IVX-AUD §19.2), the System UI with the PipeWire backend on a target, and pause on a real graph.

## Writing a test client

`pw_stream_set_control` sends every property but mute as an array. That is right for `channelVolumes`; a scalar `Props.volume` sent that way is ignored without an error (PipeWire 1.0.5). Build the `Props` pod and use `pw_stream_set_param`, as `nodeVolume()` in `audio/pipewire_test.cpp` does.

## Not known

- How it behaves on the Raspberry Pi 4's audio (no board run).
- Whether AUD inside the System UI process (`IVX_AUDIO_BACKEND=pipewire`) gives the same result on a target (not run). Through `ivx-audiod` it does: duck ×0.250, two volume steps down ×0.900.
