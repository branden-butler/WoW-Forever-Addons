"""Build an installable addon ZIP, upload it to a draft, then publish the release."""
import hashlib
import json
import os
from pathlib import Path
import re
import urllib.error
import urllib.parse
import urllib.request
import zipfile

root = Path.cwd()
config = json.loads((root / ".github/release-request.json").read_text())
version = config["version"]
assert re.fullmatch(r"1\.\d+\.\d+-beta\.\d+", version), "Expected a beta version"
assert config["tag"] == "professionbarsforever-v" + version
assert config["prerelease"] is True
addon = root / "ProfessionBarsForever"
toc = (addon / "ProfessionBarsForever.toc").read_text()
assert re.search(r"^## Version: " + re.escape(version) + r"$", toc, re.M), "TOC version mismatch"
for line in toc.splitlines():
    if line and not line.startswith("#"):
        assert (addon / line).is_file(), "Missing TOC file: " + line

asset = root / ("ProfessionBarsForever_v" + version + "_Public.zip")
with zipfile.ZipFile(asset, "w", zipfile.ZIP_DEFLATED) as archive:
    for path in sorted(addon.rglob("*")):
        if path.is_file():
            archive.write(path, path.relative_to(root).as_posix())
with zipfile.ZipFile(asset) as archive:
    assert archive.testzip() is None
    assert "ProfessionBarsForever/ProfessionBarsForever.toc" in archive.namelist()
    assert all(name.startswith("ProfessionBarsForever/") for name in archive.namelist())
    assert archive.read("ProfessionBarsForever/ProfessionBarsForever.toc").decode() == toc

repo = os.environ["RELEASE_REPOSITORY"]
sha = os.environ["RELEASE_COMMIT"]
token = os.environ["GH_TOKEN"]
base = "https://api.github.com/repos/" + repo
def api(method, url, payload=None, binary=None):
    headers = {"Authorization": "Bearer " + token, "Accept": "application/vnd.github+json",
               "X-GitHub-Api-Version": "2022-11-28", "User-Agent": "ProfessionBars-release"}
    if binary is not None:
        data = binary
        headers["Content-Type"] = "application/zip"
    elif payload is not None:
        data = json.dumps(payload).encode()
        headers["Content-Type"] = "application/json"
    else:
        data = None
    request = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(request) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        if error.code == 404 and method == "GET":
            return None
        raise RuntimeError("GitHub API failed: " + method + " " + str(error.code)) from None

release = api("GET", base + "/releases/tags/" + urllib.parse.quote(config["tag"], safe=""))
notes = (root / config["notes"]).read_text()
if release:
    assert release["draft"], "This release is already published; refusing to modify it"
    assert release["target_commitish"] == sha, "Existing draft targets a different commit"
else:
    release = api("POST", base + "/releases", {
        "tag_name": config["tag"], "target_commitish": sha, "name": config["name"],
        "body": notes, "draft": True, "prerelease": True
    })

data = asset.read_bytes()
digest = "sha256:" + hashlib.sha256(data).hexdigest()
existing = next((item for item in release.get("assets", []) if item["name"] == asset.name), None)
if existing:
    assert existing.get("digest") == digest, "Existing asset does not match this build"
else:
    upload = release["upload_url"].split("{")[0] + "?name=" + urllib.parse.quote(asset.name)
    existing = api("POST", upload, binary=data)
assert existing["size"] == len(data), "Uploaded asset size mismatch"
assert existing.get("digest", digest) == digest, "Uploaded asset checksum mismatch"
published = api("PATCH", base + "/releases/" + str(release["id"]), {"draft": False, "prerelease": True})
assert published["draft"] is False and published["prerelease"] is True
print("Published: " + published["html_url"])
print("Download: " + existing["browser_download_url"])
print(digest)
