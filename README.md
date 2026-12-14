# inet4031-team-1


| Name | Email |
|---|---|
| Tim Revnew |revne003@umn.edu |TrevnewUMN |
| Aisha |abdul785@umn.edu |
| Mohamud |abdal110@umn.edu |
| Jama | aden0100@umn.edu|
| Anwar | ahme1221@umn.edu| 


Port: 8081

Project Board: https://github.com/users/TrevnewUMN/projects/2

Google Doc Link: https://docs.google.com/document/d/1jXFGI4mOJ7J8z_GTm8XBg73XenUyOn21bZ06uHsus9M/edit?usp=sharing

## How to run this (Networking & Cloud capstone)

This brings the app and our capstone work (2 nginx and 2-4 Flask pods spread across nodes, the Flask autoscaler, PodDisruptionBudgets, the nginx retry) up from this repo on a **clean shared VM**. It needs no sudo. **Ansible (`ansible/`) and OpenTofu (`infrastructure/`, marked [PREDICT ONLY]) are reference only: do not run them.** Nothing below depends on them.

**1. Sign in and clone** (on a new VM, if the repo is private):

```bash
gh auth login                      # one teammate signs in; run `gh auth logout` at the end
git clone https://github.com/TrevnewUMN/inet4031-team-1.git
cd inet4031-team-1
```

**2. Check the tools** (pre-installed by the TA; if one is missing, tell the TA, do not install it):

```bash
docker ps --filter name=k3d- ; k3d version ; kubectl version --client ; helm version --short ; k6 version
```

**3. Rebuild** (about 5 minutes): creates cluster `team1` (1 server, 2 agents, port 8091, subnet `100.97.1.0/24`), builds and imports the Flask image, applies `manifests/`, adds the HPA and PDBs, and installs Prometheus with the Week 5 values. It stops if a `team1` cluster already exists.

```bash
bash capstone/networking-cloud/scripts/rebuild.sh
```

**4. Proof of life** (about 1.5 minutes): 3 nodes Ready, HPA and PDBs exist, `/health` returns 200 on port 8091, and a 60-second k6 run completes. It should end with `PROOF OF LIFE: PASS`.

```bash
bash capstone/networking-cloud/scripts/proof-of-life.sh
```

**Good to know**

- Commands expect the kube context `k3d-team1` (`kubectl config current-context`).
- App: `curl http://localhost:8091/health`. Prometheus: `kubectl port-forward -n monitoring svc/prometheus-server 9091:80` in its own terminal, in the foreground.
- `manifests/db-secret.yaml` and `manifests/flask-secret.yaml` hold placeholder lab passwords so a fresh rebuild works. The real passwords on our lab cluster are not in git. Never apply those two files to the existing cluster.
- To operate, test, and recover the system (load tests, node drill, rollback), see `capstone/networking-cloud/RUNBOOK.md`.

## Capstone documentation (Track 5: Networking and Cloud Infrastructure)

Everything for the capstone is in [`capstone/networking-cloud/`](capstone/networking-cloud/README.md): a week-by-week challenge log (Weeks 10 to 14), the ADR, architecture diagram and network analysis, RUNBOOK, tool versions, memory budget, rebuild gap log, control matrix, risk register, three policies, and the evidence for every success criterion. The QA report and the final retrospective are in [`docs/qa-report-final.md`](docs/qa-report-final.md) and [`docs/final-sprint-retrospective.md`](docs/final-sprint-retrospective.md).

## Presentation day: every command, step by step

This is the full live demo in the professor's order, written so the person driving (Tim) can copy each block, paste it, and press Enter. Each step says what you should see before moving on. Run everything as your normal user, not root.

### Before you start (once, before class)

**A. Check the VM has the tools.** On a local VM, the TA's `install-capstone-tools.sh` sits in your home folder:

```bash
cd ~
./install-capstone-tools.sh --check
docker ps
```

You should see: every tool with a version, and `docker ps` printing a header line with no "permission denied".
If `docker ps` says **permission denied**, add yourself to the docker group, then reboot and log back in:

```bash
sudo usermod -aG docker $USER
sudo reboot
```

**B. Build it once** (about 5 minutes):

```bash
cd ~
git clone https://github.com/TrevnewUMN/inet4031-team-1.git
cd ~/inet4031-team-1
bash capstone/networking-cloud/scripts/rebuild.sh
```

You should see: it ends with `=== Done`. If git says the folder already exists, run `cd ~/inet4031-team-1 && git pull` instead. If `rebuild.sh` says `team1` already exists, it is already built; go to step 1.

### 1. Environment Checkpoint (terminal 1)

```bash
cd ~/inet4031-team-1
bash capstone/networking-cloud/scripts/checkpoint.sh
```

You should see: `team1` in the cluster list, 3 nodes `Ready`, db 1/1, flask 2/2, nginx 2/2, 5 network policies, Prometheus pods `Running`, and `health: 200`.

### 2. Show the solution is complete and functional

**2a. Proof of life** (terminal 1, about 1.5 minutes):

```bash
bash capstone/networking-cloud/scripts/proof-of-life.sh
```

