#!/usr/bin/env bash
set -euo pipefail

key=${1:?usage: cluster-history.sh <ocm-cluster-id|exact-cluster-name>}
if [[ ! $key =~ ^[a-zA-Z0-9._-]+$ ]]; then
  printf 'Invalid cluster ID or name: %s\n' "$key" >&2
  exit 1
fi

for source in subscriptions deleted_subscriptions; do
  if ! items=$(ocm get "/api/accounts_mgmt/v1/$source" \
    -p "search=cluster_id='$key' or display_name='$key'" -p size=2 |
    jq -ce '.items | arrays'); then
    printf 'Failed to query %s for %s\n' "$source" "$key" >&2
    exit 1
  fi
  case $(jq 'length' <<< "$items") in
    0) continue ;;
    1) break ;;
    *) printf 'Multiple matches for %s in %s; use the cluster ID\n' "$key" "$source" >&2; exit 1 ;;
  esac
done

if [[ $items == '[]' ]]; then
  printf 'No subscription found for %s\n' "$key" >&2
  exit 1
fi

subscription=$(jq -c '.[0]' <<< "$items")
id=$(jq -er '.cluster_id | strings | select(length > 0)' <<< "$subscription")
if result=$(ocm get "/api/clusters_mgmt/v1/clusters/$id" 2>&1); then
  active=true
elif jq -e '.code == "CLUSTERS-MGMT-404"' <<< "$result" >/dev/null 2>&1; then
  active=false
else
  printf 'Failed to check cluster %s: %s\n' "$id" "$result" >&2
  exit 1
fi

jq -n --argjson subscription "$subscription" --argjson active "$active" --arg source "$source" '
  ($source == "deleted_subscriptions") as $archived |
  $subscription | {
    existed: true,
    currently_in_ocm: $active,
    subscription_source: $source,
    name: .display_name,
    cluster_id,
    external_cluster_id,
    status,
    created_at: (if $archived then null else .created_at end),
    deprovisioned_at_estimate: (
      if ($archived | not) and .status == "Deprovisioned" then .updated_at else null end
    ),
    archive_created_at: (if $archived then .created_at else null end),
    last_telemetry_date,
    region: .region_id,
    cloud_account_id,
    organization_id,
    subscription_id: (if $archived then .original_id else .id end),
    deleted_subscription_id: (if $archived then .id else null end)
  }'
