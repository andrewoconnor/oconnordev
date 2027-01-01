mock_provider "spacelift" {}

run "privileged_stacks_require_tracked_master" {
  command = plan

  variables {
    enable_github_repository_config = true
  }

  assert {
    condition = (
      !spacelift_aws_integration.drumroll_plan.autoattach_enabled &&
      endswith(spacelift_aws_integration.drumroll_plan.role_arn, ":role/spacelift-drumrollworld-plan") &&
      spacelift_environment_variable.drumroll_plan_trust.name == "TF_VAR_drumroll_plan_trust"
    )
    error_message = "Stage the pilot without automatic credential attachment."
  }

  assert {
    condition = alltrue([
      for stack in concat(
        [
          spacelift_stack.oconnordev,
          spacelift_stack.github_repository_config[0],
        ],
        [for key, stack in spacelift_stack.accounts : stack if !contains(["drumrollworld", "oconnordev", "production", "security", "tools"], key)]
        ) : (
        stack.branch == "master" && !stack.autodeploy && !stack.allow_run_promotion &&
        contains(stack.labels, "feature:ignore_runtime_config") && stack.before_init == tolist([chomp(local.trusted_init)])
      )
    ])
    error_message = "Privileged stacks must enforce the master gate outside the checkout."
  }
}

run "gcp_previews_keep_tracked_applies" {
  command = plan

  assert {
    condition = (
      spacelift_stack.gcp_google_auth.branch == "master" &&
      !spacelift_stack.gcp_google_auth.autodeploy &&
      !spacelift_stack.gcp_google_auth.allow_run_promotion &&
      !spacelift_stack.gcp_google_auth.terraform_external_state_access &&
      contains(spacelift_stack.gcp_google_auth.labels, "feature:ignore_runtime_config") &&
      spacelift_stack.gcp_google_auth.before_init == tolist([chomp(local.preview_init["gcp_google_auth"])]) &&
      spacelift_stack.gcp_google_auth.before_apply == tolist([chomp(local.trusted_init)])
    )
    error_message = "Google Auth previews require private state and tracked master before apply."
  }
}

run "aws_previews_keep_tracked_applies" {
  command = plan

  assert {
    condition = alltrue([
      for key in ["drumrollworld", "oconnordev", "production", "security", "tools"] : (
        spacelift_stack.accounts[key].branch == "master" &&
        !spacelift_stack.accounts[key].autodeploy &&
        !spacelift_stack.accounts[key].allow_run_promotion &&
        !spacelift_stack.accounts[key].terraform_external_state_access &&
        contains(spacelift_stack.accounts[key].labels, "feature:ignore_runtime_config") &&
        spacelift_stack.accounts[key].before_init == tolist([chomp(local.preview_init[key])]) &&
        spacelift_stack.accounts[key].before_plan == tolist([chomp(local.phase_identity[key].plan)]) &&
        spacelift_stack.accounts[key].before_apply == tolist([chomp(local.trusted_init), chomp(local.phase_identity[key].apply)])
      )
    ])
    error_message = "Both sites, PRODUCTION, SECURITY and TOOLS must preview with private state and a verified reader, and require tracked master and the writer before apply."
  }
}

run "aws_stacks_use_read_only_planners" {
  command = plan

  assert {
    condition     = length(spacelift_aws_integration_attachment.drumroll_apply) == 0 && length(spacelift_aws_integration_attachment.resume_apply) == 0 && length(spacelift_aws_integration_attachment.production_apply) == 0 && length(spacelift_aws_integration_attachment.security_apply) == 0 && length(spacelift_aws_integration_attachment.tools_apply) == 0 && length(spacelift_aws_integration_attachment.general_apply) == 0
    error_message = "Do not attach a writer before its trust is provisioned."
  }

  assert {
    condition = alltrue([
      for attachment in spacelift_aws_integration_attachment.accounts :
      attachment.read && !attachment.write
    ])
    error_message = "Every AWS planner must be read-only."
  }
}

