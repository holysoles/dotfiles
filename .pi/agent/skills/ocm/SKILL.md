---
name: ocm
description: >-
  Working with the `ocm` CLI for OpenShift Cluster Manager. Use for clusters,
  machine pools, add-ons, IDPs, upgrade policies, account/org info, and raw REST
  calls to the OCM API.
---
# OCM CLI

Use the `ocm` CLI for all OCM API operations. Named subcommands cover most
common tasks; fall back to `ocm get/post/patch/delete` for anything else.

### Auth

```sh
# Preferred: offline token from https://console.redhat.com/openshift/token
ocm login --token=<token>

# Browser-based OAuth (interactive)
ocm login --use-auth-code

# Device code (headless/remote)
ocm login --use-device-code

ocm logout
ocm whoami          # print current account info (JSON)
ocm token           # print current access token (pipe to curl etc.)
ocm token --payload # decode JWT payload
```

### Environment selection

Check the active endpoint before querying clusters: `ocm config get url`. OCM commands use that configured environment unless overridden. For a one-shot environment override, `OCM_URL` must be a full URL (for example, `OCM_URL=https://api.openshift.com` for production); aliases such as `production` are for `ocm config set url`, not the `OCM_URL` environment variable. Prefer the one-shot override to changing the persistent config for an investigation.

### Backplane cluster access

`ocm backplane` is the Backplane plugin for direct target-cluster access. Confirm
which cluster the current kubeconfig selects before acting:

```sh
ocm backplane status
```

For a hosted cluster:
- `ocm backplane login "${CLUSTER_ID}"` logs into it
- `ocm backplane login --manager "${CLUSTER_ID}"` selects its management cluster without parsing `ocm describe cluster` output.
- `ocm backplane login --service "${CLUSTER_ID}"` selects its service cluster (ACM hub); `--service` also accepts a management cluster ID.

Check `ocm backplane status` afterward to confirm the target.

### Backplane elevated access

For privileged inspection or mutation, ask the user for an approved ticket URL
for the **current session**; never reuse or assume a reason from another
session. Then pass Kubernetes arguments directly—do **not** put `oc` after
`--`:

```sh
ocm backplane elevate "https://redhat.atlassian.net/browse/ROSAENG-12345" -- \
  -n <namespace> get <resource>
```

The elevation applies to the effective kubeconfig cluster and its reason is
reused for 20 minutes. Always pass the approved reason explicitly: `elevate -n`
means **no reason argument**, and may prompt or reuse the previous reason.
`ocm-backplane` is the standalone plugin spelling and is interchangeable with
`ocm backplane` where the plugin is installed.

### Backplane Prometheus token

For an authenticated port-forward to CMO Prometheus, create a short-lived token
with an approved ticket in `REASON`. Keep it in a shell variable; do not print
or commit it.

```sh
TOKEN=$(ocm-backplane elevate "$REASON" -- \
  create token -n openshift-monitoring prometheus-k8s)
curl -fsS -H "Authorization: Bearer $TOKEN" \
  http://localhost:8080/api/v1/query \
  --data-urlencode 'query=up'
```


### Config

```sh
ocm config get url                          # current API endpoint
ocm config set url production               # aliases: production, staging, integration
ocm config set url https://api.openshift.com

# Config file: ~/.config/ocm/ocm.json (override with OCM_CONFIG env var)
# Pager: ocm config set pager less
```

### Clusters

### Deleted cluster check

Deleted clusters return 404 from Clusters Management, but their subscription may remain.
The script searches `/subscriptions` first, then `/deleted_subscriptions` if no match is found.

```sh
~/.pi/agent/skills/ocm/scripts/cluster-history.sh <OCM_CLUSTER_ID|EXACT_CLUSTER_NAME>
```

For deprovisioned records in `/subscriptions`, `deprovisioned_at_estimate` comes from
`updated_at` and is not a confirmed deletion time. For archived records,
`archive_created_at` is the archive record's creation time, not the cluster's
creation or deprovisioning time.

```sh
# List clusters (all columns by default)
ocm list clusters

# Filter by name substring
ocm list clusters mycluster

# Filter with SQL LIKE search
ocm list clusters -p "search=name like '%rosa%'"
ocm list clusters -p "search=state='ready' and product.id='rosa'"

# Custom columns
ocm list clusters --columns "id, name, state, region.id, product.id, hypershift.enabled"

# Describe a cluster (name, ID, or external ID)
ocm describe cluster mycluster
ocm describe cluster 1abc2def3ghi           # internal ID
ocm describe cluster --json mycluster | jq '.state'

# Cluster status
ocm cluster status mycluster
```

