# Terraform AWS EC2 Deployment with HashiCorp Vault

This Terraform configuration:
1. Fetches **short-lived, dynamic AWS credentials** from Vault's AWS Secrets Engine using `ephemeral "vault_aws_access_credentials"` (never written to Terraform state).
2. Uses those credentials to provision an **AWS EC2 instance** (Linux or Windows), Security Group, and a generated **EC2 Key Pair**.
3. Stores both the **EC2 Key Pair** (`<prefix>/<instance_name>/keypair`) and **EC2 Credentials** (`<prefix>/<instance_name>/credentials`, including decrypted Administrator password for Windows) in **Vault KV v2** using write-only `data_json_wo`.

## Requirements

- **Terraform** `>= 1.11.0` (required for `ephemeral` resources and write-only `_wo` attributes)
- **HashiCorp Vault** (Community, Enterprise, or HCP Vault Dedicated) with:
  - AWS Secrets Engine enabled (default mount: `aws`) and a role configured (STS `assumed_role` recommended)
  - KV v2 Secrets Engine enabled (default mount: `secret`)

## 1. Vault Prerequisites (One-Time Setup)

```bash
export VAULT_ADDR="https://vault.example.com:8200"
export VAULT_TOKEN="<your-admin-token>"

# 1. Enable AWS Secrets Engine & configure Vault's AWS credentials (or EC2/IRSA instance role)
vault secrets enable -path=aws aws
vault write aws/config/root \
  region=us-east-1 \
  access_key="<VAULT_AWS_ACCESS_KEY>" \
  secret_key="<VAULT_AWS_SECRET_KEY>"

# 2. Create an STS assumed_role for Terraform EC2 deployments (recommended over iam_user)
vault write aws/roles/terraform-ec2-deployer \
  credential_type=assumed_role \
  role_arns="arn:aws:iam::<ACCOUNT_ID>:role/TerraformEC2DeployerRole" \
  default_sts_ttl="15m" \
  max_sts_ttl="1h"

# 3. Ensure KV v2 secrets engine is enabled
vault secrets enable -path=secret kv-v2

# 4. Create a least-privilege policy for Terraform
vault policy write terraform-ec2-deployer - <<'EOF'
# Request dynamic AWS STS credentials
path "aws/sts/terraform-ec2-deployer" {
  capabilities = ["read", "update"]
}

# Write & manage EC2 key pair and credentials in KV v2
path "secret/data/ec2/*" {
  capabilities = ["create", "read", "update", "delete"]
}
path "secret/metadata/ec2/*" {
  capabilities = ["create", "read", "update", "delete"]
}
EOF
```

## 2. Deploy with Terraform

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your Vault role, region, and allowed CIDR

export VAULT_ADDR="https://vault.example.com:8200"
export VAULT_TOKEN="<token-with-terraform-ec2-deployer-policy>"

terraform init
terraform plan
terraform apply
```

## 3. Retrieve EC2 Credentials & Key Pair from Vault

```bash
# View EC2 connection credentials (instance ID, IPs, username, port, Windows password if applicable)
vault kv get -mount=secret ec2/app-server-01/credentials

# Extract the SSH private key and connect (Linux)
vault kv get -mount=secret -field=private_key_pem ec2/app-server-01/keypair > app-server-01.pem
chmod 600 app-server-01.pem

HOST=$(vault kv get -mount=secret -field=public_ip ec2/app-server-01/credentials)
USER=$(vault kv get -mount=secret -field=username ec2/app-server-01/credentials)
ssh -i app-server-01.pem "${USER}@${HOST}"
```

## Security Notes

- **Zero static AWS keys & zero AWS creds in state:** `ephemeral "vault_aws_access_credentials"` keeps the temporary AWS access key, secret key, and STS session token out of `terraform.tfstate`.
- **Write-only Vault payloads:** `vault_kv_secret_v2` uses `data_json_wo` so Vault secret payloads are not duplicated into state by the Vault resource itself.
- **State file protection:** `tls_private_key.ec2` (and `aws_instance.this.password_data` on Windows) still persist in Terraform state. Always store state in an encrypted remote backend (e.g., HCP Terraform / Terraform Enterprise, or encrypted S3 with strict IAM).
- **Production evolution:** For zero static SSH keys altogether, consider **Vault SSH Secrets Engine (Signed SSH Certificates)** or **HashiCorp Boundary + Vault** for brokered session access, and **HCP Terraform Vault-Backed Dynamic Credentials** for OIDC-based Vault login without `VAULT_TOKEN`.
