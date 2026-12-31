removed {
  from = aws_ssm_parameter.alarm_webhook_hmac
  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_ssm_parameter.consent_link_key
  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_ssm_parameter.spacelift_api_key
  lifecycle {
    destroy = false
  }
}

removed {
  from = aws_ssm_parameter.thundermail
  lifecycle {
    destroy = false
  }
}

locals {
  parameter_arn_prefix = "arn:${data.aws_partition.current.partition}:ssm:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}:parameter"

  alarm_webhook_hmac_parameter_name = "/hermes/webhooks/aws-alarms-hmac"
  consent_link_key_parameter_name   = "/hermes/oauth-callback/consent-link-key"
  spacelift_api_key_parameter_name  = "/hermes/spacelift/api-key"
  thundermail_parameter_name        = "/hermes/thundermail/app-password"

  alarm_webhook_hmac_parameter_arn = "${local.parameter_arn_prefix}${local.alarm_webhook_hmac_parameter_name}"
  consent_link_key_parameter_arn   = "${local.parameter_arn_prefix}${local.consent_link_key_parameter_name}"
  spacelift_api_key_parameter_arn  = "${local.parameter_arn_prefix}${local.spacelift_api_key_parameter_name}"
  thundermail_parameter_arn        = "${local.parameter_arn_prefix}${local.thundermail_parameter_name}"
}
