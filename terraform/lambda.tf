# Zips the Python code.
data "archive_file" "lambda" {
  type        = "zip"
  source_file = "${path.module}/../lambda/handler.py"
  output_path = "${path.module}/lambda.zip"
}

# The role the Lambda runs with.
resource "aws_iam_role" "lambda" {
  name = "${var.name}-lambda"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

# Least privilege: only the things the Lambda really does.
resource "aws_iam_role_policy" "lambda" {
  name = "permissions"
  role = aws_iam_role.lambda.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "AskTheAI"
        Effect = "Allow"
        Action = "bedrock:InvokeModel"
        # A global profile needs all three: the profile, the model in our
        # region, and the model with no region (AWS picks where it runs).
        Resource = [
          "arn:aws:bedrock:${var.aws_region}:${data.aws_caller_identity.current.account_id}:inference-profile/global.${var.model_name}",
          "arn:aws:bedrock:${var.aws_region}::foundation-model/${var.model_name}",
          "arn:aws:bedrock:::foundation-model/${var.model_name}",
        ]
      },
      {
        Sid      = "ReadTheOpenAIKey"
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = "arn:aws:ssm:${var.aws_region}:${data.aws_caller_identity.current.account_id}:parameter${var.openai_key_name}"
      },
      {
        Sid      = "SaveTheAnswer"
        Effect   = "Allow"
        Action   = "dynamodb:PutItem"
        Resource = aws_dynamodb_table.failures.arn
      },
      {
        Sid      = "SendTheEmail"
        Effect   = "Allow"
        Action   = "sns:Publish"
        Resource = aws_sns_topic.alerts.arn
      },
      {
        Sid      = "WriteLogs"
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.lambda.arn}:*"
      },
    ]
  })
}

# Lambda's own logs, deleted after 14 days to save cost.
resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${var.name}"
  retention_in_days = 14
}

resource "aws_lambda_function" "helper" {
  function_name    = var.name
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.13"
  handler          = "handler.lambda_handler"
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256
  timeout          = 29 # API Gateway waits 30 seconds at most
  memory_size      = 256

  environment {
    variables = {
      AI_PROVIDER     = var.ai_provider
      MODEL_ID        = "global.${var.model_name}"
      OPENAI_MODEL    = var.openai_model
      OPENAI_KEY_NAME = var.openai_key_name
      TABLE_NAME      = aws_dynamodb_table.failures.name
      TOPIC_ARN       = aws_sns_topic.alerts.arn
      GITHUB_OWNER    = var.github_owner
    }
  }

  depends_on = [aws_cloudwatch_log_group.lambda, aws_iam_role_policy.lambda]
}
