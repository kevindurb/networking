# Tasks

## 1. CI workflow on the main branch

- [x] 1.1 Create `.forgejo/workflows/ci.yml`: `on: [push, pull_request]`, `runs-on: [self-hosted, linux]`, checkout via `actions/checkout@v4`, install `ansible-core` (pinned major) via pip, `ansible-galaxy collection install -r ansible/requirements.yml`, then `ansible-playbook --syntax-check` on `ansible/router.yml` and `ansible/aps.yml` (working-directory `ansible/`). Verify the playbooks pass locally with the same commands before committing.: `on: [push, pull_request]`, `runs-on: [self-hosted, linux]`, checkout via `actions/checkout@v4`, install `ansible-core` (pinned major) via pip, `ansible-galaxy collection install -r ansible/requirements.yml`, then `ansible-playbook --syntax-check` on `ansible/router.yml` and `ansible/aps.yml` (working-directory `ansible/`). Verify the playbooks pass locally with the same commands before committing.
- [x] 1.2 Commit the workflow to `main` and push to `github.com/kevindurb/networking` (last normal GitHub push). Verify `git ls-remote origin main` matches local `main`.

## 2. Create and seed the forgejo repo

- [x] 2.1 With push-to-create enabled, `git remote add forgejo ssh://git@forgejo-ssh.beaver-cloud.ts.net/kevindurb/networking.git && git push forgejo main` creates the repo implicitly. Verify `curl -s https://forgejo.beaver-cloud.ts.net/api/v1/repos/kevindurb/networking` returns 200. Fallback if the push is rejected: owner creates the empty repo in the web UI (public to tailnet, no README/license/gitignore) and the push is retried.
- [x] 2.2 Verify the push-created repo's visibility is public-to-tailnet (push-to-create may default private); flip it in repo settings if needed. Verify `git ls-remote forgejo main` matches local `main` and the GitHub SHA.
- [ ] 2.3 Watch the `ci` workflow run on forgejo (web UI or `GET /api/v1/repos/kevindurb/networking/actions/runs`); it MUST go green. If red, fix on `main`, push to both remotes, and re-verify — do not proceed to archival while CI is red.

## 3. Cut over and archive

- [ ] 3.1 Archive GitHub: `gh repo archive kevindurb/networking --yes`. Verify `gh repo view kevindurb/networking --json isArchived` reports `true`.
- [ ] 3.2 Retarget the local remote: `git remote set-url origin ssh://git@forgejo-ssh.beaver-cloud.ts.net/kevindurb/networking.git`; drop or rename the temporary `forgejo` remote and (optionally) keep the GitHub URL as a read-only `github` remote. Verify `git remote -v` and a `git fetch origin` succeed.
- [ ] 3.3 Sweep for other clones on this machine and other machines that will need `git remote set-url origin` (note: only this machine is verifiable from here — flag to owner for the rest).
- [ ] 3.4 Confirm nothing in the repo or docs still presents GitHub as the source of truth (grep for `github.com/kevindurb/networking`). Update any stragglers found.

## Workflow follow-up

- Archive this change once the cutover is verified in practice (forgejo clone works, CI green, GitHub archived).
- If GitHub's public HARDWARE.md exposure is ever judged unacceptable after the fact, that is a separate decision (unarchive + delete/make private is not possible; deletion is the only lever) — raise it with the owner, do not fold it into this change.
