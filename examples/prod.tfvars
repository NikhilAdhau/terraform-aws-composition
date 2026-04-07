project    = "myapp"
env        = "prod"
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
  cors_allowed_origins = ["https://myapp.example.com"]
  # versioning=true, force_destroy=false, lifecycle_rules=true → prod defaults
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
  # deletion_protection=true, pitr_enabled=true → prod defaults
}

lambda_config = {
  source_zip           = "./dist/function.zip"
  handler              = "index.handler"
  runtime              = "python3.12"
  reserved_concurrency = 100
  # memory_size=512, log_retention=90d → prod defaults
}

api_gateway_config = {
  cors_enabled = true
  cors_origins = ["https://myapp.example.com"]
  # throttle 5000 burst / 2000 rate → prod defaults
}

eks_config = {
  cluster_version = "1.31"
  # Bring your own VPC in prod
  vpc_id     = "vpc-0abc1234"
  subnet_ids = ["subnet-0aaa", "subnet-0bbb", "subnet-0ccc"]
  # endpoint_public_access=false → prod default (private cluster)
  node_groups = {
    system = {
      instance_types = ["m5.large"]
      min_size       = 2
      max_size       = 5
      desired_size   = 2
      labels         = { role = "system" }
    }
    workers = {
      instance_types = ["m5.xlarge"]
      min_size       = 2
      max_size       = 20
      desired_size   = 4
      labels         = { role = "worker" }
    }
  }
  extra_addons = {
    aws-ebs-csi-driver = { most_recent = true }
  }
}
