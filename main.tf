# CUR 2.0 exports (AWS BCM Data Exports) for the LabLabs client portal, created in
# the organization's management (payer) account and written straight into the
# portal's buckets:
#
#   billable   -> primary billing view: the actual AWS bill
#   chargeback -> AWS Billing Conductor pro-forma view: what the customer sees
#
# Optionally also the read-only Cost Explorer role the portal uses to fill in cost
# history. It creates the same resources as the portal's CloudFormation setup
# (setup-client-cur2.sh), so use one or the other in an account, never both.

data "aws_caller_identity" "current" {}

data "aws_partition" "current" {}

locals {
  account_id = data.aws_caller_identity.current.account_id
  partition  = data.aws_partition.current.partition

  billable_bucket   = coalesce(var.billable_bucket, "portal-billable-prod-${var.destination_account_id}-data-exports")
  chargeback_bucket = coalesce(var.chargeback_bucket, "portal-chargeback-prod-${var.destination_account_id}-data-exports")

  billable_billing_view_arn = coalesce(
    var.billable_billing_view_arn,
    "arn:${local.partition}:billing::${local.account_id}:billingview/primary",
  )

  billable_export_name   = "${var.resource_prefix}-cur2"
  chargeback_export_name = "${var.resource_prefix}-chargeback-cur2"

  # Every export of this account lands under this prefix; AWS appends the export name.
  s3_prefix = "cur2/${local.account_id}"

  create_chargeback   = var.chargeback_billing_view_arn != null
  create_cost_history = var.cost_history_principal_arn != null && var.cost_history_external_id != null
}

# CreateExport is refused until this role exists.
resource "aws_iam_service_linked_role" "bcm_data_exports" {
  count = var.create_service_linked_role ? 1 : 0

  aws_service_name = "bcm-data-exports.amazonaws.com"
}

# A new IAM role takes a few seconds to become visible to BCM Data Exports.
resource "time_sleep" "service_linked_role" {
  count = var.create_service_linked_role ? 1 : 0

  create_duration = "15s"

  depends_on = [aws_iam_service_linked_role.bcm_data_exports]
}

resource "aws_bcmdataexports_export" "billable" {
  export {
    name        = local.billable_export_name
    description = "CUR 2.0 billable export (primary billing view)"

    data_query {
      query_statement = var.enable_scad ? local.cur2_scad_query : local.cur2_query

      table_configurations = {
        COST_AND_USAGE_REPORT = {
          TIME_GRANULARITY                      = var.time_granularity
          INCLUDE_RESOURCES                     = "TRUE"
          INCLUDE_MANUAL_DISCOUNT_COMPATIBILITY = "FALSE"
          INCLUDE_SPLIT_COST_ALLOCATION_DATA    = var.enable_scad ? "TRUE" : "FALSE"
          BILLING_VIEW_ARN                      = local.billable_billing_view_arn
        }
      }
    }

    destination_configurations {
      s3_destination {
        s3_bucket = local.billable_bucket
        # Without the owner, BCM cannot verify a bucket in another account and
        # CreateExport fails with "S3 bucket permission validation failed".
        s3_bucket_owner = var.destination_account_id
        s3_prefix       = local.s3_prefix
        s3_region       = var.bucket_region

        s3_output_configurations {
          overwrite   = "OVERWRITE_REPORT"
          format      = "PARQUET"
          compression = "PARQUET"
          output_type = "CUSTOM"
        }
      }
    }

    refresh_cadence {
      frequency = "SYNCHRONOUS"
    }
  }

  tags = var.tags

  lifecycle {
    precondition {
      condition     = (var.cost_history_principal_arn == null) == (var.cost_history_external_id == null)
      error_message = "cost_history_principal_arn and cost_history_external_id go together: set both or neither."
    }
  }

  depends_on = [time_sleep.service_linked_role]
}

resource "aws_bcmdataexports_export" "chargeback" {
  count = local.create_chargeback ? 1 : 0

  export {
    name        = local.chargeback_export_name
    description = "CUR 2.0 chargeback export (Billing Conductor pro-forma view)"

    data_query {
      query_statement = local.cur2_query

      table_configurations = {
        COST_AND_USAGE_REPORT = {
          TIME_GRANULARITY                      = var.time_granularity
          INCLUDE_RESOURCES                     = "TRUE"
          INCLUDE_MANUAL_DISCOUNT_COMPATIBILITY = "FALSE"
          INCLUDE_SPLIT_COST_ALLOCATION_DATA    = "FALSE"
          BILLING_VIEW_ARN                      = var.chargeback_billing_view_arn
        }
      }
    }

    destination_configurations {
      s3_destination {
        s3_bucket       = local.chargeback_bucket
        s3_bucket_owner = var.destination_account_id
        s3_prefix       = local.s3_prefix
        s3_region       = var.bucket_region

        s3_output_configurations {
          overwrite   = "OVERWRITE_REPORT"
          format      = "PARQUET"
          compression = "PARQUET"
          output_type = "CUSTOM"
        }
      }
    }

    refresh_cadence {
      frequency = "SYNCHRONOUS"
    }
  }

  tags = var.tags

  depends_on = [time_sleep.service_linked_role]
}

# Read-only Cost Explorer access for the portal's cost history fill. Only the
# portal's role can assume it, and only with this tenant's id as the external id,
# so the shared portal role cannot be steered into another customer's account.
data "aws_iam_policy_document" "cost_history_assume" {
  count = local.create_cost_history ? 1 : 0

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "AWS"
      identifiers = [var.cost_history_principal_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "sts:ExternalId"
      values   = [var.cost_history_external_id]
    }
  }
}

data "aws_iam_policy_document" "cost_history" {
  count = local.create_cost_history ? 1 : 0

  statement {
    effect = "Allow"
    actions = [
      "ce:GetCostAndUsage",
      "ce:GetDimensionValues",
      "ce:GetTags",
      "billing:ListBillingViews",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_role" "cost_history" {
  count = local.create_cost_history ? 1 : 0

  # The portal assumes the role by this name; it cannot be changed.
  name               = "portal-cost-history-readonly"
  assume_role_policy = data.aws_iam_policy_document.cost_history_assume[0].json

  tags = var.tags
}

resource "aws_iam_role_policy" "cost_history" {
  count = local.create_cost_history ? 1 : 0

  name   = "CostExplorerReadOnly"
  role   = aws_iam_role.cost_history[0].id
  policy = data.aws_iam_policy_document.cost_history[0].json
}
