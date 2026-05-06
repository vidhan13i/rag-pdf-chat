###############################################################################
# outputs.tf — what Terraform prints after `terraform apply`
###############################################################################

output "instance_id" {
  description = "EC2 Instance ID"
  value       = aws_instance.rag_server.id
}

output "public_ip" {
  description = "Elastic IP address (static public IP of your server)"
  value       = aws_eip.rag_eip.public_ip
}

output "app_url" {
  description = "URL to access the RAG PDF Chat application"
  value       = "http://${aws_eip.rag_eip.public_ip}"
}

output "ssh_command" {
  description = "SSH command to connect to your EC2 instance"
  value       = "ssh -i ~/.ssh/id_rsa ubuntu@${aws_eip.rag_eip.public_ip}"
}

output "ami_used" {
  description = "AMI ID that was used for the instance"
  value       = data.aws_ami.ubuntu.id
}
