mock_provider "aws" {}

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

run "shared_role_trust" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  assert {
    condition = jsondecode(aws_iam_role.spacelift.assume_role_policy).Statement == [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = "arn:aws:iam::324880187172:root" }
      Condition = { StringEquals = { "sts:ExternalId" = [one(var.spacelift_external_ids), var.general_trust.write_external_id] } }
    }]
    error_message = "Trust only the combined and dedicated GENERAL writer IDs."
  }
}

run "reject_general_and_tools" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    spacelift_external_ids = [
      for key in ["general", "tools"] : "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-${key}@write"
    ]
  }

  expect_failures = [aws_iam_role.spacelift]
}

run "reject_unapproved_stack" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    spacelift_external_ids = [
      "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-tools@write"
    ]
  }

  expect_failures = [aws_iam_role.spacelift]
}

run "reject_other_integration" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    spacelift_integration_id = "01BBBBBBBBBBBBBBBBBBBBBBBB"
  }

  expect_failures = [aws_iam_role.spacelift]
}

run "reject_wildcard" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    spacelift_external_ids = ["andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@*"]
  }

  expect_failures = [aws_iam_role.spacelift]
}

run "reject_production_shared_id" {
  command = plan

  plan_options {
    target = [aws_iam_role.spacelift]
  }

  variables {
    spacelift_external_ids = [
      for key in ["general", "production", "security", "tools"] : "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-${key}@write"
    ]
  }

  expect_failures = [aws_iam_role.spacelift]
}
