# Exercise the production workload HCL offline, without credentials or apply.
mock_provider "aws" {
  mock_resource "aws_sns_topic_subscription" {
    defaults = {
      pending_confirmation           = false
      confirmation_was_authenticated = true
    }
  }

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
  production_trust = {
    account_id        = "324880187172"
    read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-production@read"
    write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-production@write"
  }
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
    condition     = length(aws_iam_role.drumroll_plan) == 0 && length(aws_iam_role.drumroll_apply) == 0
    error_message = "No role may exist before Spacelift supplies the pilot integration."
  }
}

run "drumroll_plan_is_read_only" {
  command = plan

  variables {
    drumroll_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@drumrollworld@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@drumrollworld@write"
    }
  }

  assert {
    condition = (
      jsondecode(aws_iam_role.drumroll_plan[0].assume_role_policy).Statement[0].Condition.StringEquals["sts:ExternalId"] == "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@drumrollworld@read" &&
      jsondecode(aws_iam_role.drumroll_plan[0].assume_role_policy).Statement[0].Principal.AWS == "arn:aws:iam::324880187172:root"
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

  assert {
    condition = (
      jsondecode(aws_iam_role.drumroll_apply[0].assume_role_policy).Statement[0].Condition.StringEquals["sts:ExternalId"] == var.drumroll_plan_trust.write_external_id &&
      jsondecode(aws_iam_role.drumroll_apply[0].assume_role_policy).Statement[0].Principal.AWS == "arn:aws:iam::324880187172:root" &&
      contains(flatten([for s in jsondecode(aws_iam_role_policy.drumroll_plan[0].policy).Statement : s.Action]), "s3:GetAccelerateConfiguration")
    )
    error_message = "Require the exact write attachment and complete S3 refresh access."
  }

  assert {
    condition = (
      toset(flatten([for statement in jsondecode(aws_iam_role_policy.drumroll_apply[0].policy).Statement : statement.Action])) == setunion(
        toset(flatten([for statement in local.drumroll_reads : statement.Action])),
        toset([
          "cloudfront:UpdateDistribution", "cloudfront:UpdateOriginAccessControl", "cloudfront:UpdateResponseHeadersPolicy",
          "cloudwatch:PutMetricAlarm", "route53:UpdateHealthCheck", "route53:ChangeResourceRecordSets", "route53:GetChange",
          "s3:PutBucketTagging", "s3:TagResource", "s3:UntagResource",
        ])
        ) && alltrue([
          for statement in jsondecode(aws_iam_role_policy.drumroll_apply[0].policy).Statement :
          alltrue([for resource in flatten([statement.Resource]) : !strcontains(resource, "*") || resource == "arn:aws:route53:::change/*"])
      ])
    )
    error_message = "Limit the writer to site reads and explicit updates. Only generated Route 53 change IDs may use a wildcard."
  }

  assert {
    condition = alltrue([
      for statement in jsondecode(aws_iam_role_policy.drumroll_apply[0].policy).Statement :
      statement.Resource == local.drumroll_zone && try(statement.Condition["ForAllValues:StringEquals"] == {
        "route53:ChangeResourceRecordSetsActions"               = ["UPSERT"]
        "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["drumroll.world", "www.drumroll.world"]
        "route53:ChangeResourceRecordSetsRecordTypes"           = ["A", "AAAA"]
      }, false) if contains(statement.Action, "route53:ChangeResourceRecordSets")
    ])
    error_message = "Only UPSERT of the apex and www A/AAAA records is allowed."
  }
}

run "reject_wildcard_integration" {
  command = plan

  variables {
    drumroll_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@drumrollworld@read"
      write_external_id = "andrewoconnor@*@drumrollworld@write"
    }
  }

  expect_failures = [var.drumroll_plan_trust]
}

run "reject_incorrect_phase" {
  command = plan

  variables {
    drumroll_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@drumrollworld@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@drumrollworld@read"
    }
  }

  expect_failures = [var.drumroll_plan_trust]
}

run "reject_other_stack" {
  command = plan

  variables {
    drumroll_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@drumrollworld@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev@write"
    }
  }

  expect_failures = [var.drumroll_plan_trust]
}

run "reject_shared_integration" {
  command = plan

  variables {
    drumroll_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@drumrollworld@read"
      write_external_id = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@drumrollworld@write"
    }
  }

  expect_failures = [var.drumroll_plan_trust]
}

