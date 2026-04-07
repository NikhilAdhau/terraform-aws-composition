# Terraform AWS Composition Module

A composition layer over official `terraform-aws-modules` that lets you deploy
common AWS components — S3, DynamoDB, Lambda, API Gateway, EKS — by flipping
booleans and passing flat config in a single tfvars file.

---

## Quick Examples

### Deploy just an S3 bucket

```hcl
project = "myapp"
env     = "dev"

components = {
  s3 = true
}
```

### S3 + Lambda + API Gateway (serverless stack)

```hcl
project = "myapp"
env     = "dev"

components = {
  s3          = true
  lambda      = true
  api_gateway = true
}

s3_config = {
  bucket_suffix = "uploads"
}

lambda_config = {
  source_dir = "./src"
}
```

Lambda automatically gets:
- Read/write IAM access to the S3 bucket
- `S3_BUCKET_NAME` and `S3_BUCKET_ARN` injected as environment variables
- A catch-all proxy route wired from API Gateway

### Full serverless stack with DynamoDB

```hcl
project = "myapp"
env     = "dev"

components = {
  s3          = true
  dynamodb    = true
  lambda      = true
  api_gateway = true
}

dynamodb_config = {
  hash_key  = "userId"
  range_key = "createdAt"
}

lambda_config = {
  source_dir = "./src"
}
```

### EKS cluster (auto VPC)

```hcl
project = "myapp"
env     = "dev"

components = {
  eks = true
}
```

A VPC with public/private subnets and NAT gateway is created automatically.

### EKS with custom node groups

```hcl
project = "myapp"
env     = "prod"

components = {
  eks = true
}

eks_config = {
  vpc_id     = "vpc-0abc1234"
  subnet_ids = ["subnet-aaa", "subnet-bbb", "subnet-ccc"]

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
}
```

---

## Usage

```bash
# Initialise (downloads registry modules)
terraform init

# Plan / apply with an example tfvars
terraform plan  -var-file=examples/dev.tfvars
terraform apply -var-file=examples/dev.tfvars

# Or with a one-off tfvars for a quick test
cat > /tmp/quick.tfvars <<EOF
project    = "myapp"
env        = "dev"
components = { s3 = true }
EOF
terraform apply -var-file=/tmp/quick.tfvars
```

---

## How It Works

```
your tfvars
    │
    ▼
variables.tf  ── components (on/off booleans)
              ── *_config   (per-component settings)
    │
    ▼
locals.tf     ── merges user config with per-env defaults
    │
    ▼
main.tf       ── count = var.components.X ? 1 : 0
              ── calls terraform-aws-modules/* conditionally
              ── wires cross-component permissions + env vars
    │
    ▼
outputs.tf    ── exposes ARNs, endpoints, names
                 (null for disabled components)
```

### Registry modules used

| Component   | Registry Module                              | Version  |
|-------------|----------------------------------------------|----------|
| S3          | `terraform-aws-modules/s3-bucket/aws`        | `~> 4.2` |
| DynamoDB    | `terraform-aws-modules/dynamodb-table/aws`   | `~> 4.0` |
| Lambda      | `terraform-aws-modules/lambda/aws`           | `~> 7.0` |
| API Gateway | `terraform-aws-modules/apigateway-v2/aws`    | `~> 5.0` |
| EKS         | `terraform-aws-modules/eks/aws`              | `~> 20.0`|
| VPC         | `terraform-aws-modules/vpc/aws`              | `~> 5.0` |

---

## Environment Defaults

Every `*_config` field is optional. Omit it and the right default for your `env`
is applied automatically. You only need to set values that differ from these:

| Setting                     | dev              | test             | prod                  |
|-----------------------------|------------------|------------------|-----------------------|
| S3 versioning               | off              | on               | on                    |
| S3 force\_destroy           | true             | true             | **false**             |
| S3 lifecycle rules          | off              | off              | **on** (glacier/expire)|
| DynamoDB deletion protection| off              | off              | **on**                |
| DynamoDB PITR               | off              | off              | **on**                |
| Lambda memory               | 128 MB           | 256 MB           | 512 MB                |
| Lambda log retention        | 7 days           | 14 days          | 90 days               |
| API GW throttle burst       | 100              | 500              | 5 000                 |
| API GW throttle rate        | 50 /s            | 200 /s           | 2 000 /s              |
| EKS API endpoint            | public           | public           | **private only**      |
| EKS node type               | t3.medium SPOT   | t3.large ON_DEMAND | m5.large ON_DEMAND  |
| EKS NAT gateway             | single           | single           | **one per AZ**        |

