locals {
  roles = {
    plan   = ["${local.sub}:pull_request", "${local.sub}:ref:refs/heads/main"]
    apply  = ["${local.sub}:environment:infra"]
    deploy = ["${local.sub}:environment:site"]
  }
}

data "aws_iam_policy_document" "trust" {
  for_each = local.roles
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = each.value
    }
  }
}

resource "aws_iam_role" "github" {
  for_each           = local.roles
  name               = "resume-${each.key}"
  assume_role_policy = data.aws_iam_policy_document.trust[each.key].json
}

locals {
  policies = {
    plan   = data.aws_iam_policy_document.plan.json
    apply  = data.aws_iam_policy_document.apply.json
    deploy = data.aws_iam_policy_document.deploy.json
  }
  site_arns = [
    "arn:aws:s3:::${local.site_bucket}",
    "arn:aws:s3:::${local.site_bucket}/*",
  ]
}

resource "aws_iam_role_policy" "github" {
  for_each = local.policies
  name     = each.key
  role     = aws_iam_role.github[each.key].id
  policy   = each.value
}

data "aws_iam_policy_document" "plan" {
  statement {
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    actions   = ["s3:GetObject"]
    resources = ["${aws_s3_bucket.state.arn}/site/*"]
  }
  statement {
    actions   = ["s3:Get*", "s3:ListBucket"]
    resources = local.site_arns
  }
  statement {
    actions = [
      "cloudfront:Describe*", "cloudfront:Get*", "cloudfront:List*",
      "acm:DescribeCertificate", "acm:ListTagsForCertificate",
      "route53:Get*", "route53:List*",
    ]
    resources = ["*"]
  }
}

data "aws_iam_policy_document" "apply" {
  source_policy_documents = [data.aws_iam_policy_document.plan.json]
  statement {
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/site/*"]
  }
  statement {
    actions   = ["s3:*"]
    resources = local.site_arns
  }
  statement {
    actions = [
      "cloudfront:*",
      "acm:RequestCertificate", "acm:DeleteCertificate", "acm:AddTagsToCertificate",
    ]
    resources = ["*"]
  }
  statement {
    actions   = ["route53:ChangeResourceRecordSets"]
    resources = [data.aws_route53_zone.this.arn]
  }
}


data "aws_iam_policy_document" "deploy" {
  statement {
    actions   = ["s3:ListBucket", "s3:PutObject", "s3:DeleteObject"]
    resources = local.site_arns
  }
  statement {
    actions   = ["cloudfront:CreateInvalidation", "cloudfront:GetInvalidation"]
    resources = ["arn:aws:cloudfront::${data.aws_caller_identity.this.account_id}:distribution/*"]
  }
}