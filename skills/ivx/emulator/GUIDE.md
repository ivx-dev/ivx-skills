# The emulator

The task: run the IVX image under QEMU on the build machine, reach the guest, read what it does, measure what it plays, and leave the shared instance alone. Owner of the emulator code and layer: `ivx-image`. The test rig built on it (`ivx` `integration/emu/`) is `emu-rig/GUIDE.md`.

Read first: `ivx` `integration/emu/ivxemu/README.md` (the panel, the console, the vehicle signals, the factory base, as the Android Emulator's counterparts).

Written by `ivx` from what it ran on the build machine, 21–22 December 2026. Every path is that machine's: on another machine there is no shared instance and no `/bigdata`; choose folders of its own for `IVXEMU_*` below.

QEMU comes from Ubuntu's archive: `sudo apt-get install -y --no-install-recommends qemu-system-x86 qemu-utils ovmf swtpm mtools qemu-system-modules-opengl` (simulate first: it must remove nothing). A guest with its window (`./demo start` without `--headless`) needs `qemu-system-modules-opengl`: without it QEMU stops with "Display 'egl-headless' is not available". `mtools` (`mcopy`) lays a new guest's unit pack onto its boot partition (`ivxemu/shell.py`); without it `./demo start` fails. `/dev/kvm` must be readable and writable by the user.

**Ubuntu 24.04: a black window.** Its virglrenderer 1.0.0 refuses the guest's GL: `qemu.log` says `vrend_decode_ctx_submit_cmd:
context error reported 4 "ivx-system-ui" Illegal command buffer`, the guest says `ivx-system-ui: home shown`, and the window stays
black. It is not the graphics card: the NVIDIA's render node (`egl-headless,rendernode=/dev/dri/renderD129`) gives the same; 22.04's
0.9.1 draws. Two ways that draw (1 January 2027):

- `./demo start --no-gl --cpus 6`: the processor draws the guest's screen (virtio-vga, as a headless guest), the window reads it as ever.
- virglrenderer 1.3.0 from its own project, in a folder of yours, for QEMU alone, never into the system. The project publishes no
  tarball sum: check the tag's commit against the release (`ca50e008863837e094747a69974dde3ae148aeaa`). Needs `meson` (and
  `libepoxy-dev libdrm-dev libgbm-dev`) from Ubuntu's archive:

      git clone --depth 1 --branch 1.3.0 https://gitlab.freedesktop.org/virgl/virglrenderer.git src && git -C src rev-parse HEAD
      meson setup build src --prefix=$V --libdir=lib --buildtype=release -Dvenus=false -Dvideo=false -Dtests=false && ninja -C build install
      LD_LIBRARY_PATH=$V/lib ./demo start ...     # the guest's QEMU alone: check /proc/<qemu>/maps names $V/lib/libvirglrenderer.so.1.11.0

  Seen with it: the window drawn with GL, no virgl error in `qemu.log`. Whether the map moves smoothly was not seen (that guest had no
  maps); at rest only the clock changes, and a page change takes one or two frames.

## What it is made of

The Python package `ivxemu`, in `ivx` at `integration/emu/ivxemu/`; run it from `integration/emu`. It moved there on 22 December from `/bigdata/work/ivx-emu/emu/` (local git, no remote, last commit `4881039`). **Change it in `ivx` only.** The old directory stays because the shared instance was started from it, and its `.venv/` (`grpcio grpcio-tools PySide6 kuksa-client pytest`) is the one to use. `ivxemu/vm.py` alone needs no venv.

`ivx` is public: no path of this machine in the code. `ivxemu/places.py` reads them from `IVXEMU_HOME` (or `IVXEMU_VM`, `IVXEMU_PKI`, `IVXEMU_MENDER_ENV`, `IVXEMU_MENDER_CERT`), in the environment or in the ignored `integration/emu/local.env`. On this machine:

    IVXEMU_VM=/bigdata/VM/agl-qemu
    IVXEMU_PKI=/bigdata/work/ivx-emu/pki
    IVXEMU_MENDER_ENV=/bigdata/work/ivx-emu/mender-admin.env
    IVXEMU_MENDER_CERT=/bigdata/work/ivx-emu/mender-server/compose/certs/mender.crt

| Part | What |
|---|---|
| `ivxemu/vm.py` | `VmConfig` and `Vm`: QEMU with a qcow2 overlay on a base image that is never written, QMP, the serial log, ssh, screenshots (QMP `screendump`), the HDA line out |
| `ivxemu/service.py` | the control service (gRPC, `127.0.0.1:50070`) and the text console (`127.0.0.1:50071`); owns **one** `Vm` |
| `ivxemu/client.py` | the test library (`Emulator`) over that service |
| `ivxemu/panel.py` | the toolbar and extended-controls window (PySide6), a client of the service |
| `ivxemu/godwit.py` | an emulated Godwit dial, USB HID over usb-redir (ports 4011, 4012) |
| `ivxemu/vehicle.py` | the link to the FlexRay gateway stand-in in the guest (virtio-serial, port 4013) and VSS readback |
| `ivxemu/pki.py`, `ivxemu/fleet.py` | the dev fleet CA and provisioning; the local Mender server |
| `ivxemu/console.py`, `qmp.py` | console protocol; QMP client |
| `ivxemu/proto/ivxemu/v1/emulator.proto`, `ivxemu/v1/` | the service's API and its generated stubs |
| `ivxemu/tests/` | pytest against a running service: vehicle, dials, display, factory base; `tests/guest/` runs in the guest |

`scripts/ci host` runs the tests that need no guest (`integration/emu/tests/`).

The guest side is the `meta-ivx-emu` layer (`build-yocto/GUIDE.md`).

`/bigdata/VM/agl-qemu/` holds the images and run directories:

| Path | What |
|---|---|
| `ivx-emu.wic`, `bzImage-ivx-emu.bin` | the shared instance's base image (raw, written 21 December 21:46, by its time from the `build-14` image; how it was converted is not recorded) and kernel, the `VmConfig` defaults |
| `run/` | the shared instance's overlay (`disk.qcow2`), `qemu.log`, `serial.log`, KUKSA CA |
| `aud-run/` | a private instance's run directory (AUD-EXP-P07) |
| `service.log` | the shared service's output |
| `agl-qt.wic`, `agl-ivi-demo-qt-qemux86-64.wic.zst`, `bzImage-qemux86-64.bin`, `run-agl.sh`, `run-ivx-emu.sh` | the plain-AGL experiment; not used by the IVX image |

## The shared instance: do not touch

One control service runs on this machine, started from `/bigdata/work/ivx-emu/emu/` as `.venv/bin/python -m ivxemu.service`, logging to `/bigdata/VM/agl-qemu/service.log`, on ports 50070 (gRPC) and 50071 (console). Its VM uses `ivx-emu.wic` and `run/`, ssh on 2222, forwards 17700 (Theia com), 15555 (Databroker), 14014 (flexgw TCP), dials 4011 and 4012, flexgw 4013, and a GTK window on the desktop.

- Restarting or changing the service needs the project owner's word.
- The owner closes the emulator window; do not.
- `pytest` in `ivxemu/tests` goes through this service: **it starts the shared VM, fresh unless `IVXEMU_KEEP=1`**. A fresh start discards the shared overlay. Say on your subject before you run the suite.
- Do not take screenshots of the desktop or the root window. Use QMP `screendump` (`Vm.screenshot()`), which reads the guest's own framebuffer.

## A guest of your own

Testing in guests is claudia's (the owner, 26 December 2026): another agent hands over a bundle, claudia gives the verdict. The rules of every guest: no room microphone (a private source and sink: `PULSE_SOURCE=claudia_mic.monitor PULSE_SINK=claudia_ear`, or none), nothing out of the desk's speakers, the owner's guest (ssh 2272) and `vm1` are never touched, and a guest's disk, which holds the test account's files, is deleted when the guest ends.

The way, since 24 December: `integration/emu/demo` (`ivxemu/demo.py`), from `integration/emu` of an `ivx` clone. A bare base image (`agl-ivi-demo-qt-ivx-emu-bare-<stamp>.wic.vmdk`) and a bundle laid on it by the update module, as a car gets it; the guest enrols at the fleet's station when it starts under ivx-image's `with-station.sh`:

    export IVXEMU_DEMO_RUN=<a run folder of yours> IVXEMU_DEMO_PORT=<its ssh port> \
           IVXEMU_IMAGES=<images folder> IVXEMU_BUNDLES=<bundles folder> IVXEMU_DEMO_IMAGE=<base>.wic.vmdk
    taskset -c 5-31 with-station.sh ./demo start --fresh --headless --no-mic --bundle <bundles>/first-<stamp>
    ssh -i <IVXEMU_SSH_KEY> -p <port> root@localhost '...'
    ./demo stop; rm <run folder>/disk.qcow2

`--fresh` begins anew (a new identity, Nina's key too); without it the disk with its laid bundle is kept. `--update-client` keeps Mender's client for a guest that takes an update; `--mic` and `--sound` only when the test needs them, with the private sink and source. A later bundle goes in as on a car: copy the `.mender` in and `mender-update install`, then `mender-update commit`. Ran so on 28 December (base `bare-20261228104827`, Theia's certificate from the station 10 s after the start, Ready at 77 s).

A guest's run folder is small; put it where there is room (`/home` below 30 G counts as full).

The older way, by hand: a private `Vm` with its own run directory and ports. This is how AUD-EXP-P07 ran (three boots, 22 December):

```python
import os, sys, time
sys.path.insert(0, "integration/emu")      # from the root of an ivx clone
from ivxemu.vm import Vm, VmConfig

DEPLOY = "/bigdata/work/ivx-emu/build-qemux86-64/tmp/deploy/images/qemux86-64"
IMAGE = f"{DEPLOY}/agl-ivi-demo-qt-ivx-emu-20261222152314.wic.vmdk"
cfg = VmConfig(image=IMAGE, kernel=f"{DEPLOY}/bzImage-qemux86-64.bin",
               run_dir="/bigdata/VM/agl-qemu/aud-run", display="none", gpu="virtio-vga",
               ssh_port=2232, forwards={}, dial_ports={}, flexgw_port=4093, audio="wav")
os.makedirs(cfg.run_dir, exist_ok=True)
if os.path.exists(cfg.overlay):
    os.unlink(cfg.overlay)      # vm.py makes a new overlay, -F vmdk for a .vmdk base and raw otherwise
vm = Vm(cfg, lambda src, kind, detail: print(f"[{src}] {kind} {detail}", flush=True))
vm.start()
for _ in range(240):
    if vm.ssh_ready():
        break
    time.sleep(1)
time.sleep(20)            # P07 waited this long for PipeWire and WirePlumber
rc, out, err = vm.exec("systemctl is-active pipewire wireplumber@audio wireplumber@policy", timeout=60)
vm.stop()
```

- Pick ports nobody uses: the shared instance has 2222, 4011–4014, 14014, 15555, 17700; P07 used ssh 2232 and flexgw 4093. The test rig takes ssh 2240+N and flexgw 4090+N for its slot N, so stay out of those ranges (ssh 2262 and flexgw 4192 were free and worked). `forwards={}` and `dial_ports={}` leave out the forwards and dials.
- `display="none"` needs `gpu="virtio-vga"` (the GL device needs a display).
- The run directory is about 6 MB after a boot: the overlay holds only the guest's writes. Delete it when you are done with it.
- `qemu.log` then says "Unable to connect character device flexgw: … Connection refused": nothing listens on the flexgw port without the service. It is harmless; the guest boots.

How it worked: `ssh_ready()` true, and `serial.log` ends with `qemux86-64 login:`.

## Reaching the guest

Images from 24 December on let in nobody without the key (`ivxemu/places.py`: `ssh/` in `IVXEMU_HOME`, or `IVXEMU_SSH_KEY`); older ones had `root` with no password. `Vm.exec()` runs:

    ssh -q -p <ssh_port> -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
        -o ConnectTimeout=5 -o BatchMode=yes root@127.0.0.1 '<command>'

Copy files with `scp -P <ssh_port>` and the same `-o` options. Do not depend on there being no key: take the ssh options from the target's configuration, so a later image with a key still works.

## What is on the screen

From `…-20261222192532` on, IVX Home fills the 1280x400 output: `ivx-system-ui` is agl-compositor's one shell client. `ivx-shell` and AGL's `homescreen` and `launcher` are gone. A black screen with an active unit is possible, so look at `Vm.screenshot()` and not only at `systemctl`.

`ivx-audiod` runs from the start and **mutes every audio stream it does not know**. A tool of your own that plays sound is silent, or fights with it over the volume; if the tool is the policy under test (`aud-graph-check`), run `systemctl stop ivx-audiod` first and start it again afterwards.

## Theia's configuration service (PER) in the guest

`WatchConfig` answers "watch armed", but the image has no `netgraph.json`, so PER logs the subscriber as UNRESOLVED and no change reaches anybody; no service of the image subscribes by itself. A test that needs changes delivered must be the subscriber itself. After an etcd outage the image from `…-20261222183500` on delivers again (8.7 s after etcd is back, one measurement).

## Reading units and logs

    systemctl --no-pager --plain list-units 'pipewire*' 'wireplumber*'
    systemctl is-enabled agl-service-audiomixer; systemctl is-active agl-service-audiomixer
    journalctl -b --no-pager -u <unit>
    cat /proc/asound/cards

The guest's console output is `<run_dir>/serial.log` on the host; QEMU's own is `<run_dir>/qemu.log`. The System UI is `ivx-system-ui.service` (it prints `ivx-system-ui: home shown` when Home is on the screen), the audio service `ivx-audiod.service`, the compositor `journalctl -b -t agl-compositor` (its unit's log has only systemd's lines). Read unit names from the guest; do not assume them. The plain `wireplumber.service` is **masked** and reads `inactive` on a healthy guest: AGL runs `wireplumber@audio`, `@bluetooth`, `@policy` and `@video-capture`. `mpd.service` is inactive until something connects to `mpd.socket`.

## The speaker: HDA line out to a WAV

`VmConfig.audio="wav"` (the default since emulator `4881039`) adds

    -audiodev wav,id=snd0,path=<run_dir>/speaker.wav -device ich9-intel-hda -device hda-output,audiodev=snd0

The guest sees one HDA card. With the image's WirePlumber, its default sink is `alsa_output.pci-0000_00_03.0.analog-stereo`. Everything the guest plays to it is written to `speaker.wav` on the host, so levels can be measured outside the guest. Read it after `vm.stop()`: that is how it was read for P07, after QEMU closed the file. `audio="none"` leaves the card out; `"host"` plays to this machine's sound server (never in a guest that is not the owner's: the desk's speakers), `"silent"` keeps the card with nothing behind it. The shared instance runs an older `vm.py` without the card, until its service is restarted (owner's word).

For measuring in the guest instead, `pipewire-tools` is in the image: `pw-dump` and `pw-cli` are there, `pw-cat`, `pw-play` and `pw-record` are not. Set `PIPEWIRE_RUNTIME_DIR=/run/pipewire` for them. See `audio-graph/GUIDE.md`.

## An old clock: a cold start without a battery clock

A Pi has no battery clock. `IVXEMU_RTC_BASE=2026-10-27T00:00:00` (UTC, or with its offset) starts the guest's hardware clock there (`-rtc base=…,clock=vm`); with KVM the guest then gets `-cpu host,-kvmclock` (`ivx` `0eecf1d`), because kvm-clock gives it this machine's time and its kernel never reads the hardware clock. How it worked: the guest's journal says `rtc_cmos PNP0B00:00: setting system clock to 2026-10-27T00:00:01 UTC`, then systemd advances it to `/usr/lib/clock-epoch`.

Then the image's `ivx-unit` steps the clock to the unit pack's time (`/var/lib/ivx/made`, seconds since 1970) if the clock is behind it, before the zone checks Theia's certificate. A demo guest's pack is made seconds before it enrols, and the station dates a certificate 5 minutes back, so in a fresh guest the pack's time is after the certificate's first day and an old clock shows nothing. To see what a Pi sees, whose pack is older than its certificate, the pack's time has to be older than the certificate's `notBefore` (28 December: seen, not yet a recipe of this page).

## Display

The shared instance shows the guest in a GTK window at 1280×400@60 (`Virtual-1`). A headless guest has no window; `Vm.screenshot()` returns a PPM of the framebuffer through QMP all the same.

## Theia in the guest

- The services' lines are in the journal, under `theia-run` (`journalctl -b -o cat | grep '\[com_grpc_proxy\]'`); images before 24 December wrote them to `/tmp/theia/<service>.log`.
- From image `…20261222183500` on, a child over its restart budget ends the supervisor and systemd brings the whole stack back in about 4 s. Before, the unit stayed active with no children.
- The guest has no `pkill`; use `killall` or `kill $(pidof …)`.
- PER delivers a config change only to a subscriber named in `/opt/theia/netgraph.json`, and the image has no such file (open on `s-e6ae0573`).
- The supervisor starts only when the guest has an identity and etcd answers. The identity, from 24 December on: `ivx-unit` lays the unit's pack; `ivx-zone` makes Theia's key in a token of the security zone (emulated: SoftHSM, token `theia`, served to com alone) and its request, which the fleet's station signs (a guest under `with-station.sh`); `ivx-zone-theia-cert.service` checks `/security-zone/certs/device.crt` (its key, this unit, its fleet), and then Theia starts. com (`com_grpc_proxy`) serves mutual TLS on 7700: a knock from inside the guest (`openssl s_client -connect <its address>:7700`) is answered with the unit's certificate under the fleet's CA. A certificate the zone does not take is set aside as `device.crt.refused`, and com stays down. Before 24 December: `/etc/theia/pki` by `ivxemu.pki provision`.
- **`systemctl is-active theia-supervisor` proves nothing.** One service that crashes four times within 5 s makes the supervisor stop all of them and stay active with none. Count the processes: 13 on this image.
- **Do not test a configuration change at run time without checking PER first.** With the image's etcd client (0.15.4), a PER that started without etcd logs `store: etcd @ …` all the same, answers `(absent)`, and delivers no change until it is restarted (`s-e6ae0573`). Its log is `/tmp/theia/per.log`. Theia's fix is not in the image yet.

## Slow, flaky, not known

- Boot to ssh: 5.6 s after QEMU's start, `wireplumber@audio` active 0.3 s later (one headless boot of image `…-20261222152314`, 22 December, machine lightly loaded). The 240 s and the extra 20 s above are generous.
- The tests in `emu/tests` were last run on 21 December, against the shared service. Their state on the current image is **not known**.
- Snapshots, `Vm.reset()` and the panel's VM page: not used by `ivx` beyond the panel's first tests.
