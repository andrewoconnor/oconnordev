mock_provider "aws" {}

variables {
  general_trust = {
    account_id        = "324880187172"
    read_external_id  = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-general@read"
    write_external_id = "andrewoconnor@01CCCCCCCCCCCCCCCCCCCCCCCC@oconnordev-general@write"
  }
}

run "exclusive_writer_trust" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  assert {
    condition = jsondecode(aws_iam_role.spacelift.assume_role_policy).Statement == [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = "arn:aws:iam::324880187172:root" }
      Condition = { StringEquals = { "sts:ExternalId" = var.general_trust.write_external_id } }
    }]
    error_message = "Trust only the dedicated GENERAL writer ID."
  }
}
