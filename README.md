# CrowdStrike Falcon SHRA – Kubernetes Lab Deployment

This repository documents a **complete, reproducible lab implementation** of **CrowdStrike Falcon Self-Hosted Registry Assessment (SHRA)** on Kubernetes, including **optional ingestion into CrowdStrike NGSIEM (LogScale)**.

This setup is based on real-world troubleshooting and operational lessons learned, with an emphasis on **secure-by-design defaults**, clarity, and operator friendliness.

---

## 🧠 What This Lab Demonstrates

* Secure deployment of **Falcon Self-Hosted Registry Assessment (SHRA)**
* Proper authentication to **CrowdStrike private registry**
* Use of **local-path StorageClass** for lightweight lab environments
* Clean separation of install phases (auth, deploy, integrate)
* Successful registry assessment using **Docker Hub**
* Optional **NGSIEM (LogScale)** ingestion via LogScale Collector

This repository intentionally avoids fragile shortcuts (insecure registries, IP-based TLS hacks) and reflects how **security tooling actually behaves in Kubernetes**.

---

## 🏗️ Architecture Overview

```
+---------------------+
|  Docker Hub Registry |
+----------+----------+
           |
           v
+----------------------+        +-------------------+
| SHRA Executor Pod    | -----> | CrowdStrike Falcon|
| (static image scan)  |        | (Image Assessment)|
+----------+-----------+        +-------------------+
           |
           v
+----------------------+
| LogScale Collector   | -----> CrowdStrike NGSIEM
+----------------------+
```

Key points:

* SHRA performs **static image analysis** (no container execution)
* Image layers are unpacked locally in PVC-backed storage
* Only **assessment results** are sent to Falcon
* NGSIEM ingestion is optional but supported

---

## 📋 Prerequisites

### System Requirements

* Kubernetes cluster (x86_64)
* `containerd` or Docker runtime
* Internet access

### Required Tools

```bash
docker
kubectl
helm
jq
```

### Kubernetes Requirements

* Ability to create namespaces
* Ability to install StorageClasses
* `local-path` StorageClass (installed automatically in Phase 2)

---

## 🚀 Installation Flow

The deployment is intentionally split into **clear phases**.

### Phase 1 – Authentication & Configuration

Script: `install-shra.sh`

What it does:

* Prompts for Falcon API credentials
* Authenticates to CrowdStrike registry
* Pulls SHRA images locally
* Generates `registryConfigJSON`
* Creates a ready-to-edit `values.yaml`

Run:

```bash
chmod +x install-shra.sh
./install-shra.sh
```

---

### Phase 2 – Cluster Deployment

Script: `install-shra-phase2.sh`

What it does:

* Adds CrowdStrike Helm repository
* Installs `local-path` provisioner (if missing)
* Deploys SHRA via Helm
* Watches pod status
* Provides guided troubleshooting hints

Run:

```bash
chmod +x install-shra-phase2.sh
./install-shra-phase2.sh
```

Expected steady state:

```text
shra-job-controller-0   Running
shra-executor-0         Running
```

---

### Phase 3 – NGSIEM (LogScale) Ingestion (Optional)

Script: `install-shra-ngsiem.sh`

What it does:

* Prompts for LogScale URL and ingest token
* Creates Kubernetes secret
* Deploys LogScale Collector via Helm
* Sends SHRA-related logs to NGSIEM

Run:

```bash
chmod +x install-shra-ngsiem.sh
./install-shra-ngsiem.sh
```

---

## 📦 Registry Configuration

Registry onboarding is intentionally **not hardcoded**.

After SHRA is running, edit `values.yaml` and add entries under:

```yaml
registryConfigs: []
```

### Example: Docker Hub

```yaml
registryConfigs:
  - type: dockerhub
    host: registry-1.docker.io
    port: "443"
    credentials:
      username: <DOCKERHUB_USERNAME>
      password: <DOCKERHUB_TOKEN>
    allowedRepositories: "<DOCKERHUB_USERNAME>/.*"
    cronSchedule: "0 */6 * * *"
```

> ⚠️ Note: Harbor is **not recommended** for this lab unless deployed with proper DNS, TLS SANs, and Ingress.

---

## 🔍 Validation & Troubleshooting

### Watch Pods

```bash
kubectl get pods -n falcon-self-hosted-registry-assessment -w
```

### Debug Executor Init Failures

```bash
kubectl logs shra-executor-0 \
  -n falcon-self-hosted-registry-assessment \
  -c executor-init
```

Common causes:

* Registry authentication errors
* TLS/DNS mismatches
* Insufficient assessment storage size

---

## 🧹 Uninstall / Cleanup

Script: `uninstall-shra.sh`

Safely removes:

* SHRA Helm release
* SHRA namespace

Optionally removes:

* PVCs
* local-path provisioner (with confirmation)

Run:

```bash
chmod +x uninstall-shra.sh
./uninstall-shra.sh
```

---

## 🧠 Key Lessons Learned

* Kubernetes security tooling assumes **correct DNS and TLS**
* Registry auth ≠ container runtime auth
* NodePort registries are fragile for security automation
* Public registries simplify early validation
* Splitting install phases improves debuggability

These lessons explain why platforms like **OpenShift enforce strict ingress and certificate models**.

---

## 📌 Scope & Disclaimer

* This repository is intended for **lab, PoC, and learning purposes**
* Not a hardened production reference
* Always follow CrowdStrike official documentation for production deployments

---

## 🏁 Final Notes

This lab represents a **real DevSecOps workflow**, not a happy-path demo.

If you understand *why* this setup works — and why certain shortcuts failed — you already have a strong mental model for deploying security tooling in Kubernetes.

Happy hacking, and scan responsibly 🛡️
