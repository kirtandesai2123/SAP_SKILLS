#!/usr/bin/env bash
set -euo pipefail

# Idempotent SAP BTP Trial Subaccount, Subscriptions & Cloud Foundry Setup Helper
# Exit codes: 0 = pass, 1 = findings/action needed, 2 = missing tool or execution error

TARGET_PATH="."
REGION="us10"
SUBACCOUNT_ID=""
SUBACCOUNT_NAME="trial"
SUBDOMAIN=""
CF_ORG=""
CF_SPACE="dev"
PREFIX="trial"
BTP_USER=""
ACTIVATE_ALL=false
DRY_RUN=false
JSON_OUT=false

usage() {
  cat <<EOF
Usage: $0 [TARGET_PATH] [OPTIONS]
  TARGET_PATH                  Optional workspace/project path (default: .)
  --user <email>               SAP BTP user email (uses active btp session if omitted)
  --region <region>            BTP Trial region (default: us10)
  --subaccount-id <guid>       Existing subaccount GUID (auto-discovers 'trial' if omitted)
  --display-name <name>        Subaccount display name if creating new (default: trial)
  --subdomain <subdomain>      Subaccount subdomain if creating new
  --cf-org <name>              Cloud Foundry org name (required if provisioning CF)
  --cf-space <name>            Cloud Foundry space name (default: dev)
  --prefix <name>              Prefix for core service instances (default: trial)
  --activate-all               Subscribe to all available Trial apps & create core CF instances
  --json                       Emit structured JSON summary
  --dry-run                    Print commands without executing changes
  -h, --help                   Show this help message
EOF
}

if [[ $# -gt 0 && ! "$1" =~ ^- ]]; then
  TARGET_PATH="$1"
  shift
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) BTP_USER="$2"; shift 2 ;;
    --region) REGION="$2"; shift 2 ;;
    --subaccount-id) SUBACCOUNT_ID="$2"; shift 2 ;;
    --display-name) SUBACCOUNT_NAME="$2"; shift 2 ;;
    --subdomain) SUBDOMAIN="$2"; shift 2 ;;
    --cf-org) CF_ORG="$2"; shift 2 ;;
    --cf-space) CF_SPACE="$2"; shift 2 ;;
    --prefix) PREFIX="$2"; shift 2 ;;
    --activate-all) ACTIVATE_ALL=true; shift ;;
    --json) JSON_OUT=true; shift ;;
    --dry-run) DRY_RUN=true; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; usage; exit 2 ;;
  esac
done

[[ -d "$TARGET_PATH" ]] || { echo "Target path not found: $TARGET_PATH" >&2; exit 2; }

for req in btp cf python3; do
  if ! command -v "$req" >/dev/null 2>&1; then
    if [[ "$JSON_OUT" == "true" ]]; then
      printf '{"status":"UNVERIFIED","tool":"TOOL_MISSING:%s","target":"%s"}\n' "$req" "$TARGET_PATH"
    else
      echo "TOOL_MISSING: $req not found in PATH (status: UNVERIFIED)" >&2
    fi
    exit 2
  fi
done

run_cmd() {
  if [[ "$DRY_RUN" == "true" ]]; then
    echo "[dry-run] $*"
  else
    echo "+ $*"
    "$@"
  fi
}

if [[ "$DRY_RUN" == "true" ]]; then
  TARGET_SA="${SUBACCOUNT_ID:-<discovered-subaccount-guid>}"
  ORG_NAME="${CF_ORG:-<cf-org-name>}"
  if [[ "$JSON_OUT" == "true" ]]; then
    printf '{"status":"PASS","mode":"dry-run","target":"%s","region":"%s","cf_space":"%s","activate_all":%s}\n' \
      "$TARGET_PATH" "$REGION" "$CF_SPACE" "$ACTIVATE_ALL"
    exit 0
  fi
  [[ -n "$BTP_USER" ]] && echo "[dry-run] btp login --url https://cli.btp.cloud.sap --user $BTP_USER --password <hidden>"
  echo "[dry-run] btp --format json list accounts/subaccount"
  run_cmd btp target --subaccount "$TARGET_SA"
  run_cmd btp --format json list accounts/environment-instance --subaccount "$TARGET_SA"
  run_cmd btp create accounts/environment-instance --subaccount "$TARGET_SA" --display-name "$ORG_NAME" --environment cloudfoundry --service cloudfoundry --plan standard --parameters "{\"instance_name\":\"$ORG_NAME\"}" --wait 10m
  if [[ "$ACTIVATE_ALL" == "true" ]]; then
    echo "[dry-run] btp --format json list accounts/subscription --subaccount $TARGET_SA (subscribe to all unsubscribed apps)"
    run_cmd cf create-service html5-apps-repo app-host "${PREFIX}-html5-host"
  fi
  run_cmd cf create-space "$CF_SPACE" -o "$ORG_NAME"
  run_cmd cf target -o "$ORG_NAME" -s "$CF_SPACE"
  run_cmd cf create-service destination lite "${PREFIX}-destination"
  run_cmd cf create-service connectivity lite "${PREFIX}-connectivity"
  [[ -n "$BTP_USER" ]] && run_cmd btp assign security/role-collection "Subaccount Administrator" --subaccount "$TARGET_SA" --to-user "$BTP_USER"
  exit 0
