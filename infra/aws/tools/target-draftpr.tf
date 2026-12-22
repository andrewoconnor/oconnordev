locals {
  draftpr_tool = one(jsondecode(file("${local.adapter_root}/draftpr-mcp-tools.json")).toolSchemas)
}

resource "aws_bedrockagentcore_gateway_target" "draftpr" {
  name               = "draftpr"
  gateway_identifier = aws_bedrockagentcore_gateway.hermes.gateway_id
  description        = local.draftpr_tool.description

  credential_provider_configuration {
    gateway_iam_role {}
  }

  target_configuration {
    mcp {
      lambda {
        lambda_arn = aws_lambda_function.draftpr.arn
        tool_schema {
          inline_payload {
            name        = local.draftpr_tool.name
            description = local.draftpr_tool.description
            input_schema {
              type = "object"
              dynamic "property" {
                for_each = local.draftpr_tool.inputSchema.properties
                content {
                  name        = property.key
                  type        = property.value.type
                  description = property.value.description
                  required    = true
                }
              }
            }
          }
        }
      }
    }
  }

  depends_on = [
    aws_iam_role_policy.hermes_gateway_core,
    aws_iam_role_policy.draftpr_gateway_invoke,
    aws_iam_role_policy.hermes_gateway_policy_authorization,
  ]
}

resource "aws_bedrockagentcore_policy" "draftpr" {
  count = contains(var.hermes_github_allowed_repositories, "oconnordev") ? 1 : 0

  name             = "HermesDraftPRDescription"
  policy_engine_id = aws_bedrockagentcore_policy_engine.hermes.policy_engine_id
  description      = "Permit only the guarded oconnordev draft description tool."
  validation_mode  = "FAIL_ON_ANY_FINDINGS"

  definition {
    cedar {
      statement = <<-CEDAR
        permit (
          principal is AgentCore::OAuthUser,
          action == AgentCore::Action::"draftpr___updateDescription",
          resource == AgentCore::Gateway::"${aws_bedrockagentcore_gateway.hermes.gateway_arn}"
        )
        when {
          principal.hasTag("scope") &&
          principal.getTag("scope") == "${local.gateway_scope}"
        };
      CEDAR
    }
  }

  depends_on = [aws_bedrockagentcore_gateway_target.draftpr]
}