run "general_combined_trust_input" {
  command = apply

  override_resource {
    target = spacelift_aws_integration.oconnordev
    values = { id = "shared" }
  }

  assert {
    condition = (
      data.spacelift_aws_integration_attachment_external_id.general.stack_id == spacelift_stack.accounts["general"].id &&
      data.spacelift_aws_integration_attachment_external_id.general.integration_id == "shared" &&
      data.spacelift_aws_integration_attachment_external_id.general.read && data.spacelift_aws_integration_attachment_external_id.general.write &&
      spacelift_environment_variable.general_spacelift_external_ids.stack_id == spacelift_stack.accounts["general"].id &&
      spacelift_environment_variable.general_spacelift_external_ids.name == "TF_VAR_spacelift_external_ids" &&
      jsondecode(spacelift_environment_variable.general_spacelift_external_ids.value) == [
        data.spacelift_aws_integration_attachment_external_id.general.external_id
      ]
    )
    error_message = "Preserve the exact combined ID for GENERAL recovery."
  }
}

run "drumroll_phase_credentials" {
  command = apply

  variables {
    enable_drumroll_apply = true
  }

  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.drumroll["read"]
    values = { external_id = "native-read" }
  }
  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.drumroll["write"]
    values = { external_id = "native-write" }
  }
  override_resource {
    target = spacelift_aws_integration.drumroll_plan
    values = { id = "planner" }
  }
  override_resource {
    target = spacelift_aws_integration.drumroll_apply
    values = { id = "writer" }
  }
  override_resource {
    target = spacelift_aws_integration.oconnordev
    values = { id = "shared" }
  }

  assert {
    condition = (
      jsondecode(spacelift_environment_variable.drumroll_plan_trust.value).read_external_id == "native-read" &&
      jsondecode(spacelift_environment_variable.drumroll_plan_trust.value).write_external_id == "native-write" &&
      spacelift_aws_integration_attachment.accounts["drumrollworld"].integration_id == "planner" &&
      spacelift_aws_integration_attachment.drumroll_apply[0].integration_id == "writer" &&
      spacelift_aws_integration_attachment.drumroll_apply[0].stack_id == spacelift_stack.accounts["drumrollworld"].id &&
      !spacelift_aws_integration_attachment.drumroll_apply[0].read && spacelift_aws_integration_attachment.drumroll_apply[0].write &&
      !spacelift_aws_integration.drumroll_apply.autoattach_enabled &&
      length(spacelift_aws_integration_attachment.resume_apply) == 0 && length(spacelift_aws_integration_attachment.production_apply) == 0 && length(spacelift_aws_integration_attachment.security_apply) == 0 && length(spacelift_aws_integration_attachment.tools_apply) == 0 && length(spacelift_aws_integration_attachment.general_apply) == 0 &&
      strcontains(spacelift_stack.accounts["drumrollworld"].before_plan[0], "spacelift-drumrollworld-plan/?*") &&
      strcontains(spacelift_stack.accounts["drumrollworld"].before_apply[1], "spacelift-drumrollworld-apply/?*") &&
      spacelift_stack.accounts["drumrollworld"].before_plan == tolist([chomp(local.phase_identity["drumrollworld"].plan)]) &&
      spacelift_stack.accounts["drumrollworld"].before_init == tolist([chomp(local.preview_init["drumrollworld"])]) &&
      spacelift_stack.accounts["drumrollworld"].before_apply == tolist([chomp(local.trusted_init), chomp(local.phase_identity["drumrollworld"].apply)]) &&
      data.spacelift_aws_integration_attachment_external_id.drumroll["read"].read &&
      !data.spacelift_aws_integration_attachment_external_id.drumroll["read"].write &&
      !data.spacelift_aws_integration_attachment_external_id.drumroll["write"].read &&
      data.spacelift_aws_integration_attachment_external_id.drumroll["write"].write &&
      alltrue([for attachment in spacelift_aws_integration_attachment.accounts : attachment.integration_id != "shared"])
    )
    error_message = "Use dedicated, mutually exclusive Drumroll attachments only on the site stack."
  }
}

