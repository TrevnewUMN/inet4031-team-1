# Week 14 presentation plan (Shared VM, live)

> **Superseded.** This was our first plan. The final run of show follows the professor's order (checkpoint, show it works, delete, rebuild from GitHub, checkpoint, show it works, delete) and is in the top-level README under "Presentation day: every command, step by step".

The capstone guide asks Shared VM teams to clone the repo live, bring the app up from the README, and show track evidence. The track asks for an 8 to 10 minute CLI demo: baseline, scale-up under load, node drill with k6 running, and network trace. **Ask the TA whether the rebuild counts inside the 8 to 10 minutes.** This plan starts the rebuild first and talks over it, so both fit in about 10 minutes.

## Setup

- **Terminal A** (commands) and **Terminal B** (dashboard), side by side, big font.
- **Browser tab** on GitHub: `capstone/networking-cloud/evidence/README.md` (every result, in case a live step fails).
- **Tim shares his screen and types every command** (the driver). The cluster belongs to the user who creates it, so one person drives the whole time. Mohamud is the backup driver.
- Tim signs in with `gh auth login` before we start, and runs `gh auth logout` at the end.
- "Speaker" in the table below is who talks while Tim types. The driver's commands, in order, are in "Driver's command list" at the bottom.

Terminal B, started once the cluster exists (after step 1 below):

```bash
watch -n 2 'kubectl get nodes; echo; kubectl get pods -l "app in (flask,nginx)" -o wide; echo; kubectl get hpa,pdb'
```

## Run of show

| Time | Speaker | Tim types in Terminal A | What to say |
| --- | --- | --- | --- |
| 0:00 | Mohamud | `git clone https://github.com/TrevnewUMN/inet4031-team-1.git && cd inet4031-team-1` then `bash capstone/networking-cloud/scripts/rebuild.sh` | Harborlight expects 3x traffic and needs the app to keep working if a node dies, with no new paid services and 768Mi of extra memory. Everything comes back from our repo: one script, no sudo, no Ansible, no tofu. |
| 0:30 | Aisha | (rebuild running) | Baseline from `evidence/baseline-k6.txt`: 8.41 req/s, p95 306 ms, 0% failed. Our QA test cases and results are in `docs/qa-report-final.md`. |
| 1:30 | Mohamud | (rebuild running) | What we changed (ADR-001): 2 nginx pods with a retry, Flask readiness probes and spread across nodes, an HPA from 2 to 4 pods at 60% CPU, and PDBs. |
| 2:30 | Anwar | (rebuild running) | Memory: worst case 448Mi of our 768Mi budget, `maxReplicas` capped at 4 (`MEMORY-BUDGET.md`). |
| 3:30 | Tim | (rebuild running) | The request path diagram in `ARCHITECTURE.md`: load balancer on 8091, nginx Service, `flask` DNS name and Service, Flask pods, `db` Service, database, and the NetworkPolicy for each hop. |
| ~5:00 | Jama | `bash capstone/networking-cloud/scripts/proof-of-life.sh` | Proof of life: 3 nodes Ready, HPA and PDBs exist, `/health` 200, 60 s k6 run. While it runs, point at the PDBs in Terminal B: they stop planned maintenance from taking the last pod, not a crash. |
| ~6:30 | Mohamud | `k6 run capstone/networking-cloud/k6/demo-load.js` | 24 req/s, 3x our baseline. Watch TARGETS pass 60% and REPLICAS climb from 2 in Terminal B. In our full stepped test it went 3 to 4 and back to 2 with 0% failed (`autoscale-result.md`). |
| ~9:00 | Aisha | (show `evidence/drill-2-result.md`) | The node drill: agent-0 stopped 3.5 minutes. Drill 1 failed at 6.41% because Kubernetes needs about 50 s to notice a dead node. After the nginx retry, drill 2 passed at 0.57%. We also found CoreDNS has only one copy. |
| ~9:40 | Tim | `kubectl exec deploy/nginx -- nslookup flask.default.svc.cluster.local` and `kubectl get netpol` | Live proof of the trace: the `flask` name resolves to the Service IP, and the policies match the diagram. |

If there is time left, or the TA wants the drill live: first check that no nginx pod is on agent-0 (RUNBOOK section 4), then run
`PRE=20 DOWN=150 DRILL_DURATION=3m30s bash capstone/networking-cloud/scripts/node-drill.sh demo` (3.5 minutes).

## If something goes wrong

- **Rebuild stops:** read the error out loud, write it in `REBUILD-GAPS.md` afterward, and show the evidence instead. Finding gaps is the point of the rebuild.
- **HPA does not reach 4 in time:** show `evidence/hpa-over-time.txt`.
- **Drill script stops early** ("nginx pod on agent-0"): that is its safety check. Move nginx (RUNBOOK section 4) or show `drill-2-result.md`.
- **Never press Ctrl+C during a drill.** If it happens: `k3d node start k3d-team1-agent-0`.

## Driver's command list (Tim)

Copy these one at a time, in order. Wait for each to finish.

```bash
# Before we start (not on screen)
gh auth login

# 1. Clone and rebuild (about 5 minutes)
git clone https://github.com/TrevnewUMN/inet4031-team-1.git && cd inet4031-team-1
bash capstone/networking-cloud/scripts/rebuild.sh

# 2. Terminal B: second terminal, same folder, once step 1 shows "1. Cluster" finished
cd inet4031-team-1
watch -n 2 'kubectl get nodes; echo; kubectl get pods -l "app in (flask,nginx)" -o wide; echo; kubectl get hpa,pdb'

# 3. Proof of life (about 1.5 minutes), back in Terminal A
bash capstone/networking-cloud/scripts/proof-of-life.sh

# 4. Scale-up under 3x load (2.5 minutes)
k6 run capstone/networking-cloud/k6/demo-load.js

# 5. Network trace
kubectl get svc nginx flask db
kubectl exec deploy/nginx -- nslookup flask.default.svc.cluster.local
kubectl get netpol

# 6. Only if asked for a live drill (3.5 minutes; never press Ctrl+C during it)
kubectl get pods -l app=nginx -o wide
PRE=20 DOWN=150 DRILL_DURATION=3m30s bash capstone/networking-cloud/scripts/node-drill.sh demo

# After we finish
gh auth logout
```

## Rehearse

Once from a clean clone before Week 14, ideally in our Week 13 rebuild-queue slot, with Tim driving and screen-sharing exactly as on the day. Time each part.
