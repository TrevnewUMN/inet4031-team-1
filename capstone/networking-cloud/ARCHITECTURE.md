# Architecture: One Request from k6 to the Database

## Business Problem

Our capstone project focuses on improving the scalability, reliability, and network security of a three-tier incident-tracking application deployed in Kubernetes.

The application must handle increased traffic, remain available during infrastructure failures, and maintain secure communication between its components.

## Diagram

The whole system: the shared RHEL VM, the k3d cluster `team1` with its three nodes, the app, and the components we added for this track (marked **new**).

```mermaid
flowchart LR
    subgraph VM["Shared RHEL VM (Docker)"]
        K6["k6 load tests<br/>(new)"]
        subgraph K3D["k3d cluster team1: server-0, agent-0, agent-1"]
            LB["k3d-team1-serverlb<br/>host port 8091"]
            subgraph DEF["namespace default"]
                SN["nginx Service"]
                N["nginx pods x2<br/>(new: 2nd copy, 1 s retry)"]
                SF["flask Service :5000"]
                F["Flask pods 2 to 4<br/>(new: readiness, spread)"]
                HPA["HPA flask 2-4 at 60% CPU<br/>(new)"]
                PDB["PDBs flask + nginx<br/>minAvailable 1 (new)"]
                SD["db Service :5432"]
                DB[("PostgreSQL pod x1")]
            end
            subgraph KS["namespace kube-system"]
                DNS["CoreDNS x1"]
            end
            subgraph MON["namespace monitoring"]
                PROM["Prometheus"]
            end
        end
    end
    K6 -->|localhost:8091| LB
    LB -->|"port 80 (allow-ingress-to-nginx)"| SN --> N
    N -->|"flask:5000 (allow-nginx-to-flask)"| SF --> F
    F -->|"db:5432 (allow-flask-to-postgres)"| SD --> DB
    PROM -->|"/metrics (allow-prometheus-to-flask, new)"| SF
    HPA -.->|scales| F
    PDB -.->|protects| N
    PDB -.->|protects| F
    DNS -.->|resolves flask, db| N
    DNS -.-> F
```

Every hop is blocked by `default-deny-ingress` unless a named NetworkPolicy (shown on the arrow) allows it.

### Request path only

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

## What we changed and why

Each change follows [ADR-001](ADR-001.md). Before the capstone, Flask ran 3 fixed pods, nginx ran 1 pod with no limits, and nothing scaled or spread pods across nodes.

| Change | Why | Criterion |
| --- | --- | --- |
| nginx from 1 to 2 replicas, `RollingUpdate`, readiness probe, memory 32Mi/64Mi, spread across nodes | One nginx pod was a single point of failure in front of everything | 2 |
| nginx gives up on a Flask pod after 1 s and retries another | Drill 1 failed at 6.41%: for about 48 s Kubernetes kept sending traffic to the Flask pod on the stopped node | 2 |
| Flask readiness probe and spread across nodes | A pod that stops answering leaves the Service, and one node never holds every Flask pod | 2 |
| Flask liveness and readiness probes made more patient (Week 13) | Under 3x load a busy pod failed its liveness probe and was restarted | 1 |
| HPA for Flask: min 2, max 4, 60% of the 100m CPU request | Adds Flask capacity on its own when load triples; the cap keeps memory inside the budget | 1, 5 |
| PodDisruptionBudgets (`minAvailable: 1`) for Flask and nginx | Planned maintenance, such as draining a node, can never take the last copy of a tier | 3 |
| `allow-prometheus-to-flask` NetworkPolicy | `default-deny-ingress` blocked monitoring from Flask's metrics; this opens only TCP 5000, only from Prometheus | 4 |
| `rebuild.sh`, `checkpoint.sh`, `status.sh`, `proof-of-life.sh` | Anyone can rebuild and check the whole environment from the repo without sudo, OpenTofu or Ansible | Rebuild |

What we did not change, and why: no Linkerd or Cilium service mesh (a proxy in every pod costs memory, and Cilium means recreating the cluster), no database scaling (ruled out by the track), and no second CoreDNS copy (a cluster-wide change on a shared VM; it is the first item in our risk register).

## Supporting Evidence

- `evidence/request-trace.txt`
- `evidence/network-baseline.txt`
- `evidence/prometheus-flask-baseline.txt`
- `evidence/prometheus-flask-after.txt`
- `evidence/networkpolicy-denied-test.txt`

These files document the observed network configuration, monitoring improvement, and security test.
