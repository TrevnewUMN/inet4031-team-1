# Track 5: Networking and Cloud Infrastructure (Team 1)

Harborlight Logistics expects statustracker traffic to roughly triple, and Operations promised that the Support Desk keeps working through a bad afternoon. Our job was to make the existing three-tier app (nginx, Flask, PostgreSQL on a 3-node k3d cluster) scale on its own and keep serving when a node fails, on the one shared VM, with no new paid services, and within 768Mi of extra memory.

- **To run it:** see "How to run this" and "Presentation day: every command, step by step" in the [top-level README](../../README.md).
- **Team:** Mohamud Abdalla, Tim Revnew, Jama Aden, Anwar, Aisha (Hiwi withdrew from the course in early December).

## Document index

| Deliverable | File |
| --- | --- |
| Architecture Decision Record | [ADR-001.md](ADR-001.md) |
| Architecture diagram, request trace, network analysis, what we changed and why | [ARCHITECTURE.md](ARCHITECTURE.md) |
| How to operate, check and recover | [RUNBOOK.md](RUNBOOK.md) |
| Tool versions | [TOOL-VERSIONS.txt](TOOL-VERSIONS.txt) |
| Memory budget arithmetic (criterion 5) | [MEMORY-BUDGET.md](MEMORY-BUDGET.md) |
| PodDisruptionBudgets (criterion 3) | [PDB.md](PDB.md) |
| Rebuild gap log (Week 13) | [REBUILD-GAPS.md](REBUILD-GAPS.md) |
| Control matrix | [CONTROLS.csv](CONTROLS.csv) |
| Risk register | [RISK-REGISTER.md](RISK-REGISTER.md) |
| Policies (3) | [policies/](policies/) |
| Evidence for every criterion | [evidence/README.md](evidence/README.md) |
| Evidence collection script | [scripts/collect-evidence.sh](scripts/collect-evidence.sh) |
| QA test cases and results | [docs/qa-report-final.md](../../docs/qa-report-final.md) |
| Final sprint retrospective | [docs/final-sprint-retrospective.md](../../docs/final-sprint-retrospective.md) |
| Early presentation plan (superseded by the README's presentation steps) | [DEMO.md](DEMO.md) |

Code lives in [manifests/](manifests/) (HPA, PDBs, Flask HA patch), [k6/](k6/) (load tests), [scripts/](scripts/) (rebuild, checks, node drill), the repo's top-level [manifests/](../../manifests/) (app, nginx config, NetworkPolicies) and [infrastructure/](../../infrastructure/) (OpenTofu, **[PREDICT ONLY]**). The Ansible playbooks in [ansible/](../../ansible/) are reference only and are not run on the shared VM.

## Success criteria and results

| # | Criterion (track README) | Result | Evidence |
| --- | --- | --- | --- |
| 1 | Flask scales to 2+ replicas under at least 3x baseline load | Scaled 3 -> 4 (the cap), 0.00% failed of 8,955 requests | [evidence/autoscale-result.md](evidence/autoscale-result.md) |
| 2 | Under 1% failed requests during a 3-minute node drill | 0.57% (drill 1 was 6.41%; fixed with the nginx retry) | [evidence/drill-2-result.md](evidence/drill-2-result.md) |
| 3 | PodDisruptionBudget per scaled tier, and what happened during node loss | flask-pdb and nginx-pdb, `minAvailable: 1` | [evidence/pdb-during-drill.md](evidence/pdb-during-drill.md) |
| 4 | Network and service-discovery analysis, one tightened policy with a before/after test | `allow-prometheus-to-flask`: targets 0 -> 1, unlisted pod refused | [ARCHITECTURE.md](ARCHITECTURE.md) |
| 5 | Added memory limits under 768Mi, `maxReplicas` capped | 448Mi worst case, Flask capped at 4 | [MEMORY-BUDGET.md](MEMORY-BUDGET.md), [evidence/memory-budget.txt](evidence/memory-budget.txt) |

## Challenge log, week by week

### Week 10: kick-off and Architecture Decision Record

- Picked Track 5 and read the track README, success criteria and Rules of the Road.
- Wrote [ADR-001](ADR-001.md): survive a node failure first (2 nginx pods, readiness probes, spreading pods across nodes, PDBs), then autoscale Flask (HPA 2 to 4 at 60% CPU), and trace the network path. It records why we did not add a Linkerd or Cilium service mesh (memory budget, a proxy in every pod, and Cilium would mean recreating the cluster).
- Worked out the memory budget before building: 448Mi of 768Mi in the worst case.
- Found that `default-deny-ingress` blocked Prometheus from scraping Flask, and added `allow-prometheus-to-flask` with a before/after test (Tim, 2026-11-21).

### Week 11: core build

- Recorded the baseline before any change: 8.41 req/s, p95 306 ms, 0% failed (`evidence/baseline-k6.txt`).
- nginx: 2 replicas, rolling updates, readiness probe, requests and limits, spread across nodes.
- Flask: readiness probe and spread across nodes, then the HPA (min 2, max 4, 60% CPU). The same settings are written into `infrastructure/flask.tf`, marked predict-only.
- Stepped 1x/2x/3x k6 test: the HPA scaled 3 -> 4 with 0.00% failed, then back down to 2 (criterion 1).
- PodDisruptionBudgets for Flask and nginx (Jama's manifests and `PDB.md`).

### Week 12: build and integration

- Node drill 1 (agent-0 stopped 3.5 minutes): 6.41% failed, because for about 48 seconds Kubernetes still sent traffic to the Flask pod on the stopped node. It also showed that CoreDNS runs as one copy.
- Fix: nginx gives up on a Flask pod after 1 second and retries another. Node drill 2: 0.57% failed (criterion 2).
- `rebuild.sh` (no sudo, no OpenTofu, no Ansible), `proof-of-life.sh`, the RUNBOOK and the evidence index.
- Request trace and network analysis in `ARCHITECTURE.md` (Tim, criterion 4); `MEMORY-BUDGET.md` (Anwar, criterion 5); PDB behavior during the drill (Aisha, criterion 3).

### Week 13: dry run and rehearsal

- Dry run from a fresh clone (2026-12-03). Five gaps went into [REBUILD-GAPS.md](REBUILD-GAPS.md): the demo load test jumped straight to 3x (2.96% failed), a liveness probe restarted a busy Flask pod, a long pasted command got cut off, nslookup printed confusing NXDOMAIN lines, and the shared clean VM was not working.
- Fixed by pull request: the demo load ramps up, the probes are more patient, and short `status.sh` and `checkpoint.sh` scripts replace long commands. The demo load re-test passed with 0.00% failed and 0 restarts.
- Moved the rebuild to a local RHEL 9.8 VM set up with the TA's script; the first try found the driver was not in the `docker` group (gap 6).
- Final QA report with 12 test cases ([docs/qa-report-final.md](../../docs/qa-report-final.md)), slides, speaker notes, and the step-by-step presentation commands in the top-level README.

### Week 14: demo day

The professor's order: run the Environment Checkpoint, show the solution working, delete the environment, rebuild it from GitHub, re-run the checkpoint, show it working again, and delete it for the next team. Every command is in the top-level README under "Presentation day".

## Who did what

| Person | Main contributions |
| --- | --- |
| Mohamud Abdalla | ADR-001; nginx HA, Flask probes, HPA and the stepped load test; node drills and the nginx retry fix; `rebuild.sh`, `proof-of-life.sh`, `status.sh`, `checkpoint.sh`; RUNBOOK; dry-run fixes; QA report; presentation materials |
| Tim Revnew | Baseline evidence and the `allow-prometheus-to-flask` NetworkPolicy with its before/after test; request trace and network analysis in ARCHITECTURE.md; drives the live rebuild demo |
| Jama Aden | PodDisruptionBudget manifests and `PDB.md` |
| Anwar | Memory budget (`MEMORY-BUDGET.md`) |
| Aisha | PDB behavior during the node drill (`evidence/pdb-during-drill.md`); environment checkpoint evidence |
