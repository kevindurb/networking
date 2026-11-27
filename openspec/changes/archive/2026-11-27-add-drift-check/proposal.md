# Proposal

## Why

The `repo-hosting` spec currently forbids CI from contacting infrastructure, which is right for the push/PR gate but leaves no automated signal when the live router drifts from what `router.yml` declares. Today drift is only discovered when an operator remembers to run `just check`. A scheduled, read-only drift check on the self-hosted Forgejo runner closes that gap for the one target this repo actually manages today: the router. The APs (stock Omada firmware, never applied) and the travel router (unmanaged/offline) stay excluded.

## What Changes

- Add `.forgejo/workflows/drift.yml`: weekly cron (Sundays 06:00 UTC) + `workflow_dispatch`. Runs `ansible-playbook router.yml --check --diff` on the `self-hosted` runner inside the throwaway `python:3.13-slim` podman container (same pattern as `ci.yml`), with `--network=host` so the container can reach the router's tailnet address.
- Add `scripts/drift-check.sh`: executes inside the container; parses the Ansible recap. If `changed>0`, opens or updates a single `drift`-labelled issue on the repo and fails the job; when a later run is clean, closes the issue. Playbook/SSH errors fail the job **without** filing an issue (an errored check is not drift).
- Amend the `repo-hosting` spec: scope the "no infrastructure contact from CI" requirement to the push/PR workflow, and add a requirement permitting exactly this one read-only drift workflow (router only, `--check` only, no vault).
- No vault is involved: `router.yml` uses no vaulted variables. The runner reaches the router over Tailscale SSH as `tag:ci` → `router` as `root`; no SSH keys or secrets are stored in Forgejo. The workflow's built-in `GITHUB_TOKEN` (with `issues: write`) is used only to file/close the drift issue.
- Router-only to start; the matrix is structured so additional targets are a commented stanza away.

## Capabilities

### New Capabilities

None — the drift workflow is covered by an amended `repo-hosting` capability.

### Modified Capabilities

- `repo-hosting`: scope the CI-offline guarantee to the push/PR workflow; permit one scheduled, read-only drift-check workflow (router only) that fails on drift and tracks it in a Forgejo issue.

## Impact

- New: `.forgejo/workflows/drift.yml`, `scripts/drift-check.sh`.
- `openspec/specs/repo-hosting/spec.md`: amended on archive (MODIFIED/ADDED requirements).
- Requires a tailnet ACL change (manual, outside this repo): allow `tag:ci` → `router` SSH as `root`, action `accept` (not `check`, which would hang CI on re-auth).
- Forgejo's built-in Actions token needs `issues: write` on this repo (default permissions are expected to suffice; flagged in tasks if not).
- No changes to Ansible content, the vault, or device state; the workflow never applies changes (`--check` only).
- README gains a short note in the Usage section.
