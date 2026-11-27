## 1. Workflow implementation

- [x] 1.1 Add `scripts/drift-check.sh`: runs inside the throwaway `python:3.13-slim` podman container; installs `git`, `ca-certificates`, `openssh-client`; installs `ansible-core` (pinned major, same floor as `ci.yml`); installs collections from `ansible/requirements.yml`; runs `ansible-playbook router.yml --check --diff`; parses the recap for `changed=N`. `changed>0` → create or update the single open `drift`-labelled issue (recap + diff tail + run link), exit 1. Playbook/SSH error (rc≠0) → exit non-zero with **no** issue. Clean run → exit 0 and close the `drift` issue if one is open. Never runs the playbook without `--check`. (Issue open/comment/close and the `.status` fallback verified with a stubbed HTTP layer.)
- [x] 1.2 Add `.forgejo/workflows/drift.yml`: `schedule` (Sundays 06:00 UTC) + `workflow_dispatch`; `runs-on: [self-hosted, linux]`; `permissions: contents: read, issues: write`; checkout; runs the script via `podman run --rm --network=host -v "$PWD:/work:Z" -w /work -e … python:3.13-slim scripts/drift-check.sh`. Matrix lists only `router`; `aps`/travel-router appear commented out with the reason. `concurrency` prevents overlapping runs.
- [x] 1.3 Validate what is verifiable offline: `bash -n` + `shellcheck` the script (clean), YAML parsed, `openspec validate add-drift-check` passes, and the recap-parsing/issue logic was exercised against a stubbed forgejo API (open → comment → close cycle). Not verifiable offline: real router contact — needs the ACL grant (3.2).
- [x] 1.4 Add a short drift-check note to the README Usage section (what it does, that it is read-only, that it needs the ACL grant).

## 2. Spec delta

- [ ] 2.1 Amend `openspec/specs/repo-hosting/spec.md` per this change's delta — applied by `openspec archive add-drift-check` after verification (do not hand-edit the main spec in this change).

## 3. Rollout

- [ ] 3.1 Commit and push to `origin` (forgejo) on `main`.
- [ ] 3.2 **User action:** tailnet ACL — grant `tag:ci` → `router` SSH as `root`, action `accept`. Without this the check cannot connect and fails (by design, without filing an issue).
- [ ] 3.3 **User action (only if the run shows it):** confirm the repo's forgejo Actions settings allow the built-in token `issues: write`; otherwise grant it or add a scoped token secret.
- [ ] 3.4 Trigger a `workflow_dispatch` run; verify a green run and that a genuine drift produces exactly one `drift` issue which the next clean run closes (or simulate by inspecting the logic — do not induce real drift on the router).
- [ ] 3.5 After a verified run: `openspec archive add-drift-check`.

## Notes

- `just check` remains the local, operator-invoked equivalent; this workflow never applies changes.
- The `GITHUB_TOKEN` is used only for the drift issue; no SSH keys or vault material are stored in forgejo.
