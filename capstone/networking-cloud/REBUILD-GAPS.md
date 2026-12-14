# Rebuild Gap Log

Rebuild date: 2026-12-03
VM: Shared VM practice dry run (fresh clone in ~/dryrun against our live cluster; the shared clean VM was not working)
Started from commit: 0e175c3 (main after PR #59)

| # | Step in README | What happened | Root cause | Fix (PR link) |
|---|---|---|---|---|
| 1 | Demo step 8: `k6 run capstone/networking-cloud/k6/demo-load.js` | 2.96% of requests failed (83 of 2,803), threshold is 1%; p95 6.97 s | The test jumped straight to 24 req/s while Flask had 2 copies, and requests passed k6's 10 s timeout before the HPA added copies (it did reach 4) | demo-load.js now climbs from 8 to 24 req/s over 60 s, then holds; default timeout like stepped.js (branch `capstone-dryrun-fixes`) |
| 2 | Demo step 8 (same test) | A Flask pod restarted during the test (RESTARTS 3) | Liveness probe (5 s timeout, 3 misses) failed while the pod was at its 100m CPU limit, so Kubernetes killed a busy pod | Probes more patient: liveness 10 s / 6 misses, readiness 5 s / 3 misses (`flask-ha-patch.yaml`, `manifests/flask-deployment.yaml`, `flask.tf`) (branch `capstone-dryrun-fixes`) |
| 3 | Checking the app after step 8 | `curl: no URL specified!` | A long curl command was cut when pasted into the terminal; the README had no short way to check status | New `scripts/status.sh`: one short command shows nodes, pods, HPA, PDBs and response codes and times (branch `capstone-dryrun-fixes`) |
| 4 | Demo step 9: `kubectl exec deploy/nginx -- nslookup flask` | Printed the right answer (10.43.133.158, same as the flask Service) but also several `NXDOMAIN` lines and `exit code 1` | nslookup also tries the other DNS search domains for the short name, which looks like an error on screen | Use the full name `flask.default.svc.cluster.local` in DEMO.md and the dry-run docs (branch `capstone-dryrun-fixes`) |
| 5 | Clean VM rebuild | Could not run `rebuild.sh` on a clean machine | The shared clean VM was not working (professor) | Moved to a local RHEL 9.8 VM set up with the TA's `install-capstone-tools.sh` (provides Docker, k3d, kubectl, Helm and k6) |
| 6 | Local VM (2026-12-05): `rebuild.sh` step 1, creating the cluster | `permission denied while trying to connect to the Docker daemon socket`; k3d could not create the cluster | The driver's user was not in the `docker` group (`id -nG` showed only the user and `wheel`) | `sudo usermod -aG docker $USER`, then reboot and log back in; added to the README's "Before you start" step |
