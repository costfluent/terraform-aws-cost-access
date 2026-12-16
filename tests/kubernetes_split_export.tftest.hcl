mock_provider "aws" {
  override_data {
    target = data.aws_partition.current
    values = {
      partition = "aws"
    }
  }

  override_data {
    target = data.aws_region.current
    values = {
      region = "us-east-1"
    }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = {
      account_id = "123456789012"
    }
  }
}

variables {
  costfluent_principal_arn = "arn:aws:iam::123456789012:role/costfluent-connector"
  external_id              = "cf-0123456789abcdef0123456789abcdef"
  cost_export_bucket_name  = "acme-finops"
}

# Applied against the mock provider because the next run reads its settings: OpenTofu 1.12 leaves the
# outputs of a planned run unknown to later runs.
run "the_split_export_is_off_by_default" {
  command = apply

  assert {
    condition     = length(aws_bcmdataexports_export.kubernetes_split) == 0
    error_message = "The Kubernetes split export must be created only when kubernetes_split_export is true."
  }
}

run "the_split_export_lands_beside_the_focus_export_under_its_name" {
  command = plan

  variables {
    kubernetes_split_export = true
    export_prefix           = "billing"
    # OpenTofu 1.12 resolves a run's output only in a variables block, never in an assert condition.
    settings_without_split_export = run.the_split_export_is_off_by_default.settings
  }

  assert {
    condition     = aws_bcmdataexports_export.kubernetes_split[0].export[0].name == "costfluent-focus-k8s"
    error_message = "The split export must be named export_name plus -k8s, the name Costfluent derives for it."
  }

  assert {
    condition = alltrue([
      for field in ["s3_bucket", "s3_prefix", "s3_region"] :
      aws_bcmdataexports_export.kubernetes_split[0].export[0].destination_configurations[0].s3_destination[0][field] == aws_bcmdataexports_export.focus[0].export[0].destination_configurations[0].s3_destination[0][field]
    ])
    error_message = "The split export must land in the FOCUS export's bucket, prefix and region, which the role already reads."
  }

  assert {
    condition = jsonencode(aws_bcmdataexports_export.kubernetes_split[0].export[0].data_query[0].table_configurations) == jsonencode({
      COST_AND_USAGE_REPORT = {
        TIME_GRANULARITY                      = "DAILY"
        INCLUDE_RESOURCES                     = "TRUE"
        INCLUDE_IAM_PRINCIPAL_DATA            = "FALSE"
        INCLUDE_SPLIT_COST_ALLOCATION_DATA    = "TRUE"
        INCLUDE_MANUAL_DISCOUNT_COMPATIBILITY = "FALSE"
      }
    })
    error_message = "The split export must include resource IDs and split cost allocation data, daily."
  }

  assert {
    condition = alltrue([
      for operation in ["EKSPod-EC2", "ECSTask-EC2", "FargatePod", "FargateTask"] :
      strcontains(aws_bcmdataexports_export.kubernetes_split[0].export[0].data_query[0].query_statement, "'${operation}'")
    ])
    error_message = "The split export must keep the rows of EKS pods and ECS tasks, on EC2 and on Fargate."
  }

  assert {
    condition     = keys(output.settings) == keys(var.settings_without_split_export)
    error_message = "The split export adds no setting: Costfluent derives its name from the FOCUS export's."
  }
}

run "a_member_account_creates_no_split_export" {
  command = plan

  variables {
    kubernetes_split_export = true
    cost_export_bucket_name = ""
  }

  assert {
    condition     = length(aws_bcmdataexports_export.kubernetes_split) == 0
    error_message = "Without an export bucket there is no FOCUS export to put the split export beside."
  }
}

run "an_export_name_too_long_for_the_suffix_is_refused" {
  command = plan

  variables {
    kubernetes_split_export = true
    export_name             = join("", [for i in range(125) : "f"])
  }

  expect_failures = [aws_bcmdataexports_export.kubernetes_split]
}
