locals {
  prefix = "${var.project}-${var.env}"

  # ── Per-environment defaults ───────────────────────────────────────────────
  _env = {
    dev = {
      s3       = { versioning = false, force_destroy = true, lifecycle_rules = false }
      dynamodb = { billing_mode = "PAY_PER_REQUEST", deletion_protection = false, pitr_enabled = false }
      lambda   = { memory_size = 128, log_retention_days = 7 }
      api_gw   = { throttle_burst_limit = 100, throttle_rate_limit = 50 }
      eks = {
        endpoint_public_access = true
        node_group             = { instance_types = ["t3.medium"], min_size = 1, max_size = 3, desired_size = 1, capacity_type = "SPOT", disk_size = 20 }
      }
    }
    test = {
      s3       = { versioning = true, force_destroy = true, lifecycle_rules = false }
      dynamodb = { billing_mode = "PAY_PER_REQUEST", deletion_protection = false, pitr_enabled = false }
      lambda   = { memory_size = 256, log_retention_days = 14 }
      api_gw   = { throttle_burst_limit = 500, throttle_rate_limit = 200 }
      eks = {
        endpoint_public_access = true
        node_group             = { instance_types = ["t3.large"], min_size = 1, max_size = 5, desired_size = 2, capacity_type = "ON_DEMAND", disk_size = 50 }
      }
    }
    prod = {
      s3       = { versioning = true, force_destroy = false, lifecycle_rules = true }
      dynamodb = { billing_mode = "PAY_PER_REQUEST", deletion_protection = true, pitr_enabled = true }
      lambda   = { memory_size = 512, log_retention_days = 90 }
      api_gw   = { throttle_burst_limit = 5000, throttle_rate_limit = 2000 }
      eks = {
        endpoint_public_access = false
        node_group             = { instance_types = ["m5.large"], min_size = 2, max_size = 10, desired_size = 3, capacity_type = "ON_DEMAND", disk_size = 100 }
      }
    }
  }

  _d = local._env[var.env]

  # ── Resolved configs: user value wins, env default as fallback ─────────────

  s3 = {
    bucket_name          = "${local.prefix}-${var.s3_config.bucket_suffix}"
    versioning           = coalesce(var.s3_config.versioning, local._d.s3.versioning)
    force_destroy        = coalesce(var.s3_config.force_destroy, local._d.s3.force_destroy)
    lifecycle_rules      = coalesce(var.s3_config.lifecycle_rules, local._d.s3.lifecycle_rules)
    public_access_block  = var.s3_config.public_access_block
    cors_enabled         = var.s3_config.cors_enabled
    cors_allowed_origins = var.s3_config.cors_allowed_origins
    cors_allowed_methods = var.s3_config.cors_allowed_methods
  }

  dynamodb = {
    table_name          = coalesce(var.dynamodb_config.table_name, local.prefix)
    billing_mode        = coalesce(var.dynamodb_config.billing_mode, local._d.dynamodb.billing_mode)
    hash_key            = var.dynamodb_config.hash_key
    hash_key_type       = var.dynamodb_config.hash_key_type
    range_key           = var.dynamodb_config.range_key
    range_key_type      = var.dynamodb_config.range_key_type
    deletion_protection = coalesce(var.dynamodb_config.deletion_protection, local._d.dynamodb.deletion_protection)
    pitr_enabled        = coalesce(var.dynamodb_config.pitr_enabled, local._d.dynamodb.pitr_enabled)
    ttl_attribute       = var.dynamodb_config.ttl_attribute
    gsi                 = var.dynamodb_config.gsi
  }

  lambda = {
    function_name        = coalesce(var.lambda_config.function_name, local.prefix)
    runtime              = var.lambda_config.runtime
    handler              = var.lambda_config.handler
    source_dir           = var.lambda_config.source_dir
    source_zip           = var.lambda_config.source_zip
    memory_size          = coalesce(var.lambda_config.memory_size, local._d.lambda.memory_size)
    timeout              = var.lambda_config.timeout
    environment_vars     = var.lambda_config.environment_vars
    reserved_concurrency = var.lambda_config.reserved_concurrency
    layers               = var.lambda_config.layers
    extra_policy_arns    = var.lambda_config.extra_policy_arns
    log_retention_days   = coalesce(var.lambda_config.log_retention_days, local._d.lambda.log_retention_days)
  }

  api_gateway = {
    api_name             = coalesce(var.api_gateway_config.api_name, local.prefix)
    stage_name           = coalesce(var.api_gateway_config.stage_name, var.env)
    cors_enabled         = var.api_gateway_config.cors_enabled
    cors_origins         = var.api_gateway_config.cors_origins
    cors_methods         = var.api_gateway_config.cors_methods
    throttle_burst_limit = coalesce(var.api_gateway_config.throttle_burst_limit, local._d.api_gw.throttle_burst_limit)
    throttle_rate_limit  = coalesce(var.api_gateway_config.throttle_rate_limit, local._d.api_gw.throttle_rate_limit)
  }

  eks = {
    cluster_name            = coalesce(var.eks_config.cluster_name, local.prefix)
    cluster_version         = var.eks_config.cluster_version
    create_vpc              = var.components.eks && length(var.eks_config.subnet_ids) == 0
    vpc_id                  = var.eks_config.vpc_id
    subnet_ids              = var.eks_config.subnet_ids
    vpc_cidr                = var.eks_config.vpc_cidr
    endpoint_public_access  = coalesce(var.eks_config.endpoint_public_access, local._d.eks.endpoint_public_access)
    endpoint_private_access = var.eks_config.endpoint_private_access
    public_access_cidrs     = var.eks_config.public_access_cidrs
    enable_irsa             = var.eks_config.enable_irsa
    extra_addons            = var.eks_config.extra_addons
    node_groups = length(var.eks_config.node_groups) > 0 ? {
      for name, ng in var.eks_config.node_groups : name => {
        instance_types = coalesce(ng.instance_types, local._d.eks.node_group.instance_types)
        min_size       = coalesce(ng.min_size, local._d.eks.node_group.min_size)
        max_size       = coalesce(ng.max_size, local._d.eks.node_group.max_size)
        desired_size   = coalesce(ng.desired_size, local._d.eks.node_group.desired_size)
        capacity_type  = coalesce(ng.capacity_type, local._d.eks.node_group.capacity_type)
        disk_size      = coalesce(ng.disk_size, local._d.eks.node_group.disk_size)
        labels         = ng.labels
        taints         = ng.taints
      }
    } : { default = local._d.eks.node_group }
  }
}
