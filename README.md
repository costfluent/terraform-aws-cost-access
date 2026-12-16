# terraform-aws-cost-access

Grants [Costfluent](https://costfluent.com) read-only access to an AWS account's cost data.

The module creates an IAM role that Costfluent's connector role assumes, proving intent with the
external ID Costfluent issues to your organization. In a management (or standalone) account it
also creates a private S3 bucket, a daily (or hourly) FOCUS 1.2 Data Export into it, a monthly carbon
emissions Data Export and a daily Amazon Bedrock caller Data Export beside it, which is what
Costfluent reads; or it delivers the exports to a
bucket you already have, or reads a FOCUS 1.2 export that bucket already receives
([A bucket you already have](#a-bucket-you-already-have)). In a member account whose management
account you do not connect, it creates only the role, and Costfluent reads the account's cost from
Cost Explorer. A member of a management account you do connect is covered by that connection: it
needs no module, and Costfluent refuses a second connection for it.

The same resources are available without Terraform as a CloudFormation template,
[`cloudformation/costfluent-aws.json`](cloudformation/costfluent-aws.json), which the Costfluent
console opens for you.

## Requirements

- Terraform >= 1.9 or OpenTofu >= 1.12, and the AWS provider >= 6.40.0, < 7.0.0.
- The `aws` provider configured for `us-east-1`: AWS Data Exports runs only there. The bucket can
  be elsewhere through `cost_export_bucket_region`.
- Permission to create IAM roles and, in a management account, S3 buckets and Data Exports. The
  carbon emissions export also needs `sustainability:GetCarbonFootprintSummary`; without it, set
  `carbon_export_name = ""` (in the template, `CreateCarbonExport` to `false`) to skip that export.

## Usage

The Costfluent provider's `costfluent_aws_provider_info` data source reads your organization's
external ID and the principal to trust; `costfluent_provider` then registers the connection. This
module does not embed the Costfluent provider, so no Costfluent token enters your AWS pipeline
unless you put one there.

```hcl
provider "aws" {
  region = "us-east-1"
}

data "costfluent_aws_provider_info" "this" {}

module "costfluent" {
  source  = "costfluent/cost-access/aws"
  version = "~> 0.6"

  costfluent_principal_arn = data.costfluent_aws_provider_info.this.principal_arn
  external_id              = data.costfluent_aws_provider_info.this.external_id
  cost_export_bucket_name  = "acme-costfluent-export" # omit in a member account
}

resource "costfluent_provider" "aws" {
  key          = "aws"
  display_name = "AWS"
  credentials  = module.costfluent.credentials
  settings     = module.costfluent.settings
}
```

`costfluent_provider` retries for up to three minutes while the new role propagates through IAM.

Without the Costfluent provider, copy the principal ARN and external ID from the Costfluent console
(**Connect AWS → Other ways to connect → Terraform**), apply, and paste `credentials_json` and
the bucket into the console.

## Inputs

| Name | Description | Type | Default |
|------|-------------|------|---------|
| `costfluent_principal_arn` | The Costfluent role your role trusts. | `string` | required |
| `external_id` | Your Costfluent organization's external ID (`cf-` and 32 hex characters). | `string` | required |
| `cost_export_bucket_name` | Bucket to create for the export, or the one you already have. Empty in a member account. | `string` | `""` |
| `cost_export_bucket_exists` | `true` delivers to `cost_export_bucket_name`, a bucket you already have, instead of creating it. | `bool` | `false` |
| `cost_export_bucket_region` | Region of the export bucket; an EU region keeps the files in the EU. | `string` | `"us-east-1"` |
| `export_prefix` | Prefix the exports are delivered under, and the only one the role reads objects in. | `string` | `"costfluent"` |
| `export_name` | Name of the Data Export, or of the one you already have. | `string` | `"costfluent-focus"` |
| `cost_export_exists` | `true` reads a FOCUS 1.2 export the bucket already receives instead of creating one; needs `cost_export_bucket_exists`. | `bool` | `false` |
| `time_granularity` | `DAILY` or `HOURLY`: how finely the FOCUS export the module creates prices each line. Hourly holds up to 24 times the rows. | `string` | `"DAILY"` |
| `carbon_export_name` | Name of the carbon emissions Data Export. Empty creates none. | `string` | `"costfluent-carbon"` |
| `bedrock_caller_export_name` | Name of the Amazon Bedrock caller Data Export. Empty creates none. | `string` | `"costfluent-bedrock-callers"` |
| `kubernetes_split_export` | `true` creates the Kubernetes split Data Export, `export_name` plus `-k8s`, from which Costfluent shows Amazon EKS and Amazon ECS cost by cluster, namespace or service. | `bool` | `false` |
| `cloudwatch_metrics` | `true` grants `cloudwatch:GetMetricData`, which reads every CloudWatch metric in the account; Costfluent calls it only for the metrics a member binds to a business metric. | `bool` | `false` |
| `role_name` | Name of the IAM role. | `string` | `"CostfluentBillingRole"` |
| `role_path` | Path of the IAM role, for guardrails that require one; the role ARN carries it. | `string` | `"/"` |
| `role_permissions_boundary_arn` | IAM managed policy set as the role's permissions boundary; it must allow the role's reads. Null sets none. | `string` | `null` |
| `tags` | Tags applied to every resource. | `map(string)` | `{}` |

## Outputs

| Name | Description |
|------|-------------|
| `credentials` | `role_arn`, for `costfluent_provider`. |
| `credentials_json` | The same map as JSON, for the Costfluent console. |
| `settings` | `export_bucket`, `export_bucket_region`, `export_prefix`, `export_name` and, when those exports exist, `carbon_export_name` and `bedrock_export_name`; empty in a member account. |
| `role_arn` | ARN of the role Costfluent assumes. |
| `account_id` | Account the role was created in, to confirm you targeted the right one. |

None of these authenticates. Access is the role's trust in Costfluent's principal together with
your organization's external ID, and Costfluent adds the external ID itself.

## Permissions granted

| Action | Resource | Why |
|---|---|---|
| `ce:GetCostAndUsage` | `*` | History before the export's first delivery, accounts with no export, and the monthly control total. |
| `ce:GetReservationUtilization` | `*` | The Reserved Instances the account holds, with their utilisation and end dates, read daily into **Commitments**. |
| `ce:GetSavingsPlansUtilizationDetails` | `*` | The Savings Plans the account holds, with their utilisation and end dates, read daily into **Commitments**. |
| `organizations:ListAccounts` | `*` | Which member accounts a management account's cost covers. |
| `cost-optimization-hub:ListRecommendations` | `*` | The rightsizing, idle, upgrade and commitment purchase recommendations Cost Optimization Hub computes, read daily into **Savings**. |
| `cost-optimization-hub:ListEnrollmentStatuses` | `*` | Whether the account is enrolled in Cost Optimization Hub, so a hub that is not turned on shows as the step that turns it on rather than as a refused permission. |
| `billing:GetCredits` | `*` | The credits AWS has granted the account, or in a management account its organization, with their remaining amounts and expiry, read daily into the connection's **Credits** card. |
| `cloudwatch:GetMetricData` | `*` | Daily aggregates of the CloudWatch metrics a member binds to a business metric, one call a day per binding; only when `cloudwatch_metrics` is true. |
| `s3:ListBucket` | the export bucket | Finds the export's delivery for each month. |
| `s3:GetObject` | the export bucket's objects under `export_prefix` (`costfluent/` by default) | Reads that delivery. |

Cost Explorer, Organizations, Cost Optimization Hub and `billing:GetCredits` have no resource-level
permissions, so `*` is the only resource those APIs accept; it grants no access to any resource in
the account. `billing:GetCredits` only reads the credits: the role cannot redeem one
(`billing:RedeemCredits`) or change anything in billing. A role from an earlier version lacks it and
keeps working, with Costfluent counting the credits you enter in Costfluent instead; applying this
version adds it. The S3 grant exists only
when the module is given an export bucket. The role reads object contents only under the export's
prefix, `export_prefix`; it lists the whole bucket, which shows key names but not contents, because
S3 tells a role that may list the bucket that a month not yet delivered is missing (404) rather than
forbidden (403), and Costfluent reads Cost Explorer for that month instead. On a bucket you share
with other tools, the role therefore sees their key names, never their files. `cloudwatch:GetMetricData`
is granted only when `cloudwatch_metrics` is true; classic CloudWatch metrics have no resource-level
permissions, so `*` is the only resource it accepts, and it reads every metric in the account, which
is why it is off by default. Costfluent calls it only for the metrics a member binds to a business
metric, and a role without it keeps every other read. The role is assumable only by the principal in
`costfluent_principal_arn`, and only with your organization's external ID.

## The exports

- **Table:** `FOCUS_1_2_AWS`, every column, daily granularity (hourly with
  `time_granularity = "HOURLY"`, up to 24 times the rows), CSV with GZIP, overwritten per billing
  period, under `export_prefix` (`costfluent` by default), the only prefix the role may read
  objects in.
- **Carbon:** `CARBON_EMISSIONS`, every column, Parquet, in the same bucket and prefix, so the role
  needs no further permission. AWS publishes each month's provider-reported estimates by the 21st
  of the next month and delivers history back to January 2022 on the first delivery. Applying this
  version over an earlier one adds the export; `carbon_export_name = ""` leaves it out.
- **Bedrock callers:** `COST_AND_USAGE_REPORT` (CUR 2.0) with caller identity (IAM principal) and
  resource IDs, daily, CSV with GZIP, only the rows of Amazon Bedrock's model offers and only the
  columns that split them by caller, in the same bucket and prefix, so the role needs no further
  permission. Costfluent splits the FOCUS export's Bedrock cost by the IAM role or user that made
  the calls; the FOCUS export stays the source of every amount. AWS fills the caller from
  2026-04-08. A table configuration cannot change once an export exists, so applying this version
  over an earlier one adds a new export, and Costfluent learns its name from the `settings` output;
  `bedrock_caller_export_name = ""` leaves it out.
- **Kubernetes split:** with `kubernetes_split_export = true` (in the template,
  `CreateKubernetesSplitExport`), `COST_AND_USAGE_REPORT` (CUR 2.0) with split cost allocation data
  and resource IDs, daily, CSV with GZIP, only the rows of Amazon EKS pods and Amazon ECS tasks on EC2
  and Fargate and only the columns that place them, named `export_name` plus `-k8s` (so
  `export_name` may hold at most 124 characters) in the same bucket and prefix, so the role needs no
  further permission. Costfluent shows each cluster's instance cost by namespace or ECS service with
  the unused part as idle capacity, beside the EC2 rows it divides and never added to them. It
  delivers rows only once split cost allocation data is turned on for Amazon EKS or Amazon ECS in the
  management account's Cost Management preferences, from that month on; for ECS, services and tasks
  also need `enableECSManagedTags` and the `aws:ecs:serviceName` cost allocation tag activated.
  Costfluent derives the export's name from `export_name`, so it needs no new setting.
- **Bucket:** when the module creates it, private, public access blocked, SSE-S3, TLS required,
  and no expiry, so a later backfill still finds past months. Only AWS Data Exports may write to it.
- **Timing:** AWS delivers the first export within 24 to 72 hours. Until then, and for months before
  the export existed, Costfluent reads Cost Explorer. AWS can backfill up to 14 months of history
  into the export through a Billing support case.
- **Cost:** reading the export from Costfluent is S3 data transfer out on your bill; a daily export
  is typically megabytes a month.

## A bucket you already have

Set `cost_export_bucket_exists = true` with `cost_export_bucket_name` and
`cost_export_bucket_region` naming a bucket in the account the module runs in (see
[`examples/existing-bucket`](examples/existing-bucket)). The module then creates the role, its read
grant and the exports, and no bucket: it changes nothing on the bucket, its policy included, because
a bucket policy is one document and writing it would replace every statement already there.

- **A new export there** needs the bucket's policy to let AWS Data Exports deliver. A bucket that
  already receives a Data Export from this account has it; otherwise merge this statement into the
  bucket's policy before applying, with your bucket and account id:

  ```json
  {
    "Sid": "AllowDataExportsDelivery",
    "Effect": "Allow",
    "Principal": { "Service": ["billingreports.amazonaws.com", "bcm-data-exports.amazonaws.com"] },
    "Action": ["s3:PutObject", "s3:GetBucketPolicy"],
    "Resource": ["arn:aws:s3:::<bucket>", "arn:aws:s3:::<bucket>/*"],
    "Condition": {
      "StringEquals": { "aws:SourceAccount": "<account id>" },
      "StringLike": {
        "aws:SourceArn": [
          "arn:aws:cur:us-east-1:<account id>:definition/*",
          "arn:aws:bcm-data-exports:us-east-1:<account id>:export/*"
        ]
      }
    }
  }
  ```

- **An export already there** is read instead with `cost_export_exists = true` and its name in
  `export_name`. Costfluent reads `s3://<bucket>/<export_prefix>/<export_name>/`, so it must be a
  FOCUS 1.2 export with AWS columns (`FOCUS_1_2_AWS`), every column, daily or hourly, CSV with GZIP,
  delivered under that path. The carbon emissions and Bedrock caller exports are still created
  beside it unless `carbon_export_name = ""` and `bedrock_caller_export_name = ""`.
- **The bucket** must not be encrypted with a customer-managed KMS key: the role has no
  `kms:Decrypt`. A wrong region or a bucket policy that denies the role shows in Costfluent's Test
  connection, naming the bucket and region it could not read.

## Organization guardrails

Where a service control policy requires every new role to carry a permissions boundary or sit under
a path, set `role_permissions_boundary_arn` to the boundary policy and `role_path` to the path, such
as `/costfluent/`. A boundary only narrows the role: it must allow every action under
[Permissions granted](#permissions-granted), or Costfluent's reads are denied while the apply
succeeds. A path becomes part of the role ARN, `arn:aws:iam::<account>:role/costfluent/<role_name>`,
which the `credentials` output already carries and Costfluent accepts as it is.

## Upgrading from 0.1.x

0.2.0 is breaking. `costfluent_account_id` is replaced by `costfluent_principal_arn`, the trust
names one Costfluent role rather than a whole account, `external_id` must be the value Costfluent
issued to your organization, `ce:ListCostAllocationTags` is no longer granted, and `credentials`
no longer carries `external_id`. `max_session_duration` is gone: chained sessions last an hour.

## Security

- Nothing here is a long-lived key. Every session Costfluent assumes is temporary.
- `terraform destroy` removes the role and revokes Costfluent's access. The bucket and export go
  with it unless S3 refuses to delete a non-empty bucket, which keeps your history.

## License

MIT — see [LICENSE](LICENSE).
