# ------------------------------------------------------------------------------
# Vault Provider
# ------------------------------------------------------------------------------
# Authenticates using standard Vault environment variables by default:
#   - VAULT_ADDR
#   - VAULT_TOKEN (or configure an auth_login block below for AppRole / JWT / OIDC)
#   - VAULT_NAMESPACE (optional, Vault Enterprise / HCP Vault Dedicated)
provider "vault" {
  address   = var.vault_address
  namespace = var.vault_namespace

  # Uncomment to authenticate via Vault AppRole instead of VAULT_TOKEN:
  # auth_login {
  #   path = "auth/approle/login"
  #   parameters = {
  #     role_id   = var.vault_approle_role_id
  #     secret_id = var.vault_approle_secret_id
  #   }
  # }
}

# ------------------------------------------------------------------------------
# Dynamic AWS Credentials from Vault (Ephemeral - Never Stored in State)
# ------------------------------------------------------------------------------
ephemeral "vault_aws_access_credentials" "aws" {
  mount    = var.vault_aws_mount
  role     = var.vault_aws_role
  type     = var.vault_aws_credential_type
  role_arn = var.vault_aws_role_arn
  region   = var.aws_region
  ttl      = var.vault_aws_credential_type == "sts" ? var.vault_aws_sts_ttl : null
}

# ------------------------------------------------------------------------------
# AWS Provider Using Vault-Issued Short-Lived Credentials
# ------------------------------------------------------------------------------
provider "aws" {
  region     = var.aws_region
  access_key = ephemeral.vault_aws_access_credentials.aws.access_key
  secret_key = ephemeral.vault_aws_access_credentials.aws.secret_key
  token      = var.vault_aws_credential_type == "sts" ? ephemeral.vault_aws_access_credentials.aws.security_token : null

  default_tags {
    tags = {
      ManagedBy   = "Terraform"
      Environment = var.environment
    }
  }
}
