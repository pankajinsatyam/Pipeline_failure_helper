variable "aws_region" {
  description = "AWS region to build in (Mumbai)"
  type        = string
  default     = "ap-south-1"
}

variable "name" {
  description = "Name used for all resources"
  type        = string
  default     = "pipeline-failure-helper"
}

variable "github_owner" {
  description = "Only repos owned by this GitHub account may call the API"
  type        = string
}

variable "alert_email" {
  description = "Email address that receives the explanations"
  type        = string
  sensitive   = true
}

variable "model_name" {
  description = "Bedrock model. From Mumbai, Nova 2 Lite works through its 'global' profile"
  type        = string
  default     = "amazon.nova-2-lite-v1:0"
}
