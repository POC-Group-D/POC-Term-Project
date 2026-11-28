#!/usr/bin/env bash
# Run v1 and v2 of recommendationservice side by side on Azure and choose
# how much of the shop's traffic goes to v2 (the AI agent on Groq).
#
#   ./canary.sh deploy     add a new v2 revision next to v1, with 0% traffic
#   ./canary.sh 10         send 10% of recommendation requests to v2 (any 0-100)
#   ./canary.sh rollback   send all traffic back to v1
#   ./canary.sh status     show both versions and their traffic share
#   ./canary.sh watch      show v2's decisions live (Ctrl+C to stop)
#   ./canary.sh measure    put load on the shop for 5 minutes, then check the
#                          canary criteria (docs/canary-criteria.md)
#   ./canary.sh run        the canary: 10% -> 25% -> 50% -> 100%, measuring each
#                          step; rolls back to v1 as soon as a criterion fails
#   ./canary.sh deploy faulty   a v2 with an invalid Groq key (rollback demo)
#   ./canary.sh deploy v1       replace v1 with our v1 image (recommendation API v2)
#
# The facade is Container Apps traffic splitting between the two revisions,
# which carry the labels "v1" and "v2". The frontend keeps calling
# recommendationservice:80 and cannot tell which version answered.
set -euo pipefail
source "$(dirname "$0")/common.sh"

APP=recommendationservice
ARGS=(--resource-group "$AZ_RESOURCE_GROUP" --name "$APP")
V2_IMAGE="$GHCR_PREFIX/recommendationservice-v2:$IMAGE_TAG"
V1_IMAGE="$GHCR_PREFIX/recommendationservice-v1:$IMAGE_TAG"

# Name of the revision that carries a label ("v1" or "v2"), or nothing.
label_of() {
  az containerapp show "${ARGS[@]}" \
    --query "properties.configuration.ingress.traffic[?label=='$1'].revisionName | [0]" --output tsv
}

# Read GROQ_API_KEY from the environment, infra/local/.env, or a hidden prompt.
groq_key() {
  local key="${GROQ_API_KEY:-}"
  if [[ -z "$key" && -f ../local/.env ]]; then
    key="$(grep -E '^GROQ_API_KEY=' ../local/.env | head -1 | cut -d= -f2- | tr -d '\r "'"'" || true)"
  fi
  if [[ -z "$key" ]]; then
    read -rs -p "Groq API key (input hidden): " key
    echo >&2
  fi
  [[ -n "$key" ]] || { echo "A Groq API key is required." >&2; exit 1; }
  echo "$key"
}

# Sets COSMOS_ENDPOINT and COSMOS_KEY for the existing free-tier account.
cosmos_settings() {
  local account
  account="$(az deployment group show --resource-group "$AZ_RESOURCE_GROUP" --name online-boutique \
    --query properties.outputs.cosmosAccountName.value --output tsv)"
  COSMOS_ENDPOINT="$(az cosmosdb show --resource-group "$AZ_RESOURCE_GROUP" --name "$account" \
    --query documentEndpoint --output tsv)"
  COSMOS_KEY="$(az cosmosdb keys list --resource-group "$AZ_RESOURCE_GROUP" --name "$account" \
    --query primaryMasterKey --output tsv)"
}

set_v2_share() {
  local v2_share="$1"
  [[ -n "$(label_of v2)" ]] || { echo "No v2 revision yet. Run: ./canary.sh deploy" >&2; exit 1; }
  az containerapp ingress traffic set "${ARGS[@]}" \
    --label-weight "v1=$((100 - v2_share))" "v2=$v2_share" --output none
  echo "Traffic: v1 $((100 - v2_share))%, v2 ${v2_share}%"
}

