variable "drumroll_plan_trust" {
  type = object({
    account_id     = string
    integration_id = string
  })
  default = null

  validation {
    condition = var.drumroll_plan_trust == null ? true : (
      can(regex("^[0-9]{12}$", var.drumroll_plan_trust.account_id)) &&
      can(regex("^[0-9A-HJKMNP-TV-Z]{26}$", var.drumroll_plan_trust.integration_id))
    )
    error_message = "Expected the Spacelift AWS account ID and native integration ULID."
  }
}

resource "aws_iam_role" "drumroll_plan" {
  count = var.drumroll_plan_trust == null ? 0 : 1
  name  = "spacelift-drumrollworld-plan"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { AWS = "arn:aws:iam::${var.drumroll_plan_trust.account_id}:root" }
      Action    = "sts:AssumeRole"
      Condition = {
        StringEquals = {
          "sts:ExternalId" = "andrewoconnor@${var.drumroll_plan_trust.integration_id}@drumrollworld@read"
        }
      }
    }]
  })
}

resource "aws_iam_role_policy" "drumroll_plan" {
  count = length(aws_iam_role.drumroll_plan)
  name  = "drumrollworld-refresh"
  role  = aws_iam_role.drumroll_plan[count.index].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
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
        Resource = [
          "arn:aws:acm:us-east-1:${local.accounts["PRODUCTION"]}:certificate/*",
          "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:distribution/*",
          "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:origin-access-control/*",
          "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:response-headers-policy/*",
          "arn:aws:cloudwatch:us-east-1:${local.accounts["PRODUCTION"]}:alarm:drumrollworld-site-unhealthy",
          "arn:aws:route53:::healthcheck/*",
          "arn:aws:route53:::hostedzone/*",
        ]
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
        Resource = "arn:aws:s3:::drumrollworld-web"
      },
    ]
  })
}