#### Zero-egress ROSA HCP clusters

The Clusters API exposes the zero-egress marker as the string
`.properties.zero_egress == "true"` (not a top-level field or boolean). It is
not a valid server-side `search` field, so filter the returned items with `jq`.
For example, query ready ROSA HCP clusters in production and print cluster name,
ID, and OCP version:

```sh
OCM_URL=https://api.openshift.com ocm get /api/clusters_mgmt/v1/clusters \
  -p "search=state='ready' and product.id='rosa' and hypershift.enabled='true'" \
  -p size=3000 |
  jq -r '.items[] | select(.properties.zero_egress == "true") |
    [.name, .id, .version.raw_id] | @tsv' | sort
```

Adjust the requested size and paginate if the filtered cluster set exceeds it.
`version.raw_id` gives the plain OCP version (for example, `4.20.17`).

### CCS cluster AWS support-role access

For a CCS cluster, use Backplane to request temporary credentials for the cluster's
AWS support role. The command accepts an OCM cluster ID, external ID, or name; keep
the credentials in the shell and verify the resulting account and role:

```sh
eval "$(ocm backplane cloud credentials "${CLUSTER_ID}" -o env)"
aws sts get-caller-identity
```

This is distinct from `osdctl account cli`, which assumes
`OrganizationAccountAccessRole` for management-account access. Access depends on
Backplane authorization and the cluster's support-role configuration.

### Management-cluster AWS access

`ocm backplane cloud credentials` may not have the
`OrganizationAccountAccessRole` access needed for management-cluster AWS
investigations. Authenticate to the MC's payer account, then use `osdctl` to
assume that role. Management clusters may have a null `.aws.account_id`, so
derive it from the support role ARN:

```sh
PAYER_AWS_ACCOUNT="<payer-account-for-the-management-cluster-environment>"
eval "$(rh-aws-saml-login --output env "${PAYER_AWS_ACCOUNT}")"
AWS_ACCOUNT_ID=$(ocm describe cluster --json "${MC_ID}" |
  jq -r '.aws.sts.support_role_arn | split(":")[4]')
eval "$(osdctl account cli -i "${AWS_ACCOUNT_ID}" -r "${REGION}" -o env)"
aws sts get-caller-identity
```

### Stale ROSA VPC cleanup

Use the cleanup helper to remove stale, cluster-tagged VPC networking after confirming
that the ROSA cluster is deprovisioned. It scans the current AWS account and opted-in
regions; `all` means all discoverable ROSA-tagged VPCs, not every VPC in the account.
It skips clusters present in the currently configured OCM environment. Run the dry-run
first and review the VPCs/account before applying:

```sh
scripts/cleanup-cluster-aws-resources.sh <cluster-id|cluster-name|all>
scripts/cleanup-cluster-aws-resources.sh <cluster-id|cluster-name|all> --apply
```

The script requires AWS credentials for the target account and an authenticated OCM
session for the matching environment. `--apply` requires typing the exact account/VPC
count confirmation. It handles dedicated network stacks and VPC dependencies only;
unsupported resources (for example instances, unknown ENIs, peering, or transit-gateway
attachments) cause it to stop for manual review. It does not sweep IAM, S3, ACM, or
other non-network resources.

### Cluster Resources

```sh
# Add-ons
ocm list addons -c mycluster
ocm list addons -c mycluster --columns "id, name, state"

# Identity providers
ocm list idps -c mycluster

# Ingresses
ocm list ingresses -c mycluster

# Machine pools
ocm list machinepools -c mycluster

# Upgrade policies
ocm list upgradepolicies -c mycluster

# Users
ocm list users -c mycluster
```

#### Upgrade attribution (ROSA HCP)

While an upgrade policy exists, inspect its `schedule_type`, `upgrade_type`, and
`creation_timestamp`:

```sh
ocm get "/api/clusters_mgmt/v1/clusters/${CLUSTER_ID}/control_plane/upgrade_policies"
osdctl servicelog list -C "$CLUSTER_ID" --all-messages --internal -o json
```

Treat service-log `username` on user actions as evidence; `created_by` may only
identify the service that emitted the log. Completed policies may disappear. For
definitive requester attribution, correlate policy creation with OCM/API audit logs;
service logs alone may not identify who scheduled it.

### Create / Edit Resources

