###############################################################################
# rag-pdf-chat — AWS EC2 Deployment via GitHub (fast — no SSH provisioners)
# Terraform only creates infra (~2 min). user_data runs in background on EC2.
###############################################################################

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

###############################################################################
# Data sources
###############################################################################

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd/ubuntu-jammy-22.04-amd64-server-*"]
  }
  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

###############################################################################
# Security Group
###############################################################################

resource "aws_security_group" "rag_sg" {
  name        = "${var.project_name}-sg"
  description = "Allow HTTP and SSH for RAG PDF Chat"
  vpc_id      = data.aws_vpc.default.id

  ingress {
    description = "SSH"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.ssh_allowed_cidr]
  }

  ingress {
    description = "HTTP"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.project_name}-sg", Project = var.project_name }
}

###############################################################################
# SSH Key Pair
###############################################################################

resource "aws_key_pair" "deployer" {
  key_name   = "${var.project_name}-key"
  public_key = file(var.public_key_path)
}

###############################################################################
# EC2 Instance — Terraform just fires it off; user_data does all the work
###############################################################################

resource "aws_instance" "rag_server" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  key_name               = aws_key_pair.deployer.key_name
  vpc_security_group_ids = [aws_security_group.rag_sg.id]
  subnet_id              = tolist(data.aws_subnets.default.ids)[0]

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 30
    delete_on_termination = true
  }

  # All setup happens here — Terraform does NOT wait for it to finish
  user_data = templatefile("${path.module}/user_data.sh.tpl", {
    hf_token     = var.hf_token
    groq_api_key = var.groq_api_key
    project_name = var.project_name
    git_repo_url = var.git_repo_url
  })

  tags = {
    Name    = var.project_name
    Project = var.project_name
  }
}

###############################################################################
# Elastic IP
###############################################################################

resource "aws_eip" "rag_eip" {
  instance = aws_instance.rag_server.id
  domain   = "vpc"
  tags     = { Name = "${var.project_name}-eip" }
}
