resource "aws_iam_role_policy" "tools_plan" {
  name = "tools-refresh"
  role = aws_iam_role.tools_plan.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([
      {
        Effect = "Allow"
        Action = [
          "cognito-idp:DescribeUserPoolDomain",
          "config:DescribeDeliveryChannels",
          "kms:ListAliases",
          "logs:DescribeLogGroups",
          "servicequotas:GetAWSDefaultServiceQuota",
        ]
        Resource = ["*"]
        Condition = {
          StringEquals = { "aws:RequestedRegion" = "us-east-1" }
        }
      },
      {
        Effect = "Allow"
        Action = [
          "bedrock-agentcore:GetGateway",
          "bedrock-agentcore:GetGatewayTarget",
          "bedrock-agentcore:ListTagsForResource",
        ]
        Resource = [aws_bedrockagentcore_gateway.hermes.gateway_arn]
      },
      {
        Effect   = "Allow"
        Action   = ["bedrock-agentcore:GetPolicyEngine", "bedrock-agentcore:ListTagsForResource"]
        Resource = [aws_bedrockagentcore_policy_engine.hermes.policy_engine_arn]
      },
      {
        Effect = "Allow"
        Action = ["bedrock-agentcore:GetPolicy"]
        Resource = [
          aws_bedrockagentcore_policy_engine.hermes.policy_engine_arn,
          "${aws_bedrockagentcore_policy_engine.hermes.policy_engine_arn}/policy/*",
        ]
      },
      {
        Effect = "Allow"
        Action = ["bedrock-agentcore:GetWorkloadIdentity", "bedrock-agentcore:ListTagsForResource"]
        Resource = [
          local.schwab_identity_directory,
          aws_bedrockagentcore_workload_identity.gateway.workload_identity_arn,
          aws_bedrockagentcore_workload_identity.schwab.workload_identity_arn,
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "bedrock-agentcore:GetApiKeyCredentialProvider",
          "bedrock-agentcore:GetOauth2CredentialProvider",
          "bedrock-agentcore:ListTagsForResource",
        ]
        Resource = [
          local.schwab_token_vault,
          aws_bedrockagentcore_api_key_credential_provider.github.credential_provider_arn,
          aws_bedrockagentcore_api_key_credential_provider.spacelift.credential_provider_arn,
          aws_bedrockagentcore_oauth2_credential_provider.google.credential_provider_arn,
          aws_bedrockagentcore_oauth2_credential_provider.outlook.credential_provider_arn,
          aws_bedrockagentcore_oauth2_credential_provider.schwab.credential_provider_arn,
        ]
      },
      {
        Effect = "Allow"
        Action = ["cloudwatch:DescribeAlarms", "cloudwatch:ListTagsForResource"]
        Resource = [
          aws_cloudwatch_metric_alarm.gateway_user_errors.arn,
          aws_cloudwatch_metric_alarm.spacelift_rotation_errors.arn,
          aws_cloudwatch_metric_alarm.spacelift_session_token_stale.arn,
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "cognito-idp:AdminGetUser",
          "cognito-idp:DescribeResourceServer",
          "cognito-idp:DescribeUserPool",
          "cognito-idp:GetUserPoolMfaConfig",
        ]
        Resource = [aws_cognito_user_pool.hermes.arn]
      },
      {
        Effect = "Allow"
        Action = ["config:DescribeConfigurationRecorderStatus", "config:DescribeConfigurationRecorders"]
        Resource = [
          "arn:aws:config:us-east-1:${local.accounts["TOOLS"]}:configuration-recorder/${aws_config_configuration_recorder.hermes.name}/*",
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["ecr:DescribeRepositories", "ecr:GetRepositoryPolicy", "ecr:ListTagsForResource"]
        Resource = [aws_ecr_repository.tools_images.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["events:DescribeEventBus"]
        Resource = ["arn:aws:events:us-east-1:${local.accounts["TOOLS"]}:event-bus/default"]
      },
      {
        Effect   = "Allow"
        Action   = ["events:DescribeRule", "events:ListTagsForResource", "events:ListTargetsByRule"]
        Resource = [aws_cloudwatch_event_rule.alarm_webhook.arn, aws_cloudwatch_event_rule.spacelift_rotation.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["iam:GetOpenIDConnectProvider"]
        Resource = [aws_iam_openid_connect_provider.github_actions.arn]
      },
      {
        Effect = "Allow"
        Action = ["iam:GetRole", "iam:GetRolePolicy", "iam:ListAttachedRolePolicies", "iam:ListRolePolicies"]
        Resource = [
          aws_iam_role.alarm_webhook.arn,
          aws_iam_role.config_recorder.arn,
          aws_iam_role.drumrollworld_broker.arn,
          aws_iam_role.github_actions_broker.arn,
          aws_iam_role.hermes_gateway.arn,
          aws_iam_role.oauth_callback.arn,
          aws_iam_role.plaid.arn,
          aws_iam_role.schwab.arn,
          aws_iam_role.spacelift.arn,
          aws_iam_role.spacelift_rotation.arn,
          aws_iam_role.thundermail.arn,
          aws_iam_role.tools_image_publisher.arn,
          aws_iam_role.tools_plan.arn,
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["kms:DescribeKey", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:ListResourceTags"]
        Resource = [aws_kms_key.outlook_signing.arn]
      },
      {
        Effect = "Allow"
        Action = ["lambda:GetFunction", "lambda:GetFunctionCodeSigningConfig", "lambda:ListVersionsByFunction"]
        Resource = [
          aws_lambda_function.alarm_webhook.arn,
          aws_lambda_function.oauth_callback.arn,
          aws_lambda_function.plaid.arn,
          aws_lambda_function.schwab.arn,
          aws_lambda_function.spacelift_rotation.arn,
          aws_lambda_function.thundermail.arn,
        ]
      },
      {
        Effect = "Allow"
        Action = ["lambda:GetPolicy"]
        Resource = [
          aws_lambda_function.alarm_webhook.arn,
          aws_lambda_function.oauth_callback.arn,
          aws_lambda_function.spacelift_rotation.arn,
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["lambda:GetFunctionEventInvokeConfig"]
        Resource = [aws_lambda_function.alarm_webhook.arn, aws_lambda_function.spacelift_rotation.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["lambda:GetFunctionUrlConfig"]
        Resource = [aws_lambda_function.oauth_callback.arn]
      },
      {
        Effect = "Allow"
        Action = ["logs:ListTagsForResource"]
        Resource = [
          aws_cloudwatch_log_group.alarm_webhook.arn,
          aws_cloudwatch_log_group.gateway_application_logs.arn,
          aws_cloudwatch_log_group.oauth_callback.arn,
          aws_cloudwatch_log_group.plaid.arn,
          aws_cloudwatch_log_group.schwab.arn,
          aws_cloudwatch_log_group.spacelift_rotation.arn,
          aws_cloudwatch_log_group.thundermail.arn,
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["logs:GetDeliverySource", "logs:ListTagsForResource"]
        Resource = [aws_cloudwatch_log_delivery_source.gateway_application_logs.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["logs:GetDeliveryDestination", "logs:ListTagsForResource"]
        Resource = [aws_cloudwatch_log_delivery_destination.gateway_application_logs.arn]
      },
      {
        Effect = "Allow"
        Action = ["secretsmanager:DescribeSecret", "secretsmanager:GetResourcePolicy"]
        Resource = [
          aws_secretsmanager_secret.github_machine_user_pat.arn,
          aws_secretsmanager_secret.google_oauth_client.arn,
          aws_secretsmanager_secret.plaid.arn,
          aws_secretsmanager_secret.schwab_oauth_client.arn,
          aws_secretsmanager_secret.spacelift_session_token.arn,
        ]
      },
      {
        Effect   = "Allow"
        Action   = ["servicequotas:GetServiceQuota"]
        Resource = [aws_servicequotas_service_quota.lambda_concurrent_executions.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["sns:GetSubscriptionAttributes", "sns:GetTopicAttributes", "sns:ListTagsForResource"]
        Resource = [aws_sns_topic.alerts.arn]
      },
      {
        Effect   = "Allow"
        Action   = ["sqs:GetQueueAttributes", "sqs:ListQueueTags"]
        Resource = [aws_sqs_queue.spacelift_rotation_delivery.arn, aws_sqs_queue.spacelift_rotation_failure.arn]
      }
      ], [for link in aws_oam_link.security_logs : {
        Effect   = "Allow"
        Action   = ["oam:GetLink", "oam:ListTagsForResource"]
        Resource = [link.arn]
    }])
  })
}
