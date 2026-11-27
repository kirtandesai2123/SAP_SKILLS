#!/usr/bin/env bash
set -euo pipefail

# Idempotent SAP BTP Trial Subaccount & Cloud Foundry Setup Helper
# Usage:
#   ./setup_btp_trial.sh --region us10 --cf-org my-trial-org --cf-space dev [--subaccount-id <guid>] [--dry-run]

REGION="us10"
SUBACCOUNT_ID=""
SUBACCOUNT_NAME="trial"
SUBDOMAIN=""
CF_ORG=""
CF_SPACE="dev"
PREFIX="trial"
DRY_RUN=false

usage() {
  cat <<EOF
Usage: $0 [OPTIONS]
  --region <region>            BTP Trial region (default: us10)
  --subaccount-id <guid>       Existing subaccount GUID (auto-discovers 'trial' if omitted)
  --display-name <name>        Subaccount display name if creating new (default: trial)
  --subdomain <subdomain>      Subaccount subdomain if creating new
  --cf-org <name>              Cloud Foundry org name (required if provisioning CF)
  --cf-space <name>            Cloud Foundry space name (default: dev)
  --prefix <name>              Prefix for destination/connectivity service instances (default: trial)
  --dry-run                    Print commands without executing changes
  -h, --help                   Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --region) REGION="$2"; shift 2 ;;
    --subaccount-id) SUBACCOUNT_ID="$2"; shift 2 ;;
    --display-name) SUBACCOUNT_NAME="$2"; shift 2 ;;
    --subdomain) SUBDOMAIN="$2"; shift 2 ;;
    --cf-org) CF_ORG="$2"; shift 2 ;;
    --cf-space) CF_SPACE="$2"; shift 2 ;;
    --prefix) PREFIX="$2"; shift 2 ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 1 ;;
  esac
done

run_cmd() {
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[dry-run] $*"
  else
    echo "+ $*"
    "$@"
  fi
}

command -v btp >/dev/null 2>&1 || { echo "btp CLI not found in PATH" >&2; exit 1; }
command -v cf >/dev/null 2>&1 || { echo "cf CLI not found in PATH" >&2; exit 1; }
command -v python3 >/dev/null 2>&1 || { echo "python3 not found in PATH" >&2; exit 1; }

if [[ "$DRY_RUN" == "true" ]]; then
  echo "[dry-run] Would inspect subaccounts via: btp --format json list accounts/subaccount"
  TARGET_SA="${SUBACCOUNT_ID:-<discovered-subaccount-guid>}"
  ORG_NAME="${CF_ORG:-<cf-org-name>}"
  run_cmd btp target --subaccount "$TARGET_SA"
  run_cmd btp --format json list accounts/environment-instance --subaccount "$TARGET_SA"
  run_cmd btp create accounts/environment-instance --subaccount "$TARGET_SA" --display-name "$ORG_NAME" --environment cloudfoundry --service cloudfoundry --plan standard --parameters "{\"instance_name\":\"$ORG_NAME\"}" --wait 10m
  run_cmd cf create-space "$CF_SPACE" -o "$ORG_NAME"
  run_cmd cf target -o "$ORG_NAME" -s "$CF_SPACE"
  run_cmd cf create-service destination lite "${PREFIX}-destination"
  run_cmd cf create-service connectivity lite "${PREFIX}-connectivity"
  exit 0
fi

SUBACCOUNTS_JSON="$(btp --format json list accounts/subaccount)"

if [[ -z "$SUBACCOUNT_ID" ]]; then
  SUBACCOUNT_ID="$(python3 -c '
import json, sys
data = json.load(sys.stdin)
items = data.get("value", []) if isinstance(data, dict) else data
name = sys.argv[1].lower()
for sa in items:
    if sa.get("displayName", "").lower() == name or sa.get("subdomain", "").lower().startswith(name):
        print(sa.get("guid", ""))
        break
' "$SUBACCOUNT_NAME" <<< "$SUBACCOUNTS_JSON")"
fi

