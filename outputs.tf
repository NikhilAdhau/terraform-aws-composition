output "s3" {
  description = "S3 bucket details (null if not enabled)."
  value = var.components.s3 ? {
    bucket_name        = module.s3[0].s3_bucket_id
    bucket_arn         = module.s3[0].s3_bucket_arn
    bucket_domain_name = module.s3[0].s3_bucket_bucket_domain_name
  } : null
}

output "dynamodb" {
  description = "DynamoDB table details (null if not enabled)."
  value = var.components.dynamodb ? {
    table_name = module.dynamodb[0].dynamodb_table_id
    table_arn  = module.dynamodb[0].dynamodb_table_arn
  } : null
}

output "lambda" {
  description = "Lambda function details (null if not enabled)."
  value = var.components.lambda ? {
    function_name = module.lambda[0].lambda_function_name
    function_arn  = module.lambda[0].lambda_function_arn
    invoke_arn    = module.lambda[0].lambda_function_invoke_arn
    role_arn      = module.lambda[0].lambda_role_arn
    log_group     = module.lambda[0].lambda_cloudwatch_log_group_name
  } : null
}

output "api_gateway" {
  description = "API Gateway details (null if not enabled)."
  value = var.components.api_gateway ? {
    api_id     = module.api_gateway[0].api_id
    invoke_url = "${module.api_gateway[0].api_endpoint}/${local.api_gateway.stage_name}"
  } : null
}

output "eks" {
  description = "EKS cluster details (null if not enabled)."
  sensitive   = true
  value = var.components.eks ? {
    cluster_name                       = module.eks[0].cluster_name
    cluster_endpoint                   = module.eks[0].cluster_endpoint
    cluster_certificate_authority_data = module.eks[0].cluster_certificate_authority_data
    oidc_provider_arn                  = module.eks[0].oidc_provider_arn
    node_groups                        = module.eks[0].eks_managed_node_groups
  } : null
}

output "vpc" {
  description = "VPC created for EKS (null if pre-existing VPC was used)."
  value = local.eks.create_vpc ? {
    vpc_id          = module.vpc[0].vpc_id
    private_subnets = module.vpc[0].private_subnets
    public_subnets  = module.vpc[0].public_subnets
  } : null
}
