# Runbook: Networking & Cloud capstone

How to operate, check, and recover what we built for the track: nginx and Flask that keep serving through a node failure, and a Flask autoscaler for 3x traffic. Why we built it this way is in `ADR-001.md`. The request path is in `ARCHITECTURE.md`. Measured results are in `evidence/`.

All commands run on the shared VM, from the repo root (`~/inet4031-team-1`), as the user who owns the `team1` cluster.

## Safety rules (from the track)

- Only touch our own cluster: containers named `k3d-team1-*`. Never stop `k3d-team1-server-0`, `k3d-team1-serverlb`, or another team's nodes. Restart any node you stop.
- Never run `tofu` on the VM. OpenTofu files marked **[PREDICT ONLY]** are written, not applied. Live changes are made with `kubectl`.
- No `sudo`. Do not touch firewalld or `/etc/docker/daemon.json`.
- Keep load tests to a few minutes; other teams share the CPU.
- Debug pods: 64Mi memory limit or less, and delete them when finished. Under `default-deny-ingress`, a new pod gets no traffic until a NetworkPolicy allows it.
- Work on a branch and merge by pull request. Never push to `main`.

## What is running

| Piece | Setting | Defined in |
| --- | --- | --- |
| Cluster `team1` | `server-0`, `agent-0`, `agent-1`; app on `localhost:8091`; subnet `100.97.1.0/24`; context `k3d-team1` | `scripts/rebuild.sh` |
| nginx | 2 replicas, `RollingUpdate` (maxSurge 1, maxUnavailable 0), readiness probe, 50m CPU / 32Mi request, 64Mi limit, spread across nodes | `manifests/nginx-deployment.yaml` |
| nginx config | Proxies `/health` and `/api/` to Flask. 1 s connect timeout, then retries on a new connection (up to 6 tries, 8 s total) | `manifests/nginx-cm0-configmap.yaml` |
| Flask | Readiness and liveness probes on `/health`, 100m CPU / 128Mi request, 100m / 256Mi limit, spread across nodes, non-root and read-only, no `replicas` line (the HPA owns it) | `manifests/flask-deployment.yaml` (matches live; `infrastructure/flask.tf` is [PREDICT ONLY]) |
| Flask autoscaler | HPA `flask`: min 2, max 4, 60% of the CPU request | `capstone/networking-cloud/manifests/flask-hpa.yaml` |
| PDBs | `flask-pdb` and `nginx-pdb`, `minAvailable: 1` | `capstone/networking-cloud/manifests/*-pdb.yaml` |
| Database | 1 replica, not scaled (track rule) | `manifests/db-*.yaml` |
| NetworkPolicies | `default-deny-ingress` plus one allow per hop | `manifests/default-deny.yaml`, `manifests/allow-*.yaml` |

## 1. Daily health check (2 minutes)

Quick version, one short command (nodes, pods, HPA, PDBs, and response codes and times):

```bash
bash capstone/networking-cloud/scripts/status.sh
```

The full set of checks:

```bash
kubectl config current-context          # must say k3d-team1
kubectl get nodes                       # all 3 Ready
kubectl get pods -o wide | grep -E '^(NAME|db-|flask-|nginx-)'
kubectl get hpa,pdb
kubectl top pods -l 'app in (flask,nginx)'
curl -s -o /dev/null -w "health: %{http_code}\n" http://localhost:8091/health
curl -s -o /dev/null -w "api: %{http_code}\n" http://localhost:8091/api/incidents
```

Healthy means:

- 3 nodes `Ready`.
- At least 2 Flask pods and 2 nginx pods `1/1 Running`, not all on one node.
- HPA `TARGETS` shows a number (for example `cpu: 12%/60%`), not `<unknown>`.
- Both PDBs show `ALLOWED DISRUPTIONS 1`.
- `health: 200` and `api: 200`.

If something is off, go to section 9.

## 2. Apply or re-apply the capstone changes

Use this after a rebuild, or to put things back the way they should be. Each step is safe to run again.

```bash
# nginx: config first, then the Deployment.
# The config is mounted with subPath, so running pods only pick it up after a restart.
kubectl apply -f manifests/nginx-cm0-configmap.yaml
kubectl apply -f manifests/nginx-deployment.yaml
kubectl rollout restart deployment/nginx
kubectl rollout status deployment/nginx --timeout=120s

# Flask on the EXISTING cluster: patch it. Do not `kubectl apply` manifests/flask-deployment.yaml
# here: the file has no replicas line (the HPA owns the count), so applying it to this cluster
# briefly drops Flask to 1 pod (see evidence/flask-manifest-vs-live.txt). On a new cluster,
# rebuild.sh applies that file and the HPA brings Flask to 2.
kubectl patch deployment flask --patch-file capstone/networking-cloud/manifests/flask-ha-patch.yaml
kubectl rollout status deployment/flask --timeout=180s

# Autoscaler and PDBs
kubectl apply -f capstone/networking-cloud/manifests/flask-hpa.yaml
kubectl apply -f capstone/networking-cloud/manifests/flask-pdb.yaml -f capstone/networking-cloud/manifests/nginx-pdb.yaml
```

