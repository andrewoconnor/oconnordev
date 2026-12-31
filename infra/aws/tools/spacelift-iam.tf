variable "tools_trust" {
  type = object({
    account_id        = string
    read_external_id  = string
    write_external_id = string
  })
  nullable = false

  validation {
    condition = try(
      var.tools_trust.account_id == "324880187172" &&
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-tools@read$", var.tools_trust.read_external_id)[0] !=
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-tools@write$", var.tools_trust.write_external_id)[0],
      false
    )
    error_message = "Require distinct TOOLS read and write integrations from the Spacelift service account."
  }
}

locals {
  tools_phase_trust = {
    for phase, external_id in { plan = var.tools_trust.read_external_id, apply = var.tools_trust.write_external_id } : phase => {
      Effect                         = "Allow"
      Action                         = "sts:AssumeRole"
      Principal                      = { AWS = "arn:aws:iam::${var.tools_trust.account_id}:root" }
      Condition                      = { StringEquals = { "sts:ExternalId" = external_id } }
    }
  }
}

resource "aws_iam_role" "tools_plan" {
  name = "spacelift-tools-plan"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [local.tools_phase_trust.plan]
  })
}

resource "aws_iam_role" "spacelift" {
  name = "spacelift"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect    = "Allow"
        Action    = "sts:AssumeRole"
        Principal = { AWS = "arn:aws:iam::${local.accounts["GENERAL"]}:role/spacelift" }
      },
      local.tools_phase_trust.apply,
    ]
  })
}

resource "aws_iam_role_policy_attachment" "spacelift" {
  # checkov:skip=CKV_AWS_274:Accepted risk. This is the Spacelift deploy identity for the TOOLS AWS account's Hermes service root: the stack creates, updates and destroys AgentCore, Cognito, Lambda and IAM resources whose full resource set is not enumerable in advance, and the role has no permissions boundary. Replacing AdministratorAccess with a scoped policy is a separate change that needs the stack's resource inventory and a boundary policy.
  role       = aws_iam_role.spacelift.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
