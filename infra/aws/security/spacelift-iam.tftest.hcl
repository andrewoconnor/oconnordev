mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = { account_id = "482921124454" }
  }
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}" }
  }
  mock_resource "aws_bedrockagentcore_gateway" {
    defaults = {
      gateway_arn = "arn:aws:bedrock-agentcore:us-east-1:482921124454:gateway/offline-abcdefghij"
      gateway_id  = "offline-abcdefghij"
    }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::482921124454:role/offline-test" }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
}

variables {
  spacelift_run_id = "offline-test"
  security_trust = {
    account_id        = "324880187172"
    read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-security@read"
    write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-security@write"
  }
}

run "security_phase_roles" {
  command = plan

  assert {
    condition = (
      aws_iam_role_policy.security_plan.role == aws_iam_role.security_plan.name &&
      alltrue([for statement in jsondecode(aws_iam_role_policy.security_plan.policy).Statement :
        statement.Effect == "Allow" && alltrue([for action in statement.Action :
          can(regex("^[a-z0-9-]+:(Get|Describe|List)[a-zA-Z]+$", action)) && !startswith(action, "s3:GetObject")
        ]) && (statement.Resource != "*" || statement.Action == ["config:DescribeConfigurationAggregators", "config:DescribeDeliveryChannels"])
      ])
    )
    error_message = "Limit SECURITY planning to refresh reads without object contents or role chaining."
  }

  assert {
    condition = (
      aws_iam_role.spacelift.name == "spacelift" &&
      aws_iam_role_policy_attachment.spacelift.role == aws_iam_role.spacelift.name &&
      aws_iam_role_policy_attachment.spacelift.policy_arn == "arn:aws:iam::aws:policy/AdministratorAccess" &&
      jsondecode(aws_iam_role.spacelift.assume_role_policy).Statement == [
        {
          Effect    = "Allow"
          Action    = "sts:AssumeRole"
          Principal = { AWS = "arn:aws:iam::905418422177:role/spacelift" }
        },
        {
          Effect    = "Allow"
          Action    = "sts:AssumeRole"
          Principal = { AWS = "arn:aws:iam::324880187172:root" }
          Condition = { StringEquals = { "sts:ExternalId" = var.security_trust.write_external_id } }
        }
      ]
    )
    error_message = "Only GENERAL and the native SECURITY writer may assume the existing admin role."
  }

  assert {
    condition = (
      aws_iam_role.security_plan.name == "spacelift-security-plan" &&
      jsondecode(aws_iam_role.security_plan.assume_role_policy).Statement == [{
        Effect    = "Allow"
        Action    = "sts:AssumeRole"
        Principal = { AWS = "arn:aws:iam::324880187172:root" }
        Condition = { StringEquals = { "sts:ExternalId" = var.security_trust.read_external_id } }
      }]
    )
    error_message = "Only the native SECURITY reader may assume the plan role directly."
  }
}

run "reject_other_account" {
  command = plan
  variables {
    security_trust = {
      account_id        = "123456789012"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-security@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-security@write"
    }
  }
  expect_failures = [var.security_trust]
}

run "reject_other_stack" {
  command = plan
  variables {
    security_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-security@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-production@write"
    }
  }
  expect_failures = [var.security_trust]
}

run "reject_wrong_phase" {
  command = plan
  variables {
    security_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-security@write"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-security@write"
    }
  }
  expect_failures = [var.security_trust]
}

run "reject_shared_integration" {
  command = plan
  variables {
    security_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-security@read"
      write_external_id = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-security@write"
    }
  }
  expect_failures = [var.security_trust]
}

run "reject_wildcard" {
  command = plan
  variables {
    security_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-security@read"
      write_external_id = "andrewoconnor@*@oconnordev-security@write"
    }
  }
  expect_failures = [var.security_trust]
}
