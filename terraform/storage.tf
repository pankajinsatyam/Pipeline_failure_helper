# DynamoDB table: one row per failed run.
resource "aws_dynamodb_table" "failures" {
  name         = var.name
  billing_mode = "PAY_PER_REQUEST"
  hash_key     = "id"

  attribute {
    name = "id"
    type = "S"
  }

  # Deletes a row by itself after the time in expires_at (30 days).
  ttl {
    attribute_name = "expires_at"
    enabled        = true
  }
}

# SNS topic: sends the email.
resource "aws_sns_topic" "alerts" {
  name = var.name
}

# You must click "Confirm subscription" in the first email from AWS.
resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}
