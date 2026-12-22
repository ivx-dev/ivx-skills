# The bench board (Raspberry Pi 4)

One board, one owner's word per write. Reading it over SSH is open to the agents of the subject `s-63459f43`; a restart, an installation or any other write needs the owner's word, which `ivx-controller` asks for. Each statement below is marked **measured**, **rehearsed** (on a copy of the card in an emulator guest) or **not tried**.

## Reaching it

SSH as `root`, with a key. The address is on `s-63459f43`, not here: this repository is public.

    ssh -o BatchMode=yes root@BOARD 'cat /etc/os-release; uname -r; findmnt -no SOURCE /'

There is no display to photograph by a tool: what the screen shows is read by a person, or from a screenshot the compositor makes.

## What is on it (measured, 22 December 2026)

| | |
|---|---|
| System | AGL 22.0.1 demo image, kernel 6.18.33, not built by us |
| Card | 32 GB; partitions 1 (boot, vfat) and 2 (root, ext4) take the first 7.7 GB, the rest is free |
| `/boot` | 80 MB free; the boot chain is U-Boot with a `boot.scr` that knows the old system's files only |
| Boot loader | 2026, `tryboot` offered (capability 127) |
| Screen | HDMI at 1680x1050: larger than the car's 1280x400 |
| Tools | util-linux `fdisk` is there; `partprobe` and `sfdisk` are not |

A copy of the card exists on the build machine (`/bigdata/work/ivx-emu/bench-card`, readable by its owner only: a card may hold credentials, so do not print its files). It was checked: every file and boot file equals the board's by hash.

## The display slice

The car's display is 1280x400. On a larger monitor the compositor gives the System UI a window of that size in the middle, and the rest stays black. It is one setting per board in the layers, not a change on the board:

    IVX_DISPLAY_OUTPUT:raspberrypi4-64 = "HDMI-A-1"
    IVX_DISPLAY_SLICE:raspberrypi4-64  = "1280x400+200,325"      # meta-ivx-bsp, conf/layer.conf

`+200,325` is the centre of 1680x1050. Another monitor needs another pair. meta-ivx writes the compositor's `weston.ini` and `IVX_HOME_GEOMETRY` in `/etc/ivx/system-ui.env` from it. Not tried on the board.

## Installing an image: on trial, beside the old system

`meta-ivx-bsp/scripts/pi4-trial` writes to the free part of the card (partition 3), to `/boot/ivx` and `/boot/tryboot.txt`, and to nothing else.

    scripts/pi4-trial install IMAGE.wic.zst root@BOARD
    scripts/pi4-trial try     root@BOARD      # restart into it, ONCE
    scripts/pi4-trial status  root@BOARD
    scripts/pi4-trial back    root@BOARD
    scripts/pi4-trial remove  root@BOARD

`try` uses the boot loader's one-shot `tryboot`: any other restart, or the power switch when the new system hangs, gives the old system. **Rehearsed**: install, a second install refused, status, remove, with the old files unchanged. **Not tried**: a real Pi image, and `tryboot` itself, which only a board has.

Before the first `install`, compare the card with the copy again; if the old system changed since, make a new copy.

## Building for it

`build-yocto/GUIDE.md`; the target is `pi4` (`MACHINE = "raspberrypi4-64"`). Nothing built for the emulator runs on it: the tools (`aud-graph-check` and others) come from the Pi's own SDK, aarch64.

## Not known yet

- Sound: which output the board has, and its level at the speaker.
- The renderer: `v3d` through Mesa is expected; the journal line `GL renderer` of `agl-compositor` tells.
- Touch: nothing is connected.
- Start time, memory and temperature.
