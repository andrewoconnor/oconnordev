mock_provider "aws" {
  mock_data "aws_iam_policy_document" {
    defaults = { json = "{}" }
  }
}

variables {
  general_trust = {
    account_id        = "324880187172"
    read_external_id  = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-general@read"
    write_external_id = "andrewoconnor@01CCCCCCCCCCCCCCCCCCCCCCCC@oconnordev-general@write"
  }
  spacelift_account_id     = "324880187172"
  spacelift_integration_id = "01AAAAAAAAAAAAAAAAAAAAAAAA"
  spacelift_external_ids = [
    "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-general@write"
  ]
}

run "reject_wrong_stack" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    general_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-tools@read"
      write_external_id = "andrewoconnor@01CCCCCCCCCCCCCCCCCCCCCCCC@oconnordev-general@write"
    }
  }

  expect_failures = [var.general_trust]
}

run "reject_wrong_phase" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    general_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-general@write"
      write_external_id = "andrewoconnor@01CCCCCCCCCCCCCCCCCCCCCCCC@oconnordev-general@write"
    }
  }

  expect_failures = [var.general_trust]
}

run "reject_same_integration" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    general_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-general@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-general@write"
    }
  }

  expect_failures = [var.general_trust]
}

run "reject_wrong_account" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    general_trust = {
      account_id        = "123456789012"
      read_external_id  = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-general@read"
      write_external_id = "andrewoconnor@01CCCCCCCCCCCCCCCCCCCCCCCC@oconnordev-general@write"
    }
  }

  expect_failures = [var.general_trust]
}

run "reject_combined_writer" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    general_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-general@read"
      write_external_id = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-general@write"
    }
  }

  expect_failures = [aws_iam_role.spacelift]
}

run "reject_wildcard_reader" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    general_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01*@oconnordev-general@read"
      write_external_id = "andrewoconnor@01CCCCCCCCCCCCCCCCCCCCCCCC@oconnordev-general@write"
    }
  }

  expect_failures = [var.general_trust]
}

run "general_refresh" {
  command = plan

  plan_options {
    target = [aws_iam_role_policy.general_plan]
  }

  override_data {
    target = data.aws_ssoadmin_instances.organization
    values = {
      arns               = ["arn:aws:sso:::instance/ssoins-test"]
      identity_store_ids = ["d-1234567890"]
    }
  }

  override_data {
    target = data.aws_caller_identity.current
    values = { account_id = "905418422177" }
  }

  assert {
    condition = (
      aws_iam_role.general_plan.name == "spacelift-general-plan" &&
      aws_iam_role_policy.general_plan.role == aws_iam_role.general_plan.name &&
      jsondecode(aws_iam_role.general_plan.assume_role_policy).Statement == [{
        Effect    = "Allow"
        Action    = "sts:AssumeRole"
        Principal = { AWS = "arn:aws:iam::324880187172:root" }
        Condition = { StringEquals = { "sts:ExternalId" = var.general_trust.read_external_id } }
      }]
    )
    error_message = "Only the native GENERAL reader may assume the refresh role."
  }

  assert {
    condition = toset(flatten([for s in local.general_refresh.Statement : s.Action])) == toset([
      "bcm-data-exports:GetExport",
      "bcm-data-exports:ListTagsForResource",
      "budgets:ListTagsForResource",
      "budgets:ViewBudget",
      "cloudtrail:DescribeTrails",
      "cloudtrail:GetTrailStatus",
      "cloudtrail:ListTags",
      "config:DescribeConfigurationRecorderStatus",
      "config:DescribeConfigurationRecorders",
      "config:DescribeDeliveryChannels",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:ListAttachedRolePolicies",
      "iam:ListOrganizationsFeatures",
      "iam:ListRolePolicies",
      "identitystore:DescribeGroup",
      "identitystore:DescribeGroupMembership",
      "identitystore:DescribeUser",
      "organizations:DescribeOrganization",
      "organizations:DescribePolicy",
      "organizations:ListAWSServiceAccessForOrganization",
      "organizations:ListAccounts",
      "organizations:ListDelegatedAdministrators",
      "organizations:ListRoots",
      "organizations:ListTagsForResource",
      "organizations:ListTargetsForPolicy",
      "s3:GetAccelerateConfiguration",
      "s3:GetBucketAcl",
      "s3:GetBucketCORS",
      "s3:GetBucketLogging",
      "s3:GetBucketObjectLockConfiguration",
      "s3:GetBucketOwnershipControls",
      "s3:GetBucketPolicy",
      "s3:GetBucketPublicAccessBlock",
      "s3:GetBucketRequestPayment",
      "s3:GetBucketVersioning",
      "s3:GetBucketWebsite",
      "s3:GetEncryptionConfiguration",
      "s3:GetLifecycleConfiguration",
      "s3:GetReplicationConfiguration",
      "s3:ListBucket",
      "s3:ListTagsForResource",
      "sso:DescribePermissionSet",
      "sso:ListAccountAssignments",
      "sso:ListInstances",
      "sso:ListManagedPoliciesInPermissionSet",
      "sso:ListTagsForResource",
      ]) && alltrue([
      for s in local.general_refresh.Statement :
      s.Effect == "Allow"
    ]) && local.general_refresh.Statement[0].Condition.StringEquals["aws:RequestedRegion"] == "us-east-1"
    error_message = "Restrict refresh to explicit metadata reads and region-bound discovery."
  }
}