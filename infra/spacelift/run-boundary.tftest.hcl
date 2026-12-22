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
