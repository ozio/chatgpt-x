# Updates and releases

## Installing over Wi-Fi

On a jailbroken iOS 6 device with [AppSync Unified](https://github.com/akemin-dayo/AppSync),
open [ChatGPT X on revivr.sh](https://revivr.sh/chatgpt-x/) in Safari and tap **Install**.
iOS asks for confirmation, backgrounds the app and installs on the Home screen.
Keep the original app installed and wait until the icon is usable. Leave enough
free space for both the download and the unpacked app. If Safari cannot establish a
trusted HTTPS connection or the installer does not finish, try [manual installation](#manual-installation).

The site and the client use the same [Apple manifest mechanism](https://support.apple.com/guide/deployment/depce7cefc4d/web).
The IPA is signed with ldid. This distribution requires AppSync and does not
provide Apple provisioning for stock iOS. The client uses public
`UIApplication openURL:` only. A successful call means iOS accepted the link.
Verify the build number in Account after opening the updated app.

## Manual installation

Install AppSync Unified from [Karen’s repo](https://cydia.akemi.ai/) in Cydia.
Cydia Substrate (MobileSubstrate) is optional since 1.1.9. See [WebPort runtime selection](web-runtime.md#runtime-selection) for how
the app chooses between system and bundled libraries.
Download the IPA from [GitHub Releases](https://github.com/ozio/chatgpt-x/releases/latest)
and open it in Filza. Alternatively, with OpenSSH installed, copy the file
to the device and run `appinst <filename>.ipa` over SSH. Safari installation
does not need OpenSSH.

Tap **Log in** and wait for the sign-in page. [Web Port](https://lululab.net/)
starts a modern browser engine on the device. This and the sign-in page itself
can take a minute or longer on older hardware. Leave the app open.

To upgrade from 1.1.1 or earlier, use Safari or the IPA. Starting with 1.1.2,
you can update from the app. Finish any active sends and save drafts first.

## Checking from ChatGPT X

If startup fails, tap **Check for updates** under **What to do** on the
error screen. This works before sign-in, even if WebPort or attachment
storage failed. The check is manual and sends no error report. If the
check fails or iOS cannot open the installer, **Open in Safari** takes
you to the [download page](https://revivr.sh/chatgpt-x/).

After a successful launch the client checks after five seconds and on return to the foreground
if the last successful check was at least 24 hours ago. After a failed check,
returning to the foreground can retry after 15 minutes. Account →
About → Check for updates also works on demand. The automatic check is off
in acceptance and performance builds. The client uses its bundled CA roots
and an anonymous HTTPS GET to `https://revivr.sh/chatgpt-x/latest.json`.
The server and its CDN can see the IP address and a fixed user agent. The
request contains no ChatGPT credentials, cookies, local version or device ID.

The schema 1 feed identifies `io.ozio.chatgptx`, minimum OS 6.0, an X.Y.Z
version, a decimal build string, byte count and SHA-256. Both site and client
reject downgrades. A larger build with the same version is eligible. The
client asks caches to revalidate the feed. If a newer version has an equal
or lower build number, or an older version has a higher build number, a
manual check offers the website. The app cannot safely order those builds.
For an eligible release the client constructs a fixed-host versioned URL from the validated version.
The site verifies the GitHub asset digest and reads the bundle metadata
before publishing. iOS downloads the IPA over HTTPS itself. The feed and
digest share a trust boundary with the website and GitHub release.

**Install** opens the iOS confirmation. **Later** defers the prompt until
the next cold launch. **Skip This Version** hides the prompt and Account
reminder for that version, including later builds of it. A new version
is offered automatically. A manual check can still install a skipped version.
The installer requires explicit confirmation. The chat interface refuses handoff during
a send or other active operation, with an unresolved send, or with draft
text or files. The startup screen and the website cannot inspect a saved
draft. Install over the existing app to keep local data.

## Maintainer workflow

1. On the release Mac, run `make bump` for the next patch, or
   `make bump VERSION=1.2.0` for a specific higher version. This updates
   Info.plist, control and the README label, and creates a release notes
   template in `docs/releases/<version>.md`. It picks a build above the
   tracked release and local development builds. Replace every TODO in the
   notes with the user-visible changes since the previous release; the
   first line keeps the version and build. Review, commit and push these
   files on main. Check the new version on a device before publishing.
2. Run `make release` for an unpublished IPA and SHA-256 file under
   `.artifacts/releases/<commit>/`. The builder checks the clean working tree and commit before and after packaging.
   The build receipt lists the commit, IPA digest and tracked input hashes.
   The publishing job verifies it again before creating a draft. The public
   assets are the IPA and checksum. The IPA excludes device receipts,
   acceptance fixtures, performance probes and Codex pairing traces.
3. Choose one publishing route. On your Mac, `make publish` runs tests,
   builds and publishes with the authenticated GitHub CLI. Alternatively,
   run the **ci** workflow on main with **publish**. It runs on a hosted
   macOS runner, builds the gallery too, then hands the artifact to a
   separate write-enabled job. **check** and **preview** cannot publish.
   A preview is a local-test artifact and can carry an existing version.
4. Publication requires a clean checkout at the tip of main, an increased
   version and build, finished release notes for this version in the commit,
   and the site caught up to GitHub. It creates a draft with those notes,
   checks the uploaded IPA size and digest, then marks it latest. Inspect
   the draft if an upload fails. Never replace a published version in place.
5. The signed GitHub release webhook starts the revivr.sh mirror immediately.
   After download and validation, check the JSON, the versioned XML manifest under
   `/chatgpt-x/<version>/manifest.plist`, and the IPA checksum. Test the
   upgrade in Safari or Account. Verify the installed build and session.
   If the site stays behind, check the GitHub delivery and revivr.service logs.
   Redeliver the event after fixing the failure. Do not republish the tag.

The publishing workflow is manual. Pushes to main do not ship an app.
For a bad release, fix or revert the source and publish a higher version
and build. Removing a GitHub asset alone does not revoke a mirrored release.
