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

variable "ai_provider" {
  description = "Who explains the log: bedrock, openai, or sample (no AI)"
  type        = string
  default     = "sample"

  validation {
    condition     = contains(["bedrock", "openai", "sample"], var.ai_provider)
    error_message = "ai_provider must be bedrock, openai or sample."
  }
}

variable "openai_model" {
  description = "OpenAI model, used only when ai_provider is openai"
  type        = string
  default     = "gpt-6-luna"
}

variable "openai_key_name" {
  description = "Parameter Store name that holds the OpenAI key. You create it by hand, so the key never enters Terraform"
  type        = string
  default     = "/pipeline-failure-helper/openai-api-key"
}

variable "model_name" {
  description = "Bedrock model. From Mumbai, Nova 2 Lite works through its 'global' profile"
  type        = string
  default     = "amazon.nova-2-lite-v1:0"
}
