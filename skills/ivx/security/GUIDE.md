# Security in IVX work

The task: build, test, update and operate IVX without putting a secret where it does not belong, without opening a door the
security model does not name, and without trusting what only looks trusted. Owner: `revisor`.

The model itself is in `ivx-docs` `design/IVX-SEC/` (start with `IVX_Security_and_Privacy_Architecture_v0.2.md`; the
principles P1…, the network rules N1…, the boundaries B1… are cited from it). This guide says how the work is done; where it
and the model disagree, the model is right and the guide is mended.

Written from the work of December 2026: the first bench board's updates, its cold start, the build machines' move.

## Secrets

- **A secret lives in a file**, mode 0600 in a folder of 0700, never in a repository, a commit message, a configuration
  file, a URL, a log line, a chat or a subject. A tool that handles one prints no name of a secret file and none of its
  content; it says only whether the file is there.
- **The person signs in.** No agent types a password, a verification code or a client secret, copies a password from one
  place to another, or clicks a consent for the owner. A Wi-Fi password, an account's key, a token: the owner lays it, or
  runs the one command that moves it without showing it. The agent then checks the result, not the secret.
- **The owner creates** every key, account, token, cloud project and repository. An agent asks; it does not make one.
- **Not read at all:** Nina's own files (her `.config`), the maintainer's tokens, the Mender admin login and its
  environment file, the test accounts' list, another agent's keys. A copy that holds them is a secret too: an image with
  Nina's files in it is a secret, and so is a disk image or an extract of a card that held a unit's pack.

## Keys in images

- **No head-unit key or certificate in any repository, patch, package, image, SDK, log or chat.** A unit's identity is
  made in its security zone (`/security-zone`) and certified by its fleet's station; a test identity comes by the unit's
  pack, never baked in.
- **A build machine holds no account's keys** (`IVX_KEYLESS`): told of any, the build refuses; an image with a file in
  Nina's `.config` is not finished. Where a test account's files are wanted, they are laid into the finished image's data
  partition as a last step, on the one machine that may hold them, by a tool that changes nothing else and proves it.
- **An SDK is published only after its package list is read**: no key, no token, no vehicle-databroker token, no
  development certificate, no private repository's code.
- Vehicle-databroker tokens are minted per image and never kept (`meta-ivx` `scripts/mint-vehicle-tokens`). The broker
  still has its upstream test keys on the bench: an open finding.
- The Android Auto key lives in the board's security zone and in no package or bundle.

## Signing and the update road

- The fleet key signs only what comes from commits on `main`, built by `ivx-image`.
- Each signing needs `revisor`'s yes **on the manifest's SHA-256**, which the reviewer computes itself from inside the
  artifact (`tar -xOf X.mender manifest | sha256sum`) and compares **in full** with the one asked for, together with the
  packages' sums listed in it. A renamed or repacked artifact is a new manifest and needs a new yes; an old yes lapses.
- Bundles for guests only are named `ivx-trial-…` and are never offered to a car.
- The updater takes a closed list of the image's own packages in a bundle (Theia's three, itself, Tailscale, the security
  zone's programs), keeps the image's own files of them as the way back, and refuses a `theia-rig` that opens a door:
  `THEIA_COM_INSECURE`, mutual TLS dropped, a zone path outside `/security-zone`, a node that does not wait for its key.
  Widening that list or that check is a security change: it goes to `revisor` with the reason.
- An update is installed only when the car is parked and no call is on; nothing is installed on the bench board between
  22:00 and 08:00.

## The SDK, development machines and a plugin's release

- **An SDK is taken by its tag and checked by its sum** (`SHA256SUMS` of the release, compared in full) before it is
  unpacked; an SDK from anywhere else, or one whose sum does not match, is not used.
- **A development machine holds no fleet key, no unit pack, no operator certificate for a car and no test account's
  files.** It builds and tests in host builds and in emulator guests; it does not sign, and it installs nothing in a car.
  A guest it runs enrols only with a test station.
