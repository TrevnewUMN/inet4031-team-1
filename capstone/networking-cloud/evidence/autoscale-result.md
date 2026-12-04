# Criterion 1: Flask autoscaling under 3x load (2026-11-29)

Test: `k6/stepped.js`, ramping-arrival-rate, 8 req/s (1x) -> 16 req/s (2x) -> 24 req/s (3x), each held 3 minutes, against `/api/incidents`.
Files: `stepped-k6.txt` (k6 output), `hpa-over-time.txt` (HPA status every 15 s).

## What happened

| Time | Step | Flask CPU (target 60%) | Flask pods |
| --- | --- | --- | --- |
| 12:43 to 12:46 | 1x (8 req/s) | 10% to 63% | 3 |
| ~12:47 | 2x (16 req/s) | 69% then 87% | 3 -> **4** |
| 12:47 to 12:53 | 2x then 3x (24 req/s) | 75% to 98% | 4 (maxReplicas) |

- The HPA added a pod as soon as average CPU went over 60%, and reached the cap of 4.
- The test started at 3 pods, not 2: the HPA was created about 3 minutes before the test, so it had not yet scaled down to `minReplicas: 2` (it waits 5 minutes before scaling down).

## k6 results

| Metric | Value |
| --- | --- |
| Requests | 8,955 (14.2 req/s average over the whole run) |
| Failed requests | **0.00%** (threshold `http_req_failed < 0.01` passed) |
| Checks passed | 100% (8,955 of 8,955) |
| Latency | avg 1.78 s, median 1.05 s, p95 5.67 s, max 9.84 s |
| Dropped iterations | 1,004 (k6 could not start these on time because all 60 VUs were waiting on slow responses) |

## What it means

- **Autoscaling works:** Flask grew from 3 to 4 pods on its own, and no request failed.
- **4 pods is not enough for 3x at good speed:** CPU stayed at 75 to 98% with 4 pods, latency rose (p95 5.67 s versus 306 ms at baseline), and about 10% of the planned 3x requests could not be sent on time. The track caps Flask at 4 replicas, so the next lever would be a higher CPU request/limit per pod or making `/api/incidents` cheaper, not more pods.
