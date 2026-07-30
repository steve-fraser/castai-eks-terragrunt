# AWS IAM policies, role and instance profile that let CAST AI manage the
# cluster. Was: module "castai_eks_role_iam".

include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  root = read_terragrunt_config(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "tfr:///castai/eks-role-iam/castai?version=2.0.4"
}

inputs = {
  aws_account_id     = local.root.locals.aws_account_id
  aws_cluster_region = local.root.locals.cluster_region
  aws_cluster_name   = local.root.locals.cluster_name
  aws_cluster_vpc_id = local.root.locals.vpc_id

  # Was: castai_eks_user_arn.castai_user_arn.arn, which depended on
  # castai_eks_clusterid.cluster_id.id. Both are bare provider resources, so
  # they cannot exist here — the value is hardcoded instead.
  #
  # To obtain it, register the cluster with CAST AI and then call the same
  # endpoint the provider resource calls:
  #
  #   curl -s -H "X-API-Key: $CASTAI_API_TOKEN" \
  #     https://api.cast.ai/v1/kubernetes/external-clusters/<CLUSTER_ID>/assume-role-principal
  #
  # <CLUSTER_ID> is the CAST AI cluster id, visible in the console URL or via
  # GET /v1/kubernetes/external-clusters.
  castai_user_arn = "REPLACE_ME_CASTAI_USER_ARN" # TODO: replace

  create_iam_resources_per_cluster = true
}
