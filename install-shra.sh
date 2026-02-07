#!/bin/bash
set -euo pipefail

echo "========================================="
echo " CrowdStrike SHRA Installation Script"
echo "========================================="
echo

# -------------------------------------------------
# 1. Prompt for Falcon credentials
# -------------------------------------------------
read -rp "Enter Falcon Client ID: " FALCON_CLIENT_ID
read -rsp "Enter Falcon Client Secret: " FALCON_CLIENT_SECRET
echo
read -rp "Enter Falcon CID (without fc- prefix): " FALCON_CID
echo

export FALCON_CLIENT_ID
export FALCON_CLIENT_SECRET
export FALCON_CID

# -------------------------------------------------
# 2. CrowdStrike SHRA Registry Login
# (reused, known-working logic)
# -------------------------------------------------
FALCON_API_BASE="https://api.us-2.crowdstrike.com"
SHRA_REGISTRY="registry.crowdstrike.com/falcon-selfhostedregistryassessment"

echo "🔐 Requesting Falcon OAuth token..."

ACCESS_TOKEN=$(curl -s -X POST "$FALCON_API_BASE/oauth2/token" \
  -H "Content-Type: application/x-www-form-urlencoded" \
  -d "client_id=${FALCON_CLIENT_ID}" \
  -d "client_secret=${FALCON_CLIENT_SECRET}" \
  -d "grant_type=client_credentials" \
  | jq -r '.access_token')

if [[ -z "$ACCESS_TOKEN" || "$ACCESS_TOKEN" == "null" ]]; then
  echo "❌ Failed to obtain Falcon OAuth token"
  exit 1
fi

echo "✅ Falcon OAuth token acquired"

echo "🔑 Requesting SHRA registry token..."

DOCKER_LOGIN_PASSWORD=$(curl -s -X GET \
  "$FALCON_API_BASE/container-security/entities/image-registry-credentials/v1" \
  -H "Authorization: Bearer $ACCESS_TOKEN" \
  -H "Accept: application/json" \
  | jq -r '.resources[0].token')

if [[ -z "$DOCKER_LOGIN_PASSWORD" || "$DOCKER_LOGIN_PASSWORD" == "null" ]]; then
  echo "❌ Failed to obtain SHRA registry token"
  exit 1
fi

echo "✅ SHRA registry token acquired"

echo "🐳 Logging in to CrowdStrike SHRA registry..."

echo "$DOCKER_LOGIN_PASSWORD" | docker login \
  -u "fc-${FALCON_CID}" \
  "$SHRA_REGISTRY" \
  --password-stdin

echo "🎉 Docker login successful"
echo

# -------------------------------------------------
# 3. Pull SHRA images locally
# -------------------------------------------------
echo "📦 Pulling SHRA images..."

docker pull registry.crowdstrike.com/falcon-selfhostedregistryassessment/release/falcon-jobcontroller:1.0.0
docker pull registry.crowdstrike.com/falcon-selfhostedregistryassessment/release/falcon-registryassessmentexecutor:1.0.0

echo "✅ SHRA images pulled successfully"
echo

# -------------------------------------------------
# 4. Generate registryConfigJSON (base64)
# -------------------------------------------------
echo "🔐 Generating registryConfigJSON..."

REGISTRY_CONFIG_JSON_BASE64=$(cat ~/.docker/config.json | base64 -w 0)

if [[ -z "$REGISTRY_CONFIG_JSON_BASE64" ]]; then
  echo "❌ Failed to generate registryConfigJSON"
  exit 1
fi

echo "✅ registryConfigJSON generated"
echo

# -------------------------------------------------
# 5. Create SHRA namespace
# -------------------------------------------------
NAMESPACE="falcon-self-hosted-registry-assessment"

kubectl get namespace "$NAMESPACE" >/dev/null 2>&1 || \
kubectl create namespace "$NAMESPACE"

echo "✅ Namespace ensured: $NAMESPACE"
echo

# -------------------------------------------------
# 6. Generate values.yaml template
# -------------------------------------------------
echo "📝 Generating values.yaml template..."

cat > values.yaml <<EOF
# =====================================================
# CrowdStrike Falcon Self-Hosted Registry Assessment
# values.yaml (Generated)
# =====================================================

crowdstrikeConfig:
  clientID: "${FALCON_CLIENT_ID}"
  clientSecret: "${FALCON_CLIENT_SECRET}"
  region: us-2

executor:
  replicaCount: 1
  image:
    registry: registry.crowdstrike.com
    repository: falcon-selfhostedregistryassessment/release/falcon-registryassessmentexecutor
    tag: "1.0.0"
    pullPolicy: IfNotPresent
    registryConfigJSON: "${REGISTRY_CONFIG_JSON_BASE64}"

  dbStorage:
    create: true
    size: 1Gi
    storageClass: local-path

  assessmentStorage:
    type: PVC
    size: 100Gi
    pvc:
      create: true
      storageClass: local-path

jobController:
  image:
    registry: registry.crowdstrike.com
    repository: falcon-selfhostedregistryassessment/release/falcon-jobcontroller
    tag: "1.0.0"
    pullPolicy: IfNotPresent
    registryConfigJSON: "${REGISTRY_CONFIG_JSON_BASE64}"

  dbStorage:
    create: true
    size: 1Gi
    storageClass: local-path

# -----------------------------------------------------
# Registry configurations
# (INTENTIONALLY LEFT EMPTY)
# Fill this section later (e.g., dockerhub, harbor, etc.)
# -----------------------------------------------------
registryConfigs: []

EOF

echo "✅ values.yaml created"
echo

# -------------------------------------------------
# 7. Final message
# -------------------------------------------------
echo "========================================="
echo " SHRA Bootstrap Completed Successfully"
echo "========================================="
echo
echo "Next steps:"
echo "1. Review and edit values.yaml"
echo "2. Add registryConfigs when ready"
echo "3. Install SHRA using:"
echo
echo "   helm upgrade --install shra \\"
echo "     crowdstrike/falcon-self-hosted-registry-assessment \\"
echo "     -n ${NAMESPACE} \\"
echo "     -f values.yaml"
echo