---

## IAM / Roles

### Roles created automatically

| Role                  | Created by           | What it can do                                      |
|-----------------------|----------------------|-----------------------------------------------------|
| Lambda execution role | `lambda` module      | Write CloudWatch logs (always)                      |
| ↳ S3 inline policy    | this module          | GetObject, PutObject, DeleteObject, ListBucket      |
| ↳ DynamoDB inline policy | this module       | GetItem, PutItem, UpdateItem, DeleteItem, Query, Scan |
| EKS cluster role      | `eks` module         | EKS control plane AWS API calls                     |
| EKS node group role   | `eks` module         | EC2 nodes joining the cluster                       |

Inline policies are **only attached when the related component is enabled** and
are **scoped to the specific resource ARNs** — never `*`.

### Granting Lambda extra permissions

For services outside this module (Secrets Manager, SQS, SNS, etc.):

```hcl
lambda_config = {
  extra_policy_arns = [
    "arn:aws:iam::aws:policy/AmazonSSMReadOnlyAccess",
    "arn:aws:iam::123456789012:policy/MyCustomPolicy",
  ]
}
```

### Operator permissions

The IAM user or role running `terraform apply` needs permissions for every
enabled component. Minimum required actions per component:

| Component   | IAM actions needed                                              |
|-------------|-----------------------------------------------------------------|
| S3          | `s3:*` on the target bucket                                     |
| DynamoDB    | `dynamodb:*` on the target table                                |
| Lambda      | `lambda:*`, `iam:CreateRole`, `iam:AttachRolePolicy`, `logs:*`  |
| API Gateway | `apigateway:*`                                                  |
| EKS         | `eks:*`, `ec2:*`, `iam:*` (node roles + OIDC provider)          |

---

## All Configuration Options

### Top-level

```hcl
project    = "myapp"           # required — prefix for all resource names
env        = "dev"             # required — dev | test | prod
aws_region = "us-east-1"      # optional, default: us-east-1
```

### `components`

```hcl
components = {
  s3          = false   # default
  dynamodb    = false
  lambda      = false
  api_gateway = false
  eks         = false
}
```

### `s3_config`

```hcl
s3_config = {
  bucket_suffix        = "data"             # bucket name = "<project>-<env>-<suffix>"
  versioning           = null               # null → env default
  force_destroy        = null               # null → env default
  lifecycle_rules      = null               # null → env default
  public_access_block  = true
  cors_enabled         = false
  cors_allowed_origins = ["*"]
  cors_allowed_methods = ["GET", "PUT", "POST", "DELETE"]
}
```

When `lifecycle_rules = true` (or env=prod), old object versions are
transitioned: **30 days → STANDARD_IA → 90 days → GLACIER → expired at 365 days**.

### `dynamodb_config`

```hcl
dynamodb_config = {
  table_name          = null        # null → "<project>-<env>"
  billing_mode        = null        # null → env default (PAY_PER_REQUEST)
  hash_key            = "id"        # partition key
  hash_key_type       = "S"         # S | N | B
  range_key           = null        # optional sort key
  range_key_type      = "S"
  deletion_protection = null        # null → env default
  pitr_enabled        = null        # null → env default
  ttl_attribute       = null        # null disables TTL
  gsi = [
    {
      name            = "email-index"
      hash_key        = "email"
      hash_key_type   = "S"         # optional, default "S"
      range_key       = null        # optional
      range_key_type  = "S"         # optional
      projection_type = "ALL"       # ALL | KEYS_ONLY | INCLUDE
    }
  ]
}
```

### `lambda_config`

