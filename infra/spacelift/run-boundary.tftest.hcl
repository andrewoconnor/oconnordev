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
          spacelift_stack.gcp_google_auth,
        ],
        values(spacelift_stack.accounts)
        ) : (
        stack.branch == "master" && !stack.autodeploy && !stack.allow_run_promotion &&
        contains(stack.labels, "feature:ignore_runtime_config") && stack.before_init == tolist([chomp(local.trusted_init)])
      )
    ])
    error_message = "Privileged stacks must enforce the master gate outside the checkout."
  }
}

run "only_drumroll_leaves_the_shared_integration" {
  command = plan

  assert {
    condition     = length(spacelift_aws_integration_attachment.drumroll_apply) == 0
    error_message = "Do not attach a writer before its trust is provisioned."
  }

  assert {
    condition = alltrue([
      for key, attachment in spacelift_aws_integration_attachment.accounts :
      attachment.read && attachment.write == (key != "drumrollworld")
    ])
    error_message = "Drumroll must have a read-only planner and other stacks must retain both phases."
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
      spacelift_stack.accounts["drumrollworld"].before_plan == tolist([chomp(local.drumroll_identity.plan)]) &&
      spacelift_stack.accounts["drumrollworld"].before_apply == tolist([chomp(local.drumroll_identity.apply)]) &&
      data.spacelift_aws_integration_attachment_external_id.drumroll["read"].read &&
      !data.spacelift_aws_integration_attachment_external_id.drumroll["read"].write &&
      !data.spacelift_aws_integration_attachment_external_id.drumroll["write"].read &&
      data.spacelift_aws_integration_attachment_external_id.drumroll["write"].write &&
      alltrue([for key, attachment in spacelift_aws_integration_attachment.accounts : attachment.integration_id == "shared" if key != "drumrollworld"])
    )
    error_message = "Use dedicated, mutually exclusive Drumroll attachments only on the site stack."
  }
}
