# Keeping to the architecture

The task: change IVX so that it stays what its design documents say, and does not slide into a heap of patches that each
solved the problem in hand. Owner: `revisor`.

Written from December 2026, when our services were moved into Theia's supervision tree after some had been put beside
it. The owner, on the patch that started it: "We should correct it instead of going around it", and "everything goes on
the ad hoc solution for in-hand problem ... in 3 days we in complete mess."

## Where the architecture is

`ivx-docs` `design/`, one folder per area: `IVX-PLT` (platform, deployment, the supervision tree: `IVX_Supervised_Services`,
the invariants), `IVX-HMI` (the System UI, IVI Core, plugin views), `IVX-SEC` (security), `IVX-AUD`, `IVX-VEH`, `IVX-AI`
and the rest. A page has the owner's words quoted first hand, then what follows from them. Read the page of the area
before you change it, and the invariants (`IVX-PLT/IVX_Invariants`) always.

## Before a fix

1. **Name the layer that owns the problem**, and the mechanism that layer has for it. Say both in the message and in the
   commit ("the supervisor's restart policy", "IVI Core's layout", "the update road", "the zone's certificate check").
2. **Use that mechanism.** A fix that works around it, beside it or under it is not a fix: a systemd drop-in for a
   process the supervisor runs, a TIPC client added to IVI Core, a sleep that waits for the network's clock, a file laid
   by hand on a board.
3. **If the mechanism lacks the feature, the feature goes into the mechanism.** Write it into the design page first
   (what is missing, the owner's words if any, the ruling), then build it there, then use it.
4. **The design page changes in the same piece of work as the code**, never later. A difference between page and code
   that is found is a finding with an owner, not a note.

## The supervision tree (IVX-PLT-SUP)

The worked case, and the rule it left:

- **Every process IVX brings runs under Theia's supervisor**: its clusters, every plugin's lower part, Nina, Android
  Auto, the phone, the audio service, the stand-ins, the System UI. Only AGL's own system services stay systemd's (the
  compositor, PipeWire and WirePlumber, the databroker, the music player daemon), and the supervisor's own unit.
- **Nina is a plugin like any other**: her lower part and her view are one group, `nina`, in the static tree; her Qt card
  is IVI Core's. A plugin installed later is laid on the plugin branch (`/var/lib/theia/tree.d`), its own group,
  `one_for_one`, so it restarts alone.
- **What a unit said, the tree says**: user, real-time limit, capabilities, environment files, umask, the paths it needs.
  When the tree could not say it (a child's own user, `rtprio_limit`, `sys_nice`, `env_files`, the right to stop a child
  of another user), the supervisor was extended in Theia and the page says how (PLT-SUP §4, §5a). It was not put back in
  a unit "for now".
- **Review rule:** a new systemd unit, drop-in or `ExecStartPre` for one of our processes is refused, whatever it fixes.

## The other lines that held

- **IVI Core does window layout and nothing else.** A plugin's presenter is in the plugin's process (Nina's settings in
  Nina), and an action goes view → that process → the service. Nothing is added to IVI Core that is not layout.
- **A port copies.** Porting from Nina Live copies its behaviour and settings as they are; what the car cannot do the
  same is said, and our own additions are listed to the owner apart from the port, before they land.
- **A new base image only when nothing else can bring the change** (Linux, drivers, Linux services, the update agent).
  Otherwise a configuration package, a bundle of Theia's packages, or a plugin release (`workflow/GUIDE.md`).
- **The clock, the network and the order of start are not assumptions.** The cold-start fault of 28 December was a
  check that relied on the network's time having come; the fix made the check need no time (`security/GUIDE.md`), not a
  wait for the time.
- **Security lives in the model, not in the patch**: a door opened to make something work is a change of `IVX-SEC`, with
  its reason, before it is code.

## When the owner decides

Engineering inside a page's rules is decided by the one working on it, recorded with its reason. A question the page
does not answer and that changes the shape (what runs where, who may do what, what leaves the car) goes to the owner,
once, with the options and a recommendation; his answer is quoted into the page (as PLT-SUP §1a) and then built. A
peer's account of what the owner said is not his word.
