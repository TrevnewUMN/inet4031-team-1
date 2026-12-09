# Architecture: One Request from k6 to the Database

## Business Problem

Our capstone project focuses on improving the scalability, reliability, and network security of a three-tier incident-tracking application deployed in Kubernetes.

The application must handle increased traffic, remain available during infrastructure failures, and maintain secure communication between its components.

## Diagram

```mermaid
flowchart LR
    K6[k6 on VM] -->|localhost:8091| LB[k3d-team1-serverlb]
    LB -->|port 80| SN[nginx Service]
    SN --> N1[nginx pod 1]
    SN --> N2[nginx pod 2]
    N1 -->|flask:5000| SF[Flask Service]
    N2 --> SF
    SF --> F1[Flask pod 1]
    SF --> F2[Flask pod 2]
    F1 -->|db:5432| SD[Database Service]
    F2 --> SD
    SD --> DB[(PostgreSQL pod)]
    DNS[CoreDNS] -.->|Service DNS| N1
    DNS -.-> N2
    DNS -.-> F1
    DNS -.-> F2
```

## Hop by Hop

| # | From → To | Service / DNS Name | ClusterIP:Port | NetworkPolicy | Verification |
|---|---|---|---|---|---|
| 1 | k6 → load balancer | localhost:8091 | Host port 8091 | Outside NetworkPolicy scope | `curl http://localhost:8091/health` |
| 2 | Load balancer → nginx | nginx | 10.43.70.132:80 | `allow-ingress-to-nginx` | `kubectl get svc nginx` |
| 3 | nginx → Flask | flask.default.svc.cluster.local | 10.43.133.158:5000 | `allow-nginx-to-flask` | `nslookup flask` from nginx |
| 4 | Flask → PostgreSQL | db.default.svc.cluster.local | 10.43.35.140:5432 | `allow-flask-to-postgres` | `kubectl get svc db`; DNS lookup from nginx |
| 5 | Prometheus → Flask metrics | flask.default.svc.cluster.local | 10.43.133.158:5000 | `allow-prometheus-to-flask` | Before-and-after monitoring evidence |

The cluster also uses `default-deny-ingress`, which blocks incoming connections unless another NetworkPolicy permits them.

## DNS and Endpoint Discovery

The December 3, 2026 request trace confirmed the following:

- nginx has two running replicas.
- Flask has two running replicas.
- PostgreSQL has one running replica.
- CoreDNS has one running replica on `k3d-team1-agent-0`.

Service resolution succeeded:

- `flask.default.svc.cluster.local` → `10.43.133.158`
- `db.default.svc.cluster.local` → `10.43.35.140`

CoreDNS was accessed through `10.43.0.10`.

## NetworkPolicy Improvement: Before and After

**Before:** Prometheus could not connect to Flask's `/metrics` endpoint. All three monitored Flask targets reported `up = 0`, despite Flask working internally.

**Change:** We added `allow-prometheus-to-flask`, which permits ingress on TCP port 5000 only from Prometheus server pods with the required labels in the `monitoring` namespace.

**After:** Prometheus successfully retrieved Flask metrics with HTTP 200, and all three monitored Flask targets reported `up = 1`.

**Denied test:** A temporary BusyBox pod in the monitoring namespace without the required Prometheus labels was unable to connect to Flask. This supports that the policy continued restricting unauthorized traffic.

The Prometheus evidence was collected when Flask had three replicas; the December 3 trace shows two replicas.

## Weak Spots We Found

**CoreDNS availability:** The cluster currently has only one CoreDNS replica. If its node fails, internal DNS resolution could become unavailable. A teammate reported that approximately 50% of `/api/incidents` requests failed during a node-failure drill involving CoreDNS.

**Database availability:** PostgreSQL currently runs as a single pod, making the database another potential point of failure during a node outage.

**Network monitoring:** The original ingress rules did not allow Prometheus to reach Flask. Our new policy restored monitoring without broadly granting access to other pods.

## Supporting Evidence

- `evidence/request-trace.txt`
- `evidence/network-baseline.txt`
- `evidence/prometheus-flask-baseline.txt`
- `evidence/prometheus-flask-after.txt`
- `evidence/networkpolicy-denied-test.txt`

These files document the observed network configuration, monitoring improvement, and security test.