run "resume_phase_credentials" {
  command = apply

  variables {
    enable_resume_apply = true
  }

  override_resource {
    target = spacelift_aws_integration.resume["plan"]
    values = { id = "resume-plan" }
  }
  override_resource {
    target = spacelift_aws_integration.resume["apply"]
    values = { id = "resume-apply" }
  }

  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.resume["plan"]
    values = { external_id = "native-resume-read" }
  }
  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.resume["apply"]
    values = { external_id = "native-resume-write" }
  }

  assert {
    condition = alltrue([
      for phase in ["plan", "apply"] :
      !spacelift_aws_integration.resume[phase].autoattach_enabled &&
      spacelift_aws_integration.resume[phase].role_arn == "arn:aws:iam::767397796791:role/spacelift-oconnordev-resume-${phase}" &&
      data.spacelift_aws_integration_attachment_external_id.resume[phase].integration_id == spacelift_aws_integration.resume[phase].id &&
      data.spacelift_aws_integration_attachment_external_id.resume[phase].stack_id == spacelift_stack.accounts["oconnordev"].id &&
      data.spacelift_aws_integration_attachment_external_id.resume[phase].read == (phase == "plan") &&
      data.spacelift_aws_integration_attachment_external_id.resume[phase].write == (phase == "apply")
    ])
    error_message = "Derive distinct native phase IDs for the actual resume stack, without autoattachment."
  }

  assert {
    condition = (
      spacelift_environment_variable.resume_plan_trust.stack_id == spacelift_stack.accounts["production"].id &&
      spacelift_environment_variable.resume_plan_trust.name == "TF_VAR_resume_plan_trust" &&
      jsondecode(spacelift_environment_variable.resume_plan_trust.value) == {
        account_id        = data.spacelift_account.current.aws_account_id
        read_external_id  = "native-resume-read"
        write_external_id = "native-resume-write"
      } &&
      spacelift_aws_integration_attachment.accounts["oconnordev"].integration_id == "resume-plan" &&
      spacelift_aws_integration_attachment.accounts["oconnordev"].stack_id == spacelift_stack.accounts["oconnordev"].id &&
      spacelift_aws_integration_attachment.resume_apply[0].integration_id == "resume-apply" &&
      spacelift_aws_integration_attachment.resume_apply[0].stack_id == spacelift_stack.accounts["oconnordev"].id &&
      !spacelift_aws_integration_attachment.resume_apply[0].read && spacelift_aws_integration_attachment.resume_apply[0].write &&
      length(spacelift_aws_integration_attachment.drumroll_apply) == 0 &&
      !spacelift_stack.accounts["oconnordev"].terraform_external_state_access &&
      spacelift_stack.accounts["oconnordev"].before_plan == tolist([chomp(local.phase_identity["oconnordev"].plan)]) &&
      spacelift_stack.accounts["oconnordev"].before_apply == tolist([chomp(local.trusted_init), chomp(local.phase_identity["oconnordev"].apply)]) &&
      strcontains(spacelift_stack.accounts["oconnordev"].before_plan[0], "arn:aws:sts::767397796791:assumed-role/spacelift-oconnordev-resume-plan/?*") &&
      strcontains(spacelift_stack.accounts["oconnordev"].before_apply[1], "arn:aws:sts::767397796791:assumed-role/spacelift-oconnordev-resume-apply/?*") &&
      spacelift_stack.accounts["oconnordev"].before_init == tolist([chomp(local.preview_init["oconnordev"])])
    )
    error_message = "Require dedicated Resume credentials and tracked master before apply."
  }
}

run "site_writers_stay_separate" {
  command = apply

  variables {
    enable_drumroll_apply = true
    enable_resume_apply   = true
  }

  assert {
    condition = (
      spacelift_aws_integration_attachment.resume_apply[0].stack_id == spacelift_stack.accounts["oconnordev"].id &&
      spacelift_aws_integration_attachment.resume_apply[0].integration_id == spacelift_aws_integration.resume["apply"].id &&
      spacelift_aws_integration_attachment.drumroll_apply[0].stack_id == spacelift_stack.accounts["drumrollworld"].id &&
      spacelift_aws_integration_attachment.drumroll_apply[0].integration_id == spacelift_aws_integration.drumroll_apply.id
    )
    error_message = "Each writer must stay on its own site when both are enabled."
  }
}