```sh
# Machine pool (pool ID is positional)
ocm create machinepool -c mycluster --instance-type m5.xlarge --replicas 2 mp-extra
ocm edit   machinepool -c mycluster --replicas 3 mp-extra

# IDP
ocm create idp -c mycluster --type github --name github-idp --client-id <id> --client-secret <secret> --organizations myorg

# Private ingress
ocm create ingress -c mycluster --private

# User access (username is positional)
ocm create user -c mycluster --group dedicated-admins alice

# Upgrade policy (interactive)
ocm create upgrade-policy -c mycluster
```

### Account & Org

```sh
ocm account status           # current account + subscription
ocm account orgs             # organizations the account belongs to
ocm account users            # users in the org
ocm account roles            # available roles

ocm list organization        # list organizations (supports -p search=...)
ocm list quota -c mycluster  # quota consumed by a cluster
ocm list region              # available cloud provider regions
ocm list versions            # supported OCP versions (default: stable channel)
ocm list versions --channel-group candidate
# Channel groups: stable (default), candidate, fast, eus, nightly
```

### Hibernate / Resume

```sh
ocm hibernate cluster mycluster
ocm resume    cluster mycluster
```

### Cluster Login (console / API)

```sh
ocm cluster login mycluster              # opens kubeconfig/browser login
ocm cluster login mycluster --console    # open web console in browser
ocm cluster login mycluster --token      # display API login token
```

### Raw REST (escape hatch)

Use `ocm get/post/patch/delete` for anything the named commands don't cover.
The path is relative to the API root (`https://api.openshift.com`). Before
POST/PATCH/DELETE, verify `ocm config get url`, resolve resource IDs, show the
target and payload, and get confirmation unless the user explicitly requested
the mutation.

```sh
# GET — browse or query any resource
ocm get /api/clusters_mgmt/v1/clusters | jq '.items[].id'
ocm get /api/clusters_mgmt/v1/clusters -p "search=name='mycluster'" | jq '.items[0]'
ocm get /api/clusters_mgmt/v1/clusters/<ID>
ocm get /api/clusters_mgmt/v1/clusters/<ID>/credentials
ocm get /api/clusters_mgmt/v1/clusters/<ID>/logs/install | jq -r '.content'
ocm get /api/clusters_mgmt/v1/clusters/<ID>/logs/uninstall | jq -r '.content'
ocm get /api/clusters_mgmt/v1/clusters/<ID>/addons
ocm get /api/clusters_mgmt/v1/clusters/<ID>/upgrade_policies
ocm get /api/accounts_mgmt/v1/subscriptions -p "search=cluster_id='<ID>'" | jq '.items[0]'
ocm get /api/accounts_mgmt/v1/organizations/<ORG_ID>/quota_cost | jq '.items'

# POST — create resources via JSON body
echo '{"name":"mp-2","instance_type":"m5.large","replicas":2}' | \
  ocm post /api/clusters_mgmt/v1/clusters/<ID>/machine_pools

# PATCH — update resources
echo '{"replicas":3}' | \
  ocm patch /api/clusters_mgmt/v1/clusters/<ID>/machine_pools/<MP_ID>

# DELETE
ocm delete /api/clusters_mgmt/v1/clusters/<ID>/machine_pools/<MP_ID>
```

### Tips & Gotchas

- **`--parameter search=`** uses SQL LIKE syntax: `%` wildcard, `=` exact, `and`/`or`.  
  Always quote the value: `-p "search=name like 'rosa-%'"`.
- **`--json`** on `describe cluster` dumps the full JSON struct; pipe to `jq`.
- **`--debug`** prints raw HTTP requests and responses — useful for discovering undocumented API paths.
- **`--columns`** on list commands accepts dot-path notation into the JSON struct (e.g. `cloud_provider.id`, `hypershift.enabled`).
- **`ocm token`** emits only the access token string — pipe directly into `Authorization: Bearer` headers for `curl` calls to the OCM API.
- **Env aliases** for `--url` / `ocm config set url`: `production` (default), `staging`, `integration`.
- **ID types**: OCM internal ID (alphanumeric, e.g. `1abc2def`), external ID (UUID), and display name are all accepted by most commands.  
  Use `ocm describe cluster --json <name> | jq '.id,.external_id'` to resolve them.
- **Misleading not-found errors**: An expired OCM session can make `ocm describe cluster` report that no subscription or cluster matches. Run `ocm whoami`; if authentication failed, log in and retry before concluding the cluster is absent.
- **Pagination**: `ocm list` commands paginate automatically. For bounded queries against large result sets, use `ocm get` with `-p "size=10"` and `-p "page=1"`.


