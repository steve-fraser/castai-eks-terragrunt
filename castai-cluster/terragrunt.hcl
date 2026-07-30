# CAST AI cluster registration, node configurations, node templates and
# autoscaler policy. Was: module "castai_eks_cluster".
#
# The Helm charts are NOT installed here — GitOps owns them. See the
# "GitOps boundary" block below.

include "root" {
  path = find_in_parent_folders("root.hcl")
}

locals {
  root = read_terragrunt_config(find_in_parent_folders("root.hcl"))
}

terraform {
  source = "tfr:///castai/eks-cluster/castai?version=14.6.0"
}

# Was: depends_on = [module.castai_eks_role_iam]. The dependency block gives
# both the input wiring and the correct create/destroy ordering.
dependency "iam" {
  config_path = "../castai-iam"

  mock_outputs = {
    role_arn             = "arn:aws:iam::000000000000:role/mock-castai-role"
    instance_profile_arn = "arn:aws:iam::000000000000:instance-profile/mock-castai-instance-profile"
  }
  # "init" is included so this unit can be initialised before castai-iam has
  # been applied. "apply" is deliberately absent: a real apply must use the
  # real role/instance-profile ARNs.
  mock_outputs_allowed_terraform_commands = ["init", "validate", "plan"]
}

inputs = {

  # castai_api_token is deliberately not passed. The module only uses it for
  # Helm chart values, the readiness poll and Omni — all disabled below — so
  # passing it would only put the secret into state for no benefit. The provider
  # itself authenticates via the CASTAI_API_TOKEN environment variable.

  aws_account_id     = local.root.locals.aws_account_id
  aws_cluster_region = local.root.locals.cluster_region
  aws_cluster_name   = local.root.locals.cluster_name

  aws_assume_role_arn        = dependency.iam.outputs.role_arn
  delete_nodes_on_disconnect = local.root.locals.delete_nodes_on_disconnect

  # ---------------------------------------------------------------------------
  # GitOps boundary
  #
  # install_helm_apps = false makes the module create only the CAST AI cluster
  # registration resources; all 23 helm_release resources and the
  # wait_for_cluster null_resource are skipped.
  #
  # install_omni is deliberately false as well: it is NOT gated by
  # install_helm_apps, so leaving it true would still pull in the
  # castai/omni-cluster module, which installs its own Helm charts and requires
  # helm + kubernetes providers.
  #
  # The remaining install_* flags are no-ops while install_helm_apps is false;
  # they are set explicitly so this file does not imply Terraform installs them.
  #
  # wait_for_cluster_ready is false because the readiness poll only succeeds
  # once castai-agent and castai-cluster-controller are running, which now
  # happens out-of-band via GitOps.
  # ---------------------------------------------------------------------------
  install_helm_apps           = false
  install_omni                = false
  install_live                = false
  install_workload_autoscaler = false
  install_egressd             = false
  wait_for_cluster_ready      = false

  # Was: default_node_configuration = module.castai_eks_cluster.castai_node_configurations["default"]
  # That self-reference is impossible in Terragrunt inputs. The module resolves
  # this name against its own node_configurations map instead.
  default_node_configuration_name = "default"

  node_configurations = {
    default = {
      subnets              = local.root.locals.subnet_ids
      tags                 = local.root.locals.tags
      security_groups      = local.root.locals.security_group_ids
      instance_profile_arn = dependency.iam.outputs.instance_profile_arn
    }
  }

  node_templates = {
    default_by_castai = {
      name = "default-by-castai"
      # Was: configuration_id = module.castai_eks_cluster.castai_node_configurations["default"]
      configuration_name = "default"
      is_default         = true
      is_enabled         = true
      should_taint       = false

      constraints = {
        on_demand          = true
        spot               = false
        use_spot_fallbacks = false

        enable_spot_diversity                       = false
        spot_diversity_price_increase_limit_percent = 20

        spot_interruption_predictions_enabled = false
        spot_interruption_predictions_type    = "aws-rebalance-recommendations"
      }
    }

    example_spot_template = {
      configuration_name = "default"
      is_enabled         = true
      should_taint       = true

      custom_labels = {
        custom-label-key-1 = "custom-label-value-1"
        custom-label-key-2 = "custom-label-value-2"
      }

      custom_taints = [
        {
          key   = "custom-taint-key-1"
          value = "custom-taint-value-1"
        },
        {
          key   = "custom-taint-key-2"
          value = "custom-taint-value-2"
        },
      ]

      constraints = {
        fallback_restore_rate_seconds = 1800
        spot                          = true
        use_spot_fallbacks            = true
        min_cpu                       = 4
        max_cpu                       = 100
        instance_families = {
          exclude = ["m5"]
        }
        is_gpu_only = false

        # Optional: define custom priority for instances selection.
        #
        # 1. Prioritize C5a and C5ad spot instances above all else, regardless of price.
        # 2. If C5a is not available, try C6a family.
        custom_priority = [
          {
            instance_families = ["c5a", "c5ad"]
            spot              = true
          },
          {
            instance_families = ["c6a"]
            spot              = true
          },
          # 3. instances not matching any of custom priority groups will be tried after
          # nothing matches from priority groups.
        ]
      }
    }
  }

  # Autoscaling & evictor settings
  autoscaler_settings = {
    enabled                                 = false
    is_scoped_mode                          = false
    node_templates_partial_matching_enabled = false

    unschedulable_pods = {
      enabled = false
    }

    node_downscaler = {
      enabled = false

      empty_nodes = {
        enabled = false
      }

      evictor = {
        enabled                   = false
        aggressive_mode           = false
        cycle_interval            = "60s"
        node_grace_period_minutes = 10
        scoped_mode               = false
      }
    }

    cluster_limits = {
      enabled = false

      cpu = {
        max_cores = 20
        min_cores = 1
      }

      spot_backups = {
        enabled                          = false
        spot_backup_restore_rate_seconds = 1800
      }
    }
  }
}
