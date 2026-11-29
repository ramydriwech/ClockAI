"""End-to-end ClockAI demo against a running backend (standard library only).

Start the server first (demo/run_demo.ps1 or demo/run_demo.sh), then:

    python demo/walkthrough.py                 # uses http://localhost:8000
    python demo/walkthrough.py --base-url http://192.168.1.10:8000

Flow: regular user uploads clock drawings -> AI score + SHAP -> doctor reviews
(approve / reject with correction) -> history per role -> doctor shares a scan ->
admin sees model-update requests and notifications.
"""

import argparse
import json
import mimetypes
import sys
import urllib.error
import urllib.request
import uuid
from pathlib import Path

SAMPLES = Path(__file__).resolve().parent / "sample_drawings"
PASSWORD = "Demo1234"


class Api:
    def __init__(self, base_url: str) -> None:
        self.base_url = base_url.rstrip("/")

    def call(self, method: str, path: str, token: str | None = None,
             json_body: dict | None = None, file: Path | None = None):
        headers: dict[str, str] = {}
        data = None
        if token:
            headers["Authorization"] = f"Bearer {token}"
        if json_body is not None:
            data = json.dumps(json_body).encode()
            headers["Content-Type"] = "application/json"
        if file is not None:
            boundary = uuid.uuid4().hex
            ctype = mimetypes.guess_type(file.name)[0] or "image/jpeg"
            data = (
                f"--{boundary}\r\nContent-Disposition: form-data; name=\"image_file\"; "
                f"filename=\"{file.name}\"\r\nContent-Type: {ctype}\r\n\r\n"
            ).encode() + file.read_bytes() + f"\r\n--{boundary}--\r\n".encode()
            headers["Content-Type"] = f"multipart/form-data; boundary={boundary}"
        req = urllib.request.Request(self.base_url + path, data=data, headers=headers, method=method)
        try:
            with urllib.request.urlopen(req, timeout=300) as resp:
                body = resp.read()
                return json.loads(body) if body else None
        except urllib.error.HTTPError as exc:
            raise SystemExit(f"{method} {path} failed [{exc.code}]: {exc.read().decode()}")

    def login(self, email: str) -> str:
        res = self.call("POST", "/auth/login", json_body={"email": email, "password": PASSWORD})
        print(f"  logged in as {res['user']['full_name']} ({res['user']['role']})")
        return res["access_token"]


def step(title: str) -> None:
    print(f"\n=== {title} ===")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--base-url", default="http://localhost:8000")
    args = parser.parse_args()
    api = Api(args.base_url)

    step("Health check")
    try:
        print(" ", api.call("GET", "/health"))
    except urllib.error.URLError:
        sys.exit(f"Backend not reachable at {args.base_url}. Start it with demo/run_demo.ps1 or demo/run_demo.sh")

    step("Log in with the three demo roles")
    user = api.login("user@clockai.demo")
    doctor = api.login("doctor@clockai.demo")
    admin = api.login("admin@clockai.demo")

    images = sorted(SAMPLES.glob("*.jpg"))

    def upload(token: str, img: Path) -> dict:
        r = api.call("POST", "/scan/upload", token=token, file=img)
        print(f"  {img.name:<22} -> model class {r['model_predicted_class']} "
              f"({r['model_confidence']:.0%})  {r['clinical_band']}")
        return r

    step("Regular user uploads clock drawings (AI scoring + SHAP)")
    user_scans = [upload(user, img) for img in images[:4]]
    first = user_scans[0]
    interp = first["shap_interpretation"]
    print("\n  SHAP explanation for the first scan:")
    print("   ", interp if isinstance(interp, str) else json.dumps(interp, indent=2)[:600])
    if first.get("shap_image_url"):
        print(f"    heatmap: {args.base_url}{first['shap_image_url']}")

    step("Doctor scans their own patients' drawings and reviews the AI")
    doc_scans = [upload(doctor, img) for img in images[4:]]
    api.call("POST", f"/scan/{doc_scans[0]['scan_id']}/feedback", token=doctor,
             json_body={"status": "approved"})
    print(f"  approved scan {doc_scans[0]['scan_id'][:8]}")
    wrong = (doc_scans[1]["model_predicted_class"] + 1) % 6
    fb = api.call("POST", f"/scan/{doc_scans[1]['scan_id']}/feedback", token=doctor,
                  json_body={"status": "rejected", "doctor_correct_class": wrong,
                             "reason": "Demo: hands misplaced, numbers crowded on one side."})
    print(f"  rejected scan {doc_scans[1]['scan_id'][:8]} -> corrected to class {wrong} "
          f"(RL job scheduled: {fb['rl_job_scheduled']})")

    step("Admin reviews a regular user's scan (admins see every scan)")
    api.call("POST", f"/scan/{user_scans[1]['scan_id']}/feedback", token=admin,
             json_body={"status": "approved", "reason": "Demo: confirmed by admin."})
    print(f"  admin approved user scan {user_scans[1]['scan_id'][:8]}")

    step("History, seen by each role")
    for name, tok in (("user", user), ("doctor", doctor), ("admin", admin)):
        items = api.call("GET", "/history", token=tok)
        items = items.get("items", items) if isinstance(items, dict) else items
        print(f"  {name:<7} sees {len(items)} scan(s)")

    step("Doctor shares a scan with the team database")
    api.call("POST", "/doctors-db/share", token=doctor, json_body={"scan_id": doc_scans[0]["scan_id"]})
    shared = api.call("GET", "/doctors-db", token=doctor)
    shared = shared.get("items", shared) if isinstance(shared, dict) else shared
    print(f"  doctors database now holds {len(shared)} shared scan(s)")

    step("Admin: continuous-improvement loop")
    print("  model update status:", json.dumps(api.call("GET", "/model-updates/status", token=admin))[:400])
    notes = api.call("GET", "/notifications", token=admin)
    notes = notes.get("items", notes) if isinstance(notes, dict) else notes
    print(f"  admin has {len(notes)} notification(s)")

    print(f"\nDone. Explore the API interactively at {args.base_url}/docs")


if __name__ == "__main__":
    main()