deploy() {
  # Container Apps must keep several revisions active to split traffic.
  az containerapp revision set-mode "${ARGS[@]}" --mode multiple --output none

  # v1 is the newest revision that does not run the v2 (agent) image.
  local v1
  v1="$(label_of v1)"
  if [[ -z "$v1" ]]; then
    v1="$(az containerapp revision list "${ARGS[@]}" \
      --query "[?!contains(properties.template.containers[0].image, 'recommendationservice-v2')] | sort_by(@, &properties.createdTime) | [-1].name" \
      --output tsv)"
    [[ -n "$v1" ]] || { echo "Could not find the v1 revision." >&2; exit 1; }
  fi

  # Secrets live in Azure, never in the repository.
  cosmos_settings
  # (Its warning to restart the app does not apply: the new revision below reads the secrets.)
  az containerapp secret set "${ARGS[@]}" --output none --only-show-errors --secrets \
    "groq-key=$(groq_key)" "cosmos-key=$COSMOS_KEY"

  # v2 = v1's settings (port, catalog address) + the agent image and model.
  # The faulty v2 (rollback demo) gets an invalid Groq key, so every request
  # falls back to random picks.
  local suffix v2 model_key=secretref:groq-key
  suffix="v2-$(date +%m%d-%H%M)"
  if [[ "${1:-}" == faulty ]]; then
    suffix="v2-faulty-$(date +%m%d-%H%M)"
    model_key=invalid-key-for-the-rollback-demo
  fi
  v2="$APP--$suffix"
  echo "Creating $v2 from $V2_IMAGE"
  az containerapp revision copy "${ARGS[@]}" --from-revision "$v1" --revision-suffix "$suffix" \
    --image "$V2_IMAGE" --output none --set-env-vars \
    MODEL_BASE_URL=https://api.groq.com/openai/v1 "MODEL_API_KEY=$model_key" \
    MODEL_NAME=openai/gpt-oss-20b MODEL_MAX_TOKENS=600 MODEL_REASONING_EFFORT=low \
    MODEL_TOOL_CHOICE=recommend MAX_AGENT_STEPS=1 SHORTLIST_SIZE=12 CACHE_TTL_SECONDS=600 \
    "COSMOS_ENDPOINT=$COSMOS_ENDPOINT" COSMOS_KEY=secretref:cosmos-key

  az containerapp revision label add "${ARGS[@]}" --revision "$v1" --label v1 --yes --output none
  az containerapp revision label add "${ARGS[@]}" --revision "$v2" --label v2 --yes --output none
  set_v2_share 0
  echo "Next: ./canary.sh 100 (all traffic to v2) or ./canary.sh 10 (a canary step)."
}

# Replace v1 with our v1 image (recommendation API version 2), keeping v1's
# settings and leaving the traffic split as it is.
deploy_v1() {
  local v1 suffix new env
  v1="$(label_of v1)"
  [[ -n "$v1" ]] || { echo "No v1 label yet. Run: ./canary.sh deploy" >&2; exit 1; }
  # A copied revision starts from the app's newest template (possibly v2), so
  # set v1's own environment explicitly.
  mapfile -t env < <(az containerapp revision show "${ARGS[@]}" --revision "$v1" \
    --query "properties.template.containers[0].env[].join('=', [name, value])" --output tsv | tr -d '\r')
  suffix="v1-$(date +%m%d-%H%M)"
  new="$APP--$suffix"
  echo "Creating $new from $V1_IMAGE"
  az containerapp revision copy "${ARGS[@]}" --from-revision "$v1" --revision-suffix "$suffix" \
    --image "$V1_IMAGE" --replace-env-vars "${env[@]}" --output none
  az containerapp revision label add "${ARGS[@]}" --revision "$new" --label v1 --yes --output none
  # Moving a label does not move its traffic; re-apply the split by label.
  local v2_share
  v2_share="$(az containerapp show "${ARGS[@]}" \
    --query "properties.configuration.ingress.traffic[?label=='v2'].weight | [0]" --output tsv)"
  if [[ -n "$v2_share" ]]; then
    set_v2_share "$v2_share"
  else
    az containerapp ingress traffic set "${ARGS[@]}" --label-weight v1=100 --output none
  fi
  show_status
}

show_status() {
  az containerapp show "${ARGS[@]}" \
    --query "properties.configuration.ingress.traffic[].{label:label, revision:revisionName, percent:weight}" \
    --output table
}

