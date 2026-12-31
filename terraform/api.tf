# The front door: one address that GitHub Actions can call.
resource "aws_apigatewayv2_api" "api" {
  name          = var.name
  protocol_type = "HTTP"
}

# The security guard: only accepts a valid token signed by GitHub Actions.
# The Lambda then checks that the token belongs to our own account.
resource "aws_apigatewayv2_authorizer" "github" {
  api_id           = aws_apigatewayv2_api.api.id
  name             = "github-actions"
  authorizer_type  = "JWT"
  identity_sources = ["$request.header.Authorization"]

  jwt_configuration {
    issuer   = "https://token.actions.githubusercontent.com"
    audience = [var.name]
  }
}

# Connects the API to the Lambda.
resource "aws_apigatewayv2_integration" "lambda" {
  api_id                 = aws_apigatewayv2_api.api.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.helper.invoke_arn
  payload_format_version = "2.0"
}

# POST /explain is the only thing this API can do.
resource "aws_apigatewayv2_route" "explain" {
  api_id             = aws_apigatewayv2_api.api.id
  route_key          = "POST /explain"
  target             = "integrations/${aws_apigatewayv2_integration.lambda.id}"
  authorization_type = "JWT"
  authorizer_id      = aws_apigatewayv2_authorizer.github.id
}

# Publishes the API, with a speed limit to keep AI costs under control.
resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.api.id
  name        = "$default"
  auto_deploy = true

  default_route_settings {
    throttling_rate_limit  = 2
    throttling_burst_limit = 5
  }
}

# Lets API Gateway call the Lambda.
resource "aws_lambda_permission" "api" {
  statement_id  = "AllowApiGateway"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.helper.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.api.execution_arn}/*/*"
}

output "explain_url" {
  description = "Save this as the EXPLAIN_URL variable in GitHub"
  value       = "${aws_apigatewayv2_api.api.api_endpoint}/explain"
}
