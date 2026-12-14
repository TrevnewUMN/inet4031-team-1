# Final Sprint Retrospective

**Sprint:** Final (capstone, Weeks 10 to 14), Track 5: Networking and Cloud Infrastructure
**Date:** 2026-12-13
**Scrum Master:** Tim Revnew

## Sprint Goals

- Flask tier scales automatically to at least 2 replicas under a k6 load of at least 3x baseline, with evidence saved: **met**
- `http_req_failed` below 1% during a 3-minute node-failure drill on your own k3d node: **met** (0.57% on drill 2)
- PodDisruptionBudget for each scaled tier, with evidence of behavior during node loss: **met**
- Written network and service-discovery analysis with one tightened NetworkPolicy and a before/after test: **met**
- Added memory limits under the team budget (768Mi) with `maxReplicas` capped: **met** (448Mi worst case, Flask capped at 4)

## What Went Well

- We measured before we changed anything. The baseline (8.41 req/s, p95 306 ms) made every later number mean something, and every claim in our docs points to a saved evidence file.
- Failures turned into fixes quickly. Drill 1 failed at 6.41%; we found the cause (about 48 seconds before Kubernetes notices a stopped node), added the nginx retry, and drill 2 passed at 0.57%. The dry run found five gaps, and four were fixed by pull request within two days.
- The rebuild is one script. `rebuild.sh` brings back the cluster, app, autoscaler, disruption budgets, policies and monitoring from the repo without sudo, OpenTofu or Ansible, and short check scripts (`checkpoint.sh`, `status.sh`, `proof-of-life.sh`) make the demo easy to follow.

## What Could Improve

- Work was bunched at the end. Several finished pieces (memory budget, PDB write-up) sat on branches without a pull request until the last week, so they were reviewed late.
- The shared VM was a moving target: other teams' load affected our measurements, the shared clean VM was not working for the rebuild, and SSH to the VM was refused late in the sprint.
- The QA role was left uncovered when Hiwi withdrew, so the test cases were written after the build instead of before it.

## Process Change for Next Sprint

Open a draft pull request on the first day of every task, so unfinished work is visible to the whole team and nothing waits on a branch until the end. We would also name a backup owner for every role, so a team change does not leave a role (like QA) empty.

## Blockers Encountered and Resolved

- **Node drill 1 over the 1% target:** fixed with a 1-second nginx connect timeout and retry on another Flask pod (no TA help needed).
- **Demo load test failed in the dry run (2.96%) and a busy Flask pod was restarted:** the test now ramps up to 3x, and the probes are more patient. Re-test: 0.00% failed, 0 restarts.
- **Shared clean VM not working:** the professor moved every team to a local RHEL 9.8 VM built with the TA's script. On ours, the driver was not in the `docker` group; fixed with `usermod -aG docker` and a fresh login.
- **Long commands cut off when pasted:** replaced with short scripts.
- **PR rule (a teammate must approve):** slowed some merges, but kept every change reviewed.
- **Linkerd/Cilium named in the course summary but not in the track's criteria:** recorded in ADR-001 why we did not add a service mesh (memory budget and rebuild risk).

## Metrics Achieved

- Baseline p95 response time: 306 ms at 8.41 requests/second
- Peak load tested (multiple of baseline): 3x (24 requests/second)
- Maximum Flask replicas reached by the autoscaler: 4 (the cap)
- Time from load increase to first new ready replica: about 60 s (the HPA raised Flask to 4 about a minute after the 2x step began; its status is sampled every 15 s)
- Node-drill error rate (http_req_failed): 0.57% over about 4.5 minutes, with agent-0 stopped for 3.5 minutes
- Memory limits added beyond baseline: 448Mi of 768Mi

## Team Communication During Sprint

The team used a text group chat for day-to-day coordination and met during class and lab time. Async chat worked for quick questions, but replies on reviews and merges were sometimes slow, which is why some pull requests waited. Screen-sharing sessions on the shared VM (one person driving, the others watching) worked best for drills and the dry run.

## Decisions Made This Sprint

- Survive a node failure first, then autoscale (ADR-001, Approach B then A).
- HPA target 60% of a 100m CPU request; replica floor 2, cap 4 (the track's cap).
- nginx fixed at 2 replicas with a 1-second connect timeout and retry, rather than autoscaling nginx.
- PDBs with `minAvailable: 1` for Flask and nginx.
- Probes: Flask liveness 10 s timeout / 6 failures, readiness 5 s / 3 failures (after the dry run).
- Tightened NetworkPolicy: add `allow-prometheus-to-flask` (TCP 5000 from Prometheus pods only) under `default-deny-ingress`.
- No service mesh, no database scaling, no second CoreDNS copy (logged as a risk instead).
- Tim drives the live rebuild; everyone else talks through it.

## Team Contributions

| Role | Name | Primary Contribution |
|------|------|----------------------|
| Scrum Master | Tim Revnew | Baseline evidence; `allow-prometheus-to-flask` with its before/after test; request trace and network analysis in ARCHITECTURE.md; drives the live demo |
| System Admin | Aisha | PDB behavior during the node drill; environment checkpoint evidence |
| Developer | Mohamud Abdalla | ADR-001; nginx and Flask HA, HPA, stepped load test; node drills and the retry fix; rebuild and check scripts; RUNBOOK; dry-run fixes; QA report (took over QA) |
| Developer | Jama Aden | PodDisruptionBudget manifests and PDB.md |
| Developer | Anwar | Memory budget (MEMORY-BUDGET.md) |
| QA | Hiwi (withdrew in early December); covered by Mohamud Abdalla | Final QA report with 12 test cases |

## Individual Reflection (Local VM only)

Not applicable: we are a Shared VM team.
