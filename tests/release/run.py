"""Exercise version preparation and publication without touching GitHub or the checkout."""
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
    old, build = release.metadata()
    with patch("phone.next_build", return_value=int(build) + 20):
        refused(lambda: release.bump(old))
        release.bump()
    version, number = release.metadata()
    assert release.components(version) > release.components(old) and int(number) == int(build) + 20
    release.OUT = folder
    commit = "a" * 40
    dest = folder / commit
    dest.mkdir(exist_ok=True)
    ipa = dest / f"ChatGPTX-{version}.ipa"
    with ZipFile(ipa, "w") as z:
        z.writestr("Payload/ChatGPTX.app/Info.plist", release.INFO.read_bytes())
        z.writestr("Payload/ChatGPTX.app/ChatGPTX", b"fixture")
    refused(lambda: release.validate(ipa, old, number))
    digest = release.validate(ipa, version, number)
    checksum = ipa.with_suffix(".ipa.sha256")
    checksum.write_text("invalid")
    with patch.object(release, "command", return_value=commit):
        refused(release.publish)
    checksum.write_text(f"{digest}  {ipa.name}\n")
    actions = []
    asset = dict(name=ipa.name, size=ipa.stat().st_size, digest="sha256:" + digest)

    def fake(*args):
        if args[:2] == ("git", "rev-parse") or (args[:2] == ("gh", "api") and "commits/" in args[2]):
            return commit
        if args[:2] == ("git", "status") or args[:2] == ("gh", "api"):
            return ""
        assert args[:2] == ("gh", "release")
        if args[2] == "view":
            return "v" + old if "tagName" in args else json.dumps({"assets": [asset]})
        actions.append(args[2])
        return "fixture"

    def feed(request, timeout):
        assert request.full_url == "https://revivr.sh/chatgpt-x/latest.json" and timeout == 15
        return io.BytesIO(json.dumps(dict(version=old, build=build)).encode())

    with patch.object(release, "command", fake), patch("urllib.request.urlopen", feed):
        release.publish()
        assert actions == ["create", "edit"]
        actions.clear()
        asset["digest"] = "sha256:" + "0" * 64
        refused(release.publish)
        assert actions == ["create"]
    print("RELEASE_CHECKS_OK")


if __name__ == "__main__":
    main()
