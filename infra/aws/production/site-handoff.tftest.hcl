# Exercise the production workload HCL offline, without credentials or apply.
mock_provider "aws" {
  mock_resource "aws_sns_topic" {
    defaults = {
      arn = "arn:aws:sns:us-east-1:767397796791:oconnordev-alerts"
    }
  }
  mock_data "aws_partition" {
    defaults = { partition = "aws" }
  }
  mock_resource "aws_route53_zone" {
    defaults = {
      id      = "Z02434432RXWI3WCMIEA2"
      zone_id = "Z02434432RXWI3WCMIEA2"
    }
  }
  mock_resource "aws_iam_role" {
    defaults = { arn = "arn:aws:iam::767397796791:role/offline-test" }
  }
  mock_resource "aws_kms_key" {
    defaults = { arn = "arn:aws:kms:us-east-1:767397796791:key/00000000-0000-0000-0000-000000000000" }
  }
  mock_data "aws_kms_key" {
    defaults = {
      arn = "arn:aws:kms:us-east-1:767397796791:key/00000000-0000-0000-0000-000000000000"
    }
  }
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
  mock_resource "aws_acm_certificate" {
    defaults = {
      arn = "arn:aws:acm:us-east-1:767397796791:certificate/00000000-0000-0000-0000-000000000000"
    }
  }
}

variables {
  spacelift_run_id = "offline-delivery-test"
}


run "thundermail_records_match_exported_dns" {
  command = plan
  assert {
    condition = toset(keys(aws_route53_record.thundermail)) == toset(keys(jsondecode(file("${path.module}/testdata/thundermail-records.json")))) && alltrue([
      for key, record in aws_route53_record.thundermail :
      record.zone_id == "Z02434432RXWI3WCMIEA2" &&
      trimsuffix(record.name, ".") == trimsuffix(jsondecode(file("${path.module}/testdata/thundermail-records.json"))[key].name, ".") &&
      record.type == jsondecode(file("${path.module}/testdata/thundermail-records.json"))[key].type &&
      record.ttl == jsondecode(file("${path.module}/testdata/thundermail-records.json"))[key].ttl &&
      record.records == toset(jsondecode(file("${path.module}/testdata/thundermail-records.json"))[key].records)
    ])
    error_message = "Adopt exactly the exported mail record names, types, TTLs and values in the existing zone."
  }
}

run "shared_zone_certificate_and_dnssec_stay_production" {
  command = plan
  assert {
    condition     = aws_route53_zone.oconnordev.name == "oconnor.dev" && aws_acm_certificate.oconnordev.domain_name == "oconnor.dev" && contains(aws_acm_certificate.oconnordev.subject_alternative_names, "*.oconnor.dev") && aws_route53_key_signing_key.oconnordev.key_management_service_arn == aws_kms_key.dnssec.arn
    error_message = "Shared zone, wildcard certificate and DNSSEC must stay in production for Hermes MCP."
  }
}

run "no_plan_trust_without_integration" {
  command = plan

  assert {
    condition     = length(aws_iam_role.drumroll_plan) == 0
    error_message = "No role may exist before Spacelift supplies the pilot integration."
  }
}

run "drumroll_plan_is_read_only" {
  command = plan

  variables {
    drumroll_plan_trust = {
      account_id     = "123456789012"
      integration_id = "01AAAAAAAAAAAAAAAAAAAAAAAA"
    }
  }

  assert {
    condition = (
      jsondecode(aws_iam_role.drumroll_plan[0].assume_role_policy).Statement[0].Condition.StringEquals["sts:ExternalId"] == "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@drumrollworld@read" &&
      jsondecode(aws_iam_role.drumroll_plan[0].assume_role_policy).Statement[0].Principal.AWS == "arn:aws:iam::123456789012:root"
    )
    error_message = "Only the pilot's native read attachment may assume this role."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_iam_role_policy.drumroll_plan[0].policy).Statement :
      statement.Effect == "Allow" && statement.Resource != "*" && alltrue([
        for action in statement.Action : can(regex("^(acm|cloudfront|cloudwatch|iam|route53|s3):(Get|List|Describe)[A-Za-z0-9]+$", action)) && !startswith(action, "s3:GetObject")
      ])
    ])
    error_message = "Only explicit metadata reads are allowed; no role chaining, object contents or writes."
  }
}

run "reject_wildcard_integration" {
  command = plan

  variables {
    drumroll_plan_trust = { account_id = "123456789012", integration_id = "*" }
  }

  expect_failures = [var.drumroll_plan_trust]
}
