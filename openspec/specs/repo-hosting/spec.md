# repo-hosting Specification

## Purpose

Defines where this repository's source of truth lives, who can reach it, and what continuous-integration gate applies to changes to it. This is the contract for how the repo is hosted and verified — not for what the Ansible content inside does.

## Requirements

### Requirement: Source of truth is Forgejo
The canonical, writable home of this repository SHALL be the `kevindurb/networking` repository on the self-hosted Forgejo instance at `forgejo.beaver-cloud.ts.net`, reachable over tailnet HTTPS and SSH only.

#### Scenario: Clone from forgejo
- **WHEN** a fresh clone is performed from `ssh://git@forgejo-ssh.beaver-cloud.ts.net/kevindurb/networking.git`
- **THEN** the full history of the repository is available and is identical to what was pushed from the pre-migration history

#### Scenario: Forgejo repo visibility
- **WHEN** an authenticated tailnet user without special grants requests the repository
- **THEN** they can read it (the repository is public to the tailnet)

### Requirement: GitHub is archived and read-only
The `github.com/kevindurb/networking` repository SHALL be archived on GitHub after the Forgejo copy is verified, and SHALL NOT receive further pushes, mirroring, or automation.

#### Scenario: GitHub after cutover
- **WHEN** the migration completes
- **THEN** the GitHub repository is archived (read-only) and its tip matches the last pre-migration state; new work lands only on forgejo

### Requirement: CI gate on changes
Every push to the default branch and every pull request SHALL run a CI check that verifies both playbooks parse (`ansible-playbook --syntax-check` for `router.yml` and `aps.yml`) on the self-hosted Forgejo runner.

#### Scenario: Playbook syntax error
- **WHEN** a commit introduces a YAML or Ansible syntax error in either playbook or its included content
- **THEN** the CI check fails and the change is visibly red before merge/push

#### Scenario: CI needs no secrets
- **WHEN** the CI workflow runs
- **THEN** it requires no vault password, no router/AP reachability, and no GitHub or forgejo tokens beyond the workflow's own repository access

### Requirement: No infrastructure contact from CI
CI SHALL NOT run `just check`, `just aps-check`, or any playbook against live devices; those remain manual, operator-invoked actions.

#### Scenario: CI run completes
- **WHEN** the CI workflow runs on any ref
- **THEN** it finishes without opening network connections to the router, the APs, or any other managed device
