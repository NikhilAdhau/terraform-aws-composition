project    = "nikhil"
env        = "test"
aws_region = "us-east-1"

components = {
  s3          = true
  dynamodb    = true
  lambda      = true
  api_gateway = true
  eks         = true
}

s3_config = {
  bucket_suffix = "assets"
  cors_enabled  = true
}

dynamodb_config = {
  hash_key  = "userId"
  range_key = "createdAt"
  gsi = [
    {
      name     = "email-index"
      hash_key = "email"
    }
  ]
}

lambda_config = {
  source_dir = "./src"
  handler    = "index.handler"
  runtime    = "python3.12"
}

api_gateway_config = {
  cors_enabled = true
}

eks_config = {
  cluster_version = "1.31"
  # subnet_ids omitted → VPC created automatically
}
