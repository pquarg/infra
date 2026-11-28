terraform {
  backend "s3" {
    key          = "prod/terraform.tfstate"
    region       = "eu-north-1"
    profile      = "aws-project-prod"
    encrypt      = true
    use_lockfile = true
  }
}
