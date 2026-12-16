variable "costfluent_principal_arn" {
  description = "The Costfluent role your role trusts. Read it from data.costfluent_aws_provider_info.principal_arn."
  type        = string

  validation {
    condition     = can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.costfluent_principal_arn))
    error_message = "Must be an IAM role ARN."
  }
}

variable "external_id" {
  description = "Your Costfluent organization's external ID. Read it from data.costfluent_aws_provider_info.external_id; do not invent one."
  type        = string
  sensitive   = true

  validation {
    condition     = can(regex("^cf-[0-9a-f]{32}$", var.external_id))
    error_message = "Must be the external ID Costfluent issued: cf- followed by 32 hex characters."
  }
}

variable "cost_export_bucket_name" {
  description = "Bucket to create for the FOCUS 1.2 Data Export, in a management or standalone account, or the bucket you already have when cost_export_bucket_exists is true. Leave empty in a member account whose management account you do not connect: Costfluent reads its cost from Cost Explorer. A member of a management account you do connect needs no connection of its own, and Costfluent refuses one."
  type        = string
  default     = ""

  validation {
    condition     = var.cost_export_bucket_name == "" || can(regex("^[a-z0-9][a-z0-9.-]{1,61}[a-z0-9]$", var.cost_export_bucket_name))
    error_message = "Must be empty or a valid S3 bucket name."
  }
}

variable "cost_export_bucket_exists" {
  description = "true delivers the exports to cost_export_bucket_name, a bucket you already have in this account, instead of creating it. The module writes no bucket policy on it: for a new export it must already allow AWS Data Exports to deliver."
  type        = bool
  default     = false

  validation {
    condition     = !var.cost_export_bucket_exists || var.cost_export_bucket_name != ""
    error_message = "cost_export_bucket_exists needs cost_export_bucket_name, the bucket you already have."
  }
}

variable "cost_export_bucket_region" {
  description = "Region of the export bucket. The export itself always runs in us-east-1; an EU region keeps the delivered files in the EU."
  type        = string
  default     = "us-east-1"
}

variable "export_prefix" {
  description = "Prefix the exports are delivered under, and the only one the role may read objects in. Costfluent reads s3://<bucket>/<export_prefix>/<export_name>/."
  type        = string
  default     = "costfluent"

  # The same rule Costfluent holds the export_prefix setting to; no "*" means the read grant cannot
  # widen to the whole bucket.
  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)*$", var.export_prefix)) && !strcontains(var.export_prefix, "..")
    error_message = "May hold only letters, digits, '-', '_', '.' and '/', and no '..'."
  }
}

variable "cost_export_exists" {
  description = "true reads a FOCUS 1.2 Data Export you already deliver to s3://<cost_export_bucket_name>/<export_prefix>/<export_name>/ instead of creating one. It needs cost_export_bucket_exists, and the export must be FOCUS 1.2 with AWS columns, every column, daily or hourly."
  type        = bool
  default     = false

  validation {
    condition     = !var.cost_export_exists || var.cost_export_bucket_exists
    error_message = "cost_export_exists reads an export already in a bucket you have: set cost_export_bucket_exists = true too."
  }
}

variable "export_name" {
  description = "Name of the Data Export."
  type        = string
  default     = "costfluent-focus"

  validation {
    condition     = can(regex("^[A-Za-z0-9_-]{1,128}$", var.export_name))
    error_message = "May hold only letters, digits, '-' and '_'."
  }
}

variable "time_granularity" {
  description = "How finely the FOCUS export the module creates prices each line: DAILY, one row per line and day, or HOURLY, one per line and hour, which Costfluent can show hour by hour and which holds up to 24 times the rows in the bucket. Ignored when cost_export_exists is true."
  type        = string
  default     = "DAILY"

  validation {
    condition     = contains(["DAILY", "HOURLY"], var.time_granularity)
    error_message = "time_granularity must be DAILY or HOURLY."
  }
}

variable "carbon_export_name" {
  description = "Name of the carbon emissions Data Export, created beside the FOCUS export when cost_export_bucket_name is set. Creating it needs sustainability:GetCarbonFootprintSummary. Empty creates none."
  type        = string
  default     = "costfluent-carbon"

  validation {
    condition     = var.carbon_export_name == "" || can(regex("^[A-Za-z0-9_-]{1,128}$", var.carbon_export_name))
    error_message = "Must be empty or hold only letters, digits, '-' and '_'."
  }
}

variable "bedrock_caller_export_name" {
  description = "Name of the Amazon Bedrock caller Data Export (CUR 2.0 with caller identity, Bedrock rows only), created beside the FOCUS export when cost_export_bucket_name is set. Costfluent reads it to split Bedrock cost by the IAM role or user that called the model. Empty creates none."
  type        = string
  default     = "costfluent-bedrock-callers"

  validation {
    condition     = var.bedrock_caller_export_name == "" || can(regex("^[A-Za-z0-9_-]{1,128}$", var.bedrock_caller_export_name))
    error_message = "Must be empty or hold only letters, digits, '-' and '_'."
  }
}

variable "kubernetes_split_export" {
  description = "true creates a CUR 2.0 Data Export with split cost allocation data, named export_name plus \"-k8s\", beside the FOCUS export when cost_export_bucket_name is set, from which Costfluent shows Amazon EKS and Amazon ECS cost by cluster, namespace or ECS service. It delivers rows once split cost allocation data is turned on for EKS or ECS in the management account's Cost Management preferences; for ECS, services and tasks also need enableECSManagedTags and the aws:ecs:serviceName cost allocation tag activated. Off by default."
  type        = bool
  default     = false
  nullable    = false
}

variable "cloudwatch_metrics" {
  description = "true grants the role cloudwatch:GetMetricData, which reads every CloudWatch metric in the account; Costfluent calls it only for the metrics a member binds to a business metric. Off by default, so a role keeps exactly its cost reads until you opt in."
  type        = bool
  default     = false
  nullable    = false
}

variable "role_name" {
  description = "Name of the IAM role Costfluent assumes."
  type        = string
  default     = "CostfluentBillingRole"

  validation {
    condition     = can(regex("^[a-zA-Z0-9+=,.@_-]{1,64}$", var.role_name))
    error_message = "Must be a valid IAM role name (up to 64 characters)."
  }
}

variable "role_path" {
  description = "Path of the IAM role, for an organization whose guardrails require roles under one. The role ARN you give Costfluent then reads arn:<partition>:iam::<account>:role/<path><role_name>."
  type        = string
  default     = "/"
  nullable    = false

  # IAM's own path grammar: printable ASCII but space, between a leading and a trailing slash.
  validation {
    condition     = length(var.role_path) <= 512 && can(regex("^/([!-~]+/)?$", var.role_path))
    error_message = "Must start and end with '/', hold only printable ASCII characters but space, and be at most 512 characters."
  }
}

variable "role_permissions_boundary_arn" {
  description = "ARN of an IAM managed policy to set as the role's permissions boundary, for an organization whose guardrails require one on every role. A boundary only narrows the role: it must allow the role's own read permissions, or Costfluent's reads are denied. Null sets none."
  type        = string
  default     = null

  validation {
    condition     = var.role_permissions_boundary_arn == null || can(regex("^arn:aws[a-z-]*:iam::([0-9]{12}|aws):policy/.+$", var.role_permissions_boundary_arn))
    error_message = "Must be null or an IAM managed policy ARN: arn:<partition>:iam::<account ID, or aws for an AWS managed policy>:policy/<path><name>."
  }
}

variable "tags" {
  description = "Tags applied to every resource the module creates."
  type        = map(string)
  default     = {}
}
