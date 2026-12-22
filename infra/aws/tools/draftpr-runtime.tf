locals {
  draftpr_function_name = "hermes-draftpr"
}

data "archive_file" "draftpr" {
  type        = "zip"
  source_file = "${path.module}/lambdas/draftpr/draftpr.py"
  output_path = "${path.module}/.terraform-archives/draftpr.zip"
}

resource "aws_cloudwatch_log_group" "draftpr" {
  # checkov:skip=CKV_AWS_158:Encrypted with the default AWS-owned key; the runtime emits no payload or credential logs.
  # checkov:skip=CKV_AWS_338:Fourteen-day retention bounds operational logs, not an audit trail.
  name              = "/aws/lambda/${local.draftpr_function_name}"
  retention_in_days = 14
}

resource "aws_iam_role" "draftpr" {
  name = local.draftpr_function_name
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = "sts:AssumeRole", Principal = { Service = "lambda.amazonaws.com" } }]
  })
}

resource "aws_iam_role_policy" "draftpr" {
  name = "draftpr-github-secret-and-logs"
  role = aws_iam_role.draftpr.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      { Effect = "Allow", Action = ["secretsmanager:GetSecretValue"], Resource = [aws_secretsmanager_secret.github_machine_user_pat.arn] },
      { Effect = "Allow", Action = ["logs:CreateLogStream", "logs:PutLogEvents"], Resource = ["${aws_cloudwatch_log_group.draftpr.arn}:*"] }
    ]
  })
}

resource "aws_lambda_function" "draftpr" {
  # checkov:skip=CKV_AWS_116:Synchronous native gateway calls have no asynchronous retry queue.
  # checkov:skip=CKV_AWS_117:Public Secrets Manager and GitHub HTTPS need no VPC or NAT.
  # checkov:skip=CKV_AWS_173:Environment contains only the secret ARN and JSON key name, never credential values.
  # checkov:skip=CKV_AWS_272:Repository archive and source_code_hash bind the Python ZIP; account code signing is not configured.
  # checkov:skip=CKV_AWS_50:Synchronous requests carry private GitHub data and are not traced.
  function_name                  = local.draftpr_function_name
  role                           = aws_iam_role.draftpr.arn
  handler                        = "draftpr.handler"
  runtime                        = "python3.14"
  architectures                  = ["arm64"]
  timeout                        = 14
  memory_size                    = 128
  reserved_concurrent_executions = 1
  filename                       = data.archive_file.draftpr.output_path
  source_code_hash               = data.archive_file.draftpr.output_base64sha256

  environment {
    variables = {
      SECRET_ARN = aws_secretsmanager_secret.github_machine_user_pat.arn
      PAT_KEY    = var.hermes_github_machine_user_pat_json_key
    }
  }

  depends_on = [aws_cloudwatch_log_group.draftpr, aws_iam_role_policy.draftpr]
}

resource "aws_iam_role_policy" "draftpr_gateway_invoke" {
  name = "draftpr-native-invoke-only"
  role = aws_iam_role.hermes_gateway.id
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Action = ["lambda:InvokeFunction"], Resource = [aws_lambda_function.draftpr.arn] }]
  })
}
