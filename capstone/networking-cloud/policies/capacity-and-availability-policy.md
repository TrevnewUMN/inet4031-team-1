# Policy 3: Capacity, Availability and Memory Budget

**Owner:** Team 1 (Anwar for the budget, Mohamud for scaling) · **Applies to:** every workload in namespace `default` of cluster `team1` · **Reviewed:** 2026-12-13

## Purpose

statustracker keeps serving through a node failure and a 3x traffic increase without going over the memory the shared VM can give us.

## Policy

1. **No single copy of a stateless tier.** nginx and Flask always run at least 2 pods, spread across nodes (`topologySpreadConstraints`, `maxSkew: 1`).
2. **Disruption budgets.** Every scaled tier has a PodDisruptionBudget with `minAvailable: 1`, so planned maintenance can never remove its last pod.
3. **Health checks on every tier we change.** Each pod has a readiness probe so it leaves the Service when it stops answering. Liveness probes must be patient enough not to restart a pod that is only busy.
4. **Autoscaling with a hard cap.** Flask scales with an HPA from 2 to 4 pods at 60% of its CPU request. `maxReplicas` may not go above the track's cap (Flask 4, nginx 3).
5. **Every pod has memory requests and limits.** This includes temporary test pods (64Mi limit).
6. **Memory budget.** The sum of the memory limits of everything added or scaled beyond the starting setup must stay under 768Mi, counted at `maxReplicas`. Today's worst case is 448Mi (`MEMORY-BUDGET.md`). Any change that adds memory updates that file in the same pull request.
7. **The database is not scaled.** PostgreSQL stays a single pod until Harborlight decides on data-loss and downtime targets (risk R2).
8. **Prove it with measurements.** Scaling and failover claims need saved k6 output and cluster output in `evidence/`.

## Responsibilities

- Whoever changes a replica count, limit or probe updates `MEMORY-BUDGET.md` and re-runs the relevant k6 test.
- The reviewer checks the new worst-case total against 768Mi.

## Verification

`kubectl get hpa,pdb`; `kubectl top pods -A`; `scripts/collect-evidence.sh` sections 3 and 4; `evidence/autoscale-result.md`; `evidence/drill-2-result.md`.

## Exceptions

A short debug pod may run during a test if it has a 64Mi limit and is deleted afterwards.
