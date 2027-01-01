resource "spacelift_aws_integration" "oconnordev" {
  name = "oconnordev"

  role_arn                       = "arn:aws:iam::${local.general_account}:role/spacelift"
  generate_credentials_in_worker = false
  space_id                       = spacelift_space.oconnordev.id
}

data "spacelift_aws_integration_attachment_external_id" "general" {
  integration_id = spacelift_aws_integration.oconnordev.id
  stack_id       = spacelift_stack.accounts["general"].id
  read           = true
  write          = true
}

resource "spacelift_environment_variable" "general_spacelift_external_ids" {
  stack_id   = spacelift_stack.accounts["general"].id
  name       = "TF_VAR_spacelift_external_ids"
  value      = jsonencode([data.spacelift_aws_integration_attachment_external_id.general.external_id])
  write_only = false
}

resource "spacelift_environment_variable" "general_spacelift_integration_id" {
  stack_id    = spacelift_stack.accounts["general"].id
  name        = "TF_VAR_spacelift_integration_id"
  value       = spacelift_aws_integration.oconnordev.id
  write_only  = false
  description = "Spacelift AWS integration ID used by the management-account IAM role trust policy"
}

resource "spacelift_environment_variable" "general_spacelift_account_id" {
  stack_id    = spacelift_stack.accounts["general"].id
  name        = "TF_VAR_spacelift_account_id"
  value       = data.spacelift_account.current.aws_account_id
  write_only  = false
  description = "Spacelift AWS account ID used by the management-account IAM role trust policy"
}

resource "spacelift_aws_integration_attachment" "accounts" {
  for_each = local.managed_stacks

  integration_id = local.phase_stacks[each.key].planner
  stack_id       = spacelift_stack.accounts[each.key].id
  read           = true
  write          = false
}

locals {
  phase_stacks = {
    drumrollworld = {
      account = local.site_account
      label   = "Drumroll"
      planner = spacelift_aws_integration.drumroll_plan.id
      roles   = { plan = "spacelift-drumrollworld-plan", apply = "spacelift-drumrollworld-apply" }
    }
    oconnordev = {
      account = local.site_account
      label   = "Resume"
      planner = spacelift_aws_integration.resume["plan"].id
      roles   = { plan = "spacelift-oconnordev-resume-plan", apply = "spacelift-oconnordev-resume-apply" }
    }
    production = {
      account = local.site_account
      label   = "PRODUCTION"
      planner = spacelift_aws_integration.production["plan"].id
      roles   = { plan = "spacelift-production-plan", apply = "spacelift" }
    }
    security = {
      account = local.security_account
      label   = "SECURITY"
      planner = spacelift_aws_integration.security["plan"].id
      roles   = { plan = "spacelift-security-plan", apply = "spacelift" }
    }
    general = {
      account = local.general_account
      label   = "GENERAL"
      planner = spacelift_aws_integration.general["plan"].id
      roles   = { plan = "spacelift-general-plan", apply = "spacelift" }
    }
    tools = {
      account = local.tools_account
      label   = "TOOLS"
      planner = spacelift_aws_integration.tools["plan"].id
      roles   = { plan = "spacelift-tools-plan", apply = "spacelift" }
    }
  }
  general_account  = jsondecode(file("${path.module}/../aws/accounts.json"))["GENERAL"]
  tools_account    = jsondecode(file("${path.module}/../aws/accounts.json"))["TOOLS"]
  security_account = jsondecode(file("${path.module}/../aws/accounts.json"))["SECURITY"]
  site_account     = jsondecode(file("${path.module}/../aws/accounts.json"))["PRODUCTION"]
}

resource "spacelift_aws_integration" "drumroll_plan" {
  name                           = "drumrollworld-plan"
  role_arn                       = "arn:aws:iam::${local.site_account}:role/spacelift-drumrollworld-plan"
  space_id                       = spacelift_space.oconnordev.id
  generate_credentials_in_worker = false
  autoattach_enabled             = false
}

resource "spacelift_aws_integration" "drumroll_apply" {
  name                           = "drumrollworld-apply"
  role_arn                       = "arn:aws:iam::${local.site_account}:role/spacelift-drumrollworld-apply"
  space_id                       = spacelift_space.oconnordev.id
  generate_credentials_in_worker = false
  autoattach_enabled             = false
}

