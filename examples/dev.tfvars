project    = "myapp"
env        = "dev"
aws_region = "us-east-1"

components = {
  s3          = true
  dynamodb    = true
  lambda      = true
  api_gateway = true
  eks         = false
}

s3_config = {
  bucket_suffix = "assets"
  cors_enabled  = true
}

dynamodb_config = {
  hash_key  = "userId"
  range_key = "createdAt"
}

lambda_config = {
  source_dir = "./src"
  handler    = "index.handler"
  runtime    = "python3.12"
}

api_gateway_config = {
  cors_enabled = true
}

# eks_config not needed — eks component is disabled
