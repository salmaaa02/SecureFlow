variable "aws_region" {
  description = "AWS region for all resources."
  type        = string
  default     = "eu-west-3"
}

variable "owner" {
  description = "Owner tag applied to every resource."
  type        = string
  default     = "secureflow"
}

variable "github_repository" {
  description = "GitHub repository allowed to assume the CI role, as owner/name."
  type        = string

  validation {
    condition     = can(regex("^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$", var.github_repository))
    error_message = "Use the form owner/repository."
  }
}

variable "report_retention_days" {
  description = "How long security reports are kept before expiry."
  type        = number
  default     = 90
}
