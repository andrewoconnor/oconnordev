data "spacelift_account" "current" {}
data "spacelift_role" "space_admin" {
  slug = "space-admin"
}

locals {
  tofu_version = "1.13.11"
  trusted_init = <<-SH
    if [ "$TF_VAR_spacelift_run_type" != TRACKED ] || [ "$TF_VAR_spacelift_commit_branch" != master ]; then
      echo 'OpenTofu initialization requires a tracked run on master.' >&2
      exit 1
    fi
  SH

  managed_stacks = {
    general = {
      name                     = "oconnordev-general"
      description              = "general account"
      project_root             = "infra/aws/general"
      additional_project_globs = ["infra/aws/accounts.json", "infra/aws/cost-export-schema.json"]
    }
    production = {
      name                     = "oconnordev-production"
      description              = "production account"
      project_root             = "infra/aws/production"
      additional_project_globs = ["infra/aws/accounts.json"]
    }
    tools = {
      name         = "oconnordev-tools"
      description  = "OCONNORDEV-TOOLS AWS account"
      project_root = "infra/aws/tools"
      additional_project_globs = [
        "infra/aws/accounts.json",
        "agents/hermes/adapter/*-mcp-tools.json",
      ]
    }
    security = {
      name                     = "oconnordev-security"
      description              = "security account"
      project_root             = "infra/aws/security"
      additional_project_globs = ["infra/aws/accounts.json", "infra/aws/cost-export-schema.json"]
    }
    oconnordev = {
      name                     = "oconnordev-resume"
      description              = "Resume static-site workload in PRODUCTION; mandatory owner state handoff before first apply"
      project_root             = "infra/aws/oconnordev"
      additional_project_globs = ["infra/aws/accounts.json", "infra/modules/static-site/**"]
    }
    drumrollworld = {
      name                     = "drumrollworld"
      description              = "DrumrollWorld static-site workload in the PRODUCTION account"
      project_root             = "infra/aws/drumrollworld"
      additional_project_globs = ["infra/aws/accounts.json", "infra/modules/static-site/**"]
    }
  }
}

resource "spacelift_space" "oconnordev" {
  name            = "oconnordev"
  parent_space_id = "root"
  description     = "oconnordev infrastructure"
}

resource "spacelift_stack" "oconnordev" {
  name        = "oconnordev"
  description = "administrative stack"

  repository               = "oconnordev"
  branch                   = "master"
  project_root             = "infra/spacelift"
  additional_project_globs = ["infra/aws/accounts.json"]

  autodeploy            = false
  allow_run_promotion   = false
  labels                = ["feature:ignore_runtime_config"]
  before_init           = [chomp(local.trusted_init)]
  protect_from_deletion = true

  terraform_workflow_tool      = "OPEN_TOFU"
  terraform_version            = local.tofu_version
  terraform_smart_sanitization = true
}

resource "spacelift_role_attachment" "oconnordev_space_admin" {
  stack_id = spacelift_stack.oconnordev.id
  role_id  = data.spacelift_role.space_admin.id
  space_id = "root"
}
