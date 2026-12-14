# Evidence index

Where to find the proof for each item in the capstone guide's EVIDENCE-CHECKLIST (Networking and Cloud). All files are real command output saved with `tee`, plus short write-ups (`*.md`) that explain them.

| Checklist item | Checklist file name | Our file(s) |
| --- | --- | --- |
| Baseline | `baseline.txt` | `baseline-k6.txt` (8.41 req/s, p95 306 ms, 0% failed), `baseline-state.txt` |
| 1. Scales to 2+ replicas under 3x load | `hpa-over-time.txt`, `k6-load.txt` | `hpa-over-time.txt`, `stepped-k6.txt`, `hpa-scale-down.txt`, write-up `autoscale-result.md` |
| 2. Under 1% failures in a 3-minute drill | `drill-k6.txt`, `drill-times.txt` | Passing drill: `drill-2-k6.txt`, `drill-2-times.txt`, write-up `drill-2-result.md`. First (failed) drill: `drill-1-*.txt`, `drill-1-result.md` |
| 3. PDB per scaled tier and what happens on node loss | `pdb.txt`, `drill-pods.txt` | `pdb-created.txt`, `drill-2-watch.txt` (nodes, pods and PDBs every 15 s), write-up `pdb-during-drill.md` |
| 4. Request trace and tightened policy | `ARCHITECTURE.md`, `netpol-before-after.txt` | `../ARCHITECTURE.md`, `request-trace.txt`, `prometheus-flask-baseline.txt`, `prometheus-flask-after.txt`, `networkpolicy-denied-test.txt` |
| 5. Memory budget | `memory-budget.txt` | `memory-budget.txt` (limits, caps and measured use), arithmetic in `../MEMORY-BUDGET.md` |
| Environment Checkpoint | | `environment-checkpoint.txt`, script `../scripts/checkpoint.sh` |
| Rebuild proof of life | | `proof-of-life-live.txt` (live cluster, PASS) |
| QA test cases and results | | `../../../docs/qa-report-final.md` |
| RBAC test, NetworkPolicy allowed/denied test, secret scan | | Run `bash capstone/networking-cloud/scripts/collect-evidence.sh` from the repo root: it saves `collected-<date>-<time>/` with `06-rbac.txt`, `07-networkpolicy-test.txt` and (where gitleaks is installed) `gitleaks-report.json`. Earlier NetworkPolicy test output: `networkpolicy-denied-test.txt` |

Other supporting files: `nginx-ha.txt`, `flask-ha.txt`, `hpa-created.txt`, `flask-manifest-vs-live.txt` (live Flask matches `manifests/flask-deployment.yaml`; found the CPU limit drift), `drill-*-before.txt`.
