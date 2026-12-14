"""Exercise version preparation and publication without touching GitHub or the checkout."""
import hashlib
import io
import json
from pathlib import Path
import shutil
import sys
from unittest.mock import patch
from zipfile import ZipFile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / 'scripts'))
import release


def refused(operation):
    try:
        operation()
    except SystemExit:
        return
    raise AssertionError("Expected release refusal")


def main():
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for key in ("INFO", "README", "CONTROL"):
        src = getattr(release, key)
        setattr(release, key, Path(shutil.copy(src, folder)))
    release.NOTES = folder / "notes"
    old, build = release.metadata()
    with patch("phone.next_build", return_value=int(build) + 20):
        refused(lambda: release.bump(old))
        release.bump()
    version, number = release.metadata()
    assert release.components(version) > release.components(old) and int(number) == int(build) + 20
    notes = release.notes_path(version)
    assert f"compare/v{old}...v{version}" in notes.read_text()
    refused(lambda: release.check_notes(version, number))
    notes.write_text(notes.read_text().replace("TODO: one sentence on what this release brings.", "fixes things.")
                     .replace("TODO: user-visible changes, one per line.", "Fixed a thing."))
    refused(lambda: release.check_notes(version, str(int(number) + 1)))
    assert release.check_notes(version, number) == notes
    release.OUT = folder
    commit = "a" * 40
    with patch.object(release, "command", return_value=" M ios/app/main.m"):
        refused(release.build_ipa)
    with patch.object(release, "command", side_effect=["", "b"*40]):
        refused(lambda: release.check_sources(commit))
    dest = folder / commit
    dest.mkdir(exist_ok=True)
    ipa = dest / f"ChatGPTX-{version}.ipa"
    with ZipFile(ipa, "w") as z:
        z.writestr("Payload/ChatGPTX.app/Info.plist", release.INFO.read_bytes())
        z.writestr("Payload/ChatGPTX.app/ChatGPTX", b"fixture")
    refused(lambda: release.validate(ipa, old, number))
    debug = dest / "debug.ipa"
    with ZipFile(debug, "w") as z:
        z.writestr("Payload/ChatGPTX.app/Info.plist", release.INFO.read_bytes())
        z.writestr("Payload/ChatGPTX.app/ChatGPTX", b"codex-pair-debug.log")
    refused(lambda: release.validate(debug, version, number))
    for name, payload in (("OfflineSpeechModel/en-us.lm.bin", b"model"), ("ChatGPTX", b"CGXOfflineTranscriptionProvider")):
        with ZipFile(debug, "w") as z:
            z.writestr("Payload/ChatGPTX.app/Info.plist", release.INFO.read_bytes())
            if name != "ChatGPTX":
                z.writestr("Payload/ChatGPTX.app/ChatGPTX", b"fixture")
            z.writestr("Payload/ChatGPTX.app/" + name, payload)
        refused(lambda: release.validate(debug, version, number))
    digest = release.validate(ipa, version, number)
    checksum = ipa.with_suffix(".ipa.sha256")
    checksum.write_text("invalid")
    with patch.object(release, "command", return_value=commit):
        refused(release.publish)
    checksum.write_text(f"{digest}  {ipa.name}\n")
    key = "ios/app/Resources/Info.plist"
    receipt = {"commit": commit, "ipaSHA256": digest,
               "sources": {key: hashlib.sha256((release.ROOT / key).read_bytes()).hexdigest()}}
    inputs = ipa.with_suffix(".inputs.json")
    inputs.write_text(json.dumps(receipt))
    actions = []
    asset = dict(name=ipa.name, size=ipa.stat().st_size, digest="sha256:" + digest)

    def fake(*args):
        if args[:2] == ("git", "ls-files"):
            return key + "\0"
        if args[:2] == ("git", "rev-parse") or (args[:2] == ("gh", "api") and "commits/" in args[2]):
            return commit
        if args[:2] == ("git", "status") or args[:2] == ("gh", "api"):
            return ""
        assert args[:2] == ("gh", "release")
        assert "--generate-notes" not in args
        if args[2] == "create":
            assert args[args.index("--notes-file") + 1] == str(notes)
        if args[2] == "view":
            return "v" + old if "tagName" in args else json.dumps({"assets": [asset]})
        actions.append(args[2])
        return "fixture"

    def feed(request, timeout):
        assert request.full_url == "https://revivr.sh/chatgpt-x/latest.json" and timeout == 15
        return io.BytesIO(json.dumps(dict(version=old, build=build)).encode())

    with patch.object(release, "command", fake), patch("urllib.request.urlopen", feed):
        refused(lambda: release.verify_inputs(commit, digest, dict(receipt, commit="b"*40)))
        refused(lambda: release.verify_inputs(commit, digest, dict(receipt, sources={key: "0"*64})))
        refused(lambda: release.verify_inputs(commit, digest, dict(receipt, ipaSHA256="0"*64)))
        release.publish()
        assert actions == ["create", "edit"]
        actions.clear()
        asset["digest"] = "sha256:" + "0" * 64
        refused(release.publish)
        assert actions == ["create"]
        actions.clear()
        asset["digest"] = "sha256:" + digest
        notes.unlink()
        refused(release.publish)
        assert actions == []
    print("RELEASE_CHECKS_OK")


if __name__ == "__main__":
    main()