You should see: `PROOF OF LIFE: PASS`.

**2b. Dashboard** (open a **second terminal** on the VM and leave this running):

```bash
cd ~/inet4031-team-1
watch -n 2 'kubectl get nodes; echo; kubectl get pods -l "app in (flask,nginx)" -o wide; echo; kubectl get hpa,pdb'
```

**2c. 3x load test** (back in terminal 1, about 2.5 minutes):

```bash
k6 run capstone/networking-cloud/k6/demo-load.js
```

You should see: Flask `REPLICAS` climb from 2 on the dashboard, and `http_req_failed` close to 0.00% at the end.

**2d. Network trace** (terminal 1):

```bash
kubectl get svc nginx flask db
kubectl exec deploy/nginx -- nslookup flask.default.svc.cluster.local
kubectl get netpol
```

You should see: the address from `nslookup` matches the flask `CLUSTER-IP`, and 5 network policies.

### 3. Delete the environment

First press **Ctrl+C in terminal 2** to stop the dashboard. Then in terminal 1:

```bash
cd ~
k3d cluster delete team1
rm -rf ~/inet4031-team-1
k3d cluster list
```

You should see: `team1` is gone from the list.

### 4. Rebuild the environment from GitHub (about 5 minutes)

```bash
cd ~
git clone https://github.com/TrevnewUMN/inet4031-team-1.git
cd ~/inet4031-team-1
bash capstone/networking-cloud/scripts/rebuild.sh
```

You should see: one line per step starting with `===` and the time, ending with `=== Done`.

### 5. Re-run the Environment Checkpoint

```bash
bash capstone/networking-cloud/scripts/checkpoint.sh
```

You should see: the same results as step 1. If `kubectl top` says metrics are not available yet, wait about a minute and run it again. That is normal on a brand-new cluster.

### 6. Show the solution is complete and functional again

```bash
bash capstone/networking-cloud/scripts/proof-of-life.sh
bash capstone/networking-cloud/scripts/status.sh
```

You should see: `PROOF OF LIFE: PASS`, then `/health -> 200` and `/api/incidents -> 200`.

### 7. Delete the environment for the next team

```bash
cd ~
k3d cluster delete team1
rm -rf ~/inet4031-team-1
```

### If something goes wrong

- **Never press Ctrl+C while a script is running in terminal 1.** Ctrl+C is only for stopping the dashboard in terminal 2.
- A pasted command looks cut off or stuck at `>`: press Ctrl+C once to clear the line, then paste one line at a time.
- Say what happened out loud, keep going with the next step, and log it afterwards in `capstone/networking-cloud/REBUILD-GAPS.md`.

### Recap: what we did

**Where we started.** Harborlight expected about 3x more traffic. Each tier (nginx, Flask, the database) ran a single copy, with no autoscaling and nothing to keep the app up if a server stopped, on one shared server with a 768 Mi memory budget and no new paid services.

**What we built.**

