# What happened to our pods and PDBs while agent-0 was down (drill #2)

Source: `drill-2-watch.txt` (one sample approximately every 15 seconds). agent-0 stopped at 13:25:21 and started at 13:28:52.

## Timeline

| Time | agent-0 status | Flask pods (node, READY) | flask-pdb ALLOWED DISRUPTIONS | nginx-pdb ALLOWED DISRUPTIONS |
| --- | --- | --- | --- | --- |
| 13:25:07 | Ready | agent-0: 1/1, agent-1: 1/1 | 1 | 1 |
| 13:25:23 | Ready | agent-0: 1/1, agent-1: 1/1 | 1 | 1 |
| 13:26:09 | NotReady | agent-0: 1/1, agent-1: 1/1 | 0 | 1 |
| 13:27:11 | NotReady | agent-0: 1/1, agent-1: 1/1 | 0 | 1 |
| 13:29:00 | Ready | agent-0: 0/1, agent-1: 1/1 | 0 | 1 |
| 13:31:19 | Ready | agent-0: 1/1, agent-1: 1/1 | 1 | 1 |

## What we observed

- Agent-0 was first reported as NotReady at 13:26:09, which was 48 seconds after it was stopped. Kubernetes did not immediately detect that the node was unavailable.
- The Flask pod on agent-0 never disappeared or moved to another node during the drill. The node was only down for 3 minutes and 31 seconds, which was shorter than the default five-minute eviction toleration. Although the pod displayed 1/1 during the outage, this was stale status information and did not mean the pod was reachable.
- After agent-0 restarted, its Flask pod showed 0/1 at 13:29:00. It restarted on the same node and returned to 1/1 by 13:29:16.
- The flask-pdb ALLOWED DISRUPTIONS changed from 1 to 0 when agent-0 became NotReady. This meant Kubernetes could not allow another voluntary Flask pod eviction without violating the disruption budget. It returned to 1 at 13:29:16 after the second Flask pod became ready again.
- The nginx-pdb ALLOWED DISRUPTIONS stayed at 1 throughout the drill because both nginx pods were running on unaffected nodes.
- The PDB did not prevent the node failure because stopping a node is an involuntary disruption. PDBs protect against voluntary disruptions, such as draining a node during planned maintenance.

## Conclusion

Our application remained largely available during the drill because we had multiple replicas on different nodes, readiness probes, and the nginx retry configuration. These features helped keep the health request failure rate at 0.57%, below the required 1% threshold. The PDB protects our application during planned maintenance, but it does not prevent unexpected node failures.
