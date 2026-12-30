resource "aws_iam_role_policy" "security_plan" {
  name = "security-refresh"
  role = aws_iam_role.security_plan.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["config:DescribeConfigurationAggregators", "config:DescribeDeliveryChannels"]
        Resource = "*"
        Condition = {
          StringEquals = { "aws:RequestedRegion" = local.security_region }
        }
      },
      {
        Effect   = "Allow"
        Action   = ["config:DescribeConfigurationRecorders", "config:DescribeConfigurationRecorderStatus"]
        Resource = "arn:aws:config:${local.security_region}:${local.accounts["SECURITY"]}:configuration-recorder/${aws_config_configuration_recorder.security.name}/*"
      },
      {
        Effect   = "Allow"
        Action   = ["config:ListTagsForResource"]
        Resource = aws_config_configuration_aggregator.organization.arn
      },
      {
        Effect = "Allow"
        Action = ["iam:GetRole", "iam:GetRolePolicy", "iam:ListAttachedRolePolicies", "iam:ListRolePolicies"]
        Resource = [
          aws_iam_role.config_aggregator.arn,
          aws_iam_role.config_recorder.arn,
          aws_iam_role.security_gateway.arn,
          aws_iam_role.spacelift.arn,
          aws_iam_role.security_plan.arn,
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["access-analyzer:GetAnalyzer"]
        Resource = aws_accessanalyzer_analyzer.organization.arn
      },
      {
        Effect   = "Allow"
        Action   = ["athena:GetNamedQuery", "athena:GetWorkGroup", "athena:ListTagsForResource"]
        Resource = local.athena_workgroup_arn
      },
      {
        Effect = "Allow"
        Action = [
          "bedrock-agentcore:GetGateway",
          "bedrock-agentcore:GetGatewayTarget",
          "bedrock-agentcore:GetResourcePolicy",
          "bedrock-agentcore:ListTagsForResource",
        ]
        Resource = aws_bedrockagentcore_gateway.security.gateway_arn
      },
      {
        Effect   = "Allow"
        Action   = ["glue:GetDatabase"]
        Resource = [local.glue_catalog_arn, local.glue_database_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["glue:GetTags"]
        Resource = local.glue_database_arn
      },
      {
        Effect   = "Allow"
        Action   = ["glue:GetPartitionIndexes", "glue:GetTable"]
        Resource = [local.glue_catalog_arn, local.glue_database_arn, local.glue_table_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["oam:GetSink", "oam:GetSinkPolicy", "oam:ListTagsForResource"]
        Resource = aws_oam_sink.cloudwatch_logs.arn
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
        Resource = [
          aws_s3_bucket.athena_results.arn,
          aws_s3_bucket.cloudtrail.arn,
          aws_s3_bucket.config.arn,
        ]
        Condition = {
          StringEquals = { "s3:ResourceAccount" = local.accounts["SECURITY"] }
        }
      },
    ]
  })
}
