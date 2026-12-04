output "ecr_repository_url" {
  description = "URL of the ECR repository."
  value       = aws_ecr_repository.secureflow.repository_url
}

output "ci_role_arn" {
  description = "IAM role assumed by GitHub Actions through OIDC."
  value       = aws_iam_role.ci_publisher.arn
}

output "reports_bucket" {
  description = "Bucket that stores pipeline security reports."
  value       = aws_s3_bucket.reports.bucket
}
