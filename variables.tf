variable "destination_account_id" {
  description = "AWS account that owns the destination buckets (the LabLabs portal collection account)."
  type        = string
  default     = "284657666203"

  validation {
    condition     = can(regex("^[0-9]{12}$", var.destination_account_id))
    error_message = "destination_account_id must be a 12-digit AWS account id."
  }
}

variable "billable_bucket" {
  description = "Destination bucket of the billable export. Defaults to portal-billable-prod-<destination_account_id>-data-exports."
  type        = string
  default     = null
}

variable "chargeback_bucket" {
  description = "Destination bucket of the chargeback export. Defaults to portal-chargeback-prod-<destination_account_id>-data-exports."
  type        = string
  default     = null
}

variable "bucket_region" {
  description = "Region of the destination buckets."
  type        = string
  default     = "us-east-1"
}

variable "billable_billing_view_arn" {
  description = "Billing view of the billable export. Defaults to the primary billing view of this account (the actual AWS bill)."
  type        = string
  default     = null
}

variable "chargeback_billing_view_arn" {
  description = "AWS Billing Conductor billing view (arn:aws:billing::<account>:billingview/billing-group-<id>) of the chargeback export. Leave null to create only the billable export. List the views with: aws billing list-billing-views --region us-east-1"
  type        = string
  default     = null

  validation {
    condition     = var.chargeback_billing_view_arn == null || can(regex("^arn:aws[a-z-]*:billing::[0-9]{12}:billingview/.+$", var.chargeback_billing_view_arn))
    error_message = "chargeback_billing_view_arn must be a billing view ARN (arn:aws:billing::<account>:billingview/...)."
  }
}

variable "resource_prefix" {
  description = "Prefix of the export names (<prefix>-cur2, <prefix>-chargeback-cur2). The portal looks for the default; change it only when LabLabs asks you to."
  type        = string
  default     = "portal"
}

variable "enable_scad" {
  description = "Include Split Cost Allocation Data in the billable export. The chargeback export never has it: AWS rejects it on Billing Conductor views. Changing it replaces the billable export, which loses its backfilled history."
  type        = bool
  default     = true
}

variable "time_granularity" {
  description = "Time granularity of both exports. Changing it replaces the exports, which loses their backfilled history."
  type        = string
  default     = "HOURLY"

  validation {
    condition     = contains(["HOURLY", "DAILY", "MONTHLY"], var.time_granularity)
    error_message = "time_granularity must be HOURLY, DAILY or MONTHLY."
  }
}

variable "create_service_linked_role" {
  description = "Create the AWSServiceRoleForBCMDataExports service-linked role. Set to false when the account already has it (it does once any Data Export was created there)."
  type        = bool
  default     = true
}

variable "cost_history_principal_arn" {
  description = "IAM role of the LabLabs portal allowed to assume the read-only Cost Explorer role portal-cost-history-readonly. Set it together with cost_history_external_id; leave both null to create no role."
  type        = string
  default     = null

  validation {
    condition     = var.cost_history_principal_arn == null || can(regex("^arn:aws[a-z-]*:iam::[0-9]{12}:role/.+$", var.cost_history_principal_arn))
    error_message = "cost_history_principal_arn must be an IAM role ARN (arn:aws:iam::<account>:role/...)."
  }
}

variable "cost_history_external_id" {
  description = "sts:ExternalId the portal must present to assume the cost history role: the tenant id LabLabs gives you, a lower-case UUID."
  type        = string
  default     = null

  validation {
    condition     = var.cost_history_external_id == null || can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.cost_history_external_id))
    error_message = "cost_history_external_id must be a lower-case UUID."
  }
}

variable "tags" {
  description = "Tags for the exports and the cost history role."
  type        = map(string)
  default     = {}
}
