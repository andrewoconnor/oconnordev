locals {
  preview_init = {
    for key in ["drumrollworld", "oconnordev", "production", "security", "tools", "general", "gcp_google_auth"] : key => <<-SH
      case "$TF_VAR_spacelift_run_type" in
        TRACKED) [ "$TF_VAR_spacelift_commit_branch" = master ] || exit 1 ;;
        PROPOSED) [ -n "$TF_VAR_spacelift_commit_branch" ] && [ "$TF_VAR_spacelift_commit_branch" != master ] || exit 1 ;;
        *) echo '${key == "gcp_google_auth" ? "Google Auth" : local.phase_stacks[key].label} requires a branch preview or a tracked run on master.' >&2; exit 1 ;;
      esac
    SH
  }

  phase_identity = {
    for key, site in local.phase_stacks : key => {
      for phase in ["plan", "apply"] : phase => <<-SH
        caller=$(aws sts get-caller-identity --region us-east-1 --query Arn --output text) || exit 1
        case "$caller" in
          arn:aws:sts::${site.account}:assumed-role/${site.roles[phase]}/?*) echo "Verified ${site.label} ${phase} identity" ;;
          *) echo "Unexpected ${site.label} ${phase} identity" >&2; exit 1 ;;
        esac
      SH
    }
  }
}

resource "spacelift_stack" "accounts" {
  for_each = local.managed_stacks

  name        = each.value.name
  description = each.value.description
  space_id    = spacelift_space.oconnordev.id

  repository               = "oconnordev"
  branch                   = "master"
  project_root             = each.value.project_root
  additional_project_globs = each.value.additional_project_globs

  autodeploy            = false
  protect_from_deletion = true
  allow_run_promotion   = false
  before_init           = [chomp(lookup(local.preview_init, each.key, local.trusted_init))]
  before_plan           = contains(keys(local.phase_identity), each.key) ? [chomp(local.phase_identity[each.key].plan)] : []
  before_apply          = contains(keys(local.phase_identity), each.key) ? [chomp(local.trusted_init), chomp(local.phase_identity[each.key].apply)] : []
  labels                = ["managed", "depends-on:${spacelift_stack.oconnordev.id}", "feature:ignore_runtime_config"]

  terraform_workflow_tool         = "OPEN_TOFU"
  terraform_version               = local.tofu_version
  terraform_smart_sanitization    = true
  terraform_external_state_access = contains(keys(local.phase_identity), each.key) ? false : null
}

resource "spacelift_stack" "github_repository_config" {
  count = var.enable_github_repository_config ? 1 : 0

  name        = "oconnordev-github-repository-config"
  description = "Manage Actions variables for the oconnordev repository"
  space_id    = spacelift_space.oconnordev.id

  repository   = "oconnordev"
  branch       = "master"
  project_root = "infra/github/oconnordev"

  autodeploy            = false
  protect_from_deletion = true
  allow_run_promotion   = false
  before_init           = [chomp(local.trusted_init)]
  labels                = ["managed", "depends-on:${spacelift_stack.oconnordev.id}", "feature:ignore_runtime_config"]

  terraform_workflow_tool      = "OPEN_TOFU"
  terraform_version            = local.tofu_version
  terraform_smart_sanitization = true
}