# The bench board (Raspberry Pi 4)

The task: put an image on the bench board, bring it to life, and update it. `ivx-image` builds the image and starts updates on the **test** board; the owner puts in the card, joins networks and lays credentials.

The board is for checking an installation, and for what needs the real thing (voice, a phone, Bluetooth). Look for faults on a virtual machine first: `emulator/GUIDE.md`.

Read first: `build-yocto/GUIDE.md` (the target is `pi4`, `MACHINE = "raspberrypi4-64"`), `security/GUIDE.md` (enrolment, keys, signing). Written from a new card's first day, 28 December 2026. What was not tried says so.

## The rules

- **The card is a secret.** It carries the unit's own pack and, on a unit of the lab, a test account. The image for it, a copy of it and anything read back are 0600, on the signing machine only.
- Reaching it: SSH as `root` with a key, over the bench cable. Its address, its unit id and its station id are not in this repository. Check its host key each time; a new card has a new one.
- Every update goes through the ground station and the car's own update service, as it would for a customer's car. No helper program stays on the car, and no package is copied onto it by hand.
- Don't start an update during a call or while somebody uses the car's screen. Tell the owner first.
- Nobody but the owner reads or writes the Wi-Fi settings (`house.config`, below), the phone link's credentials, or joins the car to a private network.

## A new card, step by step

1. **The image**: the empty base, built from the mains. It has no plugin; those come with the first bundle.
2. **The unit's pack**: `ivxemu`'s `unit image` puts a unit's identity into a copy of the image (first partition) and forgets the pack; from then on only that image has it.
3. **Find the right device before you write.** Name it by its serial number, not by `/dev/sdX`; it must be removable, of a card's size, and not mounted. A person confirms it's the card.
4. **Write, then read back every byte** and compare the sum. A card that takes the write can still be bad: one passed for a card and stopped at the kernel's start.
5. The board starts: it makes its own keys, and shows an empty home screen.
6. **Clock first** (below), then the certificate: the station's run signs the request that the board made. Without the certificate, Theia's services don't answer the station.
7. The first bundle. On a bare card the car itself installs the first one that it is offered; every later one is started from the station.

A faulty card with a unit's pack is erased whole and read back as zeros before anyone throws it away.

### The layout

| Partition | Size | What |
|---|---|---|
| 1 | 130 MiB | boot (vfat): firmware, kernel, `config.txt` |
| 2 | 6 GiB | the system |
| 3 | the rest, grown at first start | `/data`: the updatable state, Nina's data, plugins' state, maps |

There is one system partition, so **a new base means a new card**. Everything else comes by an update: plugins, the System UI, Theia, the updater, the board's settings. Two system partitions wait for a larger disk.

## The clock

The board has no battery clock. It starts in the past, and then every certificate looks "not valid yet".

- On the bench, a **time server on the cable** gives the time (its address comes with DHCP). `connmanctl clock` must say `TimeserverSynced = True`. The server's address shows under `connmanctl services SERVICE`, not there.
- `ivx-zone` (0.3 and later) doesn't refuse a certificate because of a wrong clock; it moves the clock forward to a time it can trust, and waits for the server for the rest. Seen after two cold starts: the station got an answer after about 40 seconds.
- Set no clock by hand on a board that has such a server: it hides the fault.

After a restart, in this order: the clock, then `systemctl --failed`, then whether the station gets an answer.

`ivx-zone-theia-cert.service` shows **inactive (dead)** after it did its work. That's right: it runs once for each change of the certificate, started by its path unit. Look at its journal and at Theia's `com`, not at its state.

## Networks

- **The cable** is the default, and what updates use on the bench.
- **Wi-Fi** is ConnMan's. The owner lays `/var/lib/connman/house.config` (0600, root) with the network's name and pass phrase; ConnMan joins by itself. Agents neither read nor copy that file. No name, pass phrase or address goes into a log, a note or a package.
- **Bluetooth** is off on a new card unless the board's configuration package says otherwise. A person's later choice stays.
- The private network's client is in the base, but joined by the owner alone, with a one-time key.

## Settings of the board

They come in a **configuration package** named by processor and board, `ivx-config-aarch64-pi4` (`ivx`, `config/platforms/`), not in a new base. The installer refuses it on another board. Change a named setting there, raise the version, and bring it by an update. `config.txt` is written from it on the board, so a change made there by hand is lost.

The display slice is set in the layers. The car's display is 1280x400; on a larger monitor the picture gets a window of that size and the rest stays black:

    IVX_DISPLAY_OUTPUT:raspberrypi4-64 = "HDMI-A-1"
    IVX_DISPLAY_SLICE:raspberrypi4-64  = "1280x400+200,325"      # the centre of 1680x1050

See such a setting *work*, on the screen or in a guest of the same size, before you call an image ready: once it was in the file, and no program read it.

## An update

1. `ivx-image` builds the bundle: whole, or only what changed (it names the release it starts from).
2. The security owner reads the list and says yes; it's signed on the signing machine.
3. It is uploaded and offered to this one car.
4. The install is started through the station (`image/check`, then `image/install` with the release's name). The station calls the car's `com`; the car's updater verifies the signature and the start release, and installs.
5. Then look: the release that runs (`mender-update show-artifact`), `systemctl --failed`, the station's step (`done`), Nina and the System UI back.

The step says `checking`, `offered`, then `done`; `up_to_date` is a success too. Several bundles that build on each other go one after the other; stop at the first that fails. Today every group of our programs restarts with an update; restarting only what changed isn't built yet.

## Helpers

On the machine that has the operator's certificate there are small scripts, not published because they know one unit: `pi5unit-ssh.sh` (a command on the board, host key checked), `pi5unit-first.sh` (first contact: who it is, its public keys, who gets in), `pi5unit-rtdb.sh` (reads one node of Theia's live state over mutual TLS), `gs-ask.sh` (one call to the station), `pi5-install.sh NAME…` (step 4 and 5 above). To read `rtdb` you need an operator's certificate of the fleet; there is no other way in, and it writes nothing.

## What broke, and what it was

| What you see | Why | Do |
|---|---|---|
| the kernel starts and stops at once, another card works | a bad card | another card; erase the bad one |
| the station gets no answer after a restart | the clock, or no certificate | `connmanctl clock`; `/security-zone/certs/device.crt` is there? |
| "not valid yet" for a certificate made minutes ago | the board's clock is hours behind | the time server |
| the station says 502 on the first call | `com` isn't up yet, or the station has no address for the car | wait a minute, then see the address |
| Bluetooth is off after a new card | its stored state is new | the configuration package |

## Not known yet

- The level at the speaker, and sound errors in a long playback.
- Temperature and memory over a day.
- A start with neither time server nor network, longer than a few minutes.
- `meta-ivx-bsp` `scripts/pi4-trial` (a second system in a card's free space, started once by `tryboot`): rehearsed in an emulator only. With today's layout, the card has no free space for it.
