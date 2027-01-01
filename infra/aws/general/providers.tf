provider "aws" {
  region              = "us-east-1"
  allowed_account_ids = [local.general_account_id]
}