run "resume_roles_require_native_trust" {
  command = plan
  assert {
    condition     = length(aws_iam_role.resume) == 0 && length(aws_iam_role_policy.resume) == 0
    error_message = "No resume credentials before the controller supplies trust."
  }
}

run "resume_phase_boundaries" {
  command = plan
  variables {
    resume_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-resume@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-resume@write"
    }
  }

  assert {
    condition = alltrue([
      for phase, id in { plan = var.resume_plan_trust.read_external_id, apply = var.resume_plan_trust.write_external_id } :
      aws_iam_role.resume[phase].name == "spacelift-oconnordev-resume-${phase}" &&
      aws_iam_role_policy.resume[phase].role == aws_iam_role.resume[phase].name &&
      jsondecode(aws_iam_role.resume[phase].assume_role_policy).Statement == [{
        Effect    = "Allow"
        Principal = { AWS = "arn:aws:iam::324880187172:root" }
        Action    = "sts:AssumeRole"
        Condition = { StringEquals = { "sts:ExternalId" = id } }
      }]
    ])
    error_message = "Only the exact native attachment for this stack and phase can assume each role."
  }

  assert {
    condition = alltrue([
      for s in jsondecode(aws_iam_role_policy.resume["plan"].policy).Statement :
      s.Effect == "Allow" && alltrue([for action in s.Action :
        can(regex("^(cloudfront|cloudwatch|iam|route53|s3):(Get|List|Describe)[A-Za-z0-9]+$", action)) &&
        !startswith(action, "s3:GetObject") && action != "route53:GetDNSSEC"
        ]) && alltrue([for arn in flatten([s.Resource]) : contains([
          "arn:aws:cloudfront::767397796791:distribution/E2YPD9UPXXK53Y",
          "arn:aws:cloudfront::767397796791:origin-access-control/EVAK2TKU1DBHN",
          "arn:aws:cloudfront::767397796791:response-headers-policy/dadeb972-fc31-40ca-bd9b-a387055d09ae",
          "arn:aws:cloudwatch:us-east-1:767397796791:alarm:oconnordev-site-unhealthy",
          "arn:aws:route53:::healthcheck/41a21898-52ad-5102-09c6-fa9381f3f54b",
          "arn:aws:route53:::hostedzone/Z02434432RXWI3WCMIEA2",
          "arn:aws:s3:::oconnordev-web",
          "arn:aws:iam::767397796791:role/oconnordev-site-deploy",
      ], arn)])
    ])
    error_message = "Only site metadata reads, never object contents, certificate access, role chaining or writes."
  }

  assert {
    condition = jsondecode(aws_iam_role_policy.resume["apply"].policy).Statement == concat(
      jsondecode(aws_iam_role_policy.resume["plan"].policy).Statement,
      [
        {
          Effect = "Allow"
          Action = [
            "cloudfront:UpdateDistribution", "cloudfront:UpdateOriginAccessControl", "cloudfront:UpdateResponseHeadersPolicy",
            "cloudwatch:PutMetricAlarm", "route53:UpdateHealthCheck",
          ]
          Resource = [
            "arn:aws:cloudfront::767397796791:distribution/E2YPD9UPXXK53Y",
            "arn:aws:cloudfront::767397796791:origin-access-control/EVAK2TKU1DBHN",
            "arn:aws:cloudfront::767397796791:response-headers-policy/dadeb972-fc31-40ca-bd9b-a387055d09ae",
            "arn:aws:cloudwatch:us-east-1:767397796791:alarm:oconnordev-site-unhealthy",
            "arn:aws:route53:::healthcheck/41a21898-52ad-5102-09c6-fa9381f3f54b",
          ]
        },
        {
          Effect   = "Allow"
          Action   = ["route53:ChangeResourceRecordSets"]
          Resource = "arn:aws:route53:::hostedzone/Z02434432RXWI3WCMIEA2"
          Condition = {
            "ForAllValues:StringEquals" = {
              "route53:ChangeResourceRecordSetsActions"               = ["UPSERT"]
              "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["oconnor.dev", "www.oconnor.dev"]
              "route53:ChangeResourceRecordSetsRecordTypes"           = ["A", "AAAA"]
            }
          }
        },
        { Effect = "Allow", Action = ["route53:GetChange"], Resource = "arn:aws:route53:::change/*" },
        { Effect = "Allow", Action = ["s3:PutBucketTagging", "s3:TagResource", "s3:UntagResource"], Resource = "arn:aws:s3:::oconnordev-web" },
      ]
    )
    error_message = "Restrict updates to this site and keep MCP and mail records outside DNS write access."
  }
}