run "production_phase_credentials" {
  command = apply

  variables {
    enable_production_apply = true
  }

  override_resource {
    target = spacelift_aws_integration.production["plan"]
    values = { id = "production-plan" }
  }
  override_resource {
    target = spacelift_aws_integration.production["apply"]
    values = { id = "production-apply" }
  }

  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.production["plan"]
    values = { external_id = "native-production-read" }
  }
  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.production["apply"]
    values = { external_id = "native-production-write" }
  }

  assert {
    condition = alltrue([
      for phase in ["plan", "apply"] :
      !spacelift_aws_integration.production[phase].autoattach_enabled &&
      spacelift_aws_integration.production[phase].role_arn == (phase == "plan" ? "arn:aws:iam::767397796791:role/spacelift-production-plan" : "arn:aws:iam::767397796791:role/spacelift") &&
      data.spacelift_aws_integration_attachment_external_id.production[phase].integration_id == spacelift_aws_integration.production[phase].id &&
      data.spacelift_aws_integration_attachment_external_id.production[phase].stack_id == spacelift_stack.accounts["production"].id &&
      data.spacelift_aws_integration_attachment_external_id.production[phase].read == (phase == "plan") &&
      data.spacelift_aws_integration_attachment_external_id.production[phase].write == (phase == "apply")
    ])
    error_message = "Derive distinct native phase IDs for the actual production stack, without autoattachment."
  }

  assert {
    condition = (
      spacelift_environment_variable.production_trust.stack_id == spacelift_stack.accounts["production"].id &&
      spacelift_environment_variable.production_trust.name == "TF_VAR_production_trust" &&
      jsondecode(spacelift_environment_variable.production_trust.value) == {
        account_id        = data.spacelift_account.current.aws_account_id
        read_external_id  = "native-production-read"
        write_external_id = "native-production-write"
      } &&
      spacelift_aws_integration_attachment.accounts["production"].integration_id == "production-plan" &&
      spacelift_aws_integration_attachment.accounts["production"].stack_id == spacelift_stack.accounts["production"].id &&
      spacelift_aws_integration_attachment.accounts["production"].read && !spacelift_aws_integration_attachment.accounts["production"].write &&
      spacelift_aws_integration_attachment.production_apply[0].integration_id == "production-apply" &&
      spacelift_aws_integration_attachment.production_apply[0].stack_id == spacelift_stack.accounts["production"].id &&
      !spacelift_aws_integration_attachment.production_apply[0].read && spacelift_aws_integration_attachment.production_apply[0].write &&
      !spacelift_stack.accounts["production"].terraform_external_state_access &&
      spacelift_stack.accounts["production"].before_init == tolist([chomp(local.preview_init["production"])]) &&
      length(spacelift_stack.accounts["production"].before_plan) == 1 &&
      strcontains(spacelift_stack.accounts["production"].before_plan[0], "arn:aws:sts::767397796791:assumed-role/spacelift-production-plan/?*") &&
      length(spacelift_stack.accounts["production"].before_apply) == 2 &&
      spacelift_stack.accounts["production"].before_apply[0] == chomp(local.trusted_init) &&
      strcontains(spacelift_stack.accounts["production"].before_apply[1], "arn:aws:sts::767397796791:assumed-role/spacelift/?*")
    )
    error_message = "Require direct phase credentials and tracked-master-only PRODUCTION applies."
  }
}

run "security_phase_credentials" {
  command = apply

  variables {
    enable_security_apply = true
  }

  override_resource {
    target = spacelift_aws_integration.security["plan"]
    values = { id = "security-plan" }
  }
  override_resource {
    target = spacelift_aws_integration.security["apply"]
    values = { id = "security-apply" }
  }

  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.security["plan"]
    values = { external_id = "native-security-read" }
  }
  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.security["apply"]
    values = { external_id = "native-security-write" }
  }

  assert {
    condition = alltrue([
      for phase in ["plan", "apply"] :
      !spacelift_aws_integration.security[phase].autoattach_enabled &&
      spacelift_aws_integration.security[phase].role_arn == (phase == "plan" ? "arn:aws:iam::482921124454:role/spacelift-security-plan" : "arn:aws:iam::482921124454:role/spacelift") &&
      data.spacelift_aws_integration_attachment_external_id.security[phase].integration_id == spacelift_aws_integration.security[phase].id &&
      data.spacelift_aws_integration_attachment_external_id.security[phase].stack_id == spacelift_stack.accounts["security"].id &&
      data.spacelift_aws_integration_attachment_external_id.security[phase].read == (phase == "plan") &&
      data.spacelift_aws_integration_attachment_external_id.security[phase].write == (phase == "apply")
    ])
    error_message = "Derive distinct native phase IDs for the actual security stack, without autoattachment."
  }

  assert {
    condition = (
      spacelift_environment_variable.security_trust.stack_id == spacelift_stack.accounts["security"].id &&
      spacelift_environment_variable.security_trust.name == "TF_VAR_security_trust" &&
      jsondecode(spacelift_environment_variable.security_trust.value) == {
        account_id        = data.spacelift_account.current.aws_account_id
        read_external_id  = "native-security-read"
        write_external_id = "native-security-write"
      } &&
      spacelift_aws_integration_attachment.accounts["security"].integration_id == "security-plan" &&
      spacelift_aws_integration_attachment.accounts["security"].stack_id == spacelift_stack.accounts["security"].id &&
      spacelift_aws_integration_attachment.accounts["security"].read && !spacelift_aws_integration_attachment.accounts["security"].write &&
      spacelift_aws_integration_attachment.security_apply[0].integration_id == "security-apply" &&
      spacelift_aws_integration_attachment.security_apply[0].stack_id == spacelift_stack.accounts["security"].id &&
      !spacelift_aws_integration_attachment.security_apply[0].read && spacelift_aws_integration_attachment.security_apply[0].write &&
      !spacelift_stack.accounts["security"].terraform_external_state_access &&
      spacelift_stack.accounts["security"].before_init == tolist([chomp(local.preview_init["security"])]) &&
      length(spacelift_stack.accounts["security"].before_plan) == 1 &&
      strcontains(spacelift_stack.accounts["security"].before_plan[0], "arn:aws:sts::482921124454:assumed-role/spacelift-security-plan/?*") &&
      length(spacelift_stack.accounts["security"].before_apply) == 2 &&
      spacelift_stack.accounts["security"].before_apply[0] == chomp(local.trusted_init) &&
      strcontains(spacelift_stack.accounts["security"].before_apply[1], "arn:aws:sts::482921124454:assumed-role/spacelift/?*")
    )
    error_message = "Require direct phase credentials and tracked-master-only SECURITY applies."
  }
}

