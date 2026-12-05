resource "tls_private_key" "rsa_key_gen" {
  algorithm = "RSA"
  rsa_bits  = 4096
}

resource "aws_key_pair" "key_pair" {
  key_name   = "EC2-Key"
  public_key = tls_private_key.rsa_key_gen.public_key_openssh
}

resource "local_file" "pvt_key" {
  content         = tls_private_key.rsa_key_gen.private_key_pem
  filename        = "${path.module}/aws_pvt_key.pem"
  file_permission = "0400"
}

# Trust policy
resource "aws_iam_role" "profile_role" {
  name = "profile_role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid       = "StsAssumeRole"
      Action    = "sts:AssumeRole"
      Effect    = "Allow"
      Principal = { 
        Service = "ec2.amazonaws.com"
      }
    }]
  })
}

# Permissions policy
resource "aws_iam_role_policy" "profile_role_policy" {
  name = "profile_role_policy"
  role = aws_iam_role.profile_role.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "IamPassRole"
        Effect   = "Allow"
        Action   = "iam:PassRole"
        Resource = aws_iam_role.profile_role.arn
        Condition = {
          StringEquals = { 
            "iam:PassedToService" = "ec2.amazonaws.com" 
          }
        }
      },
      {
        Sid    = "ListEc2AndListInstanceProfiles"
        Effect = "Allow"
        Action = [
          "iam:ListInstanceProfiles",
          "ec2:Describe*",
          "ec2:Search*",
          "ec2:Get*"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_security_group" "sg_ssh" {
  name        = "allow-ssh"
  description = "Allow SSH access to the EC2 instance"
}

resource "aws_vpc_security_group_ingress_rule" "ssh_ingress" {
  security_group_id = aws_security_group.sg_ssh.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
}

resource "aws_vpc_security_group_egress_rule" "all_egress" {
  security_group_id = aws_security_group.sg_ssh.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

resource "aws_iam_instance_profile" "assume_profile" {
  name = "ec2_instance_profile"
  role = aws_iam_role.profile_role.name
}

data "aws_ssm_parameter" "ec2_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_instance" "ec2_instances" {
  ami                         = data.aws_ssm_parameter.ec2_ami.value
  instance_type               = "t3.micro"
  key_name                    = aws_key_pair.key_pair.key_name
  iam_instance_profile        = aws_iam_instance_profile.assume_profile.name
  vpc_security_group_ids      = [aws_security_group.sg_ssh.id] 
  associate_public_ip_address = true                           

  tags = {
    Name        = "HelloWorld"
    Description = "EC2 instance that can be logged in via the generated key pair"
  }
}

output "ssh_command" {
  value = "ssh -i ${local_file.pvt_key.filename} ec2-user@${aws_instance.ec2_instances.public_ip}"
}