# ── Data sources ──────────────────────────────────────────────────────────────

data "aws_availability_zones" "available" {
  count = local.eks.create_vpc ? 1 : 0
  state = "available"
}

# ── S3 ────────────────────────────────────────────────────────────────────────
# https://registry.terraform.io/modules/terraform-aws-modules/s3-bucket/aws

module "s3" {
  count   = var.components.s3 ? 1 : 0
  source  = "terraform-aws-modules/s3-bucket/aws"
  version = "~> 4.2"

  bucket        = local.s3.bucket_name
  force_destroy = local.s3.force_destroy

  versioning = {
    enabled = local.s3.versioning
  }

  server_side_encryption_configuration = {
    rule = {
      apply_server_side_encryption_by_default = {
        sse_algorithm = "AES256"
      }
    }
  }

  block_public_acls       = local.s3.public_access_block
  block_public_policy     = local.s3.public_access_block
  ignore_public_acls      = local.s3.public_access_block
  restrict_public_buckets = local.s3.public_access_block

  cors_rule = local.s3.cors_enabled ? [
    {
      allowed_headers = ["*"]
      allowed_methods = local.s3.cors_allowed_methods
      allowed_origins = local.s3.cors_allowed_origins
      expose_headers  = ["ETag"]
      max_age_seconds = 3000
    }
  ] : []

  lifecycle_rule = local.s3.lifecycle_rules ? [
    {
      id     = "expire-old-versions"
      status = "Enabled"
      noncurrent_version_transition = [
        { noncurrent_days = 30, storage_class = "STANDARD_IA" },
        { noncurrent_days = 90, storage_class = "GLACIER" },
      ]
      noncurrent_version_expiration     = { noncurrent_days = 365 }
      abort_incomplete_multipart_upload = { days_after_initiation = 7 }
    }
  ] : []
}

# ── DynamoDB ──────────────────────────────────────────────────────────────────
# https://registry.terraform.io/modules/terraform-aws-modules/dynamodb-table/aws

module "dynamodb" {
  count   = var.components.dynamodb ? 1 : 0
  source  = "terraform-aws-modules/dynamodb-table/aws"
  version = "~> 4.0"

  name         = local.dynamodb.table_name
  billing_mode = local.dynamodb.billing_mode
  hash_key     = local.dynamodb.hash_key
  range_key    = local.dynamodb.range_key

  deletion_protection_enabled    = local.dynamodb.deletion_protection
  point_in_time_recovery_enabled = local.dynamodb.pitr_enabled

  ttl_enabled        = local.dynamodb.ttl_attribute != null
  ttl_attribute_name = local.dynamodb.ttl_attribute != null ? local.dynamodb.ttl_attribute : ""

  attributes = distinct(concat(
    [{ name = local.dynamodb.hash_key, type = local.dynamodb.hash_key_type }],
    local.dynamodb.range_key != null
    ? [{ name = local.dynamodb.range_key, type = local.dynamodb.range_key_type }]
    : [],
    flatten([
      for g in local.dynamodb.gsi : concat(
        [{ name = g.hash_key, type = g.hash_key_type }],
        g.range_key != null ? [{ name = g.range_key, type = g.range_key_type }] : [],
      )
    ])
  ))

  global_secondary_indexes = [
    for g in local.dynamodb.gsi : {
      name            = g.name
      hash_key        = g.hash_key
      range_key       = g.range_key
      projection_type = g.projection_type
      write_capacity  = null
      read_capacity   = null
    }
  ]
}

# ── Lambda ────────────────────────────────────────────────────────────────────
# https://registry.terraform.io/modules/terraform-aws-modules/lambda/aws

module "lambda" {
  count   = var.components.lambda ? 1 : 0
  source  = "terraform-aws-modules/lambda/aws"
  version = "~> 7.0"

  function_name = local.lambda.function_name
  runtime       = local.lambda.runtime
  handler       = local.lambda.handler
  memory_size   = local.lambda.memory_size
  timeout       = local.lambda.timeout
  layers        = local.lambda.layers

  reserved_concurrent_executions = local.lambda.reserved_concurrency

  source_path            = local.lambda.source_dir
  local_existing_package = local.lambda.source_dir == null ? local.lambda.source_zip : null

  cloudwatch_logs_retention_in_days = local.lambda.log_retention_days

  # Auto-inject ARNs/names from co-deployed resources.
  environment_variables = merge(
    local.lambda.environment_vars,
    var.components.s3 ? {
      S3_BUCKET_NAME = module.s3[0].s3_bucket_id
      S3_BUCKET_ARN  = module.s3[0].s3_bucket_arn
    } : {},
    var.components.dynamodb ? {
      DYNAMODB_TABLE_NAME = module.dynamodb[0].dynamodb_table_id
      DYNAMODB_TABLE_ARN  = module.dynamodb[0].dynamodb_table_arn
    } : {},
  )

  attach_policies    = length(local.lambda.extra_policy_arns) > 0
  policies           = local.lambda.extra_policy_arns
  number_of_policies = length(local.lambda.extra_policy_arns)

