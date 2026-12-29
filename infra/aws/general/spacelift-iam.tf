variable "spacelift_account_id" {
  description = "AWS account ID of the Spacelift service account, passed from the Spacelift management stack."
  type        = string
}

variable "spacelift_integration_id" {
  description = "ID of the Spacelift AWS integration, passed from the Spacelift management stack."
  type        = string
}

locals {
  spacelift_iam_role_name = "spacelift"
}

variable "spacelift_external_ids" {
  description = "Native external IDs for the shared Spacelift read/write attachments."
  type        = list(string)
  nullable    = false
}

resource "aws_iam_role" "spacelift" {
  name = local.spacelift_iam_role_name
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${var.spacelift_account_id}:root" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "sts:ExternalId" = var.spacelift_external_ids } }
    }]
  })

  lifecycle {
    precondition {
      condition = (
        var.spacelift_account_id == "324880187172" &&
        can(regex("^[0-9A-HJKMNP-TV-Z]{26}$", var.spacelift_integration_id)) &&
        var.spacelift_external_ids == tolist([
          for key in ["general", "production", "security", "tools"] : "andrewoconnor@${var.spacelift_integration_id}@oconnordev-${key}@write"
        ])
      )
      error_message = "Require the four shared read/write attachment IDs in stack order from the expected Spacelift account and integration."
    }
  }
}

resource "aws_iam_role_policy_attachment" "spacelift" {
  # checkov:skip=CKV_AWS_274:Accepted risk. This is the Spacelift deploy identity for the general account: the stack creates, updates and destroys organization, Identity Center and IAM resources whose full resource set is not enumerable in advance, and the role has no permissions boundary. Replacing AdministratorAccess with a scoped policy is a separate change that needs the stack's resource inventory and a boundary policy.
  role       = aws_iam_role.spacelift.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
