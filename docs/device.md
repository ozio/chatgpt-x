# Device workflow

During development the app is built on the Mac and installed over USB on a
jailbroken iOS 6 device (iPhone, iPod touch or iPad) connected to it.
`scripts/phone.py` drives everything. These `make` targets wrap it:

```bash
make phone-setup      # once per device: profile, SSH key, USB tunnel, device checks
make phone-doctor     # check the route: USB identity, SSH, installed app
make phone            # build current source, install, verify
make phone-build      # build only
make phone-install    # install the latest verified build, then verify
make phone-check      # verify installed bytes, process, foreground and app state
make phone-screen     # take a native screenshot
python3 scripts/phone.py window  # development app window only
make phone-restart    # one cold launch, keeping a supplied draft
make phone-touch-install   # touch input for tap, swipe and longpress (restarts the device UI)
```

With one set-up device connected, every target finds its profile. With several,
add `DEVICE=<name>` (for example `make phone DEVICE=ipad`). `PHONE_ARGS` passes
other flags, for example `make phone-check PHONE_ARGS='--package /abs/path --launch'`.

For updates and developer restarts, the USB tool archives a foreground
checkpoint only when it stopped the matching process, the installed build
matches and the marker still has the same hash. It leaves signal records,
interrupted launches and records from already stopped apps in place.

## Requirements on the device

From Cydia, after the jailbreak:

- **AppSync Unified** (repo `https://cydia.akemi.ai/`). It lets iOS install
  IPAs not signed by Apple and provides `/usr/bin/appinst`. Without `appinst`
  the tool installs through installation_proxy over USB; AppSync is still needed.
- **OpenSSH** (package `openssh`): the Mac reaches the device over SSH through a
  USB tunnel, and Codex computer pairing uses its `ssh-agent`. The app starts
  its own agent, which holds the device key so that the app cannot read it
  (`ios/api/codex/pair/CGXCodexPairAgent.h`). The key lives in the agent's
  memory: after the device restarts, forget the local setup and pair again.
- **uiopen**, to open the app and the kit gallery from the Mac.
- **Cydia Substrate** (MobileSubstrate) is needed for the touch input helper.
  The app itself does not require it: WebPort prefers the device's
  `/usr/lib/libsubstrate.dylib` when it loads and provides `MSHookFunction`,
  and otherwise uses the bundled `CGXSubstrateShim.dylib`. The bootstrap
  records which one it used as `hooking` (`system` or `bundled`).
  [Startup codes](web-runtime.md#reading-an-error-report) distinguish a
  missing library, a loader failure and a missing function.

On the Mac: `brew install libimobiledevice ldid make cmake` (libimobiledevice
gives `idevice_id`, `ideviceinfo` and `iproxy`).

## Setting up a device: `make phone-setup`

Connect and unlock one iOS 6 device or an iPhone 4s on 8.4.1 (12H321)
or 9.3.6 (13G37). Use a distinct profile name for each OS after a restore.
When multiple profiles match the same connected phone, the tool checks
the live OS build before selecting a profile. Run in a terminal:

```bash
make phone-setup NAME=iphone   # NAME is your choice; default: the model, e.g. iphone5-2
```

The script:

1. reads the device identity (model, iOS version and build) and UDID;
2. starts `iproxy` from a loopback port (2300–2399) to the device's port 22,
   bound to that UDID. Later `phone.py` runs start it again when needed;
3. scans the device's SSH host key and shows its fingerprint. Compare it with
   `ssh-keygen -lf /etc/ssh/ssh_host_rsa_key.pub` on the device and confirm
   (or pass `--accept-host-key`);
4. creates an RSA key for this device and authorises it. If the key is not on
   the device yet, ssh asks **you** for the device's root password once (the
   jailbreak default is `alpine`; change it with `passwd`). The password is not
   stored. An agent never types it: without a terminal the script prints the
   command for a person to run;
5. lists what is installed on the device (`appinst`, `uiopen`, OpenSSH,
   MobileSubstrate, touch input) and what to do next.

Everything lands in the git-ignored `.private/devices/`: `<name>.json` (the
profile) and `<name>/` (SSH config, known_hosts, key, touch token). Run it again
at any time; it keeps the key, port and host key.

The profile binds the tools to that exact device: the same UDID, model, iOS
version and build. If you update iOS or swap devices, run setup again. Before any
install the tool also checks that a small helper on the device reports the same
UDID and hardware over SSH.

