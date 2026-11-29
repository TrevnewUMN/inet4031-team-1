# PodDisruptionBudgets (Criterion 3)

## What a PDB is

A PodDisruptionBudget (PDB) is a Kubernetes rule that helps keep a minimum number of pods running during planned maintenance, such as draining a node. It helps prevent too many application pods from being unavailable at the same time.

## What we set

| PDB | Selects | minAvailable | Replicas |
| --- | --- | --- | --- |
| flask-pdb | app: flask | 1 | 2 to 4 (HPA) |
| nginx-pdb | app: nginx | 1 | 2 |

## Why minAvailable 1

We chose minAvailable 1 instead of 2 because Nginx only has 2 replicas. Setting it to 2 would block every node drain because Kubernetes would not be allowed to make either pod unavailable during planned maintenance.

## What a PDB does NOT protect against

A PDB does not protect against sudden crashes or a node unexpectedly stopping, such as using docker stop or k3d node stop. These are involuntary disruptions, so the PDB does not prevent them. This is why we also use at least 2 replicas spread across different nodes.

## Files

- capstone/networking-cloud/manifests/flask-pdb.yaml
- capstone/networking-cloud/manifests/nginx-pdb.yaml
- infrastructure/pdb.tf (PREDICT ONLY)