run "reject_resume_controller_slug" {
  command = plan
  variables {
    resume_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-resume@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev@write"
    }
  }
  expect_failures = [var.resume_plan_trust]
}

run "reject_resume_wrong_phase" {
  command = plan
  variables {
    resume_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-resume@write"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-resume@write"
    }
  }
  expect_failures = [var.resume_plan_trust]
}

run "reject_resume_same_integration" {
  command = plan
  variables {
    resume_plan_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-resume@read"
      write_external_id = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-resume@write"
    }
  }
  expect_failures = [var.resume_plan_trust]
}

run "production_phase_roles" {
  command = plan

  assert {
    condition = (
      aws_iam_role.production_plan.name == "spacelift-production-plan" &&
      jsondecode(aws_iam_role.production_plan.assume_role_policy).Statement == [{
        Effect    = "Allow"
        Action    = "sts:AssumeRole"
        Principal = { AWS = "arn:aws:iam::324880187172:root" }
        Condition = { StringEquals = { "sts:ExternalId" = var.production_trust.read_external_id } }
      }] &&
      jsondecode(aws_iam_role.spacelift.assume_role_policy).Statement == [
        {
          Effect    = "Allow"
          Action    = "sts:AssumeRole"
          Principal = { AWS = "arn:aws:iam::324880187172:root" }
          Condition = { StringEquals = { "sts:ExternalId" = var.production_trust.write_external_id } }
        }
      ]
    )
    error_message = "Trust only the matching native ID for each phase."
  }

  assert {
    condition = (
      aws_iam_role_policy.production_plan.role == aws_iam_role.production_plan.name &&
      alltrue([for statement in jsondecode(aws_iam_role_policy.production_plan.policy).Statement :
        statement.Effect == "Allow" && alltrue([for action in statement.Action : can(regex("^[a-z0-9]+:(Describe|Get|List)[A-Za-z0-9]+$", action))])
      ]) &&
      toset(flatten([for statement in jsondecode(aws_iam_role_policy.production_plan.policy).Statement : statement.Action if statement.Resource == "*"])) == toset([
        "cloudfront:ListCachePolicies", "cloudfront:ListOriginRequestPolicies", "cloudfront:ListResponseHeadersPolicies", "config:DescribeDeliveryChannels", "kms:ListAliases"
      ])
    )
    error_message = "Only explicit refresh reads may be granted, with global scope limited to discovery."
  }
}

run "reject_production_controller_slug" {
  command = plan
  variables {
    production_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-production@read"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev@write"
    }
  }
  expect_failures = [var.production_trust]
}

run "reject_production_wrong_phase" {
  command = plan
  variables {
    production_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-production@write"
      write_external_id = "andrewoconnor@01BBBBBBBBBBBBBBBBBBBBBBBB@oconnordev-production@write"
    }
  }
  expect_failures = [var.production_trust]
}

run "reject_production_same_integration" {
  command = plan
  variables {
    production_trust = {
      account_id        = "324880187172"
      read_external_id  = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-production@read"
      write_external_id = "andrewoconnor@01AAAAAAAAAAAAAAAAAAAAAAAA@oconnordev-production@write"
    }
  }
  expect_failures = [var.production_trust]
}

run "pending_alert_email" {
  command = plan

  plan_options {
    target = [aws_sns_topic_subscription.alerts_email]
  }

  override_resource {
    target = aws_sns_topic_subscription.alerts_email
    values = {
      pending_confirmation           = true
      confirmation_was_authenticated = false
    }
  }

  assert {
    condition     = aws_sns_topic_subscription.alerts_email.endpoint == "andrew@oconnor.dev" && aws_sns_topic_subscription.alerts_email.protocol == "email"
    error_message = "Send alerts only to the designated email endpoint."
  }
}

run "protect_alert_email" {
  command = plan

  plan_options {
    target = [aws_sns_topic_subscription.alerts_email]
  }

  override_resource {
    target = aws_sns_topic_subscription.alerts_email
    values = {
      pending_confirmation           = false
      confirmation_was_authenticated = false
    }
  }

  expect_failures = [aws_sns_topic_subscription.alerts_email]
}
