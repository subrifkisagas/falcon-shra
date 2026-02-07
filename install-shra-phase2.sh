#!/bin/bash
set -euo pipefail

NAMESPACE="falcon-self-hosted-registry-assessment"
RELEASE_NAME="shra"
HELM_REPO_NAME="crowdstrike"
HELM_REPO_URL="https://crowdstrike.github.io/falcon-helm"

echo "========================================="
echo " SHRA Phase 2 – Deployment & Validation"
echo "========================================="
echo

# -------------------------------------------------
# 1. Add CrowdStrike Helm repo
# -------------------------------------------------
echo "📦 Adding CrowdStrike Helm repository..."

if helm repo list | grep -q "^${HELM_REPO_NAME}"; then
  echo "ℹ️  Helm repo '${HELM_REPO_NAME}' already exists, skipping"
else
  helm repo add "${HELM_REPO_NAME}" "${HELM_REPO_URL}"
fi

helm repo update
echo "✅ Helm repo ready"
echo

# -------------------------------------------------
# 2. Ensure local-path StorageClass exists
# -------------------------------------------------
echo "💾 Checking for local-path StorageClass..."

if kubectl get storageclass local-path >/dev/null 2>&1; then
  echo "✅ local-path StorageClass already present"
else
  echo "⚠️  local-path StorageClass not found"
  echo "📥 Installing local-path provisioner..."

  kubectl apply -f \
    https://raw.githubusercontent.com/rancher/local-path-provisioner/master/deploy/local-path-storage.yaml

  echo "⏳ Waiting for local-path provisioner to be ready..."
  kubectl rollout status deployment/local-path-provisioner \
    -n local-path-storage
fi

echo

# -------------------------------------------------
# 3. Ensure SHRA namespace exists
# -------------------------------------------------
echo "📁 Ensuring namespace '${NAMESPACE}' exists..."

kubectl get namespace "${NAMESPACE}" >/dev/null 2>&1 || \
kubectl create namespace "${NAMESPACE}"

echo "✅ Namespace ready"
echo

# -------------------------------------------------
# 4. Deploy SHRA using values.yaml
# -------------------------------------------------
if [[ ! -f values.yaml ]]; then
  echo "❌ values.yaml not found in current directory"
  echo "➡️  Run Phase 1 script first"
  exit 1
fi

echo "🚀 Deploying SHRA via Helm..."

helm upgrade --install "${RELEASE_NAME}" \
  crowdstrike/falcon-self-hosted-registry-assessment \
  -n "${NAMESPACE}" \
  -f values.yaml

echo "✅ Helm deployment triggered"
echo

# -------------------------------------------------
# 5. Validation – watch pod status
# -------------------------------------------------
echo "🔍 Watching SHRA pods (Ctrl+C to stop watching)..."
echo

kubectl get pods -n "${NAMESPACE}" -w

# -------------------------------------------------
# 6. Post-watch guidance (printed after Ctrl+C)
# -------------------------------------------------
cat <<EOF

=========================================
 Validation Guidance
=========================================

✔️ Expected steady-state:
  - shra-job-controller-0   Running
  - shra-executor-0         Running

❗ If shra-executor-0 is failing or restarting, run:

  kubectl logs shra-executor-0 \\
    -n ${NAMESPACE} \\
    -c executor-init

Common causes:
- Registry authentication issues
- TLS / DNS issues with target registry
- Insufficient storage size
- Incorrect registryConfigs

=========================================
EOF
