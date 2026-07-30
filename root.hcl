# Root Terragrunt configuration.
#
# Every value that the original Terraform resolved via a `data` source is
# hardcoded here instead, so that no custom Terraform is required. Replace the
# REPLACE_ME placeholders before applying.
#
# Handy lookups:
#   aws sts get-caller-identity --query Account --output text
#   aws eks describe-cluster --name <cluster> --region <region> \
#     --query 'cluster.resourcesVpcConfig'

locals {
  # was: data.aws_caller_identity.current.account_id
  aws_account_id = "REPLACE_ME_ACCOUNT_ID" # TODO: replace

  # was: var.cluster_region / var.cluster_name
  cluster_region = "us-east-1"               # TODO: replace
  cluster_name   = "REPLACE_ME_CLUSTER_NAME" # TODO: replace

  # was: data.aws_eks_cluster.existing_cluster.vpc_config[0].vpc_id
  vpc_id = "vpc-REPLACE_ME" # TODO: replace

  # was: data.aws_eks_cluster.existing_cluster.vpc_config[0].subnet_ids
  subnet_ids = [
    "subnet-REPLACE_ME_A", # TODO: replace
    "subnet-REPLACE_ME_B",
  ]

  # was: concat(
  #   [data.aws_eks_cluster.existing_cluster.vpc_config[0].cluster_security_group_id],
  #   tolist(data.aws_eks_cluster.existing_cluster.vpc_config[0].security_group_ids)
  # )
  # Flattened into a single hardcoded list: cluster SG first, then the
  # additional SGs.
  security_group_ids = [
    "sg-REPLACE_ME_CLUSTER_SG", # TODO: replace (vpc_config.clusterSecurityGroupId)
    "sg-REPLACE_ME_ADDITIONAL", # TODO: replace (vpc_config.securityGroupIds)
  ]

  # was: var.tags
  tags = {}

  # was: var.castai_api_token. Not defined as a local: the castai provider picks
  # CASTAI_API_TOKEN up from the environment, and the module only consumes the
  # token for Helm values / the readiness poll / Omni — all disabled here.

  # was: var.delete_nodes_on_disconnect
  delete_nodes_on_disconnect = false
}

# Provider configuration for every unit.
#
# Only `aws` and `castai` are configured. The eks-cluster module also declares
# `helm` and `null` in required_providers, so Terraform downloads them, but with
# install_helm_apps = false no helm resources exist and the provider needs no
# configuration (and therefore no kubeconfig / EKS endpoint / CA cert).
generate "providers" {
  path      = "providers_generated.tf"
  if_exists = "overwrite_terragrunt"
  contents  = <<-EOF
    provider "aws" {
      region = "${local.cluster_region}"
    }

    provider "castai" {
      # api_token is intentionally omitted: the provider reads CASTAI_API_TOKEN
      # from the environment itself, so the secret is never written to disk in
      # the generated .tf file.
    }
  EOF
}

# Note: no `required_providers` is generated here. Each registry module is used
# directly as the root module and already declares its own required_providers
# in versions.tf; generating a second one is a "Duplicate required providers
# configuration" error.