  # Auto-grant access to co-deployed S3 and DynamoDB.
  attach_policy_statements = merge(
    var.components.s3 ? {
      s3_access = {
        effect  = "Allow"
        actions = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject", "s3:ListBucket"]
        resources = [
          module.s3[0].s3_bucket_arn,
          "${module.s3[0].s3_bucket_arn}/*",
        ]
      }
    } : {},
    var.components.dynamodb ? {
      dynamodb_access = {
        effect = "Allow"
        actions = [
          "dynamodb:GetItem", "dynamodb:PutItem", "dynamodb:UpdateItem",
          "dynamodb:DeleteItem", "dynamodb:Query", "dynamodb:Scan",
          "dynamodb:BatchGetItem", "dynamodb:BatchWriteItem",
        ]
        resources = [
          module.dynamodb[0].dynamodb_table_arn,
          "${module.dynamodb[0].dynamodb_table_arn}/index/*",
        ]
      }
    } : {},
  )
}

# ── API Gateway (HTTP API v2) ─────────────────────────────────────────────────
# https://registry.terraform.io/modules/terraform-aws-modules/apigateway-v2/aws

module "api_gateway" {
  count   = var.components.api_gateway ? 1 : 0
  source  = "terraform-aws-modules/apigateway-v2/aws"
  version = "~> 5.0"

  name          = local.api_gateway.api_name
  protocol_type = "HTTP"

  cors_configuration = local.api_gateway.cors_enabled ? {
    allow_origins = local.api_gateway.cors_origins
    allow_methods = local.api_gateway.cors_methods
    allow_headers = ["Content-Type", "Authorization", "X-Amz-Date", "X-Api-Key"]
  } : {}

  stage_name   = local.api_gateway.stage_name
  deploy_stage = true

  stage_default_route_settings = {
    throttling_burst_limit = local.api_gateway.throttle_burst_limit
    throttling_rate_limit  = local.api_gateway.throttle_rate_limit
  }

  # Catch-all Lambda proxy — only wired when lambda component is also enabled.
  create_routes_and_integrations = var.components.lambda
  routes = var.components.lambda ? {
    "ANY /" = {
      integration = {
        uri                    = module.lambda[0].lambda_function_arn
        payload_format_version = "2.0"
        timeout_milliseconds   = local.lambda.timeout * 1000
      }
    }
    "$default" = {
      integration = {
        uri                    = module.lambda[0].lambda_function_arn
        payload_format_version = "2.0"
        timeout_milliseconds   = local.lambda.timeout * 1000
      }
    }
  } : {}
}

# ── VPC (auto-created when EKS enabled without existing subnet_ids) ────────────
# https://registry.terraform.io/modules/terraform-aws-modules/vpc/aws

module "vpc" {
  count   = local.eks.create_vpc ? 1 : 0
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = "${local.prefix}-vpc"
  cidr = local.eks.vpc_cidr

  azs = slice(data.aws_availability_zones.available[0].names, 0, 3)

  private_subnets = [
    cidrsubnet(local.eks.vpc_cidr, 4, 0),
    cidrsubnet(local.eks.vpc_cidr, 4, 1),
    cidrsubnet(local.eks.vpc_cidr, 4, 2),
  ]
  public_subnets = [
    cidrsubnet(local.eks.vpc_cidr, 4, 8),
    cidrsubnet(local.eks.vpc_cidr, 4, 9),
    cidrsubnet(local.eks.vpc_cidr, 4, 10),
  ]

  enable_nat_gateway     = true
  single_nat_gateway     = var.env != "prod"
  one_nat_gateway_per_az = var.env == "prod"
  enable_dns_hostnames   = true
  enable_dns_support     = true

  public_subnet_tags  = { "kubernetes.io/role/elb" = 1 }
  private_subnet_tags = { "kubernetes.io/role/internal-elb" = 1 }
}

# ── EKS ──────────────────────────────────────────────────────────────────────
# https://registry.terraform.io/modules/terraform-aws-modules/eks/aws

module "eks" {
  count   = var.components.eks ? 1 : 0
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.0"

  cluster_name    = local.eks.cluster_name
  cluster_version = local.eks.cluster_version

  vpc_id     = local.eks.create_vpc ? module.vpc[0].vpc_id : local.eks.vpc_id
  subnet_ids = local.eks.create_vpc ? module.vpc[0].private_subnets : local.eks.subnet_ids

  cluster_endpoint_public_access       = local.eks.endpoint_public_access
  cluster_endpoint_private_access      = local.eks.endpoint_private_access
  cluster_endpoint_public_access_cidrs = local.eks.public_access_cidrs

  enable_irsa = local.eks.enable_irsa

  cluster_addons = merge(
    {
      coredns    = { most_recent = true }
      kube-proxy = { most_recent = true }
      vpc-cni    = { most_recent = true }
    },
    local.eks.extra_addons,
  )

  eks_managed_node_groups = {
    for name, ng in local.eks.node_groups : name => {
      instance_types = ng.instance_types
      min_size       = ng.min_size
      max_size       = ng.max_size
      desired_size   = ng.desired_size
      capacity_type  = ng.capacity_type
      disk_size      = ng.disk_size
      labels         = try(ng.labels, {})
      taints         = try(ng.taints, [])
    }
  }

  node_security_group_additional_rules = {
    ingress_self_all = {
      description = "Node-to-node communication"
      protocol    = "-1"
      from_port   = 0
      to_port     = 0
      type        = "ingress"
      self        = true
    }
  }
}
