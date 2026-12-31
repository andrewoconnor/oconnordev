locals {
  hermes_cognito_client_id = "addce6f5cl1dv7qbsuejv56v4"
  hermes_cognito_domain    = "hermes-mcp-${data.aws_caller_identity.current.account_id}"
  cognito_issuer           = "https://cognito-idp.${data.aws_region.current.region}.amazonaws.com/${aws_cognito_user_pool.hermes.id}"
  cognito_token_url        = "https://${aws_cognito_user_pool_domain.hermes.domain}.auth.${data.aws_region.current.region}.amazoncognito.com/oauth2/token"
}

resource "aws_cognito_user_pool" "hermes" {
  name = "hermes-mcp-m2m"

  admin_create_user_config {
    allow_admin_create_user_only = true
  }

  password_policy {
    minimum_length    = 20
    require_lowercase = true
    require_numbers   = true
    require_symbols   = true
    require_uppercase = true
  }
}

resource "aws_cognito_resource_server" "hermes" {
  user_pool_id = aws_cognito_user_pool.hermes.id
  identifier   = "hermes-mcp"
  name         = "Hermes MCP gateway"

  scope {
    scope_name        = "invoke"
    scope_description = "Invoke the shared Hermes MCP Gateway."
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_cognito_user_pool_domain" "hermes" {
  domain       = local.hermes_cognito_domain
  user_pool_id = aws_cognito_user_pool.hermes.id
}

removed {
  from = aws_cognito_user_pool_client.hermes
  lifecycle {
    destroy = false
  }
}
