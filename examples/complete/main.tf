# Both exports and the cost history role, run in the management (payer) account.
# The values below are placeholders: copy the real block from the tenant's
# onboarding page in the LabLabs portal.

terraform {
  required_version = ">= 1.3"
}

provider "aws" {
  region = "us-east-1"
}

module "portal_cur2" {
  source = "../.."

  chargeback_billing_view_arn = "arn:aws:billing::111122223333:billingview/billing-group-444455556666"

  cost_history_principal_arn = "arn:aws:iam::999988887777:role/portal-hub"
  cost_history_external_id   = "00000000-0000-4000-8000-000000000000"
}

output "billable_export_arn" {
  value = module.portal_cur2.billable_export_arn
}

output "chargeback_export_arn" {
  value = module.portal_cur2.chargeback_export_arn
}
