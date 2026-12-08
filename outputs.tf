output "instance_id" {
  description = "ID of the deployed EC2 instance."
  value       = aws_instance.this.id
}

output "instance_public_ip" {
  description = "Public IP address of the EC2 instance."
  value       = aws_instance.this.public_ip
}

output "instance_private_ip" {
  description = "Private IP address of the EC2 instance."
  value       = aws_instance.this.private_ip
}

output "aws_key_pair_name" {
  description = "Name of the EC2 Key Pair registered in AWS."
  value       = aws_key_pair.ec2.key_name
}

output "vault_keypair_secret_path" {
  description = "Vault KV v2 path containing the EC2 SSH key pair (private & public keys)."
  value       = "${var.vault_kv_mount}/${vault_kv_secret_v2.ec2_keypair.name}"
}

output "vault_credentials_secret_path" {
  description = "Vault KV v2 path containing the EC2 instance connection credentials."
  value       = "${var.vault_kv_mount}/${vault_kv_secret_v2.ec2_credentials.name}"
}