if [[ -z "$SUBACCOUNT_ID" ]]; then
  [[ -n "$SUBDOMAIN" ]] || { echo "No existing subaccount matched '$SUBACCOUNT_NAME'. Pass --subdomain to create one." >&2; exit 1; }
  run_cmd btp create accounts/subaccount --display-name "$SUBACCOUNT_NAME" --region "$REGION" --subdomain "$SUBDOMAIN" --wait 10m
  SUBACCOUNTS_JSON="$(btp --format json list accounts/subaccount)"
  SUBACCOUNT_ID="$(python3 -c '
import json, sys
data = json.load(sys.stdin)
items = data.get("value", []) if isinstance(data, dict) else data
for sa in items:
    if sa.get("subdomain") == sys.argv[1]:
        print(sa.get("guid", ""))
        break
' "$SUBDOMAIN" <<< "$SUBACCOUNTS_JSON")"
fi

[[ -n "$SUBACCOUNT_ID" ]] || { echo "Failed to resolve subaccount GUID." >&2; exit 1; }
echo "Target Subaccount GUID: $SUBACCOUNT_ID"
run_cmd btp target --subaccount "$SUBACCOUNT_ID"

ENVS_JSON="$(btp --format json list accounts/environment-instance --subaccount "$SUBACCOUNT_ID")"
CF_INFO="$(python3 -c '
import json, sys
data = json.load(sys.stdin)
items = data.get("environmentInstances", []) if isinstance(data, dict) else data
for env in items:
    if env.get("environmentType") == "cloudfoundry":
        labels = json.loads(env.get("labels") or "{}") if isinstance(env.get("labels"), str) else (env.get("labels") or {})
        print(labels.get("Org Name:", ""), labels.get("API Endpoint:", ""))
        break
' <<< "$ENVS_JSON")"

EXISTING_ORG="$(echo "$CF_INFO" | awk '{print $1}')"
CF_API="$(echo "$CF_INFO" | awk '{print $2}')"

if [[ -z "$EXISTING_ORG" ]]; then
  [[ -n "$CF_ORG" ]] || { echo "No CF environment found; pass --cf-org <name> to provision one." >&2; exit 1; }
  run_cmd btp create accounts/environment-instance \
    --subaccount "$SUBACCOUNT_ID" \
    --display-name "$CF_ORG" \
    --environment cloudfoundry \
    --service cloudfoundry \
    --plan standard \
    --parameters "{\"instance_name\":\"$CF_ORG\"}" \
    --wait 10m
  ENVS_JSON="$(btp --format json list accounts/environment-instance --subaccount "$SUBACCOUNT_ID")"
  CF_INFO="$(python3 -c '
import json, sys
data = json.load(sys.stdin)
items = data.get("environmentInstances", []) if isinstance(data, dict) else data
for env in items:
    if env.get("environmentType") == "cloudfoundry":
        labels = json.loads(env.get("labels") or "{}") if isinstance(env.get("labels"), str) else (env.get("labels") or {})
        print(labels.get("Org Name:", ""), labels.get("API Endpoint:", ""))
        break
' <<< "$ENVS_JSON")"
  EXISTING_ORG="$(echo "$CF_INFO" | awk '{print $1}')"
  CF_API="$(echo "$CF_INFO" | awk '{print $2}')"
fi

echo "Cloud Foundry Org: $EXISTING_ORG | API: $CF_API"
if ! cf target >/dev/null 2>&1; then
  echo "Run: cf login -a \"$CF_API\" -o \"$EXISTING_ORG\" --sso"
  exit 0
fi

cf target -o "$EXISTING_ORG" >/dev/null 2>&1 || true
if ! cf space "$CF_SPACE" >/dev/null 2>&1; then
  run_cmd cf create-space "$CF_SPACE" -o "$EXISTING_ORG"
fi
run_cmd cf target -o "$EXISTING_ORG" -s "$CF_SPACE"

if ! cf service "${PREFIX}-destination" >/dev/null 2>&1; then
  run_cmd cf create-service destination lite "${PREFIX}-destination"
fi
if ! cf service "${PREFIX}-connectivity" >/dev/null 2>&1; then
  run_cmd cf create-service connectivity lite "${PREFIX}-connectivity"
fi

echo "BTP Trial setup verified."
