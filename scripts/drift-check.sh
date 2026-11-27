#!/bin/bash
# Scheduled drift check for one Ansible target, run inside a throwaway
# python:3.13-slim container on the self-hosted runner (see .forgejo/workflows/drift.yml).
#
# The playbook is ALWAYS executed with --check --diff: nothing is ever
# applied to the target. Exit codes:
#   0 — no drift (changed=0); any open "drift" issue is closed
#   1 — drift detected (changed>0); the single "drift" issue is opened/updated
#   2 — the check itself failed (SSH/playbook error, unparseable recap); NO issue is filed
set -uo pipefail

TARGET_NAME="${TARGET_NAME:?TARGET_NAME must be set}"
PLAYBOOK="${PLAYBOOK:?PLAYBOOK must be set}"
REPO="${REPO:?REPO must be set}"                 # owner/name
API="${API:?API must be set}"                   # e.g. https://forgejo.example.com/api/v1
RUN_URL="${RUN_URL:-}"                          # link back to the workflow run
# TOKEN only needed when there is something to file/close; always provided.
TOKEN="${TOKEN:-}"

log() { echo "[drift:$TARGET_NAME] $*"; }

export DEBIAN_FRONTEND=noninteractive
log "installing dependencies"
apt-get update -qq
apt-get install -y -qq --no-install-recommends git ca-certificates openssh-client >/dev/null
pip install --quiet "ansible-core>=2.17,<3"
ansible-galaxy collection install -r ansible/requirements.yml >/dev/null

cd ansible || exit 2
LOG=/tmp/drift.log
set +e
ansible-playbook "$PLAYBOOK" --check --diff 2>&1 | tee "$LOG"
rc=${PIPESTATUS[0]}
set -u

if [ "$rc" -ne 0 ]; then
  log "playbook failed (rc=$rc); this is a check failure, NOT drift — not filing an issue"
  exit 2
fi

recap=$(grep -Eo 'changed=[0-9]+' "$LOG" | tail -1 || true)
if [ -z "$recap" ]; then
  log "no recap line (changed=N) found in playbook output; check failed, not treating as drift"
  exit 2
fi
changed="${recap#changed=}"
log "recap reports changed=${changed}"

export TARGET_NAME LOG_PATH="$LOG" REPO API TOKEN RUN_URL
python3 - "$changed" <<'PYEOF'
import json, os, re, sys, urllib.request, urllib.error

changed = int(sys.argv[1])
log_text = open(os.environ["LOG_PATH"], errors="replace").read()
recap = next((l.rstrip() for l in reversed(log_text.splitlines()) if re.search(r"changed=\d+", l)), "")
diff_tail = log_text[-20000:]
target = os.environ["TARGET_NAME"]
api = os.environ["API"].rstrip("/")
repo = os.environ["REPO"]
token = os.environ.get("TOKEN", "")
run_url = os.environ.get("RUN_URL", "")

def req(method, path, payload=None):
    data = json.dumps(payload).encode() if payload is not None else None
    r = urllib.request.Request(
        api + path,
        data=data,
        method=method,
        headers={
            "Authorization": f"token {token}",
            "Accept": "application/json",
            "Content-Type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(r, timeout=30) as resp:
            body = resp.read().decode()
            return getattr(resp, "status", getattr(resp, "code", 200)), body
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode(errors="replace")
    except Exception as e:  # network error: report, don't crash the verdict path blindly
        return 0, str(e)

# Forgejo's issue API expects label IDs (not names) in the create body,
# so resolve (creating if needed) the `drift` label once up front.
def drift_label_id():
    st, body = req("GET", f"/repos/{repo}/labels?limit=100")
    if st == 200:
        try:
            for label in json.loads(body):
                if label.get("name") == "drift":
                    return label.get("id")
        except json.JSONDecodeError:
            pass
    st, body = req("POST", f"/repos/{repo}/labels",
                   {"name": "drift", "color": "d73a4a", "description": "Drift detected by the scheduled check"})
    if st in (200, 201):
        try:
            return json.loads(body).get("id")
        except json.JSONDecodeError:
            return None
    print(f"[drift] warning: could not ensure 'drift' label (http {st}): {body[:200]}")
    return None

def open_drift_issue():
    st, body = req("GET", f"/repos/{repo}/issues?state=open&labels=drift&type=issues&per_page=10")
    if st == 200:
        try:
            for issue in json.loads(body):
                # GitHub omits `pull_request` for issues; Forgejo always
                # includes it (null for issues) — test truthiness, not presence.
                if not issue.get("pull_request"):
                    return issue
        except json.JSONDecodeError:
            pass
    return None

def run_line():
    return f"\n\nRun: {run_url}" if run_url else ""

if changed > 0:
    label_id = drift_label_id() if token else None
    body = (
        f"The scheduled drift check found **{changed} changed task(s)** on `{target}` "
        f"(`ansible-playbook --check --diff`, nothing was applied).\n\n"
        f"Recap: `{recap.strip()}`\n"
        f"{run_line()}\n\n"
        f"<details><summary>tail of --check --diff output</summary>\n\n```\n{diff_tail}\n```\n</details>\n\n"
        f"Closes automatically on the next clean run."
    )
    if not token:
        print("[drift] no TOKEN available; cannot file issue", file=sys.stderr)
        sys.exit(1)
    issue_payload = {"title": f"Drift detected on {target}", "body": body}
    if label_id is not None:
        issue_payload["labels"] = [label_id]
    else:
        print("[drift] warning: creating issue without the 'drift' label (unavailable)")
    issue = open_drift_issue()
    if issue:
        st, out = req("POST", f"/repos/{repo}/issues/{issue['number']}/comments", {"body": body})
        print(f"[drift] commented on existing issue #{issue['number']} (http {st})")
        if st >= 400:
            print(f"[drift] response: {out[:500]}")
    else:
        st, out = req("POST", f"/repos/{repo}/issues", issue_payload)
        try:
            num = json.loads(out).get("number", "?")
        except Exception:
            num = "?"
        print(f"[drift] opened issue #{num} (http {st})")
        if st >= 400:
            print(f"[drift] response: {out[:500]}")
    sys.exit(1)

# changed == 0 — clean run; auto-close any open drift issue.
issue = open_drift_issue() if token else None
if issue:
    req("POST", f"/repos/{repo}/issues/{issue['number']}/comments",
        {"body": f"Clean run on `{target}` (`changed=0`). Closing.{run_line()}"})
    st, out = req("PATCH", f"/repos/{repo}/issues/{issue['number']}", {"state": "closed"})
    print(f"[drift] closed resolved issue #{issue['number']} (http {st})")
else:
    print("[drift] no drift and no open drift issue")
sys.exit(0)
PYEOF
