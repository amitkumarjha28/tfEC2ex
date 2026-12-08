locals {
  vpc_id       = var.vpc_id != null ? var.vpc_id : data.aws_vpc.default[0].id
  ami_id       = var.ami_id != null ? var.ami_id : (var.os_type == "linux" ? data.aws_ami.al2023[0].id : data.aws_ami.windows[0].id)
  ec2_username = var.ssh_username != null ? var.ssh_username : (var.os_type == "linux" ? "ec2-user" : "Administrator")
  access_port  = var.os_type == "linux" ? 22 : 3389

  vault_keypair_path     = "${var.vault_kv_path_prefix}/${var.instance_name}/keypair"
  vault_credentials_path = "${var.vault_kv_path_prefix}/${var.instance_name}/credentials"
}

# ------------------------------------------------------------------------------
# Network & AMI Discovery
# ------------------------------------------------------------------------------
data "aws_vpc" "default" {
  count   = var.vpc_id == null ? 1 : 0
  default = true
}

data "aws_ami" "al2023" {
  count       = var.ami_id == null && var.os_type == "linux" ? 1 : 0
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_ami" "windows" {
  count       = var.ami_id == null && var.os_type == "windows" ? 1 : 0
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

# ------------------------------------------------------------------------------
# EC2 Key Pair Generation & AWS Registration
# ------------------------------------------------------------------------------
resource "tls_private_key" "ec2" {
  algorithm = var.key_algorithm
  rsa_bits  = var.key_algorithm == "RSA" ? 4096 : null

  lifecycle {
    precondition {
      condition     = var.os_type != "windows" || var.key_algorithm == "RSA"
      error_message = "AWS EC2 Windows password decryption requires key_algorithm = \"RSA\"."
    }
  }
}

resource "aws_key_pair" "ec2" {
  key_name_prefix = "${var.instance_name}-"
  public_key      = tls_private_key.ec2.public_key_openssh

  tags = {
    Name = "${var.instance_name}-key"
  }
}

# ------------------------------------------------------------------------------
# EC2 Security Group
# ------------------------------------------------------------------------------
resource "aws_security_group" "ec2" {
  name_prefix = "${var.instance_name}-sg-"
  description = "Security group for ${var.instance_name}"
  vpc_id      = local.vpc_id

  tags = {
    Name = "${var.instance_name}-sg"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_vpc_security_group_ingress_rule" "admin_access" {
  for_each = toset(var.allowed_ingress_cidrs)

  security_group_id = aws_security_group.ec2.id
  description       = var.os_type == "linux" ? "SSH access" : "RDP access"
  cidr_ipv4         = each.value
  from_port         = local.access_port
  to_port           = local.access_port
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "all_outbound" {
  security_group_id = aws_security_group.ec2.id
  description       = "Allow all outbound traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# ------------------------------------------------------------------------------
# EC2 Instance
# ------------------------------------------------------------------------------
resource "aws_instance" "this" {
  ami                         = local.ami_id
  instance_type               = var.instance_type
  key_name                    = aws_key_pair.ec2.key_name
  subnet_id                   = var.subnet_id
  vpc_security_group_ids      = [aws_security_group.ec2.id]
  associate_public_ip_address = var.associate_public_ip_address
  get_password_data           = var.os_type == "windows"

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required" # Enforce IMDSv2
    http_put_response_hop_limit = 1
  }

  root_block_device {
    volume_type = "gp3"
    encrypted   = true
  }

  tags = {
    Name = var.instance_name
  }
}

# ------------------------------------------------------------------------------
# Store EC2 Key Pair in Vault KV v2 (Write-Only Payload)
# ------------------------------------------------------------------------------
resource "vault_kv_secret_v2" "ec2_keypair" {
  mount               = var.vault_kv_mount
  name                = local.vault_keypair_path
  delete_all_versions = false

  data_json_wo = jsonencode({
    key_name           = aws_key_pair.ec2.key_name
    key_pair_id        = aws_key_pair.ec2.key_pair_id
    algorithm          = tls_private_key.ec2.algorithm
    public_key_openssh = tls_private_key.ec2.public_key_openssh
    private_key_pem    = tls_private_key.ec2.private_key_pem
    private_key_ssh    = tls_private_key.ec2.private_key_openssh
    fingerprint_md5    = tls_private_key.ec2.public_key_fingerprint_md5
    fingerprint_sha256 = tls_private_key.ec2.public_key_fingerprint_sha256
  })
  data_json_wo_version = var.vault_secret_version

  custom_metadata {
    max_versions = 5
    data = {
      managed_by    = "terraform"
      instance_name = var.instance_name
      aws_region    = var.aws_region
      secret_type   = "ec2-keypair"
    }
  }

  lifecycle {
    replace_triggered_by = [
      aws_key_pair.ec2.id
    ]
  }
}

# ------------------------------------------------------------------------------
# Store EC2 Connection Credentials in Vault KV v2 (Write-Only Payload)
# ------------------------------------------------------------------------------
resource "vault_kv_secret_v2" "ec2_credentials" {
  mount               = var.vault_kv_mount
  name                = local.vault_credentials_path
  delete_all_versions = false

  data_json_wo = jsonencode(merge(
    {
      instance_id        = aws_instance.this.id
      instance_name      = var.instance_name
      os_type            = var.os_type
      aws_region         = var.aws_region
      availability_zone  = aws_instance.this.availability_zone
      public_ip          = aws_instance.this.public_ip
      private_ip         = aws_instance.this.private_ip
      public_dns         = aws_instance.this.public_dns
      username           = local.ec2_username
      port               = local.access_port
      key_name           = aws_key_pair.ec2.key_name
      keypair_vault_path = "${var.vault_kv_mount}/${local.vault_keypair_path}"
    },
    var.os_type == "windows" ? {
      administrator_password = rsadecrypt(aws_instance.this.password_data, tls_private_key.ec2.private_key_pem)
    } : {}
  ))
  data_json_wo_version = var.vault_secret_version

  custom_metadata {
    max_versions = 5
    data = {
      managed_by    = "terraform"
      instance_name = var.instance_name
      aws_region    = var.aws_region
      secret_type   = "ec2-credentials"
    }
  }

  lifecycle {
    replace_triggered_by = [
      aws_instance.this.id,
      aws_key_pair.ec2.id
    ]
  }
}