- Flask autoscales from 2 to 4 pods at 60% CPU (the track's cap is 4).
- nginx runs 2 pods and retries another Flask pod after 1 second if one stops answering.
- PodDisruptionBudgets for Flask and nginx, pods spread across the 3 nodes, and more patient health checks.
- Every connection is blocked by default and opened by one named NetworkPolicy; we added `allow-prometheus-to-flask` so monitoring can read Flask's metrics.
- Worst-case memory of everything we added: 448 Mi of the 768 Mi budget.
- One script (`rebuild.sh`) rebuilds the whole environment from this repo in about 5 minutes.

**What we proved** (saved output in `capstone/networking-cloud/evidence/`):

| Track criterion | Result |
| --- | --- |
| 1. Scale out under 3x load | Flask went to 4 pods; 0.00% failed requests |
| 2. Under 1% failures with a node stopped | 0.57% (first drill was 6.41%; fixed with the nginx retry) |
| 3. Disruption budget per scaled tier | flask-pdb and nginx-pdb, and what they did during the drill |
| 4. Request trace and one tighter policy | Prometheus blocked before, allowed after; an unlisted pod is still refused |
| 5. Memory under 768 Mi | 448 Mi worst case; Flask pods really use about 25 to 38 Mi |

**What the live demo shows.** The environment is healthy and working, then it is deleted completely, rebuilt from GitHub alone, and is healthy and working again.

**Known limits.** At 3x traffic nothing fails, but the slowest requests take a few seconds because Flask's CPU is the limit even at 4 pods. Cluster DNS (CoreDNS) runs as one copy. The database is not scaled (a track rule).

**More detail:** `capstone/networking-cloud/ARCHITECTURE.md`, `ADR-001.md`, `MEMORY-BUDGET.md`, `evidence/README.md`, and `docs/qa-report-final.md`.

## Project Overview

This repository contains Team 1's work for INET 4031. Our project uses a three-tier application with Nginx as the frontend, Flask as the backend, and PostgreSQL as the database.

Throughout the labs, we worked with Docker Compose, Kubernetes (k3d), Ansible, and OpenTofu to deploy and manage the application.

## Application Architecture

The application has three main components:

- **Frontend:** Nginx serves the application and forwards API requests to Flask.
- **Backend:** Flask processes application requests and communicates with the database.
- **Database:** PostgreSQL stores application data.

The goal of this project is to automate deployment, keep the application running, and make it easier to rebuild the environment when needed.


## Week 2 - Docker Compose

During Week 2, our team worked on deploying a three-tier application using Docker Compose.

- Set up the Nginx frontend, Flask backend, and PostgreSQL database.
- Used Docker Compose to run the application services together.
- Added health checks to help monitor the containers.
- Used a persistent volume for database storage.
- Worked with Ansible to automate the deployment process.

The Week 2 application files are located in the `week-2/` folder.

## Week 3 - Kubernetes and k3d

During Week 3, our team worked on moving the application from Docker Compose to Kubernetes using k3d.

- Created a Kubernetes cluster using k3d.
- Worked on deploying the Nginx, Flask, and PostgreSQL components.
- Used Kubernetes services to connect the application components.
- Worked with health checks, replicas, and persistent database storage.
- Started organizing Kubernetes configuration files in the `manifests/` folder.

Some Week 3 setup files and automation still need to be checked and completed.

## Week 4 - OpenTofu

During Week 4, our team worked on using OpenTofu to manage part of our Kubernetes deployment.

- Added OpenTofu configuration files in the `infrastructure/` folder.
- Configured the Kubernetes provider and local state backend.
- Updated the Flask configuration to use three replicas.
- Added an Ansible role for installing OpenTofu.
- Added a Week 4 validation script and QA report.

The OpenTofu changes were merged into the main branch through pull request #32. The remaining checker failures and full rebuild still need to be verified.


## Ansible Automation

The `ansible/` folder holds our automation playbooks and roles. As the Week 1 Wiki instructs, they are written and committed for reference and for rebuilding on an empty VM, but they are **not run on the shared lab VM**. Bringing the app up does not depend on them.

`ansible/site.yml` grows one play per week (Weeks 1 to 4), run with `ansible/inventory` (localhost):

| Week | Play (role) | What it does |
| --- | --- | --- |
| 1 | Baseline environment setup | Installs baseline packages (curl, git, vim, Python), EPEL, ansible-core and Docker CE; starts Docker and adds the user to the `docker` group |
| 2 | Deploy application stack (`app-stack`) | Brings up the Docker Compose stack. Commented out in Week 3 because the app now runs on Kubernetes |
| 3 | Set up k3d cluster (`k3d-setup`) | Installs k3d if missing and creates the `team1` cluster (2 agents, port 8091, subnet 100.97.1.0/24) |
| 4 | Initialize OpenTofu (`opentofu-setup`) | Confirms OpenTofu is installed and runs `tofu init` in `infrastructure/` |

Other playbooks, separate from `site.yml`:

- `ansible/lab5-node-exporter.yml` (inventory `ansible/inventory-lab5`, role `node-exporter`): Lab 5 Canvas Task 1, turns on node-exporter for every node of the `team1` cluster and checks `/metrics` on port 9100. It uses Helm and kubectl as the logged-in user, and is the one playbook we ran on the lab VM.
- `ansible/firewall-hardening.yml` (role `firewall-hardening`): Lab 7 Canvas Task 1, a ufw default-deny policy for web, app and db hosts. Reference only: the shared lab VM has no separate web, app or db hosts.

## Environment Recovery

One goal of this project is to make it possible to rebuild the application using the files stored in GitHub.

The main project folders are:

- `week-2/` - Docker Compose application files.
- `manifests/` - Kubernetes configuration files.
- `infrastructure/` - OpenTofu configuration files.
- `ansible/` - Automation playbooks and roles.
- `scripts/` - Validation and checking scripts.
- `docs/` - QA reports and project documentation.

### Recovery Plan

1. Clone the team GitHub repository.
2. Install the required tools, including Docker, Ansible, kubectl, k3d, and OpenTofu.
3. Review the Ansible playbooks and configuration files.
4. Recreate the Kubernetes cluster using the completed k3d setup process.
5. Deploy the application using the appropriate Kubernetes and OpenTofu configurations.
6. Run the validation scripts and check the application health.

This was our original plan. The tested rebuild is now `bash capstone/networking-cloud/scripts/rebuild.sh` (see "How to run this" above); every gap found while testing it is in `capstone/networking-cloud/REBUILD-GAPS.md`.

## Known Issues and Remaining Work

The earlier issues in this section (low disk space, a missing Flask image, unchecked Week 3 automation, an untested rebuild) were fixed during Weeks 5 to 13; `capstone/networking-cloud/scripts/rebuild.sh` now rebuilds everything from this repo. What is still open, from `capstone/networking-cloud/RISK-REGISTER.md`:

- CoreDNS runs one copy, so losing its node breaks name lookups inside the cluster (risk R1).
- PostgreSQL is a single pod; the track does not allow scaling it (risk R2).
- At 3x traffic nothing fails, but responses slow down because Flask's CPU is the limit even at 4 pods (risk R3).
- The repository has not been secret-scanned yet; `capstone/networking-cloud/scripts/collect-evidence.sh` runs gitleaks where it is installed (risk R9).