Profiles made by hand before `make phone-setup` (`.private/phone.json` with an
`askpass` script) still work through `--profile`; they are matched against the
device list in `SUPPORTED_DEVICES` in `scripts/phone.py`.

## Touch input

`tap`, `swipe` and `longpress` need a small development helper on the device,
built from `ios/phone-tools/touch/` and never shipped in the app:

```bash
make phone-touch-install    # build with a per-device token, install, restart backboardd
make phone-touch-ping       # state: locked, frontmost app, ready
make phone-touch-uninstall  # remove it, restart backboardd
```

`ChatGPTXTouch.dylib` loads only into `backboardd` and replays touches the way
a finger does. It accepts a request only with the token from your
`.private/devices/<name>/touch-token`, only while the device is unlocked and only
for the app named in the request, which must be in front. Installing or removing
it restarts `backboardd`, which restarts the device's interface and closes the
running apps, so install it while no send is in progress and no draft is open.

## What an update does

1. Checks that the package was built from the current source tree. It refuses a
   downgrade and refuses to update while a request or send is in progress.
2. Backs up the app's `Documents` and `Library` privately. If the composer has an
   unsent draft, you must supply it with `--draft-file`. The new build restores it
   once.
3. Writes a checkpoint, installs once with `appinst` and verifies the installed
   bytes against the IPA. If the result of an install is unknown, the tool refuses
   another install until you reconcile it with `phone-check`.
4. Launches the app and waits for a ready, signed-in foreground state. It stops on
   rate limits, security challenges or sign-in errors.

The first install of the bundle ID skips steps 1, 2 and 4, because there is no
session or data yet. You sign in by hand.

The tool never signs in, resets a session, sends a message or changes server
settings. Receipts and screenshots are written to
`.artifacts/phone-theos-20261110/`.

## Window capture on iOS 8

On the 4s running 8.4.1 the native capture can be entirely black and the
foreground bundle can be empty. Use `python3 scripts/phone.py window` with
an active development build. The tool places a one-time request in the app
sandbox, signals the app and retrieves its window PNG over USB. It removes
both files afterwards. This excludes the system keyboard, SpringBoard and
other system overlays. Window observations authorize only in-app actions in development builds.
Release builds omit the responder and the UI state receipt.

Each action consumes the deployment.json beside the latest window.png.
Use the new observation returned after a successful action for the next one.
Set RUN to the directory containing the image and X and Y to the observed pixel position.

```bash
python3 scripts/phone.py window
python3 scripts/phone.py window-tap --observation "$RUN/deployment.json" --x "$X" --y "$Y"
```

Use `window-scroll` with the same arguments plus `--to-x` and `--to-y`
for vertical scrolling. `window-sample` inserts a fixed test prompt with
an emoji into an already focused empty chat composer. It never sends the
prompt. Sending requires a separate tap and a live test budget.

The app compares the current rendering to its last snapshot and consumes
the request once. Backgrounding, a changed rendering or 30 seconds of age
invalidates the observation. Even a blinking caret can change the rendering.
On refusal, inspect a fresh capture. On an
unknown result, reconcile the checkpoint before issuing further input.
This path exercises UIKit controls, navigation and scroll views directly.
It does not synthesize system HID events, test recognizer timing, drive
the system keyboard or require a backboardd tweak.

On iOS 8 and 9 the installation proxy gives separate bundle and data paths.
The 4s uses /var/mobile/Containers/Bundle on 8.4.1 and /var/containers/Bundle
on 9.3.6. Both keep the writable sandbox under /var/mobile/Containers/Data.
The tool validates both and uses the data container for Documents and Library,
including the backup and draft handoff. Always resolve the paths again after
an update.

## Touch input for UI checks

```bash
python3 scripts/phone.py tap --observation <screen-run>/deployment.json --x X --y Y
```

Coordinates come from a fresh screenshot (at most 30 s old), in its pixels
(640×1136 on an iPhone 5, 768×1024 on an iPad mini), and the target app must be
in the foreground. Screenshots use the device's native portrait frame: on an iPad
in landscape the picture is turned by 90°, and so are the coordinates. Each observation can be used
only once, and an input with an unknown outcome is never replayed. `swipe` and
`longpress` follow the same rules.

## Acceptance builds

`--acceptance` builds include test fixtures from `tests/` and require an explicit
`--package` path. They never become the default package. Always finish with an
ordinary build and install.