run "tools_phase_credentials" {
  command = apply

  variables {
    enable_tools_apply = true
  }

  override_resource {
    target = spacelift_aws_integration.tools["plan"]
    values = { id = "tools-plan" }
  }
  override_resource {
    target = spacelift_aws_integration.tools["apply"]
    values = { id = "tools-apply" }
  }

  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.tools["plan"]
    values = { external_id = "native-tools-read" }
  }
  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.tools["apply"]
    values = { external_id = "native-tools-write" }
  }

  assert {
    condition = alltrue([
      for phase in ["plan", "apply"] :
      !spacelift_aws_integration.tools[phase].autoattach_enabled &&
      spacelift_aws_integration.tools[phase].role_arn == (phase == "plan" ? "arn:aws:iam::421680664125:role/spacelift-tools-plan" : "arn:aws:iam::421680664125:role/spacelift") &&
      data.spacelift_aws_integration_attachment_external_id.tools[phase].integration_id == spacelift_aws_integration.tools[phase].id &&
      data.spacelift_aws_integration_attachment_external_id.tools[phase].stack_id == spacelift_stack.accounts["tools"].id &&
      data.spacelift_aws_integration_attachment_external_id.tools[phase].read == (phase == "plan") &&
      data.spacelift_aws_integration_attachment_external_id.tools[phase].write == (phase == "apply")
    ])
    error_message = "Derive distinct native phase IDs for the actual tools stack, without autoattachment."
  }

  assert {
    condition = (
      spacelift_environment_variable.tools_trust.stack_id == spacelift_stack.accounts["tools"].id &&
      spacelift_environment_variable.tools_trust.name == "TF_VAR_tools_trust" &&
      jsondecode(spacelift_environment_variable.tools_trust.value) == {
        account_id        = data.spacelift_account.current.aws_account_id
        read_external_id  = "native-tools-read"
        write_external_id = "native-tools-write"
      } &&
      spacelift_aws_integration_attachment.accounts["tools"].integration_id == "tools-plan" &&
      spacelift_aws_integration_attachment.accounts["tools"].stack_id == spacelift_stack.accounts["tools"].id &&
      spacelift_aws_integration_attachment.accounts["tools"].read && !spacelift_aws_integration_attachment.accounts["tools"].write &&
      spacelift_aws_integration_attachment.tools_apply[0].integration_id == "tools-apply" &&
      spacelift_aws_integration_attachment.tools_apply[0].stack_id == spacelift_stack.accounts["tools"].id &&
      !spacelift_aws_integration_attachment.tools_apply[0].read && spacelift_aws_integration_attachment.tools_apply[0].write &&
      !spacelift_stack.accounts["tools"].terraform_external_state_access &&
      spacelift_stack.accounts["tools"].before_init == tolist([chomp(local.preview_init["tools"])]) &&
      length(spacelift_stack.accounts["tools"].before_plan) == 1 &&
      strcontains(spacelift_stack.accounts["tools"].before_plan[0], "arn:aws:sts::421680664125:assumed-role/spacelift-tools-plan/?*") &&
      length(spacelift_stack.accounts["tools"].before_apply) == 2 &&
      spacelift_stack.accounts["tools"].before_apply[0] == chomp(local.trusted_init) &&
      strcontains(spacelift_stack.accounts["tools"].before_apply[1], "arn:aws:sts::421680664125:assumed-role/spacelift/?*")
    )
    error_message = "Require direct phase credentials and tracked-master-only TOOLS applies."
  }
}

