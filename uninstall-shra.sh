#!/bin/bash
set -euo pipefail

NAMESPACE="falcon-self-hosted-registry-assessment"
RELEASE_NAME="shra"
LOCAL_PATH_NS="local-path-storage"

echo "========================================="
echo " SHRA Uninstall Script"
echo "========================================="
echo

# -------------------------------------------------
# 1. Uninstall SHRA Helm release
# -------------------------------------------------
echo "🧹 Checking for SHRA Helm release..."

if helm list -n "${NAMESPACE}" | grep -q "^${RELEASE_NAME}"; then
  echo "🗑️  Uninstalling SHRA Helm release..."
  helm uninstall "${RELEASE_NAME}" -n "${NAMESPACE}"
  echo "✅ SHRA Helm release removed"
else
  echo "ℹ️  SHRA Helm release not found, skipping"
fi

echo

# -------------------------------------------------
# 2. Delete SHRA namespace
# -------------------------------------------------
echo "📁 Checking SHRA namespace..."

if kubectl get namespace "${NAMESPACE}" >/dev/null 2>&1; then
  echo "🗑️  Deleting namespace '${NAMESPACE}'..."
  kubectl delete namespace "${NAMESPACE}"
  echo "⏳ Waiting for namespace to terminate..."
  kubectl wait --for=delete namespace/"${NAMESPACE}" --timeout=120s || true
  echo "✅ Namespace removed"
else
  echo "ℹ️  Namespace '${NAMESPACE}' not found, skipping"
fi

echo

# -------------------------------------------------
# 3. Optional: Clean up orphaned PVCs (safety prompt)
# -------------------------------------------------
read -rp "❓ Delete any remaining SHRA PVCs? (y/N): " DELETE_PVC

if [[ "${DELETE_PVC,,}" == "y" ]]; then
  echo "🧽 Cleaning up SHRA PVCs (if any)..."
  kubectl delete pvc \
    -n "${NAMESPACE}" \
    --all \
    --ignore-not-found
  echo "✅ PVC cleanup attempted"
else
  echo "ℹ️  PVC cleanup skipped"
fi

echo

# -------------------------------------------------
# 4. Optional: Remove local-path provisioner
# -------------------------------------------------
read -rp "❓ Remove local-path provisioner? (y/N): " REMOVE_LOCAL_PATH

if [[ "${REMOVE_LOCAL_PATH,,}" == "y" ]]; then
  echo "⚠️  WARNING: This affects all workloads using local-path storage"
  read -rp "Type 'DELETE' to confirm: " CONFIRM

  if [[ "$CONFIRM" == "DELETE" ]]; then
    echo "🗑️  Removing local-path provisioner..."
    kubectl delete -f \
      https://raw.githubusercontent.com/rancher/local-path-provisioner/master/deploy/local-path-storage.yaml \
      --ignore-not-found
    echo "✅ local-path provisioner removed"
  else
    echo "❌ Confirmation failed, skipping local-path removal"
  fi
else
  echo "ℹ️  local-path provisioner retained"
fi

echo

# -------------------------------------------------
# 5. Final status
# -------------------------------------------------
echo "========================================="
echo " SHRA Uninstall Completed"
echo "========================================="
echo
echo "What was NOT removed:"
echo "- Docker credentials"
echo "- Helm repositories"
echo "- Falcon API credentials"
echo "- Local images"
echo
echo "System is now clean for a fresh install."
echo
