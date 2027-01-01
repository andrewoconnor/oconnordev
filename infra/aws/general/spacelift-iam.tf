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
  description = "Single native external ID for the GENERAL read/write attachment."
  type        = list(string)
  nullable    = false
}

variable "general_trust" {
  type = object({
    account_id        = string
    read_external_id  = string
    write_external_id = string
  })
  nullable = false

  validation {
    condition = try(
      var.general_trust.account_id == "324880187172" &&
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-general@read$", var.general_trust.read_external_id)[0] !=
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-general@write$", var.general_trust.write_external_id)[0],
      false
    )
    error_message = "Require distinct GENERAL read and write integrations from the Spacelift service account."
  }
}

resource "aws_iam_role" "general_plan" {
  name = "spacelift-general-plan"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${var.general_trust.account_id}:root" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "sts:ExternalId" = var.general_trust.read_external_id } }
    }]
  })
}

resource "aws_iam_role" "spacelift" {
  name = local.spacelift_iam_role_name
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${var.spacelift_account_id}:root" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "sts:ExternalId" = concat(var.spacelift_external_ids, [var.general_trust.write_external_id]) } }
    }]
  })

  lifecycle {
    precondition {
      condition = (
        var.spacelift_account_id == "324880187172" &&
        can(regex("^[0-9A-HJKMNP-TV-Z]{26}$", var.spacelift_integration_id)) &&
        !startswith(var.general_trust.read_external_id, "andrewoconnor@${var.spacelift_integration_id}@") &&
        !startswith(var.general_trust.write_external_id, "andrewoconnor@${var.spacelift_integration_id}@") &&
        var.spacelift_external_ids == tolist([
          "andrewoconnor@${var.spacelift_integration_id}@oconnordev-general@write"
        ])
      )
      error_message = "Require the exact combined GENERAL attachment and two independent phase integrations."
    }
  }
}

resource "aws_iam_role_policy_attachment" "spacelift" {
  # checkov:skip=CKV_AWS_274:Accepted risk. This is the Spacelift deploy identity for the general account: the stack creates, updates and destroys organization, Identity Center and IAM resources whose full resource set is not enumerable in advance, and the role has no permissions boundary. Replacing AdministratorAccess with a scoped policy is a separate change that needs the stack's resource inventory and a boundary policy.
  role       = aws_iam_role.spacelift.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