run "general_phase_credentials" {
  command = apply

  variables {
    enable_general_apply = true
  }

  override_resource {
    target = spacelift_aws_integration.general["plan"]
    values = { id = "general-plan" }
  }
  override_resource {
    target = spacelift_aws_integration.general["apply"]
    values = { id = "general-apply" }
  }

  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.general_phase["plan"]
    values = { external_id = "native-general-read" }
  }
  override_data {
    target = data.spacelift_aws_integration_attachment_external_id.general_phase["apply"]
    values = { external_id = "native-general-write" }
  }

  assert {
    condition = alltrue([
      for phase in ["plan", "apply"] :
      spacelift_aws_integration.general[phase].name == "oconnordev-general-${phase}" &&
      !spacelift_aws_integration.general[phase].generate_credentials_in_worker &&
      !spacelift_aws_integration.general[phase].autoattach_enabled &&
      spacelift_aws_integration.general[phase].role_arn == (phase == "plan" ? "arn:aws:iam::905418422177:role/spacelift-general-plan" : "arn:aws:iam::905418422177:role/spacelift") &&
      data.spacelift_aws_integration_attachment_external_id.general_phase[phase].integration_id == spacelift_aws_integration.general[phase].id &&
      data.spacelift_aws_integration_attachment_external_id.general_phase[phase].stack_id == spacelift_stack.accounts["general"].id &&
      data.spacelift_aws_integration_attachment_external_id.general_phase[phase].read == (phase == "plan") &&
      data.spacelift_aws_integration_attachment_external_id.general_phase[phase].write == (phase == "apply")
    ])
    error_message = "Derive distinct native phase IDs for the actual general stack, without autoattachment."
  }

  assert {
    condition = (
      spacelift_environment_variable.general_trust.stack_id == spacelift_stack.accounts["general"].id &&
      spacelift_environment_variable.general_trust.name == "TF_VAR_general_trust" &&
      jsondecode(spacelift_environment_variable.general_trust.value) == {
        account_id        = data.spacelift_account.current.aws_account_id
        read_external_id  = "native-general-read"
        write_external_id = "native-general-write"
      } &&
      spacelift_aws_integration_attachment.accounts["general"].integration_id == "general-plan" &&
      spacelift_aws_integration_attachment.accounts["general"].stack_id == spacelift_stack.accounts["general"].id &&
      spacelift_aws_integration_attachment.accounts["general"].read && !spacelift_aws_integration_attachment.accounts["general"].write &&
      spacelift_aws_integration_attachment.general_apply[0].integration_id == "general-apply" &&
      spacelift_aws_integration_attachment.general_apply[0].stack_id == spacelift_stack.accounts["general"].id &&
      !spacelift_aws_integration_attachment.general_apply[0].read && spacelift_aws_integration_attachment.general_apply[0].write &&
      !spacelift_stack.accounts["general"].terraform_external_state_access &&
      spacelift_stack.accounts["general"].before_init == tolist([chomp(local.trusted_init)]) &&
      length(spacelift_stack.accounts["general"].before_plan) == 1 &&
      strcontains(spacelift_stack.accounts["general"].before_plan[0], "arn:aws:sts::905418422177:assumed-role/spacelift-general-plan/?*") &&
      length(spacelift_stack.accounts["general"].before_apply) == 2 &&
      spacelift_stack.accounts["general"].before_apply[0] == chomp(local.trusted_init) &&
      strcontains(spacelift_stack.accounts["general"].before_apply[1], "arn:aws:sts::905418422177:assumed-role/spacelift/?*")
    )
    error_message = "Require direct phase credentials and tracked-master-only GENERAL applies."
  }
}