Then run the health check in section 1.

### Changing the nginx config safely

Test a new config inside a running nginx pod before you apply it. If the test fails, nothing changes:

```bash
F=manifests/nginx-cm0-configmap.yaml
kubectl create -f $F --dry-run=client -o jsonpath='{.data.nginx\.conf}' \
  | kubectl exec -i deploy/nginx -- sh -c 'cat > /tmp/default.conf; printf "events {}\nhttp { include /tmp/default.conf; }\n" > /tmp/t.conf; nginx -t -c /tmp/t.conf'
```

Only if it prints `test is successful`, apply it and restart nginx (section 2).

## 3. Load tests

| Test | Command | Time | What it shows |
| --- | --- | --- | --- |
| Baseline | `k6 run capstone/networking-cloud/k6/baseline.js` | 2 min | Normal speed (we measured 8.41 req/s, p95 306 ms) |
| Stepped 1x/2x/3x (graded) | see below | 11 min | HPA scales Flask up, then back down |
| Demo load | `k6 run capstone/networking-cloud/k6/demo-load.js` | 2.5 min | Climbs from 1x to 3x over 1 minute, then holds 3x, for the presentation |

Stepped test, recording the HPA every 15 seconds:

```bash
E=capstone/networking-cloud/evidence
( while true; do echo "$(date +%T)  $(kubectl get hpa flask --no-headers)"; sleep 15; done ) > $E/hpa-over-time.txt 2>&1 &
W=$!
k6 run capstone/networking-cloud/k6/stepped.js | tee $E/stepped-k6.txt
kill $W
```

Before a load test, wait until the HPA is back at 2 replicas (about 5 minutes after the last test), so the scale-up starts from the floor.

## 4. Node drill

### Before a drill

1. **Check where the database is.** Stop the agent that does **not** run `db` (it has been on `agent-1`, so we stop `agent-0`).
2. **Check nginx.** The nginx retry protects the nginx-to-Flask hop only. If an nginx pod is on the node you will stop, move it:
   ```bash
   kubectl get pods -l app=nginx -o wide
   kubectl cordon k3d-team1-agent-0
   kubectl delete pod -l app=nginx --field-selector spec.nodeName=k3d-team1-agent-0
   sleep 3; kubectl rollout status deployment/nginx --timeout=120s
   kubectl uncordon k3d-team1-agent-0
   ```
   The drill script also checks both of these and stops if either is wrong.
3. All 3 nodes are `Ready` and the app answers 200.

### Run it

```bash
# Graded drill: 60 s of traffic, agent-0 down 210 s, 7 min of k6 in total
bash capstone/networking-cloud/scripts/node-drill.sh 3

# Short demo version: down 150 s, 3.5 min of k6 in total
PRE=20 DOWN=150 DRILL_DURATION=3m30s bash capstone/networking-cloud/scripts/node-drill.sh demo
```

The number or name after the script labels the evidence files: `evidence/drill-<run>-{before,times,watch,k6}.txt`. **Do not press Ctrl+C**: the node would stay stopped. If that happens, see section 9.

### Reading the result

- Pass: `http_req_failed{scenario:health}` shows a check mark and a rate under 1%.
- `/api/incidents` is measured separately. It fails about half the time while the node is down because CoreDNS has one replica (see "Known limits").
- What happened to the pods and PDBs during drill #2 is written up in `evidence/pdb-during-drill.md`.

## 5. Rebuild on a clean VM

Follow the top-level README, "How to run this": sign in with `gh auth login`, clone, then:

```bash
bash capstone/networking-cloud/scripts/rebuild.sh        # about 5 minutes
bash capstone/networking-cloud/scripts/proof-of-life.sh  # should end with PROOF OF LIFE: PASS
```

`rebuild.sh` stops if a `team1` cluster already exists, so it never touches the live cluster. Log every problem in `REBUILD-GAPS.md`, fix it by pull request, and update the README.

## 6. Changing the Flask image

```bash
docker build --network host -t team1-flask:latest week-2/app
k3d image import team1-flask:latest -c team1
kubectl rollout restart deployment/flask
kubectl rollout status deployment/flask --timeout=180s
```

Because of `umask 077`, edited files become mode 600. The Dockerfile copies the app with `COPY --chmod=644`, so keep that if you add files.

## 7. Prometheus

