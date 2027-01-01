locals {
  general_refresh = {
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "cloudtrail:DescribeTrails",
          "config:DescribeDeliveryChannels",
          "iam:ListOrganizationsFeatures",
          "organizations:DescribeOrganization",
          "organizations:ListAWSServiceAccessForOrganization",
          "organizations:ListAccounts",
          "organizations:ListDelegatedAdministrators",
          "organizations:ListRoots",
          "sso:ListInstances",
        ]
        Resource = ["*"]
        Condition = {
          StringEquals = { "aws:RequestedRegion" = "us-east-1" }
        }
      },
      {
        Effect = "Allow"
        Action = [
          "iam:GetRole",
          "iam:ListAttachedRolePolicies",
          "iam:ListRolePolicies",
        ]
        Resource = concat([
          aws_iam_role.spacelift.arn,
          aws_iam_role.general_plan.arn,
          aws_iam_service_linked_role.cloudtrail.arn,
          aws_iam_service_linked_role.access_analyzer.arn,
        ], aws_iam_role.config_recorder[*].arn)
      },
      {
        Effect   = "Allow"
        Action   = ["iam:GetRolePolicy"]
        Resource = [aws_iam_role.general_plan.arn]
      },
      {
        Effect = "Allow"
        Action = [
          "organizations:DescribePolicy",
          "organizations:ListTagsForResource",
          "organizations:ListTargetsForPolicy",
        ]
        Resource = [aws_organizations_policy.deny_leave_and_close_account.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["cloudtrail:GetTrailStatus", "cloudtrail:ListTags"]
        Resource = [local.cloudtrail_trail_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["config:DescribeConfigurationRecorderStatus", "config:DescribeConfigurationRecorders"]
        Resource = ["arn:aws:config:us-east-1:${local.general_account_id}:configuration-recorder/default/*"]
      },
      {
        Effect = "Allow"
        Action = [
          "identitystore:DescribeGroup",
          "identitystore:DescribeGroupMembership",
          "identitystore:DescribeUser",
        ]
        Resource = [
          "arn:aws:identitystore::${local.general_account_id}:identitystore/${local.identity_store_id}",
          "arn:aws:identitystore:::user/${aws_identitystore_user.andrew.user_id}",
          "arn:aws:identitystore:::group/${aws_identitystore_group.administrators.group_id}",
          "arn:aws:identitystore:::membership/${aws_identitystore_group_membership.andrew_administrator.membership_id}",
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "sso:DescribePermissionSet",
          "sso:ListAccountAssignments",
          "sso:ListManagedPoliciesInPermissionSet",
          "sso:ListTagsForResource",
        ]
        Resource = concat([
          local.identity_center_instance_arn,
          aws_ssoadmin_permission_set.administrators.arn,
        ], [for id in values(local.identity_center_accounts) : "arn:aws:sso:::account/${id}"])
      },
      {
        Effect   = "Allow"
        Action   = ["bcm-data-exports:GetExport", "bcm-data-exports:ListTagsForResource"]
        Resource = [aws_bcmdataexports_export.org_cost_usage.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["budgets:ListTagsForResource", "budgets:ViewBudget"]
        Resource = [aws_budgets_budget.monthly_cost.arn]
      },
      {
        Effect = "Allow"
        Action = [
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
        ]
        Resource = [aws_s3_bucket.org_cost_usage.arn]
      },
    ]
  }
}

resource "aws_iam_role_policy" "general_plan" {
  name   = "general-refresh"
  role   = aws_iam_role.general_plan.name
  policy = jsonencode(local.general_refresh)
}
