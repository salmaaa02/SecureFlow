resource "aws_ecr_repository" "secureflow" {
  name                 = "secureflow-api"
  image_tag_mutability = "IMMUTABLE" # a scanned and signed tag can never be overwritten

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = aws_kms_key.secureflow.arn
  }
}

resource "aws_ecr_lifecycle_policy" "secureflow" {
  repository = aws_ecr_repository.secureflow.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the 20 most recent images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 20
      }
      action = { type = "expire" }
    }]
  })
}
