variable "drumroll_plan_trust" {
  type = object({
    account_id        = string
    read_external_id  = string
    write_external_id = string
  })
  default = null

  validation {
    condition = var.drumroll_plan_trust == null ? true : try(
      var.drumroll_plan_trust.account_id == "324880187172" &&
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@drumrollworld@read$", var.drumroll_plan_trust.read_external_id)[0] !=
      regex("^andrewoconnor@([0-9A-HJKMNP-TV-Z]{26})@drumrollworld@write$", var.drumroll_plan_trust.write_external_id)[0],
      false
    )
    error_message = "Require distinct Drumroll read and write integrations from the Spacelift service account."
  }
}

locals {
  drumroll_trust = var.drumroll_plan_trust == null ? {} : {
    for phase, external_id in {
      read  = var.drumroll_plan_trust.read_external_id
      write = var.drumroll_plan_trust.write_external_id
      } : phase => jsonencode({
        Version = "2012-10-17"
        Statement = [{
          Effect    = "Allow"
          Principal = { AWS = "arn:aws:iam::${var.drumroll_plan_trust.account_id}:root" }
          Action    = "sts:AssumeRole"
          Condition = { StringEquals = { "sts:ExternalId" = external_id } }
        }]
    })
  }
  drumroll_zone   = "arn:aws:route53:::hostedzone/Z0365360D5RX8W1I1I4L"
  drumroll_bucket = "arn:aws:s3:::drumrollworld-web"
  drumroll_resources = [
    "arn:aws:acm:us-east-1:${local.accounts["PRODUCTION"]}:certificate/71aa1866-f8aa-4136-9a2c-f70f24ded92f",
    "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:distribution/E2BLPH773DJFNB",
    "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:origin-access-control/E1CC9UYMVOHSL8",
    "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:response-headers-policy/85f7fab3-2a2b-4ffe-92ce-fc0395e5b655",
    "arn:aws:cloudwatch:us-east-1:${local.accounts["PRODUCTION"]}:alarm:drumrollworld-site-unhealthy",
    "arn:aws:route53:::healthcheck/31a21890-4364-5102-05f7-6939a072ba84",
    local.drumroll_zone,
  ]
  drumroll_reads = [
    {
      Effect = "Allow"
      Action = [
        "acm:DescribeCertificate",
        "acm:ListTagsForCertificate",
        "cloudfront:GetDistribution",
        "cloudfront:GetDistributionConfig",
        "cloudfront:GetOriginAccessControl",
        "cloudfront:GetResponseHeadersPolicy",
        "cloudfront:ListTagsForResource",
        "cloudwatch:DescribeAlarms",
        "cloudwatch:ListTagsForResource",
        "route53:GetDNSSEC",
        "route53:GetHealthCheck",
        "route53:GetHostedZone",
        "route53:ListResourceRecordSets",
        "route53:ListTagsForResource",
      ]
      Resource = local.drumroll_resources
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
      Resource = "arn:aws:iam::${local.accounts["PRODUCTION"]}:role/drumrollworld-site-deploy"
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
      Resource = local.drumroll_bucket
    },
  ]
}

resource "aws_iam_role" "drumroll_plan" {
  count              = var.drumroll_plan_trust == null ? 0 : 1
  name               = "spacelift-drumrollworld-plan"
  assume_role_policy = local.drumroll_trust.read

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_role_policy" "drumroll_plan" {
  count = length(aws_iam_role.drumroll_plan)
  name  = "drumrollworld-refresh"
  role  = aws_iam_role.drumroll_plan[count.index].name

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = local.drumroll_reads
  })
}

resource "aws_iam_role" "drumroll_apply" {
  count              = var.drumroll_plan_trust == null ? 0 : 1
  name               = "spacelift-drumrollworld-apply"
  assume_role_policy = local.drumroll_trust.write

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_iam_role_policy" "drumroll_apply" {
  count = length(aws_iam_role.drumroll_apply)
  name  = "drumrollworld-update"
  role  = aws_iam_role.drumroll_apply[count.index].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat(local.drumroll_reads, [
      {
        Effect = "Allow"
        Action = [
          "cloudfront:UpdateDistribution",
          "cloudfront:UpdateOriginAccessControl",
          "cloudfront:UpdateResponseHeadersPolicy",
          "cloudwatch:PutMetricAlarm",
          "route53:UpdateHealthCheck",
        ]
        Resource = local.drumroll_resources
      },
      {
        Effect   = "Allow"
        Action   = ["route53:ChangeResourceRecordSets"]
        Resource = local.drumroll_zone
        Condition = {
          "ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsActions"               = ["UPSERT"]
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["drumroll.world", "www.drumroll.world"]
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
        Resource = local.drumroll_bucket
      },
    ])
  })
}
