# The Gift API: S3 (wishlist.json) -> Lambda -> API Gateway GET /gifts


locals {
  wishlist_key  = "wishlist.json"
  function_name = "${var.team}-get-gifts${var.name_suffix}"
}

# ---- Private bucket holding the gift list ----
resource "aws_s3_bucket" "wishlist" {
  bucket        = "${var.team}-wishlist-${var.account_id}${var.name_suffix}"
  force_destroy = true # only holds wishlist.json, which Terraform re-uploads
}

resource "aws_s3_bucket_public_access_block" "wishlist" {
  bucket                  = aws_s3_bucket.wishlist.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "wishlist" {
  bucket       = aws_s3_bucket.wishlist.id
  key          = local.wishlist_key
  source       = "${path.module}/../data/wishlist.json"
  etag         = filemd5("${path.module}/../data/wishlist.json")
  content_type = "application/json"
}

# ---- Lambda execution role: read ONE object, write its own logs ----
data "aws_iam_policy_document" "lambda_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda" {
  name               = "${var.team}-get-gifts-role${var.name_suffix}"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume.json
}

resource "aws_iam_role_policy_attachment" "lambda_logs" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

data "aws_iam_policy_document" "lambda_s3" {
  statement {
    sid       = "ReadWishlist"
    actions   = ["s3:GetObject"]
    resources = [
      "${aws_s3_bucket.wishlist.arn}/${local.wishlist_key}"
    ]
  }
}

resource "aws_iam_role_policy" "lambda_s3" {
  name   = "read-wishlist"
  role   = aws_iam_role.lambda.id
  policy = data.aws_iam_policy_document.lambda_s3.json
}

# ---- The function ----
data "archive_file" "lambda" {
  type        = "zip"
  source_file = "${path.module}/../lambda/lambda_function.py"
  output_path = "${path.module}/build/lambda.zip"
}

resource "aws_lambda_function" "gifts" {
  function_name    = local.function_name
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.13"
  handler          = "lambda_function.lambda_handler"
  filename         = data.archive_file.lambda.output_path
  source_code_hash = data.archive_file.lambda.output_base64sha256

  environment {
    variables = {
      BUCKET = aws_s3_bucket.wishlist.id
      KEY    = local.wishlist_key
    }
  }

depends_on = [
  aws_iam_role_policy_attachment.lambda_logs,
  aws_iam_role_policy.lambda_s3,
]

}

# ---- REST API: GET /gifts with Lambda proxy integration ----
resource "aws_api_gateway_rest_api" "gifts" {
  name = "${var.team}-gifts-api${var.name_suffix}"

  endpoint_configuration {
    types = ["REGIONAL"]
  }
}

resource "aws_api_gateway_resource" "gifts" {
  rest_api_id = aws_api_gateway_rest_api.gifts.id
  parent_id   = aws_api_gateway_rest_api.gifts.root_resource_id
  path_part   = "gifts"
}

resource "aws_api_gateway_method" "get" {
  rest_api_id   = aws_api_gateway_rest_api.gifts.id
  resource_id   = aws_api_gateway_resource.gifts.id
  http_method   = "GET"
  authorization = "NONE" # public, read-only gift list
}

resource "aws_api_gateway_integration" "lambda" {
  rest_api_id             = aws_api_gateway_rest_api.gifts.id
  resource_id             = aws_api_gateway_resource.gifts.id
  http_method             = aws_api_gateway_method.get.http_method
  type                    = "AWS_PROXY"
  integration_http_method = "POST" # API Gateway always invokes Lambda with POST
  uri                     = aws_lambda_function.gifts.invoke_arn
}

# Allow API Gateway (this API, GET /gifts only) to invoke the function.
resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.gifts.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_api_gateway_rest_api.gifts.execution_arn}/*/${aws_api_gateway_method.get.http_method}${aws_api_gateway_resource.gifts.path}"
}

resource "aws_api_gateway_deployment" "gifts" {
  rest_api_id = aws_api_gateway_rest_api.gifts.id

  # Redeploy whenever the API's shape changes.
  triggers = {
    redeploy = sha1(jsonencode([
      aws_api_gateway_resource.gifts.id,
      aws_api_gateway_method.get.id,
      aws_api_gateway_integration.lambda.id,
    ]))
  }

  lifecycle {
    create_before_destroy = true
  }

  depends_on = [aws_api_gateway_integration.lambda]
}

resource "aws_api_gateway_stage" "prod" {
  rest_api_id   = aws_api_gateway_rest_api.gifts.id
  deployment_id = aws_api_gateway_deployment.gifts.id
  stage_name    = "prod"
}

output "api_url" {
  description = "Full Gift API address. Put this in src/config.js as API_URL."
  value       = "${aws_api_gateway_stage.prod.invoke_url}/gifts"
}