```bash
# Run in its own terminal, in the foreground. Stop with Ctrl+C.
kubectl port-forward -n monitoring svc/prometheus-server 9091:80
# Clean up a stuck one:
pkill -u $USER -f "kubectl port-forward"
```

Installed by `rebuild.sh` with chart `prometheus-community/prometheus` 29.35.0 and `week-5/prometheus-values.yaml`. Its history starts empty on a new cluster.

## 8. Settings that live outside git

| Item | Where it is | Notes |
| --- | --- | --- |
| Branch protection on `main` | GitHub repo settings | 1 approving review required, branch must be up to date, `build-and-push` required. You cannot approve your own PR. |
| Lab passwords | Kubernetes Secrets `db-credentials` and `flask-credentials` on the lab cluster | Not in git. `manifests/*-secret.yaml` hold placeholders for a fresh rebuild. Never apply them to the existing cluster. |
| kubeconfig | `~/.kube/config` of the user who created the cluster | k3d writes it; commands expect context `k3d-team1`. |

## 9. Recovery

| Problem | What you see | Fix |
| --- | --- | --- |
| A node is stopped (drill interrupted, or it crashed) | `kubectl get nodes` shows `NotReady`; `k3d node list` shows it `exited` | `k3d node start k3d-team1-agent-0` (use the right node name). Wait about 30 s, then `kubectl get nodes`. |
| The whole cluster is stopped | `kubectl` cannot connect; `k3d cluster list` shows `0/1` servers | `k3d cluster start team1`, then section 1. This happened once in November: the server node had been stopped for about 36 hours. |
| Site down after an nginx change | `curl` returns 502/504 or nothing | `kubectl rollout undo deployment/nginx`. Then put the last good config back: `git checkout <last-good-commit> -- manifests/nginx-cm0-configmap.yaml`, apply it, and restart nginx. |
| Flask pods piled on one node | `kubectl get pods -l app=flask -o wide` shows 2 or more on one node and none on another | `kubectl delete pod <one of the extra pods>`. The replacement goes to the emptier node. The spread rule is `ScheduleAnyway`, so this can happen after a rollout. |
| HPA shows `<unknown>` | `kubectl get hpa` TARGETS is `<unknown>/60%` | Check `kubectl get deploy metrics-server -n kube-system`. It runs on one node, so after a node stop it can take a minute to come back. |
| HPA stuck at 4 after a test | REPLICAS stays at 4 | Normal for 5 minutes after load stops (scale-down wait). Check again after that. |
| PDB `ALLOWED DISRUPTIONS 0` | A drain waits or refuses | A pod of that app is not ready. Wait for it, or check `kubectl describe pod`. Do not delete the PDB to force a drain. |
| `/api/incidents` fails, `/health` works | API 500/502 while health is 200 | Probably DNS: `kubectl get pods -n kube-system -l k8s-app=kube-dns -o wide`. If its node is down, start the node. |
| Undo the whole capstone | (rollback) | `kubectl delete -f capstone/networking-cloud/manifests/flask-hpa.yaml -f capstone/networking-cloud/manifests/flask-pdb.yaml -f capstone/networking-cloud/manifests/nginx-pdb.yaml`, then `kubectl rollout undo deployment/flask` and `kubectl rollout undo deployment/nginx`. |

## Known limits

- **CoreDNS has one replica.** When its node stops, every request that needs a DNS lookup fails. `/api/incidents` failed about 50% in both drills, because Flask looks up `db` for each new database connection. A second replica on another node would fix it (about 170Mi more memory limit). k3s re-applies its own CoreDNS manifest when the server restarts, so a scaled-up CoreDNS may need to be scaled again after a restart.
- **An nginx pod on the stopped node is not covered.** The k3d load balancer in front of nginx has no retry we control, which is why we move nginx before a drill. A possible fix to test is `externalTrafficPolicy: Local` on the nginx Service.
- **3x load at the 4-pod cap is slow.** No requests failed, but p95 rose to 5.67 s and CPU stayed at 75 to 98% with 4 Flask pods (`evidence/autoscale-result.md`). Each Flask pod's CPU limit is 100m, the same as its request, so at 3x every pod was at its ceiling. `flask.tf` had said 500m; the live value was 100m all along (`evidence/flask-manifest-vs-live.txt`). Raising the limit is the next lever, not more pods (the track caps Flask at 4).
- **Node failure detection takes about 50 seconds.** agent-0 showed `NotReady` 48 s after it stopped (`evidence/pdb-during-drill.md`). The nginx retry covers this gap for `/health`.
- **Health checks on a busy Flask pod.** In the Dec 3 dry run, a Flask pod at its 100m CPU limit was restarted by its liveness probe in the middle of the 3x test. The probes now allow 10 s per check and 6 misses (liveness) or 5 s and 3 misses (readiness) before acting.