```hcl
lambda_config = {
  function_name        = null            # null → "<project>-<env>"
  runtime              = "python3.12"
  handler              = "index.handler"
  source_dir           = "./src"         # auto-packaged ─┐ use one
  source_zip           = "./dist/fn.zip" # pre-built zip  ─┘ not both
  memory_size          = null            # null → env default (128/256/512 MB)
  timeout              = 30              # seconds
  reserved_concurrency = -1              # -1 = unreserved
  log_retention_days   = null            # null → env default (7/14/90 days)
  layers               = []
  extra_policy_arns    = []
  environment_vars     = {}              # merged with auto-injected vars below
}
```

**Auto-injected environment variables** (when related component is enabled):

| Variable             | Set when         |
|----------------------|------------------|
| `S3_BUCKET_NAME`     | `s3 = true`      |
| `S3_BUCKET_ARN`      | `s3 = true`      |
| `DYNAMODB_TABLE_NAME`| `dynamodb = true`|
| `DYNAMODB_TABLE_ARN` | `dynamodb = true`|

### `api_gateway_config`

```hcl
api_gateway_config = {
  api_name             = null     # null → "<project>-<env>"
  stage_name           = null     # null → env name (dev/test/prod)
  cors_enabled         = false
  cors_origins         = ["*"]
  cors_methods         = ["GET", "POST", "PUT", "DELETE", "OPTIONS"]
  throttle_burst_limit = null     # null → env default (100 / 500 / 5000)
  throttle_rate_limit  = null     # null → env default (50 / 200 / 2000)
}
```

When `lambda = true`, a catch-all proxy integration (`ANY /` + `$default`) is
wired to the Lambda function automatically.

### `eks_config`

```hcl
eks_config = {
  cluster_name            = null              # null → "<project>-<env>"
  cluster_version         = "1.31"
  vpc_id                  = null              # null → VPC created automatically
  subnet_ids              = []               # empty → VPC created automatically
  vpc_cidr                = "10.0.0.0/16"   # used only when auto-creating VPC
  endpoint_public_access  = null             # null → env default (true/true/false)
  endpoint_private_access = true
  public_access_cidrs     = ["0.0.0.0/0"]
  enable_irsa             = true
  node_groups = {
    "<name>" = {
      instance_types = null          # null → env default
      min_size       = null          # null → env default
      max_size       = null          # null → env default
      desired_size   = null          # null → env default
      capacity_type  = null          # null → env default (SPOT in dev, ON_DEMAND in test/prod)
      disk_size      = null          # null → env default (20/50/100 GB)
      labels         = {}
      taints = [
        { key = "dedicated", value = "gpu", effect = "NO_SCHEDULE" }
      ]
    }
  }
  extra_addons = {
    aws-ebs-csi-driver = { most_recent = true }
  }
}
```

Default addons always installed: `coredns`, `kube-proxy`, `vpc-cni`.  
`node_groups` empty → a single `default` node group is created using env defaults.

**Auto-created VPC** (when `vpc_id`/`subnet_ids` not provided):

| Resource         | dev/test         | prod                    |
|------------------|------------------|-------------------------|
| Private subnets  | 3 (for nodes)    | 3 (for nodes)           |
| Public subnets   | 3 (for LBs)      | 3 (for LBs)             |
| NAT gateway      | 1 (shared)       | 3 (one per AZ)          |
| Subnet CIDR      | auto from vpc_cidr | auto from vpc_cidr    |

---

## Outputs

```bash
terraform output -json
```

| Output        | Contents                                               |
|---------------|--------------------------------------------------------|
| `s3`          | `bucket_name`, `bucket_arn`, `bucket_domain_name`      |
| `dynamodb`    | `table_name`, `table_arn`                              |
| `lambda`      | `function_name`, `function_arn`, `invoke_arn`, `role_arn`, `log_group` |
| `api_gateway` | `api_id`, `invoke_url`                                 |
| `eks`         | `cluster_name`, `cluster_endpoint`, `oidc_provider_arn`, `node_groups` |
| `vpc`         | `vpc_id`, `private_subnets`, `public_subnets` (only when auto-created) |

Disabled components output `null`.

---

## Requirements

| Tool      | Version   |
|-----------|-----------|
| Terraform | >= 1.3.0  |
| AWS provider | ~> 5.0 |
