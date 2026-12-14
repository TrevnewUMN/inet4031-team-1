# Policy 1: Network Access Inside the Cluster

**Owner:** Team 1 (Tim Revnew) · **Applies to:** cluster `team1`, namespaces `default` and `monitoring` · **Reviewed:** 2026-12-13

## Purpose

Only the connections statustracker needs may reach its pods, so a compromised or misconfigured pod cannot reach the database or the API.

## Policy

1. **Deny by default.** Namespace `default` keeps `default-deny-ingress`. No pod accepts traffic unless a named NetworkPolicy allows it.
2. **One policy per allowed path.** Each allowed connection has its own NetworkPolicy with a name that says what it allows:
   - `allow-ingress-to-nginx`: the load balancer to nginx on port 80
   - `allow-nginx-to-flask`: nginx to Flask on TCP 5000
   - `allow-flask-to-postgres`: Flask to PostgreSQL on TCP 5432
   - `allow-prometheus-to-flask`: Prometheus server pods in `monitoring` to Flask on TCP 5000
3. **Narrow selectors.** Policies select pods by label and, where needed, namespace. No policy may allow all pods, all namespaces or all ports.
4. **Service names, not pod addresses.** Components reach each other through Service names (`flask`, `db`), which cluster DNS resolves.
5. **Test both directions.** Every new or changed policy needs a test of the allowed path and of a denied path (a pod without the allowed labels), saved in `evidence/`.

## Responsibilities

- The person adding a policy writes the before/after test and opens a pull request.
- The reviewer checks that the selector, namespace and port are as narrow as possible.

## Verification

`kubectl get netpol` and `kubectl describe netpol`; the request trace in `ARCHITECTURE.md`; `scripts/collect-evidence.sh` sections 5 and 7.

## Exceptions

Temporary test pods (DNS and policy tests) need no policy because they must be denied. Any other exception needs a pull request that states why and for how long.
