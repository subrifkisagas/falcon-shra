#!/bin/bash
set -euo pipefail

NAMESPACE="falcon-self-hosted-registry-assessment"
HELM_REPO_NAME="logscale-collector-helm"
HELM_REPO_URL="https://registry.crowdstrike.com/log-collector-us1-prod"
RELEASE_NAME="logscale-collector"

echo "========================================="
echo " SHRA → NGSIEM (LogScale) Ingestion Setup"
echo "========================================="
echo

# -------------------------------------------------
# 1. Prompt for LogScale variables
# -------------------------------------------------
read -rp "Enter LogScale URL (without /services/collector): " LOGSCALE_URL
read -rsp "Enter LogScale Ingest Token: " LOGSCALE_KEY
echo

export LOGSCALE_URL
export LOGSCALE_KEY

# -------------------------------------------------
# 2. Ensure namespace exists
# -------------------------------------------------
echo "📁 Ensuring namespace '${NAMESPACE}' exists..."

kubectl get namespace "${NAMESPACE}" >/dev/null 2>&1 || {
  echo "❌ Namespace '${NAMESPACE}' not found"
  echo "➡️  Deploy SHRA first before enabling NGSIEM ingestion"
  exit 1
}

echo "✅ Namespace exists"
echo

# -------------------------------------------------
# 3. Create LogScale ingest token secret
# -------------------------------------------------
echo "🔐 Creating LogScale ingest token secret..."

kubectl delete secret logscale-collector-token \
  -n "${NAMESPACE}" \
  --ignore-not-found

kubectl create secret generic logscale-collector-token \
  --from-literal=ingestToken="${LOGSCALE_KEY}" \
  --namespace "${NAMESPACE}"

echo "✅ Secret 'logscale-collector-token' created"
echo

# -------------------------------------------------
# 4. Add LogScale Collector Helm repo
# -------------------------------------------------
echo "📦 Adding LogScale Collector Helm repository..."

if helm repo list | grep -q "^${HELM_REPO_NAME}"; then
  echo "ℹ️  Helm repo '${HELM_REPO_NAME}' already exists, skipping"
else
  helm repo add "${HELM_REPO_NAME}" "${HELM_REPO_URL}"
fi

helm repo update
echo "✅ Helm repo ready"
echo

# -------------------------------------------------
# 5. Install LogScale Collector
# -------------------------------------------------
echo "🚀 Installing LogScale Collector..."

helm install "${RELEASE_NAME}" \
  "${HELM_REPO_NAME}/logscale-collector" \
  --create-namespace \
  --namespace "${NAMESPACE}" \
  --set humioAddress="${LOGSCALE_URL}" \
  --set humioIngestTokenSecretName="logscale-collector-token" \
  --set resources.requests.cpu=0 \
  --set resources.requests.memory=0 \
  --set resources.limits.cpu="100m" \
  --set resources.limits.memory="128Mi"

echo "✅ LogScale Collector installation triggered"
echo

# -------------------------------------------------
# 6. Validation – watch pods
# -------------------------------------------------
echo "🔍 Watching pods in namespace '${NAMESPACE}' (Ctrl+C to stop)..."
echo

kubectl get pods -n "${NAMESPACE}" -w