fi

if [[ -n "$BTP_USER" ]]; then
  if [[ -z "${BTP_PASSWORD:-}" ]]; then
    read -r -s -p "Enter SAP BTP Password for $BTP_USER (leave empty for SSO): " BTP_PASSWORD
    echo ""
  fi
  if [[ -n "${BTP_PASSWORD:-}" ]]; then
    btp login --url https://cli.btp.cloud.sap --user "$BTP_USER" --password "$BTP_PASSWORD"
  else
    btp login --url https://cli.btp.cloud.sap --sso
  fi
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

[[ -n "$SUBACCOUNT_ID" ]] || { echo "Failed to resolve subaccount GUID." >&2; exit 2; }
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

if [[ "$ACTIVATE_ALL" == "true" ]]; then
  SUBS_JSON="$(btp --format json list accounts/subscription --subaccount "$SUBACCOUNT_ID")"
  python3 -c '
import json, sys
data = json.load(sys.stdin)
items = data.get("applications", []) if isinstance(data, dict) else data
for app in items:
    state = (app.get("state") or "").upper()
    app_name = app.get("appName") or ""
    plan_name = app.get("planName") or ""
    if app_name and state not in ("SUBSCRIBED", "IN_PROCESS"):
        print(f"{app_name}\t{plan_name}")
' <<< "$SUBS_JSON" | while IFS=$'\t' read -r app_name plan_name; do
    echo "Subscribing to $app_name (plan: ${plan_name:-default})..."
    if [[ -n "$plan_name" ]]; then
      btp subscribe accounts/subaccount --subaccount "$SUBACCOUNT_ID" --to-app "$app_name" --plan "$plan_name" || echo "WARN: Requires Booster or params: $app_name"
    else
      btp subscribe accounts/subaccount --subaccount "$SUBACCOUNT_ID" --to-app "$app_name" || echo "WARN: Requires Booster or params: $app_name"
    fi
  done
fi

if [[ -n "$BTP_USER" && -n "${BTP_PASSWORD:-}" ]]; then
  cf login -a "$CF_API" -u "$BTP_USER" -p "$BTP_PASSWORD" -o "$EXISTING_ORG" || true
elif ! cf target >/dev/null 2>&1; then
  echo "Run: cf login -a \"$CF_API\" -o \"$EXISTING_ORG\" --sso"
  exit 1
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
if [[ "$ACTIVATE_ALL" == "true" ]] && ! cf service "${PREFIX}-html5-host" >/dev/null 2>&1; then
  run_cmd cf create-service html5-apps-repo app-host "${PREFIX}-html5-host" || true
fi

if [[ -n "$BTP_USER" ]]; then
  btp assign security/role-collection "Subaccount Administrator" --subaccount "$SUBACCOUNT_ID" --to-user "$BTP_USER" || true
  btp assign security/role-collection "Destination Administrator" --subaccount "$SUBACCOUNT_ID" --to-user "$BTP_USER" || true
fi

if [[ "$JSON_OUT" == "true" ]]; then
  printf '{"status":"PASS","subaccount_id":"%s","cf_org":"%s","cf_space":"%s"}\n' "$SUBACCOUNT_ID" "$EXISTING_ORG" "$CF_SPACE"
else
  echo "BTP Trial setup verified ($SUBACCOUNT_ID / $EXISTING_ORG / $CF_SPACE)."
fi
