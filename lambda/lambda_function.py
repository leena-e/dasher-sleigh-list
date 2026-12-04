import json
import os

import boto3

s3 = boto3.client("s3")

# Supplied by Terraform (terraform/api.tf, aws_lambda_function.gifts environment).
BUCKET = os.environ["BUCKET"]
KEY = os.environ.get("KEY", "wishlist.json")


def lambda_handler(event, context):
    response = s3.get_object(Bucket=BUCKET, Key=KEY)
    gifts = json.loads(response["Body"].read().decode("utf-8"))

    return {
        "statusCode": 200,
        "headers": {
            "Content-Type": "application/json",
            "Access-Control-Allow-Origin": "*",
        },
        "body": json.dumps(gifts),
    }