data "spacelift_aws_integration_attachment_external_id" "drumroll" {
  for_each = {
    read  = spacelift_aws_integration.drumroll_plan.id
    write = spacelift_aws_integration.drumroll_apply.id
  }

  integration_id = each.value
  stack_id       = spacelift_stack.accounts["drumrollworld"].id
  read           = each.key == "read"
  write          = each.key == "write"
}

resource "spacelift_environment_variable" "drumroll_plan_trust" {
  stack_id   = spacelift_stack.accounts["production"].id
  name       = "TF_VAR_drumroll_plan_trust"
  write_only = false
  value = jsonencode({
    account_id        = data.spacelift_account.current.aws_account_id
    read_external_id  = data.spacelift_aws_integration_attachment_external_id.drumroll["read"].external_id
    write_external_id = data.spacelift_aws_integration_attachment_external_id.drumroll["write"].external_id
  })
}

resource "spacelift_aws_integration_attachment" "drumroll_apply" {
  count = var.enable_drumroll_apply ? 1 : 0

  integration_id = spacelift_aws_integration.drumroll_apply.id
  stack_id       = spacelift_stack.accounts["drumrollworld"].id
  read           = false
  write          = true

  depends_on = [spacelift_aws_integration_attachment.accounts["drumrollworld"]]
}

resource "spacelift_aws_integration" "resume" {
  for_each = toset(["plan", "apply"])

  name                           = "oconnordev-resume-${each.key}"
  role_arn                       = "arn:aws:iam::${local.site_account}:role/spacelift-oconnordev-resume-${each.key}"
  space_id                       = spacelift_space.oconnordev.id
  generate_credentials_in_worker = false
  autoattach_enabled             = false
}

data "spacelift_aws_integration_attachment_external_id" "resume" {
  for_each = spacelift_aws_integration.resume

  integration_id = each.value.id
  stack_id       = spacelift_stack.accounts["oconnordev"].id
  read           = each.key == "plan"
  write          = each.key == "apply"
}

resource "spacelift_environment_variable" "resume_plan_trust" {
  stack_id   = spacelift_stack.accounts["production"].id
  name       = "TF_VAR_resume_plan_trust"
  write_only = false
  value = jsonencode({
    account_id        = data.spacelift_account.current.aws_account_id
    read_external_id  = data.spacelift_aws_integration_attachment_external_id.resume["plan"].external_id
    write_external_id = data.spacelift_aws_integration_attachment_external_id.resume["apply"].external_id
  })
}

resource "spacelift_aws_integration_attachment" "resume_apply" {
  count = var.enable_resume_apply ? 1 : 0

  integration_id = spacelift_aws_integration.resume["apply"].id
  stack_id       = spacelift_stack.accounts["oconnordev"].id
  read           = false
  write          = true

  depends_on = [spacelift_aws_integration_attachment.accounts["oconnordev"]]
}

resource "spacelift_aws_integration" "production" {
  for_each = toset(["plan", "apply"])

  name                           = "oconnordev-production-${each.key}"
  role_arn                       = "arn:aws:iam::${local.site_account}:role/${each.key == "plan" ? "spacelift-production-plan" : "spacelift"}"
  space_id                       = spacelift_space.oconnordev.id
  generate_credentials_in_worker = false
  autoattach_enabled             = false
}

data "spacelift_aws_integration_attachment_external_id" "production" {
  for_each = spacelift_aws_integration.production

  integration_id = each.value.id
  stack_id       = spacelift_stack.accounts["production"].id
  read           = each.key == "plan"
  write          = each.key == "apply"
}

resource "spacelift_environment_variable" "production_trust" {
  stack_id   = spacelift_stack.accounts["production"].id
  name       = "TF_VAR_production_trust"
  write_only = false
  value = jsonencode({
    account_id        = data.spacelift_account.current.aws_account_id
    read_external_id  = data.spacelift_aws_integration_attachment_external_id.production["plan"].external_id
    write_external_id = data.spacelift_aws_integration_attachment_external_id.production["apply"].external_id
  })
}

resource "spacelift_aws_integration_attachment" "production_apply" {
  count = var.enable_production_apply ? 1 : 0

  integration_id = spacelift_aws_integration.production["apply"].id
  stack_id       = spacelift_stack.accounts["production"].id
  read           = false
  write          = true

  depends_on = [spacelift_aws_integration_attachment.accounts["production"]]
}

