# QA Report: Final Sprint, Networking and Cloud Infrastructure

| | |
|---|---|
| **Section** | Shared VM (team 1) |
| **Test author(s)** | Mohamud Abdalla (took over the QA role after Hiwi withdrew from the course) |
| **Tester** | Mohamud Abdalla, with Tim driving the cluster for the live runs |
| **Commit tested** | `git rev-parse --short HEAD` = `8faac3c` (main after PR #60) |
| **Dates** | Cases written: 2026-12-08 (expected results taken from the track's success criteria and ADR-001, written in Week 11). Cases run: 2026-11-21 to 2026-12-08 (dates per case below) |

Note on order: the QA role was not covered after Hiwi withdrew, so these cases were written after most of the work was done. To keep them honest, every "Expected" below is the target from the track README or ADR-001, not the result we got. Where the actual result missed the target, it is recorded as a finding in Rework Required.

All evidence paths are relative to `capstone/networking-cloud/`.

---

## Test Cases

### TC-01: Baseline recorded before any change

| Field | Value |
|---|---|
| Criterion | Baseline (needed for criterion 1's "3x baseline") |
| Type | Positive |
| Preconditions | Cluster `team1` as handed over: Flask 3 replicas, nginx 1 replica, no HPA |
| Steps (exact commands) | `k6 run capstone/networking-cloud/k6/baseline.js` and `kubectl get deploy,pods -o wide` |
| Expected (written before running) | A request rate, p95 latency, failure rate and replica count are saved before any capstone change |
| Actual (output or evidence path) | `evidence/baseline-k6.txt`: 8.41 req/s, p95 306 ms, 0% failed. `evidence/baseline-state.txt`: Flask 3/3, nginx 1/1, db 1/1 |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-29 Rebuilt VM: not re-run (baseline is a before-change measurement) |
| Notes | 3x baseline = about 24 req/s, which is the peak used in TC-02 and TC-11 |

### TC-02: Flask scales out under 3x baseline load

| Field | Value |
|---|---|
| Criterion | 1 |
| Type | Positive |
| Preconditions | HPA `flask` (min 2, max 4, 60% CPU) applied; Flask has a 100m CPU request |
| Steps (exact commands) | `k6 run capstone/networking-cloud/k6/stepped.js` (8, then 16, then 24 req/s, 3 minutes each) while `kubectl get hpa flask` is recorded every 15 s |
| Expected (written before running) | Flask replicas rise above the starting count (and to at least 2) while load is at 3x; `http_req_failed` under 1% |
| Actual (output or evidence path) | `evidence/autoscale-result.md`, `evidence/hpa-over-time.txt`, `evidence/stepped-k6.txt`: replicas went 3 -> 4 when CPU passed 60%; 8,955 requests, 0.00% failed; p95 5.67 s |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-29 Rebuilt VM: 2026-12-05 (3x demo load, see TC-11) |
| Notes | Finding: at 3x, 4 pods ran at 75 to 98% CPU and latency rose from 306 ms to 5.67 s (p95). It scales and nothing fails, but it is slow. Next lever is more CPU per pod, not more pods (cap is 4) |

### TC-03: Autoscaler never goes past its cap

| Field | Value |
|---|---|
| Criterion | 1 and 5 |
| Type | Negative (must be blocked) |
| Preconditions | Same as TC-02 |
| Steps (exact commands) | During TC-02, `kubectl get hpa flask` every 15 s (saved in `evidence/hpa-over-time.txt`); check the REPLICAS column |
| Expected (written before running) | Even with CPU over target, Flask never goes above `maxReplicas: 4` |
| Actual (output or evidence path) | `evidence/hpa-over-time.txt`: CPU reached 98% of target, REPLICAS stayed at 4 for the rest of the run. `manifests/flask-hpa.yaml`: `maxReplicas: 4` |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-29 Rebuilt VM: 2026-12-05 |
| Notes | This cap is what keeps the memory budget (TC-10) true in the worst case |

### TC-04: Autoscaler scales back down after load

| Field | Value |
|---|---|
| Criterion | 1 |
| Type | Positive |
| Preconditions | TC-02 finished |
| Steps (exact commands) | Wait at least 5 minutes after k6 ends, then `kubectl describe hpa flask` and `kubectl get pods -l app=flask -o wide` |
| Expected (written before running) | Replicas return to `minReplicas: 2` once CPU is below target |
| Actual (output or evidence path) | `evidence/hpa-scale-down.txt`: events "New size: 4" then "New size: 2; reason: All metrics below target"; 2 Flask pods left, one on agent-0 and one on agent-1 |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-29 Rebuilt VM: not re-run |
| Notes | The 5-minute scale-down wait is the Kubernetes default |

### TC-05: Under 1% failed requests while one agent node is stopped

| Field | Value |
|---|---|
| Criterion | 2 |
| Type | Positive |
| Preconditions | 2 Flask and 2 nginx pods spread across nodes; no nginx pod on agent-0 (the script checks this) |
| Steps (exact commands) | `bash capstone/networking-cloud/scripts/node-drill.sh 2` (k6 `drill.js` runs about 4.5 minutes; `k3d-team1-agent-0` is stopped for 3.5 minutes, then started) |
| Expected (written before running) | `http_req_failed` under 1% for the whole run |
| Actual (output or evidence path) | Drill 1: `evidence/drill-1-result.md`, 6.41% failed (FAIL). Drill 2, after the nginx retry fix: `evidence/drill-2-result.md`, `drill-2-k6.txt`, `drill-2-times.txt`, 0.57% failed (PASS) |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-29 (drill 1 fail, drill 2 pass) Rebuilt VM: not re-run live (we show the evidence; running a drill on the shared VM affects other teams' CPU) |
| Notes | Drill 1 failure is Rework #1. The drill also showed CoreDNS runs as a single copy (Rework #3) |

### TC-06: PodDisruptionBudgets exist for each scaled tier and behave as documented

| Field | Value |
|---|---|
| Criterion | 3 |
| Type | Positive |
| Preconditions | `manifests/flask-pdb.yaml` and `manifests/nginx-pdb.yaml` applied (`minAvailable: 1` each) |
| Steps (exact commands) | `kubectl get pdb`; during TC-05, `kubectl get pdb` every 15 s (in `drill-2-watch.txt`) |
| Expected (written before running) | Both PDBs exist with 1 allowed disruption at 2 replicas. When a node fails, the PDB does not stop it (involuntary), but allowed disruptions for that tier drop to 0 |
| Actual (output or evidence path) | `evidence/pdb-created.txt`: flask-pdb and nginx-pdb, min available 1, allowed disruptions 1. `evidence/pdb-during-drill.md`: flask-pdb went 1 -> 0 when agent-0 was NotReady and back to 1 after it recovered; nginx-pdb stayed 1 (no nginx pod on agent-0) |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-29 Rebuilt VM: 2026-12-02 (proof of life checks both PDBs exist) |
| Notes | The Flask pod on agent-0 was not evicted, because the node came back before the 5-minute eviction timeout |

### TC-07: Request path resolves through Service names

| Field | Value |
|---|---|
| Criterion | 4 |
| Type | Positive |
| Preconditions | App running; nginx config calls Flask as `flask:5000`; Flask calls `db:5432` |
| Steps (exact commands) | `kubectl get svc nginx flask db`; `kubectl exec deploy/nginx -- nslookup flask.default.svc.cluster.local`; same for `db` |
| Expected (written before running) | Each name resolves to the ClusterIP of its own Service, matching the diagram in `ARCHITECTURE.md` |
| Actual (output or evidence path) | `evidence/request-trace.txt`: `flask.default.svc.cluster.local` -> 10.43.133.158 (the flask Service IP); `db.default.svc.cluster.local` -> 10.43.35.140 (the db Service IP) |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-12-03 Rebuilt VM: 2026-12-03 dry run (fresh clone) |
| Notes | The short name also prints NXDOMAIN lines for the other search domains; that is normal and is why the demo uses the full name (REBUILD-GAPS #4) |

### TC-08: Prometheus can scrape Flask after the new NetworkPolicy

| Field | Value |
|---|---|
| Criterion | 4 |
| Type | Positive (before/after) |
| Preconditions | `default-deny-ingress` in place; Prometheus in namespace `monitoring` |
| Steps (exact commands) | Before: read Prometheus's `up` value for each Flask target (job `kubernetes-service-endpoints`, service `flask`). Apply `manifests/allow-prometheus-to-flask.yaml`. After: read the same targets again |
| Expected (written before running) | Before: Flask targets are 0 (blocked by default deny). After: every Flask target is 1 |
| Actual (output or evidence path) | `evidence/prometheus-flask-baseline.txt`: every Flask target `-> 0`. `evidence/prometheus-flask-after.txt`: all 3 Flask targets `-> 1` |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-21 Rebuilt VM: 2026-12-05 (policy is in the repo and listed by the checkpoint script) |
| Notes | This is our added policy for criterion 4 |

### TC-09: A pod without the allowed labels cannot reach Flask

| Field | Value |
|---|---|
| Criterion | 4 |
| Type | Negative (must be blocked) |
| Preconditions | Policies from TC-08 in place |
| Steps (exact commands) | Start a busybox test pod `team1-policy-test` (64Mi limit) whose labels no policy allows, `kubectl exec` into it and `wget` Flask's Service at `flask.default.svc.cluster.local:5000`, then delete the pod |
| Expected (written before running) | The connection is refused or times out; no data comes back |
| Actual (output or evidence path) | `evidence/networkpolicy-denied-test.txt`: `wget: can't connect to remote host (10.43.133.158): Connection refused`, exit code 1 |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-21 Rebuilt VM: not re-run |
| Notes | The test pod had a 64Mi limit and was deleted afterwards (counted in TC-10) |

### TC-10: Memory limits of additions stay under 768Mi and caps are set

| Field | Value |
|---|---|
| Criterion | 5 |
| Type | Positive |
| Preconditions | All capstone changes applied |
| Steps (exact commands) | `kubectl get hpa flask`; `kubectl get deploy -o custom-columns=...` (requests and limits); `kubectl top pods -A`; `free -h` |
| Expected (written before running) | Worst-case limits of everything added or scaled are under 768Mi; Flask `maxReplicas` is 4 or less; nginx 3 or less; the database is not scaled; every pod we added has memory requests and limits |
| Actual (output or evidence path) | `MEMORY-BUDGET.md` (Anwar): 256Mi (4th Flask pod) + 128Mi (2 nginx at 64Mi) + 64Mi (one debug pod) = 448Mi of 768Mi, 320Mi spare. `evidence/memory-budget.txt`: limits match the manifests (Flask 256Mi, nginx 64Mi), HPA max 4, nginx fixed at 2, db not scaled; measured use 24 to 38Mi per Flask pod and 8Mi for nginx |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-11-29 Rebuilt VM: same manifests, applied by `rebuild.sh`; live re-check planned on the local VM |
| Notes | Real use is far below the limits. The 2026-12-08 live re-check could not run (SSH to the shared VM was refused), so `memory-budget.txt` collects the saved measurements |

### TC-11: 3x demo load passes after the dry-run fixes

| Field | Value |
|---|---|
| Criterion | 1 (demo version) |
| Type | Positive |
| Preconditions | PR #60 merged: `k6/demo-load.js` ramps from 8 to 24 req/s; Flask probes more patient |
| Steps (exact commands) | `k6 run capstone/networking-cloud/k6/demo-load.js` while watching `kubectl get hpa,pods` |
| Expected (written before running) | `http_req_failed` under 1%; no Flask pod restarts |
| Actual (output or evidence path) | First dry run (2026-12-03): 2.96% failed and a Flask pod restarted (REBUILD-GAPS #1 and #2). After the fix, `evidence/demo-load-after-fix.txt`: 0.00% failed of 1,822 requests, HPA reached 3 pods, 0 restarts |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-12-03 (fail) Rebuilt VM: 2026-12-05 (pass) |
| Notes | Rework #2 |

### TC-12: Rebuild proof of life from a fresh clone

| Field | Value |
|---|---|
| Criterion | Rebuild |
| Type | Rebuild |
| Preconditions | Tools installed; no `team1` cluster; fresh `git clone` of main |
| Steps (exact commands) | `git clone https://github.com/TrevnewUMN/inet4031-team-1.git && cd inet4031-team-1`; `bash capstone/networking-cloud/scripts/rebuild.sh`; `bash capstone/networking-cloud/scripts/checkpoint.sh`; `bash capstone/networking-cloud/scripts/proof-of-life.sh` |
| Expected (written before running) | Rebuild ends with `=== Done`; 3 nodes Ready; HPA and both PDBs exist; `/health` returns 200 on port 8091; a 60-second k6 run completes |
| Actual (output or evidence path) | `evidence/proof-of-life-live.txt`: PROOF OF LIFE: PASS (3 nodes Ready, HPA and PDBs exist, `/health` 200, 0.00% failed of 241). Shared VM dry run from a fresh clone on 2026-12-03 passed except the demo load (fixed, TC-11). Local VM rebuild: first try failed with Docker "permission denied" (Rework #4) |
| Status | [x] Pass [ ] Fail [ ] Blocked |
| Run on | Original VM: 2026-12-02 Rebuilt VM: 2026-12-03 (shared VM dry run); Local VM: ________ |
| Notes | Fill in the Local VM date after the full rebuild on Tim's VM |

---

## Success Criteria Verification

| Criterion | Evidence | Test case(s) | Met? |
|---|---|---|---|
| 1. Scales to 2+ replicas under at least 3x baseline load | `evidence/baseline-k6.txt`, `evidence/hpa-over-time.txt`, `evidence/stepped-k6.txt`, `evidence/autoscale-result.md` | TC-01, TC-02, TC-03, TC-04, TC-11 | [x] Yes [ ] No |
| 2. Under 1% failed requests during a 3-minute drill (one agent node stopped) | `evidence/drill-2-k6.txt`, `evidence/drill-2-times.txt`, `evidence/drill-2-result.md` | TC-05 | [x] Yes [ ] No |
| 3. PodDisruptionBudget for each scaled tier and what happened to the pods | `evidence/pdb-created.txt`, `evidence/drill-2-watch.txt`, `evidence/pdb-during-drill.md` | TC-06 | [x] Yes [ ] No |
| 4. Request trace in ARCHITECTURE.md and one tightened or added NetworkPolicy with a before/after test | `ARCHITECTURE.md`, `evidence/request-trace.txt`, `evidence/prometheus-flask-baseline.txt`, `evidence/prometheus-flask-after.txt`, `evidence/networkpolicy-denied-test.txt` | TC-07, TC-08, TC-09 | [x] Yes [ ] No |
| 5. Memory limits of additions under 768Mi, `maxReplicas` capped, arithmetic saved | `MEMORY-BUDGET.md`, `evidence/memory-budget.txt` | TC-03, TC-10 | [x] Yes [ ] No |

---

## Rebuild Verification (Week 13)

| Check | Result |
|---|---|
| Rebuild date and VM (new VirtualBox VM, or Shared VM queue slot) | Shared VM dry run 2026-12-03 (fresh clone; the shared clean VM was not working). Local VM (Tim's RHEL 9.8 VM with the TA's script): ________ |
| Started from commit | `0e175c3` (dry run); `8faac3c` (after PR #60) |
| Proof of life, Shared VM: Three nodes `Ready`; HPA and PodDisruptionBudgets exist; `/health` returns 200 on your Kubernetes port; a 60-second k6 run completes | [x] Pass [ ] Fail |
| Proof of life, Local VM: One node `Ready`; HPA and PodDisruptionBudget exist; `/health` returns 200 on the `web` Service address; a 60-second k6 run completes | Not applicable (we are a Shared VM team; our local VM runs the same 3-node setup) |
| Every app change came back (schema, routes, services, images) | [x] Yes [ ] No |
| Gaps logged in `capstone/networking-cloud/REBUILD-GAPS.md` and fixed by pull request | 5 gaps found, 4 fixed (PR #60); #5 (clean VM) moved to the local VM |
| All test cases above re-run on the rebuilt VM | [ ] Yes [x] No (TC-04, TC-05, TC-09 not re-run: see each case) |

---

## Deliverables Verification

- [x] Implementation committed under `capstone/networking-cloud/` (merged by pull request)
- [x] `capstone/networking-cloud/RUNBOOK.md`: operate, check, and recover
- [x] `capstone/networking-cloud/TOOL-VERSIONS.txt` (and `requirements.txt` for Python packages)
- [ ] `capstone/networking-cloud/ARCHITECTURE.md` with a diagram and a "What we changed and why" section (diagram done; "What we changed and why" section still to add)
- [x] "How to run this" section in the top-level README
- [x] `capstone/networking-cloud/REBUILD-GAPS.md` from the Week 13 rebuild
- [x] This QA report, with every case run and signed
- [ ] Shared VM: `docs/final-sprint-retrospective.md`
- [x] `capstone/networking-cloud/DESIGN-BRIEF.md`, only if a criterion was replaced, with the approval noted (not needed: no criterion replaced)
- [ ] Discussion answers in the Google Doc
- [x] Final presentation and Week 14 rebuild presentation prepared (slides, run of show and speaker notes)
- [x] Track-specific: `evidence/` with saved output for every criterion (HPA over time, k6 summaries, drill times, memory arithmetic)
- [x] Track-specific: Network and service-discovery analysis in `ARCHITECTURE.md`, with one before/after NetworkPolicy test
- [x] Track-specific: Shared VM: OpenTofu for the scaling objects marked **[PREDICT ONLY]** (`infrastructure/flask.tf`, `infrastructure/pdb.tf`); prediction in the Google Doc still to add

---

## Rework Required

| # | Failed case or criterion | What is wrong | Fix and owner | Re-test date | Re-test result |
|---|---|---|---|---|---|
| 1 | TC-05, drill 1 | 6.41% failed: for about 48 s after agent-0 stopped, Kubernetes still sent traffic to the Flask pod on it | nginx gives up on a Flask pod after 1 s and retries another (Mohamud, Tim) | 2026-11-29 | Pass, 0.57% failed (drill 2) |
| 2 | TC-11, first dry run | 2.96% failed and a busy Flask pod was restarted by its liveness probe | Demo load ramps up instead of jumping to 3x; probes more patient (Mohamud, PR #60) | 2026-12-05 | Pass, 0.00% failed, 0 restarts |
| 3 | TC-05 (finding, not a criterion) | CoreDNS runs as one copy; when its node stopped, `/api/incidents` failed about half the time | Run a second CoreDNS copy on another node (fits the budget: 448 + 170 = 618Mi). Not done: outside our app, and a cluster-wide change on the shared VM | Open | Documented exception |
| 4 | TC-12, local VM | `rebuild.sh` failed with Docker "permission denied" on Tim's new VM: his user was not in the `docker` group | `sudo usermod -aG docker $USER`, then log out and back in (Tim) | ________ | ________ |

---

## Sign-Off

**Overall status:** [ ] All criteria met [x] Met with documented exceptions [ ] Rework required

**Exceptions** (criteria not met, and why):

```
All five criteria are met. Documented exceptions:
- Latency at 3x: requests do not fail, but p95 rises to 5.67 s because Flask's CPU is the limit even at 4 pods (TC-02).
- CoreDNS single copy (Rework #3): found in the drill, not fixed (cluster-wide change on a shared VM).
- Not every case was re-run on a rebuilt VM (TC-04, TC-05, TC-09); see each case.
```

| Role | Name | Date |
|---|---|---|
| Test author | Mohamud Abdalla | 2026-12-08 |
| Tester (Local VM: same person) | Mohamud Abdalla | 2026-12-08 |

**Notes:** Technical quality: every result above comes from saved command output in `evidence/`, and both failures we hit (drill 1 and the first demo load) were fixed and re-tested by pull request. Team coordination: Hiwi, who held the QA role, withdrew from the course in early December, so the test cases were written late (see the note at the top). Everything went through pull requests, and the branch rule meant a teammate had to approve before merging. Drills were kept short because about six teams share the VM's CPU.
