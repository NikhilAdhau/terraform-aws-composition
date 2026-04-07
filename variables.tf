variable "project" {
  type        = string
  description = "Project name — used as a prefix for all resource names."
}

variable "env" {
  type        = string
  description = "Deployment environment: dev, test, or prod."
  validation {
    condition     = contains(["dev", "test", "prod"], var.env)
    error_message = "env must be one of: dev, test, prod."
  }
}

variable "aws_region" {
  type    = string
  default = "us-east-1"
}

# ── Component toggles ──────────────────────────────────────────────────────────
# Set a component to true to deploy it. Config for each lives in *_config below.

variable "components" {
  type = object({
    s3          = optional(bool, false)
    dynamodb    = optional(bool, false)
    lambda      = optional(bool, false)
    api_gateway = optional(bool, false)
    eks         = optional(bool, false)
  })
  default = {}
}

# ── Per-component config ───────────────────────────────────────────────────────
# All fields are optional — omitted fields fall back to per-env defaults
# defined in locals.tf. Only set what differs from the defaults.

variable "s3_config" {
  type = object({
    bucket_suffix        = optional(string, "data") # bucket = "<project>-<env>-<suffix>"
    versioning           = optional(bool, null)     # null → env default
    force_destroy        = optional(bool, null)
    lifecycle_rules      = optional(bool, null)
    public_access_block  = optional(bool, true)
    cors_enabled         = optional(bool, false)
    cors_allowed_origins = optional(list(string), ["*"])
    cors_allowed_methods = optional(list(string), ["GET", "PUT", "POST", "DELETE"])
  })
  default = {}
}

variable "dynamodb_config" {
  type = object({
    table_name          = optional(string, null) # null → "<project>-<env>"
    billing_mode        = optional(string, null)
    hash_key            = optional(string, "id")
    hash_key_type       = optional(string, "S")
    range_key           = optional(string, null)
    range_key_type      = optional(string, "S")
    deletion_protection = optional(bool, null)
    pitr_enabled        = optional(bool, null)
    ttl_attribute       = optional(string, null)
    gsi = optional(list(object({
      name            = string
      hash_key        = string
      hash_key_type   = optional(string, "S")
      range_key       = optional(string, null)
      range_key_type  = optional(string, "S")
      projection_type = optional(string, "ALL")
    })), [])
  })
  default = {}
}

variable "lambda_config" {
  type = object({
    function_name        = optional(string, null) # null → "<project>-<env>"
    runtime              = optional(string, "python3.12")
    handler              = optional(string, "index.handler")
    source_dir           = optional(string, null) # auto-packaged
    source_zip           = optional(string, null) # pre-built zip path
    memory_size          = optional(number, null)
    timeout              = optional(number, 30)
    environment_vars     = optional(map(string), {})
    reserved_concurrency = optional(number, -1) # -1 = unreserved
    layers               = optional(list(string), [])
    extra_policy_arns    = optional(list(string), [])
    log_retention_days   = optional(number, null)
  })
  default = {}
}

variable "api_gateway_config" {
  type = object({
    api_name             = optional(string, null) # null → "<project>-<env>"
    stage_name           = optional(string, null) # null → env name
    cors_enabled         = optional(bool, false)
    cors_origins         = optional(list(string), ["*"])
    cors_methods         = optional(list(string), ["GET", "POST", "PUT", "DELETE", "OPTIONS"])
    throttle_burst_limit = optional(number, null)
    throttle_rate_limit  = optional(number, null)
  })
  default = {}
}

variable "eks_config" {
  type = object({
    cluster_name            = optional(string, null) # null → "<project>-<env>"
    cluster_version         = optional(string, "1.31")
    vpc_id                  = optional(string, null) # null → VPC created automatically
    subnet_ids              = optional(list(string), [])
    vpc_cidr                = optional(string, "10.0.0.0/16")
    endpoint_public_access  = optional(bool, null)
    endpoint_private_access = optional(bool, true)
    public_access_cidrs     = optional(list(string), ["0.0.0.0/0"])
    enable_irsa             = optional(bool, true)
    node_groups = optional(map(object({
      instance_types = optional(list(string), null)
      min_size       = optional(number, null)
      max_size       = optional(number, null)
      desired_size   = optional(number, null)
      capacity_type  = optional(string, null)
      disk_size      = optional(number, null)
      labels         = optional(map(string), {})
      taints = optional(list(object({
        key    = string
        value  = string
        effect = string
      })), [])
    })), {})
    extra_addons = optional(map(object({
      most_recent = optional(bool, true)
    })), {})
  })
  default = {}
}
