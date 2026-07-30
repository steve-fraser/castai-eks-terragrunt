# CAST AI EKS onboarding — Terragrunt

Onboards an existing EKS cluster to CAST AI using the upstream registry modules
directly. There is **no custom Terraform in this repo** — no `.tf` files, no
wrapper modules, no `data` sources. Everything the original Terraform resolved
dynamically is hardcoded in `root.hcl`.

```
root.hcl              # shared locals + generated aws/castai providers
castai-iam/           # castai/eks-role-iam/castai  2.0.4
castai-cluster/       # castai/eks-cluster/castai  14.6.0
```

## Helm charts are installed by GitOps

`castai-cluster` runs with `install_helm_apps = false`, so Terraform creates
**only** the CAST AI registration resources. GitOps is responsible for
installing:

`castai-agent`, `castai-cluster-controller`, `castai-evictor` (+`evictor-ext`),
`castai-spot-handler`, `castai-pod-pinner`, `castai-workload-autoscaler`,
`castai-egressd`, `castai-live`, and Omni.

`install_omni` is explicitly `false`: unlike the other flags it is **not** gated
by `install_helm_apps`, so leaving it `true` would still pull in the
`castai/omni-cluster` module and install charts. `wait_for_cluster_ready` is
`false` because the readiness poll only passes once the agent and
cluster-controller are running, which now happens out of band.

Because nothing Helm-related is created, no `helm` or `kubernetes` provider is
configured and no kubeconfig / EKS endpoint / CA cert is needed.

## Before you apply: fill in the placeholders

Everything marked `REPLACE_ME` must be replaced. All of it lives in `root.hcl`
except the CAST AI user ARN, which is in `castai-iam/terragrunt.hcl`.

| Placeholder | Where it came from | How to get it |
| --- | --- | --- |
| `aws_account_id` | `data.aws_caller_identity.current` | `aws sts get-caller-identity --query Account --output text` |
| `cluster_name`, `cluster_region` | `var.*` | you know these |
| `vpc_id`, `subnet_ids`, `security_group_ids` | `data.aws_eks_cluster.existing_cluster.vpc_config[0]` | `aws eks describe-cluster --name <cluster> --region <region> --query 'cluster.resourcesVpcConfig'` |
| `castai_user_arn` | `castai_eks_user_arn` resource | see below |

`security_group_ids` is the original
`concat([cluster_security_group_id], tolist(security_group_ids))` flattened into
one list: put `clusterSecurityGroupId` first, then everything in
`securityGroupIds`.

### The `castai_user_arn` chicken-and-egg

The original config used two bare provider resources — `castai_eks_clusterid`
to register the cluster and get its ID, then `castai_eks_user_arn` to turn that
ID into an ARN. Bare resources can't exist here, and there is a genuine ordering
problem anyway: the ARN depends on the cluster being registered, but the cluster
module depends on the IAM role.

So register the cluster (CAST AI console, or the `castai-cluster` unit) and then
call the same endpoint the provider resource calls:

```sh
curl -s -H "X-API-Key: $CASTAI_API_TOKEN" \
  https://api.cast.ai/v1/kubernetes/external-clusters/<CLUSTER_ID>/assume-role-principal
```

Paste the resulting ARN into `castai-iam/terragrunt.hcl`.

`castai_eks_clusterid` itself was dropped: nothing referenced it, and
`castai/eks-cluster` registers the cluster itself and exposes `cluster_id` as an
output.

## Usage

```sh
export CASTAI_API_TOKEN=...        # read directly by the castai provider

terragrunt run --all init
terragrunt run --all plan
terragrunt run --all apply         # castai-iam first, then castai-cluster
```

State is local. The `dependency` block in `castai-cluster` handles both the
input wiring and the create/destroy ordering that `depends_on` used to provide.
It supplies mock IAM ARNs for `init`/`validate`/`plan` so the cluster unit can
be planned before the IAM unit exists — `apply` is deliberately excluded from
that list.

## Notes on the conversion

Two self-references in the original were impossible to express as Terragrunt
inputs:

- `default_node_configuration = module.castai_eks_cluster.castai_node_configurations["default"]`
  → `default_node_configuration_name = "default"`
- `node_templates[*].configuration_id = module.castai_eks_cluster.castai_node_configurations["default"]`
  → per-template `configuration_name = "default"`

The module prefers the `*_name` form and resolves it against its own
node-configuration map, so the behaviour is identical.

Node templates, constraints, custom labels/taints, `custom_priority` and
`autoscaler_settings` are carried over verbatim.