# Follow v2's decisions as they are stored in Cosmos DB, one line each. (The
# Azure log stream cannot be piped on Windows: the CLI holds its output back.)
watch_v2() {
  local py
  [[ -n "$(label_of v2)" ]] || { echo "No v2 revision yet. Run: ./canary.sh deploy" >&2; exit 1; }
  py="$(tools_python)"
  cosmos_settings
  echo "Watching v2 decisions in Cosmos DB (open product pages in the shop; Ctrl+C to stop)..."
  COSMOS_ENDPOINT="$COSMOS_ENDPOINT" COSMOS_KEY="$COSMOS_KEY" "$py" -u -c '
import os, time
from azure.cosmos import CosmosClient

records = (CosmosClient(os.environ["COSMOS_ENDPOINT"], credential=os.environ["COSMOS_KEY"])
           .get_database_client("recommendations").get_container_client("agent-decisions"))
since, seen = int(time.time()) - 2, set()
try:
    while True:
        new = [r for r in records.query_items(
                   "SELECT * FROM c WHERE c._ts >= @since",
                   parameters=[{"name": "@since", "value": since}], enable_cross_partition_query=True)
               if r["id"] not in seen]
        for r in sorted(new, key=lambda r: r["timestamp"]):
            seen.add(r["id"])
            since = max(since, r["_ts"])
            outcome = r["outcome"].upper()
            seconds = r["latencyMs"] / 1000
            tokens = r["promptTokens"] + r["completionTokens"]
            detail = r["reason"] or r["fallbackReason"]
            model = r["model"]
            print(f"{outcome:8} {seconds:5.1f} s | model: {model} | tokens: {tokens} | {detail}")
        time.sleep(2)
except KeyboardInterrupt:
    pass
'
}

# Python for the measuring tools (load generator, checker), in a local .venv.
tools_python() {
  local py
  for py in .venv/Scripts/python.exe .venv/bin/python; do
    [[ -x "$py" ]] && { echo "$py"; return; }
  done
  echo "Installing the measuring tools (once, about a minute)..." >&2
  python -m venv .venv >&2
  for py in .venv/Scripts/python.exe .venv/bin/python; do
    [[ -x "$py" ]] && break
  done
  "$py" -m pip install --quiet --disable-pip-version-check -r requirements.txt >&2
  echo "$py"
}

measure() {
  local minutes="${MEASURE_MINUTES:-5}" users="${LOAD_USERS:-2}" py url v1 v2 start end
  v1="$(label_of v1)"
  v2="$(label_of v2)"
  [[ -n "$v2" ]] || { echo "No v2 revision yet. Run: ./canary.sh deploy" >&2; exit 1; }
  py="$(tools_python)"
  url="$(az deployment group show --resource-group "$AZ_RESOURCE_GROUP" --name online-boutique \
    --query properties.outputs.frontendUrl.value --output tsv)"
  show_status

  echo "Load: $users shoppers for $minutes minutes (Online Boutique load generator)..."
  start="$(date +%s)"
  "$py" -m locust -f ../../online-boutique/src/loadgenerator/locustfile.py --host "$url" \
    --headless --users "$users" --spawn-rate 1 --run-time "${minutes}m" --csv .venv/load \
    >/dev/null 2>&1 || true
  end="$(date +%s)"
  "$py" -c '
import csv
row = [r for r in csv.DictReader(open(".venv/load_stats.csv")) if r["Name"] == "Aggregated"][0]
print("Shop pages: %s requests, %s failed, p95 %s ms" % (row["Request Count"], row["Failure Count"], row["95%"]))'

  echo "Waiting 3 minutes for Azure Monitor to receive the request counts..."
  sleep 180
  cosmos_settings
  COSMOS_ENDPOINT="$COSMOS_ENDPOINT" COSMOS_KEY="$COSMOS_KEY" "$py" canary_check.py \
    --start "$start" --end "$end" --v1 "$v1" --v2 "$v2" \
    --app-id "$(az containerapp show "${ARGS[@]}" --query id --output tsv)" \
    --resource-group "$AZ_RESOURCE_GROUP" --budget poc-group-d-monthly
}

# The canary: each step sends a larger share to v2 and measures it. All
# criteria met: go on to the next step. Any criterion violated: roll back.
run_canary() {
  local share
  for share in ${CANARY_STEPS:-10 25 50 100}; do
    echo
    echo "=== Canary step: v2 ${share}% ==="
    set_v2_share "$share"
    if ! measure; then
      echo
      echo "ROLLBACK: a criterion was violated at ${share}%."
      set_v2_share 0
      exit 1
    fi
    echo "Step passed."
  done
  echo
  echo "PROMOTED: v2 met every criterion at each step and now serves 100% of traffic."
}

case "${1:-}" in
  deploy)   require_login
            if [[ "${2:-}" == v1 ]]; then deploy_v1; else deploy "${2:-}"; fi ;;
  run)      require_login; run_canary ;;
  rollback) require_login; set_v2_share 0 ;;
  status)   require_login; show_status ;;
  watch)    require_login; watch_v2 ;;
  measure)  require_login; measure ;;
  [0-9]|[0-9][0-9]|100) require_login; set_v2_share "$1" ;;
  *)
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 1
    ;;
esac
