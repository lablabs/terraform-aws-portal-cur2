output "billable_export_arn" {
  description = "ARN of the billable export. AWS Support asks for it in a backfill request."
  value       = aws_bcmdataexports_export.billable.arn
}

output "billable_destination" {
  description = "Where the billable export writes its data."
  value       = "s3://${local.billable_bucket}/${local.s3_prefix}/${local.billable_export_name}/data/"
}

output "chargeback_export_arn" {
  description = "ARN of the chargeback export, or null when it is not created."
  value       = one(aws_bcmdataexports_export.chargeback[*].arn)
}

output "chargeback_destination" {
  description = "Where the chargeback export writes its data, or null when it is not created."
  value       = local.create_chargeback ? "s3://${local.chargeback_bucket}/${local.s3_prefix}/${local.chargeback_export_name}/data/" : null
}

output "cost_history_role_arn" {
  description = "ARN of the read-only Cost Explorer role, or null when it is not created."
  value       = one(aws_iam_role.cost_history[*].arn)
}