resource "spacelift_aws_integration" "security" {
  for_each = toset(["plan", "apply"])

  name                           = "oconnordev-security-${each.key}"
  role_arn                       = "arn:aws:iam::${local.security_account}:role/${each.key == "plan" ? "spacelift-security-plan" : "spacelift"}"
  space_id                       = spacelift_space.oconnordev.id
  generate_credentials_in_worker = false
  autoattach_enabled             = false
}

data "spacelift_aws_integration_attachment_external_id" "security" {
  for_each = spacelift_aws_integration.security

  integration_id = each.value.id
  stack_id       = spacelift_stack.accounts["security"].id
  read           = each.key == "plan"
  write          = each.key == "apply"
}

resource "spacelift_environment_variable" "security_trust" {
  stack_id   = spacelift_stack.accounts["security"].id
  name       = "TF_VAR_security_trust"
  write_only = false
  value = jsonencode({
    account_id        = data.spacelift_account.current.aws_account_id
    read_external_id  = data.spacelift_aws_integration_attachment_external_id.security["plan"].external_id
    write_external_id = data.spacelift_aws_integration_attachment_external_id.security["apply"].external_id
  })
}

resource "spacelift_aws_integration_attachment" "security_apply" {
  count = var.enable_security_apply ? 1 : 0

  integration_id = spacelift_aws_integration.security["apply"].id
  stack_id       = spacelift_stack.accounts["security"].id
  read           = false
  write          = true

  depends_on = [spacelift_aws_integration_attachment.accounts["security"]]
}

resource "spacelift_aws_integration" "tools" {
  for_each = toset(["plan", "apply"])

  name                           = "oconnordev-tools-${each.key}"
  role_arn                       = "arn:aws:iam::${local.tools_account}:role/${each.key == "plan" ? "spacelift-tools-plan" : "spacelift"}"
  space_id                       = spacelift_space.oconnordev.id
  generate_credentials_in_worker = false
  autoattach_enabled             = false
}

data "spacelift_aws_integration_attachment_external_id" "tools" {
  for_each = spacelift_aws_integration.tools

  integration_id = each.value.id
  stack_id       = spacelift_stack.accounts["tools"].id
  read           = each.key == "plan"
  write          = each.key == "apply"
}

resource "spacelift_environment_variable" "tools_trust" {
  stack_id   = spacelift_stack.accounts["tools"].id
  name       = "TF_VAR_tools_trust"
  write_only = false
  value = jsonencode({
    account_id        = data.spacelift_account.current.aws_account_id
    read_external_id  = data.spacelift_aws_integration_attachment_external_id.tools["plan"].external_id
    write_external_id = data.spacelift_aws_integration_attachment_external_id.tools["apply"].external_id
  })
}

resource "spacelift_aws_integration_attachment" "tools_apply" {
  count = var.enable_tools_apply ? 1 : 0

  integration_id = spacelift_aws_integration.tools["apply"].id
  stack_id       = spacelift_stack.accounts["tools"].id
  read           = false
  write          = true

  depends_on = [spacelift_aws_integration_attachment.accounts["tools"]]
}

resource "spacelift_aws_integration" "general" {
  for_each = toset(["plan", "apply"])

  name                           = "oconnordev-general-${each.key}"
  role_arn                       = "arn:aws:iam::${local.general_account}:role/${each.key == "plan" ? "spacelift-general-plan" : "spacelift"}"
  space_id                       = spacelift_space.oconnordev.id
  generate_credentials_in_worker = false
  autoattach_enabled             = false
}

data "spacelift_aws_integration_attachment_external_id" "general_phase" {
  for_each = spacelift_aws_integration.general

  integration_id = each.value.id
  stack_id       = spacelift_stack.accounts["general"].id
  read           = each.key == "plan"
  write          = each.key == "apply"
}

resource "spacelift_environment_variable" "general_trust" {
  stack_id   = spacelift_stack.accounts["general"].id
  name       = "TF_VAR_general_trust"
  write_only = false
  value = jsonencode({
    account_id        = data.spacelift_account.current.aws_account_id
    read_external_id  = data.spacelift_aws_integration_attachment_external_id.general_phase["plan"].external_id
    write_external_id = data.spacelift_aws_integration_attachment_external_id.general_phase["apply"].external_id
  })
}

resource "spacelift_aws_integration_attachment" "general_apply" {
  count = var.enable_general_apply ? 1 : 0

  integration_id = spacelift_aws_integration.general["apply"].id
  stack_id       = spacelift_stack.accounts["general"].id
  read           = false
  write          = true

  depends_on = [spacelift_aws_integration_attachment.accounts["general"]]
}
