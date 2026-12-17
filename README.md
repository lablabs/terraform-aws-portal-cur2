# terraform-aws-portal-cur2

Terraform module that connects an AWS organization to the [LabLabs](https://lablabs.io) client portal. It creates the CUR 2.0 exports (AWS BCM Data Exports) the portal reads, and optionally the read-only role the portal uses to fill in cost history.

It is the Terraform alternative to the portal's setup script (`setup-client-cur2.sh`), which deploys the same resources with CloudFormation. Use one or the other in an account, never both: the export names and the role name are fixed.

## What it creates

| Resource | Name | When |
|---|---|---|
| Billable export: the primary billing view, i.e. your actual AWS bill | `portal-cur2` | always |
| Chargeback export: an AWS Billing Conductor pro-forma view | `portal-chargeback-cur2` | `chargeback_billing_view_arn` is set |
| Read-only Cost Explorer role, assumable only by the portal with your tenant id as the external id | `portal-cost-history-readonly` | `cost_history_principal_arn` and `cost_history_external_id` are set |
| Service-linked role `AWSServiceRoleForBCMDataExports` | | `create_service_linked_role` is true (default) |

Both exports write Parquet straight into the portal's buckets, under `cur2/<your account id>/<export name>/`. Nothing is stored in your account.

The cost history role allows `ce:GetCostAndUsage`, `ce:GetDimensionValues`, `ce:GetTags` and `billing:ListBillingViews`, and nothing else.

## Before you apply

- Run it in the organization's **management (payer) account**. CUR 2.0 for the whole organization can only be exported from there.
- Use an AWS provider in **`us-east-1`**: BCM Data Exports is served from that region.
- LabLabs must have allowed your account on the destination buckets first. Until then `apply` fails with `S3 bucket permission validation failed`. Your LabLabs contact confirms when this is done.
- AWS provider `>= 6.71.0` (the first version that can set the destination bucket owner), Terraform `>= 1.3`.

## Usage

Copy the block from your tenant's onboarding page in the portal; it has your values filled in. It looks like this:

```hcl
provider "aws" {
  region = "us-east-1"
}

module "portal_cur2" {
  source = "github.com/lablabs/terraform-aws-portal-cur2?ref=v0.1.0"

  chargeback_billing_view_arn = "arn:aws:billing::111122223333:billingview/billing-group-444455556666"

  cost_history_principal_arn = "arn:aws:iam::999988887777:role/portal-hub"
  cost_history_external_id   = "00000000-0000-4000-8000-000000000000"
}
```

Find the billing view for the chargeback export with:

```bash
aws billing list-billing-views --region us-east-1 \
  --query "billingViews[?billingViewType=='BILLING_GROUP'].[name,arn]" --output table
```

Leave `chargeback_billing_view_arn` out if your organization has no Billing Conductor billing group. Only the billable export is created then.

**Pin the version.** Use a tag as above, or a commit SHA if you want the code you reviewed and nothing else. Read the release notes before you move to a new version: a change to an export's name, description, table settings (granularity, Split Cost Allocation Data, billing view), destination or refresh cadence makes Terraform replace the export, and a replaced export loses the history AWS backfilled into it. A change to the column list alone is applied in place.

**Service-linked role.** Terraform cannot create `AWSServiceRoleForBCMDataExports` only when it is missing. If the account already has it (it does once any Data Export was created there), set `create_service_linked_role = false`, or the apply fails. Check with:

```bash
aws iam get-role --role-name AWSServiceRoleForBCMDataExports
```

## After you apply

1. The first delivery arrives within about 24 hours.
2. History is not included. Ask AWS for a backfill of each export: Billing console → Data Exports → the export → *Backfill data*, or an AWS Support case. The portal's onboarding page has the text for the case, and the `*_export_arn` outputs are the ARNs AWS asks for.

## Inputs

| Name | Description | Default |
|---|---|---|
| `chargeback_billing_view_arn` | Billing Conductor billing view of the chargeback export. `null` creates only the billable export. | `null` |
| `cost_history_principal_arn` | The portal's IAM role allowed to assume the cost history role. Set together with `cost_history_external_id`. | `null` |
| `cost_history_external_id` | External id the portal must present: your tenant id, a lower-case UUID. | `null` |
| `destination_account_id` | Account that owns the destination buckets (the portal collection account). | `"284657666203"` |
| `billable_bucket` | Destination bucket of the billable export. | `portal-billable-prod-<destination_account_id>-data-exports` |
| `chargeback_bucket` | Destination bucket of the chargeback export. | `portal-chargeback-prod-<destination_account_id>-data-exports` |
| `bucket_region` | Region of the destination buckets. | `"us-east-1"` |
| `billable_billing_view_arn` | Billing view of the billable export. | the account's primary view |
| `enable_scad` | Split Cost Allocation Data in the billable export. The chargeback export never has it; AWS rejects it on Billing Conductor views. Changing it replaces the billable export. | `true` |
| `time_granularity` | `HOURLY`, `DAILY` or `MONTHLY`. Changing it replaces the exports. | `"HOURLY"` |
| `resource_prefix` | Prefix of the export names. The portal expects the default. | `"portal"` |
| `create_service_linked_role` | Create `AWSServiceRoleForBCMDataExports`. Set to `false` if the account already has it. | `true` |
| `tags` | Tags for the exports and the role. | `{}` |

## Outputs

| Name | Description |
|---|---|
| `billable_export_arn` | ARN of the billable export. |
| `billable_destination` | S3 location the billable export writes to. |
| `chargeback_export_arn` | ARN of the chargeback export, or `null`. |
| `chargeback_destination` | S3 location the chargeback export writes to, or `null`. |
| `cost_history_role_arn` | ARN of the cost history role, or `null`. |

## Troubleshooting

| Error | Cause | Fix |
|---|---|---|
| `S3 bucket permission validation failed` | Your account is not yet allowed on the destination buckets. | Ask your LabLabs contact, then apply again. |
| `Service role name AWSServiceRoleForBCMDataExports has been taken` | The service-linked role already exists. | Set `create_service_linked_role = false`. |
| `EntityAlreadyExists: Role with name portal-cost-history-readonly` | The role was created earlier by the portal's setup script. | Delete that CloudFormation stack (`portal-cost-history-role`), or leave the two `cost_history_*` inputs out. |
| An export with the same name already exists | The exports were created earlier by the setup script or by hand. | Import them (`terraform import`), or keep the existing setup and do not use this module. |

## License

Apache 2.0, see [LICENSE](LICENSE).
