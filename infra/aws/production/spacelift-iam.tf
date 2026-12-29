variable "production_trust" {
  type = object({
    account_id        = string
    read_external_id  = string
    write_external_id = string
  })
  nullable = false

  validation {
    condition = try(
      var.production_trust.account_id == "324880187172" &&
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-production@read$", var.production_trust.read_external_id)[0] !=
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-production@write$", var.production_trust.write_external_id)[0],
      false
    )
    error_message = "Require distinct PRODUCTION read and write integrations from the Spacelift service account."
  }
}

locals {
  production_phase_trust = {
    for phase, external_id in { plan = var.production_trust.read_external_id, apply = var.production_trust.write_external_id } : phase => {
      Effect                         = "Allow"
      Action                         = "sts:AssumeRole"
      Principal                      = { AWS = "arn:aws:iam::${var.production_trust.account_id}:root" }
      Condition                      = { StringEquals = { "sts:ExternalId" = external_id } }
    }
  }
}

resource "aws_iam_role" "production_plan" {
  name = "spacelift-production-plan"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [local.production_phase_trust.plan]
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
      local.production_phase_trust.apply
    ]
  })
}

resource "aws_iam_role_policy_attachment" "spacelift" {
  # checkov:skip=CKV_AWS_274:Accepted risk. This is the Spacelift deploy identity for the production account: the stack creates, updates and destroys CloudFront, Route 53, DNSSEC, ACM and S3 resources whose full resource set is not enumerable in advance, and the role has no permissions boundary. Replacing AdministratorAccess with a scoped policy is a separate change that needs the stack's resource inventory and a boundary policy.
  role       = aws_iam_role.spacelift.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}
