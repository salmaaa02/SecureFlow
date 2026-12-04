data "aws_caller_identity" "current" {}

# Customer-managed key used to encrypt ECR images and the security reports bucket.
resource "aws_kms_key" "secureflow" {
  description             = "SecureFlow - encryption of images and security reports"
  enable_key_rotation     = true
  deletion_window_in_days = 30
  policy                  = data.aws_iam_policy_document.kms.json
}

resource "aws_kms_alias" "secureflow" {
  name          = "alias/secureflow"
  target_key_id = aws_kms_key.secureflow.key_id
}

data "aws_iam_policy_document" "kms" {
  #checkov:skip=CKV_AWS_111:Standard KMS key policy pattern - in a key policy "*" refers to this key only.
  #checkov:skip=CKV_AWS_356:Standard KMS key policy pattern - in a key policy "*" refers to this key only.
  #checkov:skip=CKV_AWS_109:Root account administration of the key is required to avoid an unmanageable key.
  statement {
    sid       = "EnableRootAccountAdministration"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
}
