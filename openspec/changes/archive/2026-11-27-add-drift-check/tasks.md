## 1. Workflow implementation

- [x] 1.1 Add `scripts/drift-check.sh`: runs inside the throwaway `python:3.13-slim` podman container; installs `git`, `ca-certificates`, `openssh-client`; installs `ansible-core` (pinned major, same floor as `ci.yml`); installs collections from `ansible/requirements.yml`; runs `ansible-playbook router.yml --check --diff`; parses the recap for `changed=N`. `changed>0` → create or update the single open `drift`-labelled issue (recap + diff tail + run link), exit 1. Playbook/SSH error (rc≠0) → exit non-zero with **no** issue. Clean run → exit 0 and close the `drift` issue if one is open. Never runs the playbook without `--check`. (Issue open/comment/close and the `.status` fallback verified with a stubbed HTTP layer.)
- [x] 1.2 Add `.forgejo/workflows/drift.yml`: `schedule` (Sundays 06:00 UTC) + `workflow_dispatch`; `runs-on: [self-hosted, linux]`; `permissions: contents: read, issues: write`; checkout; runs the script via `podman run --rm --network=host -v "$PWD:/work:Z" -w /work -e … python:3.13-slim scripts/drift-check.sh`. Matrix lists only `router`; `aps`/travel-router appear commented out with the reason. `concurrency` prevents overlapping runs.
- [x] 1.3 Validate what is verifiable offline: `bash -n` + `shellcheck` the script (clean), YAML parsed, `openspec validate add-drift-check` passes, and the recap-parsing/issue logic was exercised against a stubbed forgejo API (open → comment → close cycle). Not verifiable offline: real router contact — needs the ACL grant (3.2).
- [x] 1.4 Add a short drift-check note to the README Usage section (what it does, that it is read-only, that it needs the ACL grant).

## 2. Spec delta

- [x] 2.1 Amend `openspec/specs/repo-hosting/spec.md` per this change's delta — applied by `openspec archive add-drift-check` after verification (do not hand-edit the main spec in this change).

## 3. Rollout

- [x] 3.1 Commit and push to `origin` (forgejo) on `main`.
- [x] 3.2 **User action:** tailnet ACL — grant `tag:ci` → `router` SSH as `root`, action `accept`. **Done** (user granted; runner connected on first attempt).
- [x] 3.3 **User action (only if the run shows it):** confirmed not needed — the built-in `GITHUB_TOKEN` filed and labeled the drift issue successfully.
- [x] 3.4 Triggered `workflow_dispatch` runs. Verified end-to-end on 2026-11-27: first run found real drift (open `drift` issue #1, job failed as designed); after the router/repo were reconciled (`ipv6: '1'`, see `router_network` commit), a re-run went green and **auto-closed issue #1**. Two script bugs were found and fixed en route (422 on label names vs IDs; Forgejo's `pull_request: null` shape defeating the issue lookup). No drift ever reached the router — the workflow only ever ran `--check`.
- [x] 3.5 After a verified run: archive this change.

## Notes

- `just check` remains the local, operator-invoked equivalent; this workflow never applies changes.
- The `GITHUB_TOKEN` is used only for the drift issue; no SSH keys or vault material are stored in forgejo.
