# Design

## Context

The repo's only CI today is `.forgejo/workflows/ci.yml`: `ansible-playbook --syntax-check` on both playbooks, in a throwaway `python:3.13-slim` podman container on the self-hosted runner (`ci-runner`, `tag:ci`, a bootc VM with a read-only `/usr`). `repo-hosting` currently forbids CI from contacting any device. The router is reachable from the tailnet at `100.124.132.94`; per repo docs, Tailscale SSH is enabled on the router and the LAN dropbear does not accept keys from outside. The `ci-runner` is online on the tailnet. `router.yml` uses no vault variables (the vault is AP-only and `aps.yml` is an unapplied draft).

## Goals / Non-Goals

**Goals:**

- Weekly, automated, read-only drift signal for the router.
- Failure is visible as a red job plus a single tracked forgejo issue (created/updated on drift, closed on recovery).
- Zero stored secrets: Tailscale SSH for device auth; the built-in workflow token for the issue.
- Adding a future target is a one-line matrix edit.

**Non-Goals:**

- No `--apply` ever; the workflow never mutates the router.
- No AP/travel-router targets (stock Omada firmware; unmanaged/offline).
- No push/PR trigger — drift is caused by out-of-band change, not by commits.
- No changes to the push/PR CI workflow or its offline guarantee.
- No auto-remediation, no webhooks/notifications beyond the red job + issue.

## Decisions

### 1. Weekly cron (Sundays 06:00 UTC) + `workflow_dispatch`

Drift arrives without a commit, so push/PR triggers are the wrong coupling. Weekly is enough signal for a small home network; manual dispatch covers on-demand verification. Cron is UTC and unattended; a skipped/missed week is acceptable degradation.

### 2. Auth: Tailscale SSH from `tag:ci` (no stored keys)

The router's Tailscale SSH server authorizes by the *calling node's* tailnet identity, checked against the tailnet ACL. The plan is `tag:ci → router`, SSH as `root`, action `accept`. This keeps every secret out of Forgejo. Rejected alternative: a dedicated CI keypair in forgejo secrets (works via the LAN subnet route, but adds a long-lived credential to store and rotate for no benefit). Prerequisite outside this repo: the ACL grant. If `action` were `check`, Tailscale would demand interactive re-auth and the job would hang until timeout — the grant must be plain `accept`.

### 3. Same podman pattern as `ci.yml`, plus `--network=host`

The runner's read-only `/usr` rules out host-level pip, so the playbook runs inside a throwaway `python:3.13-slim`. Unlike `ci.yml`, the container needs the tailnet, so it runs with `--network=host` — it then shares the host's `tailscale0` and `100.124.132.94` is directly reachable. The script uses `python3` + `urllib` for the forgejo API (curl is not in the slim image), keeping the installed package set identical to `ci.yml` plus `openssh-client`.

### 4. Drift detection: parse the recap; one tracking issue

`ansible-playbook --check --diff` exits 0 whenever the playbook itself succeeds, so drift cannot be read from the exit code. The script parses the terminal recap for `changed=N`:

- `changed>0` → open or update the single `drift`-labelled issue (recap + tail of the diff + run link), exit 1 (job red).
- `changed=0` → succeed; if a `drift` issue is open, comment and close it ("clean run"), exit 0.
- playbook/SSH error (rc≠0) or no parseable recap → exit non-zero, **no** issue; an errored check is an outage of the check, not drift.

Rejected: failing on rc only (always 0, useless); a new issue per run (noise); a personal access token (built-in `GITHUB_TOKEN` with `issues: write` is sufficient and is not a user credential).

### 5. Router-only matrix, everything else commented out

The matrix lists `router` only. `aps` / travel-router appear as comments with the reason (stock Omada firmware; unmanaged). The drift job must never touch a device this repo does not manage.

## Risks / Trade-offs

- [ACL grant missing/wrong (`check` instead of `accept`)] → auth fails fast with an SSH error; job red, no issue filed. Mitigated by the manual rollout step and by the error being actionable in the log.
- [A `community.openwrt` module misreports in `--check` mode → permanent false positive] → the check reports drift it cannot show how to fix. Triage from the issue body (full recap + diff tail); fix state out-of-band or exclude the offending task. Nothing is applied to the router either way. `just check` has the same exposure today and is accepted practice.
- [`GITHUB_TOKEN` lacks `issues: write` on this repo] → the drift job still fails red after detecting drift, but issue bookkeeping is skipped; flip repo Actions permissions or add a token secret. Surfaced, not silent.
- [Podman container gets host networking] → same trust posture as the existing host-backend runner jobs; container is ephemeral and installs only public-index packages.
- [Issue never auto-closes if the workflow is disabled] → by design; the issue is closed by the next clean run or manually.
- [Weekly cadence misses fast drift] → acceptable for a home router; `workflow_dispatch` tightens it when wanted.

## Migration Plan

1. Merge this change; on archive the `repo-hosting` spec delta is applied.
2. **Manual:** grant the tailnet ACL `tag:ci → router` SSH as `root`, `accept`.
3. **Manual, if needed:** confirm Actions token permissions on the repo allow `issues: write`.
4. `git push origin main`; trigger `workflow_dispatch`; verify a green run (or a genuine drift issue) and confirm issue create/comment/close on a real or simulated drift.
5. `openspec archive add-drift-check` once verified.

Rollback: delete `.forgejo/workflows/drift.yml` (and `scripts/drift-check.sh`); the amended spec rolls back with the archive machinery. No device state is ever modified by this workflow, so rollback has no router-side component.
