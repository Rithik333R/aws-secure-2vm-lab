terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
}

# variables

variable "region" {
  type    = string
  default = "ap-southeast-2"
}

variable "my_ip_cidr" {
  type        = string
  description = "Laptop public IP in /32 form, used for the RDP rule"
}

variable "vm1_key_name" {
  type        = string
  description = "Existing key pair for the Windows VM"
}

variable "vm2_key_name" {
  type        = string
  description = "Existing key pair for the Linux VM"
}

variable "vm1_instance_type" {
  type    = string
  default = "t3.small"
}

variable "vm2_instance_type" {
  type    = string
  default = "t3.micro"
}

# latest Windows Server 2022 and Amazon Linux 2023 images

data "aws_ami" "windows" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["Windows_Server-2022-English-Full-Base-*"]
  }
}

data "aws_ami" "linux" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}

# network

resource "aws_vpc" "main" {
  cidr_block           = "10.0.0.0/16"
  enable_dns_hostnames = true
  tags                 = { Name = "vpc-jumpbox-lab", Project = "jumpbox-lab" }
}

resource "aws_internet_gateway" "igw" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "igw-jumpbox-lab", Project = "jumpbox-lab" }
}

resource "aws_subnet" "public" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.1.0/24"
  tags       = { Name = "subnet-public-vm1", Project = "jumpbox-lab" }
}

resource "aws_subnet" "private" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.2.0/24"
  tags       = { Name = "subnet-private-vm2", Project = "jumpbox-lab" }
}

# the public subnet is public because of the route to the internet gateway
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.igw.id
  }

  tags = { Name = "rt-public", Project = "jumpbox-lab" }
}

resource "aws_route_table_association" "public" {
  subnet_id      = aws_subnet.public.id
  route_table_id = aws_route_table.public.id
}

# no internet route here, and no NAT gateway on purpose
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id
  tags   = { Name = "rt-private", Project = "jumpbox-lab" }
}

resource "aws_route_table_association" "private" {
  subnet_id      = aws_subnet.private.id
  route_table_id = aws_route_table.private.id
}

# security groups

resource "aws_security_group" "vm1" {
  name        = "vm1-jumpbox-sg"
  description = "RDP from my IP only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "RDP from my laptop"
    from_port   = 3389
    to_port     = 3389
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "vm1-jumpbox-sg", Project = "jumpbox-lab" }
}

# SSH is allowed only from VM1's security group, not from an IP
resource "aws_security_group" "vm2" {
  name        = "vm2-private-sg"
  description = "SSH from VM1 security group only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "SSH from VM1"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.vm1.id]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "vm2-private-sg", Project = "jumpbox-lab" }
}

# instances

resource "aws_instance" "vm1" {
  ami                         = data.aws_ami.windows.id
  instance_type               = var.vm1_instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.vm1.id]
  key_name                    = var.vm1_key_name
  associate_public_ip_address = true

  tags = { Name = "vm1-windows-jumpbox", Project = "jumpbox-lab" }
}

resource "aws_instance" "vm2" {
  ami                         = data.aws_ami.linux.id
  instance_type               = var.vm2_instance_type
  subnet_id                   = aws_subnet.private.id
  vpc_security_group_ids      = [aws_security_group.vm2.id]
  key_name                    = var.vm2_key_name
  associate_public_ip_address = false
  private_ip                  = "10.0.2.10"

  tags = { Name = "vm2-linux-private", Project = "jumpbox-lab" }
}

output "vm1_public_ip" {
  value = aws_instance.vm1.public_ip
}

output "vm2_private_ip" {
  value = aws_instance.vm2.private_ip
}