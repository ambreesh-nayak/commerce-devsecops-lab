variable "enable_advisory_lambda" {
  description = "Opt in to a non-public AWS Lambda for synthetic telemetry triage."
  type        = bool
  default     = false
}
variable "bedrock_model_arn" {
  description = "Optional exact IAM resource ARN for one approved Bedrock model. Empty disables model use."
  type        = string
  default     = ""
  validation {
    condition = var.bedrock_model_arn == "" || (
      startswith(var.bedrock_model_arn, "arn:aws:bedrock:") && !strcontains(var.bedrock_model_arn, "*")
    )
    error_message = "Pass a specific Bedrock model ARN without wildcards."
  }
}
data "archive_file" "advisory" {
  count       = var.enable_advisory_lambda ? 1 : 0
  type        = "zip"
  output_path = "${path.module}/.terraform/advisory-lambda.zip"
  source {
    content  = file("${path.module}/../../ops/triage.py")
    filename = "triage.py"
  }
  source {
    content  = file("${path.module}/../../ops/lambda_advisory.py")
    filename = "lambda_advisory.py"
  }
}
resource "aws_cloudwatch_log_group" "advisory" {
  count             = var.enable_advisory_lambda ? 1 : 0
  name              = "/aws/lambda/atlas-market-advisory"
  retention_in_days = 30
}
resource "aws_iam_role" "advisory" {
  count       = var.enable_advisory_lambda ? 1 : 0
  name_prefix = "atlas-advisory-"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}
resource "aws_iam_role_policy" "advisory" {
  count = var.enable_advisory_lambda ? 1 : 0
  role  = aws_iam_role.advisory[0].id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = concat([{
      Effect   = "Allow"
      Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
      Resource = "${aws_cloudwatch_log_group.advisory[0].arn}:*"
      }], var.bedrock_model_arn == "" ? [] : [{
      Effect   = "Allow"
      Action   = ["bedrock:InvokeModel"]
      Resource = var.bedrock_model_arn
    }])
  })
}
resource "aws_lambda_function" "advisory" {
  count                          = var.enable_advisory_lambda ? 1 : 0
  function_name                  = "atlas-market-advisory"
  role                           = aws_iam_role.advisory[0].arn
  handler                        = "lambda_advisory.lambda_handler"
  runtime                        = "python3.13"
  filename                       = data.archive_file.advisory[0].output_path
  source_code_hash               = data.archive_file.advisory[0].output_base64sha256
  timeout                        = 25
  reserved_concurrent_executions = 2
  environment {
    variables = var.bedrock_model_arn == "" ? {} : { BEDROCK_MODEL_ID = var.bedrock_model_arn }
  }
  depends_on = [aws_cloudwatch_log_group.advisory, aws_iam_role_policy.advisory]
}
