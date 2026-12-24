variable "resume_plan_trust" {
  type = object({
    account_id        = string
    read_external_id  = string
    write_external_id = string
  })
  default = null

  validation {
    condition = var.resume_plan_trust == null ? true : try(
      var.resume_plan_trust.account_id == "324880187172" &&
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-resume@read$", var.resume_plan_trust.read_external_id)[0] !=
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@oconnordev-resume@write$", var.resume_plan_trust.write_external_id)[0],
      false
    )
    error_message = "Require distinct resume read and write integrations from the Spacelift service account."
  }
}

locals {
  resume_external_ids = var.resume_plan_trust == null ? {} : {
    plan  = var.resume_plan_trust.read_external_id
    apply = var.resume_plan_trust.write_external_id
  }
  resume_zone   = "arn:aws:route53:::hostedzone/Z02434432RXWI3WCMIEA2"
  resume_bucket = "arn:aws:s3:::oconnordev-web"
  resume_delivery = [
    "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:distribution/E2YPD9UPXXK53Y",
    "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:origin-access-control/EVAK2TKU1DBHN",
    "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:response-headers-policy/dadeb972-fc31-40ca-bd9b-a387055d09ae",
    "arn:aws:cloudwatch:us-east-1:${local.accounts["PRODUCTION"]}:alarm:oconnordev-site-unhealthy",
    "arn:aws:route53:::healthcheck/41a21898-52ad-5102-09c6-fa9381f3f54b",
  ]
  resume_reads = [
    {
      Effect = "Allow"
      Action = [
        "cloudfront:GetDistribution",
        "cloudfront:GetDistributionConfig",
        "cloudfront:GetOriginAccessControl",
        "cloudfront:GetResponseHeadersPolicy",
        "cloudfront:ListTagsForResource",
        "cloudwatch:DescribeAlarms",
        "cloudwatch:ListTagsForResource",
        "route53:GetHealthCheck",
        "route53:ListTagsForResource",
      ]
      Resource = local.resume_delivery
    },
    {
      Effect   = "Allow"
      Action   = ["route53:GetHostedZone", "route53:ListResourceRecordSets"]
      Resource = local.resume_zone
    },
    {
      Effect = "Allow"
      Action = [
        "iam:GetRole",
        "iam:GetRolePolicy",
        "iam:ListAttachedRolePolicies",
        "iam:ListRolePolicies",
        "iam:ListRoleTags",
      ]
      Resource = "arn:aws:iam::${local.accounts["PRODUCTION"]}:role/oconnordev-site-deploy"
    },
    {
      Effect = "Allow"
      Action = [
        "s3:GetAccelerateConfiguration",
        "s3:GetBucketAcl",
        "s3:GetBucketCORS",
        "s3:GetBucketLocation",
        "s3:GetBucketLogging",
        "s3:GetBucketObjectLockConfiguration",
        "s3:GetBucketPolicy",
        "s3:GetBucketPublicAccessBlock",
        "s3:GetBucketRequestPayment",
        "s3:GetBucketTagging",
        "s3:GetBucketVersioning",
        "s3:GetBucketWebsite",
        "s3:GetEncryptionConfiguration",
        "s3:GetLifecycleConfiguration",
        "s3:GetReplicationConfiguration",
        "s3:ListBucket",
        "s3:ListTagsForResource",
      ]
      Resource = local.resume_bucket
    },
  ]
  resume_updates = [
    {
      Effect = "Allow"
      Action = [
        "cloudfront:UpdateDistribution",
        "cloudfront:UpdateOriginAccessControl",
        "cloudfront:UpdateResponseHeadersPolicy",
        "cloudwatch:PutMetricAlarm",
        "route53:UpdateHealthCheck",
      ]
      Resource = local.resume_delivery
    },
    {
      Effect   = "Allow"
      Action   = ["route53:ChangeResourceRecordSets"]
      Resource = local.resume_zone
      Condition = {
        "ForAllValues:StringEquals" = {
          "route53:ChangeResourceRecordSetsActions"               = ["UPSERT"]
          "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["oconnor.dev", "www.oconnor.dev"]
          "route53:ChangeResourceRecordSetsRecordTypes"           = ["A", "AAAA"]
        }
      }
    },
    {
      Effect   = "Allow"
      Action   = ["route53:GetChange"]
      Resource = "arn:aws:route53:::change/*"
    },
    {
      Effect   = "Allow"
      Action   = ["s3:PutBucketTagging", "s3:TagResource", "s3:UntagResource"]
      Resource = local.resume_bucket
    },
  ]
  resume_permissions = {
    plan  = local.resume_reads
    apply = concat(local.resume_reads, local.resume_updates)
  }
}

resource "aws_iam_role" "resume" {
  for_each = local.resume_external_ids

  name = "spacelift-oconnordev-resume-${each.key}"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${var.resume_plan_trust.account_id}:root" }
      Action    = "sts:AssumeRole"
      Condition = { StringEquals = { "sts:ExternalId" = each.value } }
    }]
  })

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_role_policy" "resume" {
  for_each = local.resume_external_ids

  name = "oconnordev-resume-${each.key}"
  role = aws_iam_role.resume[each.key].name
  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.resume_permissions[each.key]
  })
}
