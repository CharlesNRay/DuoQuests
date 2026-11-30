"""Uploads the rendered icons (branding/icons/skills, passives, statuses) to Roblox with the Open Cloud Assets API and writes
their asset ids to tools/icons/image_ids.json. Then run `py -3 tools/icons/icons.py` to put them into the game.

YOU run this (your key stays on your PC):
  1. create.roblox.com > Credentials (Open Cloud) > API keys > Create: give it "Assets" Read + Write, allow your IP
  2. in PowerShell:   $env:ROBLOX_API_KEY = "<the key>";  $env:ROBLOX_USER_ID = "<your Roblox user id>"
  3. py -3 tools/icons/upload_icons.py          (skips icons already in image_ids.json; safe to run again)

Each icon is uploaded as a Decal named "IPQ skill <SkillId>". Roblox moderates new images, so a few may show blank
until they pass. NOT tested yet (written 2026-11-30 without access to a key).
"""
import json, os, sys, time, uuid
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
ICONS = os.path.join(ROOT, "branding", "icons", "skills")
IDS = os.path.join(HERE, "image_ids.json")
API = "https://apis.roblox.com/assets/v1"


def request(method, url, key, body=None, headers=None):
    req = urllib.request.Request(url, data=body, method=method, headers=dict(headers or {}, **{"x-api-key": key}))
    with urllib.request.urlopen(req, timeout=60) as res:
        return json.loads(res.read().decode("utf-8") or "{}")


def upload(path, name, key, user_id):
    boundary = uuid.uuid4().hex
    meta = json.dumps({
        "assetType": "Decal", "displayName": name, "description": "Idle Party Quest skill icon (game-icons.net, CC BY 3.0)",
        "creationContext": {"creator": {"userId": str(user_id)}},
    })
    data = open(path, "rb").read()
    body = b"".join([
        b"--" + boundary.encode() + b"\r\nContent-Disposition: form-data; name=\"request\"\r\n\r\n" + meta.encode() + b"\r\n",
        b"--" + boundary.encode() + b"\r\nContent-Disposition: form-data; name=\"fileContent\"; filename=\"" + os.path.basename(path).encode()
        + b"\"\r\nContent-Type: image/png\r\n\r\n" + data + b"\r\n",
        b"--" + boundary.encode() + b"--\r\n",
    ])
    op = request("POST", API + "/assets", key, body, {"Content-Type": "multipart/form-data; boundary=" + boundary})
    op_path = op.get("path") or ("operations/" + op.get("operationId", ""))
    for _ in range(30):
        result = request("GET", API + "/" + op_path, key)
        if result.get("done"):
            return int(result["response"]["assetId"])
        time.sleep(2)
    raise RuntimeError("upload of %s did not finish" % name)


def main():
    key, user_id = os.environ.get("ROBLOX_API_KEY"), os.environ.get("ROBLOX_USER_ID")
    if not key or not user_id:
        sys.exit("Set ROBLOX_API_KEY and ROBLOX_USER_ID first (see the top of this file).")
    ids = json.load(open(IDS, encoding="utf-8")) if os.path.isfile(IDS) else {}
    for set_name, folder, label in (("Skills", "skills", "skill"), ("Passives", "passives", "passive"), ("Statuses", "statuses", "status")):
        done = ids.setdefault(set_name, {})
        path = os.path.join(ROOT, "branding", "icons", folder)
        files = sorted(f for f in os.listdir(path) if f.endswith(".png"))
        for index, file in enumerate(files, 1):
            icon_id = file[:-4]
            if done.get(icon_id):
                continue
            try:
                done[icon_id] = upload(os.path.join(path, file), "IPQ %s %s" % (label, icon_id), key, user_id)
                print("%s %3d/%d %s -> %s" % (set_name, index, len(files), icon_id, done[icon_id]))
            except Exception as err:  # keep what worked; run again for the rest
                print("%s %3d/%d %s FAILED: %s" % (set_name, index, len(files), icon_id, err))
            json.dump(ids, open(IDS, "w", encoding="utf-8"), indent=2, sort_keys=True)
            time.sleep(0.5)
    print("done. Now run: py -3 tools/icons/icons.py")


if __name__ == "__main__":
    main()
