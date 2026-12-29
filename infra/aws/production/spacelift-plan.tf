resource "aws_iam_role_policy" "production_plan" {
  name = "production-refresh"
  role = aws_iam_role.production_plan.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "cloudfront:ListCachePolicies",
          "cloudfront:ListOriginRequestPolicies",
          "cloudfront:ListResponseHeadersPolicies",
          "config:DescribeDeliveryChannels",
          "kms:ListAliases",
        ]
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = ["iam:GetRole", "iam:GetRolePolicy", "iam:ListAttachedRolePolicies", "iam:ListRolePolicies"]
        Resource = [for name in [
          "oconnordev-alarm-forwarding",
          "oconnordev-config-recorder",
          "spacelift",
          "spacelift-production-plan",
          "spacelift-drumrollworld-plan",
          "spacelift-drumrollworld-apply",
          "spacelift-oconnordev-resume-plan",
          "spacelift-oconnordev-resume-apply",
        ] : "arn:aws:iam::${local.accounts["PRODUCTION"]}:role/${name}"]
      },
      {
        Effect   = "Allow"
        Action   = ["config:DescribeConfigurationRecorders", "config:DescribeConfigurationRecorderStatus"]
        Resource = "arn:aws:config:us-east-1:${local.accounts["PRODUCTION"]}:configuration-recorder/default/*"
      },
      {
        Effect   = "Allow"
        Action   = ["events:DescribeRule", "events:ListTagsForResource", "events:ListTargetsByRule"]
        Resource = "arn:aws:events:us-east-1:${local.accounts["PRODUCTION"]}:rule/oconnordev-alarm-forwarding"
      },
      {
        Effect   = "Allow"
        Action   = ["sns:GetSubscriptionAttributes", "sns:GetTopicAttributes", "sns:ListTagsForResource"]
        Resource = "arn:aws:sns:us-east-1:${local.accounts["PRODUCTION"]}:oconnordev-alerts"
      },
      {
        Effect   = "Allow"
        Action   = ["oam:GetLink", "oam:ListTagsForResource"]
        Resource = "arn:aws:oam:us-east-1:${local.accounts["PRODUCTION"]}:link/25f0dfcd-3f58-4d79-82dc-2d9651ba548c"
      },
      {
        Effect   = "Allow"
        Action   = ["route53:GetDNSSEC", "route53:GetHostedZone", "route53:ListResourceRecordSets", "route53:ListTagsForResource"]
        Resource = "arn:aws:route53:::hostedzone/Z02434432RXWI3WCMIEA2"
      },
      {
        Effect   = "Allow"
        Action   = ["kms:DescribeKey", "kms:GetKeyPolicy", "kms:GetKeyRotationStatus", "kms:ListResourceTags"]
        Resource = "arn:aws:kms:us-east-1:${local.accounts["PRODUCTION"]}:key/1d4c00d6-2a1a-41c2-97bb-11eddffe199a"
      },
      {
        Effect   = "Allow"
        Action   = ["acm:DescribeCertificate", "acm:ListTagsForCertificate"]
        Resource = "arn:aws:acm:us-east-1:${local.accounts["PRODUCTION"]}:certificate/bee0428e-c1bf-4569-9fd5-a75c85523b3b"
      },
      {
        Effect   = "Allow"
        Action   = ["cloudfront:GetDistribution", "cloudfront:ListTagsForResource"]
        Resource = "arn:aws:cloudfront::${local.accounts["PRODUCTION"]}:distribution/E16VAPTD13OUL8"
      },
      {
        Effect = "Allow"
        Action = ["cloudfront:GetCachePolicy", "cloudfront:GetOriginRequestPolicy", "cloudfront:GetResponseHeadersPolicy"]
        Resource = [
          "arn:aws:cloudfront::*:cache-policy/4135ea2d-6df8-44a3-9df3-4b5a84be39ad",
          "arn:aws:cloudfront::*:origin-request-policy/b689b0a8-53d0-40ab-baf2-68738e2966ac",
          "arn:aws:cloudfront::*:response-headers-policy/67f7725c-6f97-4210-82d7-5512b31e9d03",
        ]
      },
    ]
  })
}
