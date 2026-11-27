# Proposal

## Why

Forgejo is now the primary self-hosted forge (`forgejo.beaver-cloud.ts.net`), and `dotfiles` has already cut over with CI-driven mirroring working. This repo still lives only on GitHub. Consolidating removes a second dependency on an external service for a repo whose entire content is public but operationally sensitive (home-network topology, Ansible playbooks for live gear), and brings the repo under the same hosting, auth, and review surface as the rest of the forgejo repos.

## What Changes

- Create `kevindurb/networking` on forgejo (public to the tailnet, matching `dotfiles`), seeded with this repo's full history.
- Add a minimal Forgejo Actions CI workflow: `ansible-playbook --syntax-check` for `router.yml` and `aps.yml` on push and pull request. No vault access, no live-router contact, no `just check`/`aps-check`.
- Point this clone's `origin` at `ssh://git@forgejo-ssh.beaver-cloud.ts.net/kevindurb/networking.git`; forgejo becomes the only writable remote.
- **BREAKING**: archive `github.com/kevindurb/networking` (read-only snapshot) once forgejo hosting and CI are verified green. No mirror and no sync between the two — forgejo is authoritative, GitHub is frozen.
- No new mirror infrastructure: the `gh-mirror` composite action and the `kevindurb-forgejo-mirror` GitHub App are deliberately not used.

## Capabilities

### New Capabilities
- `repo-hosting`: where this repository's source of truth lives, who can reach it, and what CI gate applies to changes.

### Modified Capabilities
- None.

## Impact

- `.forgejo/workflows/ci.yml` added (only repo file added by this change).
- Local clone: `origin` retargeted to forgejo; other clones on other machines must be retargeted by hand (documented in tasks).
- `github.com/kevindurb/networking` becomes read-only after archival; nothing in this repo references it (only `ansible/requirements.yml` references github.com, for the upstream collection, unaffected).
- Forgejo runner (`ci-runner` VM) gains one more job type; supply-chain surface grows by `ansible-core` (PyPI) and `community.openwrt` (git, pinned 1.9.0) downloaded at CI time.
- No changes to Ansible content, playbooks, vault, or router/AP state.
