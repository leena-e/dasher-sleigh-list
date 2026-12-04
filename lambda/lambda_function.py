import json
import boto3
 
s3 = boto3.client("s3")
 
BUCKET = "dasher-wishlist-962804699607-tf"
KEY = "wishlist.json"
 
 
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