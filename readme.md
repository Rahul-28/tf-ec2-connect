# Terraform EC2 Connect

This project uses Terraform to provision an SSH-accessible Amazon Linux EC2 instance in AWS. It creates the required key pair, security group, IAM instance profile, and EC2 instance, and also includes a separate configuration for bootstrapping an S3 Terraform state bucket.

## What gets created

The root configuration provisions the following resources in `ap-southeast-2`:

- A 4096-bit RSA private key
- An AWS EC2 key pair named `EC2-Key`
- A PEM private key file at `aws_pvt_key.pem`
- An IAM role and instance profile for the EC2 instance
- A security group that allows inbound SSH on port 22
- A public `t3.micro` EC2 instance running the latest Amazon Linux 2023 AMI
- A Terraform output containing the SSH command

The EC2 instance is tagged with:

- `Name`: `HelloWorld`
- `Description`: `EC2 instance that can be logged in via the generated key pair`

The bootstrap configuration creates an S3 bucket for remote Terraform state, with bucket versioning and public access blocked.

## Repository layout

```text
.
├── main.tf                    # EC2, key pair, security group, and IAM resources
├── terraform.tf               # AWS provider and S3 backend configuration
├── bootstrap-backend/
│   ├── main.tf                # S3 backend bucket
│   └── provider.tf            # Bootstrap AWS provider
└── .github/workflows/
    └── terraform.yml           # Terraform format and validation CI
```

## Prerequisites

- Terraform CLI
- An AWS account
- AWS credentials available through a supported method, such as:
  - `AWS_ACCESS_KEY_ID` and `AWS_SECRET_ACCESS_KEY`
  - An AWS CLI profile
  - IAM role credentials when running in AWS
- The ability to create EC2, IAM, SSM, and S3 resources
- SSH client software

Before applying changes, configure and verify your AWS identity:

```bash
aws configure
aws sts get-caller-identity
```

## Configure the remote backend

The bootstrap configuration creates an S3 bucket named `terraform-state-storage-rxhul` in `ap-southeast-2`. Terraform state is stored under `prod/network/terraform.tfstate`, and S3 native state locking is enabled.

There is currently a name mismatch between the backend and bootstrap configurations:

- `bootstrap-backend/main.tf` creates `terraform-state-storage-rxhul`
- `terraform.tf` specifies `terraform_state_storage`

S3 bucket names cannot contain underscores. Update the `bucket` value in `terraform.tf` to match the bootstrapped bucket name before initializing:

```hcl
backend "s3" {
  bucket       = "terraform-state-storage-rxhul"
  key          = "prod/network/terraform.tfstate"
  encrypt      = true
  region       = "ap-southeast-2"
  use_lockfile = true
}
```

## Deployment

### 1. Create the S3 state bucket

```bash
cd bootstrap-backend
terraform init
terraform plan
terraform apply
```

Confirm that the bucket was created:

```bash
aws s3api head-bucket --bucket terraform-state-storage-rxhul
```

### 2. Initialize the root configuration

Return to the project root and initialize Terraform:

```bash
cd ..
terraform init
```

### 3. Review and apply the infrastructure

```bash
terraform fmt -recursive
terraform validate
terraform plan
terraform apply
```

The apply command creates the EC2 key pair and private key locally. Terraform prints the SSH command as an output:

```bash
terraform output -raw ssh_command
```

You can also connect directly:

```bash
ssh -i ./aws_pvt_key.pem ec2-user@<public-ip>
```

## Security notes

- The security group allows SSH from `0.0.0.0/0`. Restrict `aws_vpc_security_group_ingress_rule` to your public IP or corporate CIDR before production use.
- `aws_pvt_key.pem` is generated locally with permission `0400`. Do not commit it or share it.
- The IAM instance profile allows EC2 describe/search/get operations and IAM pass-role access. Review these permissions before using the instance in another environment.
- An AWS EC2 key pair is regional. Use the `ap-southeast-2` provider setting consistently.
- Public EC2 access should be used only for development or test environments unless additional network controls are in place.

## CI

The GitHub Actions workflow runs on pushes and pull requests. It initializes Terraform without a backend and checks:

- Terraform formatting
- Terraform configuration validity

AWS credentials and deployment steps are intentionally not configured in the workflow.

## Destroy resources

To remove the EC2 infrastructure:

```bash
terraform destroy
```

The bootstrap S3 bucket is managed separately. Destroy it only after confirming that all required Terraform state has been removed or backed up:

```bash
cd bootstrap-backend
terraform destroy
```
