# Policy 2: Change Management and Rebuild

**Owner:** Team 1 (Tim Revnew, Scrum Master) · **Applies to:** the `TrevnewUMN/inet4031-team-1` repository and cluster `team1` · **Reviewed:** 2026-12-13

## Purpose

Every change to statustracker's infrastructure is reviewed, recorded in git, and can be rebuilt from the repository alone.

## Policy

1. **Git is the source of truth.** Every change to manifests, scripts, k6 tests or configuration is committed to the repository. A change made live with `kubectl` must be written back to the repository in the same pull request.
2. **Pull requests only.** `main` is protected. Every change goes through a pull request with at least one approving review from another team member.
3. **Small, described changes.** A pull request says what changed, why, and how it was tested, and points to any evidence file.
4. **No secrets in git.** Only placeholder lab passwords may be committed (`db-secret.yaml`, `flask-secret.yaml`). Real passwords, tokens and keys are never committed or pasted into chat or AI tools.
5. **Shared VM rules.** No `sudo`, no OpenTofu (`infrastructure/` is **[PREDICT ONLY]**) and no Ansible runs on the shared VM. Only containers named `k3d-team1-*` may be stopped.
6. **Rebuildable at any time.** `scripts/rebuild.sh` must bring the whole environment back from a fresh clone. After any change that affects the rebuild, run `checkpoint.sh` and `proof-of-life.sh`.
7. **Log what breaks.** Anything that fails during a rebuild or dry run is logged in `REBUILD-GAPS.md` with its cause and the pull request that fixed it.

## Responsibilities

- Author: opens the pull request, tests the change, saves evidence.
- Reviewer: reads the change, checks it follows this policy, then approves.
- Scrum Master: makes sure pull requests do not wait more than two days for review (team charter).

## Verification

Pull request history on GitHub; branch protection settings; `REBUILD-GAPS.md`; the Week 14 live rebuild from a fresh clone.

## Exceptions

None for `main`. An emergency fix during a demo is written up as a pull request right after.
