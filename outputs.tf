# The field names are the contract Costfluent validates against: the credential fields it requires
# of an AWS connection and the optional settings it accepts.
# Renaming one here breaks every connection made with this module, and Costfluent's own build checks
# both. Neither authenticates: access comes from the role's trust in Costfluent's principal
# and your organization's external ID, which Costfluent adds itself.
locals {
  credentials = {
    role_arn = aws_iam_role.costfluent.arn
  }

  settings = local.create_export ? {
    export_bucket        = var.cost_export_bucket_name
    export_bucket_region = var.cost_export_bucket_region
    export_prefix        = var.export_prefix
    export_name          = var.export_name
    carbon_export_name   = local.create_carbon_export ? var.carbon_export_name : null
    bedrock_export_name  = local.create_bedrock_caller_export ? var.bedrock_caller_export_name : null
  } : {}
}

output "credentials" {
  description = "Credential fields for costfluent_provider."
  value       = local.credentials
}

output "credentials_json" {
  description = "The same credentials as a JSON object, for the Costfluent console."
  value       = jsonencode(local.credentials)
}

output "settings" {
  description = "Settings for costfluent_provider: where the FOCUS, carbon and Bedrock caller exports land. Empty in a member account."
  # A setting the module did not create is left out rather than sent empty.
  value = { for key, value in local.settings : key => value if value != null }
}

output "role_arn" {
  description = "ARN of the role Costfluent assumes."
  value       = aws_iam_role.costfluent.arn
}

output "account_id" {
  description = "Account the role was created in, to confirm you targeted the right one."
  value       = data.aws_caller_identity.current.account_id
}
