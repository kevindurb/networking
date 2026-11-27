# Repo Hosting Specification (Delta)

## MODIFIED Requirements

### Requirement: No infrastructure contact from CI
The push/pull-request CI workflow SHALL NOT run `just check`, `just aps-check`, or any playbook against live devices; those remain manual, operator-invoked actions. The sole exception is the drift-check workflow defined by "Scheduled drift check", which may contact the router read-only (`--check --diff`). No CI workflow SHALL apply changes to any device.

#### Scenario: CI run completes
- **WHEN** the push/pull-request CI workflow runs on any ref
- **THEN** it finishes without opening network connections to the router, the APs, or any other managed device

#### Scenario: No CI workflow applies changes
- **WHEN** any workflow runs on the self-hosted runner
- **THEN** no playbook is executed without `--check`

## ADDED Requirements

### Requirement: Scheduled drift check
A dedicated Forgejo Actions workflow SHALL run the router playbook in `--check --diff` mode on the self-hosted runner weekly and on demand. It SHALL NOT apply changes, SHALL NOT require the vault password, and SHALL be the only CI workflow permitted to contact managed devices. The router SHALL be the only target until other devices are managed by this repo. The job SHALL fail when the playbook reports changes (`changed=N`, N > 0) and SHALL track a single `drift`-labelled issue, closing it when a later run is clean. It SHALL authenticate via Tailscale SSH as `tag:ci` → `router` and SHALL store no SSH keys; the built-in workflow token MAY be used solely for the drift issue.

#### Scenario: Drift detected
- **WHEN** a scheduled or dispatched drift run reports one or more changed tasks
- **THEN** the job fails, a single `drift`-labelled issue is open on the repository (created or updated, carrying the recap and the tail of the diff), and no changes are applied to the router

#### Scenario: No drift
- **WHEN** a drift run reports `changed=0`
- **THEN** the job succeeds and any previously opened `drift` issue is closed with a comment recording the clean run

#### Scenario: Router unreachable or task error
- **WHEN** the playbook cannot connect or a task fails
- **THEN** the job fails without opening or modifying the drift issue (an errored check is not reported as drift)

#### Scenario: Manual on-demand check
- **WHEN** a maintainer dispatches the workflow or waits for the weekly schedule
- **THEN** the same read-only check runs with the same failure and issue semantics

#### Scenario: Other devices stay silent
- **WHEN** the drift workflow runs
- **THEN** only the router is contacted; the APs and the travel router are not
