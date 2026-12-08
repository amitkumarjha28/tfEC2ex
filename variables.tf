# ------------------------------------------------------------------------------
# Vault Configuration Variables
# ------------------------------------------------------------------------------
variable "vault_address" {
  description = "Vault server URL. Leave null to use the VAULT_ADDR environment variable."
  type        = string
  default     = null
}

variable "vault_namespace" {
  description = "Optional Vault namespace (Vault Enterprise / HCP Vault Dedicated). Leave null to use VAULT_NAMESPACE or root."
  type        = string
  default     = null
}

variable "vault_aws_mount" {
  description = "Mount path of the Vault AWS Secrets Engine."
  type        = string
  default     = "aws"
}

variable "vault_aws_role" {
  description = "Name of the Vault AWS Secrets Engine role used to mint dynamic AWS credentials for Terraform."
  type        = string
}

variable "vault_aws_credential_type" {
  description = "Credential type requested from Vault AWS Secrets Engine: 'sts' (recommended, short-lived assumed role/federation token) or 'creds' (dynamic IAM user)."
  type        = string
  default     = "sts"

  validation {
    condition     = contains(["sts", "creds"], var.vault_aws_credential_type)
    error_message = "vault_aws_credential_type must be either 'sts' or 'creds'."
  }
}

variable "vault_aws_role_arn" {
  description = "Optional AWS IAM Role ARN to assume when the Vault AWS role is configured with multiple role_arns."
  type        = string
  default     = null
}

variable "vault_aws_sts_ttl" {
  description = "TTL for STS credentials requested from Vault (only used when vault_aws_credential_type = 'sts')."
  type        = string
  default     = "15m"
}

variable "vault_kv_mount" {
  description = "Mount path of the Vault KV v2 secrets engine where EC2 credentials and key pair will be stored."
  type        = string
  default     = "secret"
}

variable "vault_kv_path_prefix" {
  description = "Prefix path inside the KV v2 mount for storing EC2 secrets (results in <prefix>/<instance_name>/keypair and <prefix>/<instance_name>/credentials)."
  type        = string
  default     = "ec2"
}

variable "vault_secret_version" {
  description = "Version counter for write-only Vault KV v2 payloads. Increment to force re-writing secrets into Vault without replacing the EC2 instance."
  type        = number
  default     = 1
}

# ------------------------------------------------------------------------------
# AWS & EC2 Configuration Variables
# ------------------------------------------------------------------------------
variable "aws_region" {
  description = "AWS region to deploy the EC2 instance into."
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Deployment environment tag (e.g., dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "instance_name" {
  description = "Name of the EC2 instance (also used for key pair prefix and Vault secret path)."
  type        = string
  default     = "vault-managed-ec2"
}

variable "instance_type" {
  description = "EC2 instance type."
  type        = string
  default     = "t3.micro"
}

variable "os_type" {
  description = "Target OS: 'linux' (Amazon Linux 2023 + SSH) or 'windows' (Windows Server 2022 + RDP + decrypted Administrator password stored in Vault)."
  type        = string
  default     = "linux"

  validation {
    condition     = contains(["linux", "windows"], var.os_type)
    error_message = "os_type must be either 'linux' or 'windows'."
  }
}

variable "ami_id" {
  description = "Optional AMI ID override. If null, the latest Amazon Linux 2023 (linux) or Windows Server 2022 (windows) AMI is automatically selected."
  type        = string
  default     = null
}

variable "vpc_id" {
  description = "VPC ID where the security group will be created. Leave null to use the region's default VPC."
  type        = string
  default     = null
}

variable "subnet_id" {
  description = "Optional subnet ID to launch the EC2 instance into. Leave null to use a default subnet in the default VPC."
  type        = string
  default     = null
}

variable "associate_public_ip_address" {
  description = "Whether to associate a public IP address with the EC2 instance."
  type        = bool
  default     = true
}

variable "allowed_ingress_cidrs" {
  description = "List of CIDR blocks allowed to connect to SSH (22) or RDP (3389). Empty by default (no inbound access) for security."
  type        = list(string)
  default     = []
}

variable "ssh_username" {
  description = "Optional override for the EC2 OS login username stored in Vault. Defaults to 'ec2-user' (Linux) or 'Administrator' (Windows)."
  type        = string
  default     = null
}

variable "key_algorithm" {
  description = "Key pair algorithm ('RSA' or 'ED25519'). Note: Windows EC2 password decryption requires 'RSA'."
  type        = string
  default     = "RSA"

  validation {
    condition     = contains(["RSA", "ED25519"], var.key_algorithm)
    error_message = "key_algorithm must be either 'RSA' or 'ED25519'."
  }
}
