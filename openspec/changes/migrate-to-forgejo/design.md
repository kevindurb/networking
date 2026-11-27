# Design

## Context

See proposal.md. Current state: the only copy of this repo lives at `github.com/kevindurb/networking` (public, `main` only, no CI, no branch protection). Forgejo (`forgejo.beaver-cloud.ts.net`, tailnet-only) is the house forge and already hosts `dotfiles` and `gh-mirror`; its Actions runner works and `actions/checkout` + host-backend jobs are proven there. Local tooling: `gh` CLI is authenticated; no Forgejo CLI (`tea`/`fj`) and no forgejo API token exist on this workstation. The owner is enabling forgejo's push-to-create feature, so the `kevindurb/networking` repo can be created implicitly by the first push instead of a web-UI step; visibility of a push-created repo must be verified afterward and flipped to public-to-tailnet if it does not default correctly.

## Goals / Non-Goals

**Goals:**
- One authoritative remote on forgejo, containing this full history
- A green CI signal on forgejo for the playbooks, requiring no secrets
- GitHub frozen as an archived snapshot; zero ongoing coupling between the two

**Non-Goals:**
- No mirroring in either direction (the `gh-mirror` machinery is explicitly not adopted)
- No changes to Ansible content, vault data, or any managed device
- No new GitHub-side automation (no Renovate/Actions left running on GitHub)
- Not retroactively reducing GitHub's existing public exposure (decided: archive only)

## Decisions

### 1. Push to GitHub first, archive, then cutover origin to forgejo

Order: (1) commit the CI workflow, (2) push to `github.com/kevindurb/networking` as usual, (3) push the same `main` SHA to forgejo (push-to-create creates the repo), (4) verify repo visibility and set it to public-to-tailnet if needed, (5) CI goes green on forgejo, (6) `gh repo archive`, (7) retarget local `origin` to forgejo.

Rationale: both remotes then hold the identical commit — the archived GitHub snapshot includes the CI workflow, and there is no window where the only copy with the final tree lives on a machine. Alternative: push only to forgejo and archive GitHub missing the CI commit — rejected; identical SHAs make verification (`git ls-remote` both sides) trivial and the archive self-consistent.

### 2. No mirror workflow; forgejo is the only write path

`gh-mirror` and the GitHub App exist for repos that need a live GitHub presence. The owner chose full cutover + archive, which makes mirroring pure overhead. After archival, GitHub rejects pushes anyway, so a forgotten mirror workflow would fail loudly rather than silently drift — still, none is installed. Keeping the repos decoupled also means forgejo CI never needs GitHub credentials.

### 3. CI shape: host-runner syntax check, no containers, no vault

The self-hosted runner is host-backend (jobs run as root on the VM, not in pods), so the workflow follows the `dotfiles` pattern: `actions/checkout@v4`, then a single setup step that installs `ansible-core` via `pip` (pinned major) and `ansible-galaxy collection install -r ansible/requirements.yml` (installs `community.openwrt` 1.9.0 from its pinned git ref), then `ansible-playbook --syntax-check` on both playbooks. Verified locally: both playbooks pass `--syntax-check` without the vault password or any device access.

Alternatives rejected: `yamllint` alone (catches YAML errors, not Ansible semantics; keep it out of scope unless wanted later); `ansible-lint` (larger install and a rule surface to triage — not "minimal"); running `just check` (touches live devices and needs the vault — explicitly forbidden by the project constraints); job containers (unsupported/unnecessary on this runner).

### 4. Forgejo repo created by push-to-create; everything else scripted

No `tea` CLI and no forgejo token on this workstation, and creating one just for this is disproportionate. The owner is enabling push-to-create on the forgejo instance, so the first `git push forgejo main` creates `kevindurb/networking` implicitly. Fallback if push-to-create is not usable in the moment: create the empty repo in the web UI (no README/license/gitignore) and push. Visibility: public to the tailnet, matching `dotfiles`/`gh-mirror` — push-created repos may not default to that, so verify (and flip if needed) right after the first push.

### 5. Local remote handling after cutover

`origin` is retargeted to `ssh://git@forgejo-ssh.beaver-cloud.ts.net/kevindurb/networking.git` (plain SSH with the default key, same as `dotfiles`). The old GitHub URL is kept as a non-`origin` remote (e.g. `github`) pointing at the archived, read-only repo for provenance, or dropped — implementer's call, noted in tasks.

## Risks / Trade-offs

- [Archived GitHub snapshot remains publicly readable, including HARDWARE.md network details] → Accepted by owner decision (full cutover, archive only). Remediation would be delete/private, which was explicitly not chosen; flagged so it's a conscious trade-off.
- [Archiving GitHub is effectively irreversible for automation that assumes a live repo (badges, external links)] → No in-repo references to the GitHub URL exist (verified: only `ansible/requirements.yml` references github.com, for the upstream collection). Other clones on other machines need `git remote set-url origin` — captured as a task.
- [`pip install ansible-core` on the runner is new supply-chain surface] → Same trust model as existing runner jobs (dotfiles downloads release tarballs); pin a major version; collections come from the repo's own pinned `requirements.yml`.
- [CI failure blocks pushes to main if required-status is set] → No branch protection is being added to forgejo in this change; CI is advisory-but-visible, matching repo norms. (Merge gating can be a follow-up.)
- [Runner has capacity 1; a queued job delays CI] → Job is seconds-long; acceptable.

## Migration Plan

1. Commit `.forgejo/workflows/ci.yml` to `main`; push to `github.com/kevindurb/networking`.
2. `git remote add forgejo ssh://git@forgejo-ssh.beaver-cloud.ts.net/kevindurb/networking.git && git push forgejo main` (relies on push-to-create; if the push is rejected because the repo does not exist yet, the owner creates it empty in the web UI — no README/license — and the push is retried).
3. Verify the new repo's visibility is public-to-tailnet (flipping it in repo settings if push-to-create defaulted it private); verify the forgejo CI run is green and `git ls-remote` on both remotes matches local `main`.
4. `gh repo archive kevindurb/networking --yes`.
5. `git remote set-url origin ssh://git@forgejo-ssh.beaver-cloud.ts.net/kevindurb/networking.git`; remove or rename the old GitHub remote; optionally delete the `forgejo` temp remote after origin is retargeted.

Rollback: before step 4, the forgejo side can be torn down and recreated freely; GitHub remains writable until archived. After step 4, rollback = `gh repo unarchive` + retarget origin back — possible but should not be needed once CI is green.

## Open Questions

- None that change the spec or approach. Runner `pip` availability is verified at implementation time; fallback is `python3 -m ensurepip` or a `podman run` wrapper, both local to the workflow file.