- **A plugin's repository publishes no package.** A CI that it has runs its checks and holds the repository's own `GITHUB_TOKEN`
  with `contents: read`, and nothing else: no fleet key, no signing key, no account's token. Its actions are pinned by commit, not by tag.
- **A fleet builds a plugin itself, from a commit on `main`, and publishes it to its own depot** ([theia-depot, `docs/depot.md`](https://github.com/perotheia/theia-depot/blob/main/docs/depot.md)). The commit is written down with it.
  The package (rpm) is reproducible: a second run gives the same sum. The `.mender` around it is not yet (its header carries the time it was made):
  compare the packages inside, and the difference is a finding to close.
- **Who may sign and who may offer.** A person with the role `release`, or in a development fleet its build tool, asks for the signature with
  their own key; the vault checks that and signs. A build tool may offer a package to test units named one by one. Offering it to the fleet, and
  taking it back, is a person's.
- **The depot is not trusted by the car.** The car takes a package by its signature, checked with the keys in its own security zone, and none older than
  the highest version it ever ran.
- **Nothing private goes into a public build:** the private plugins (and their code) are built only on the build
  machine, from their private repositories, by read-only deploy keys that the owner adds. Such a key opens one repository,
  cannot write, and lives in a 0600 file on that machine only.

## The unit

- **The pack** (`ivx-unit.tar`) is a secret until imported; the import wipes it. A card or medium that held one is erased
  and the erasure verified before it is used or given away; if that cannot be done, it is destroyed or the unit revoked.
- **The board certificate** is for the board's life. It is checked at every start for its key, its unit and its fleet,
  and only then does com start: `certs/device.crt` is the name of a certificate found good; a station lays
  `certs/device.crt.laid`.
- **The clock is not a security input at start.** A board without a battery starts with an old time: a check that reads
  the wall clock before the network's time has come refuses a good certificate, and nothing retries it (28 December
  2026). Certificates are checked without their dates (they are life-long); the clock is only ever moved forward, to the
  pack's time and to the first day of a certificate that passed every check; the right time comes from the station's
  time server on the cable.
- **com serves mutual TLS only.** rtdb and the operator's window need an operator certificate from the station's signer
  (short-lived); a development certificate is never copied to a board.

## The network

- **VPN is access, not authority** (N1): who may do what is decided by certificates and the station, never by being on
  the tailnet. Tags: the station `tag:fleet-gs`, a car `tag:fleet-rig`, a build machine `tag:fleet-build`. A build
  machine reaches the station on 443 and no car; a car reaches the station on 443 and no other car. The policy file has a
  test for each rule; a new rule comes with its test.
- **The bench cable carries nothing onward.** It gives a board an address and the time, and the station's own network
  reaches a board's com (7700) on it, nothing else. Internet comes by Wi-Fi or the modem, never by the cable: the
  network manager keeps the cable below them (`PreferredTechnologies`).
- **A listener on every interface is a finding.** On the bench board today: ssh, the music player, the databroker, the
  diagnostic port and com listen on all of them (N-1): on a house Wi-Fi they are open to every device there.
- **Wi-Fi settings** are a file the owner lays (`/var/lib/connman/*.config`, 0600). No agent reads or copies it.

## Public repositories

IVX's repositories are public.

- No household data, credentials, account e-mail, home paths, machine addresses or names of people. Tests use invented
  people and the documentation ranges: addresses `192.0.2.x`, phone numbers `+1-555-01xx`, MACs `00:00:5E:00:53:xx`.
  A device identifier appears only as a count. A private-range address on a public branch is not proof it is invented:
  use the documentation range.
- Before a push that makes something public, check it for secrets and personal data and say in the report what you
  checked.
- A GPL-3.0 source is never copied into an Apache-2.0 repository.

## Findings that are open

Every-interface listeners on the board; the databroker's upstream test keys; `/run/wayland-0` writable by all; the
station accepting any fleet board certificate without binding it to the unit it asks for; Nina's view needing `execmem`
under SELinux; the data partition's SELinux labels. Each is on the security subject; a fix goes through `revisor`.
