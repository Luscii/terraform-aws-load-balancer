# The real provider without credentials: it renders the policy document itself,
# where a mocked one would return random text.
provider "aws" {
  region                      = "eu-central-1"
  access_key                  = "test"
  secret_key                  = "test"
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

override_data {
  target = data.aws_caller_identity.current
  values = { account_id = "111111111111" }
}

variables {
  name                = "orders"
  security_groups_ids = ["sg-0123456789abcdef0"]
  subnet_ids          = ["subnet-0123456789abcdef0", "subnet-0123456789abcdef1"]
}

run "policy_names_the_bucket_by_arn" {
  command = plan

  variables {
    enable_access_logs        = true
    create_access_logs_bucket = false
    access_logs_bucket_name   = "my-log-bucket"
    access_logs_prefix        = "orders"
  }

  assert {
    condition     = jsondecode(output.access_logs_bucket_policy).Statement[0].Resource == "arn:aws:s3:::my-log-bucket/orders/AWSLogs/111111111111/*"
    error_message = "The bucket policy must name the log location by its ARN."
  }
}

run "own_bucket_uses_the_supported_encryption" {
  command = plan

  variables {
    enable_access_logs        = true
    access_logs_bucket_config = { name = "logs" }
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.access_logs[0].rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "Load balancer logs only support AES256 (SSE-S3)."
  }
}

run "refuses_a_kms_key" {
  command = plan

  variables {
    enable_access_logs        = true
    access_logs_bucket_config = { name = "logs", kms_master_key_id = "alias/logs" }
  }

  expect_failures = [var.access_logs_bucket_config]
}

run "refuses_kms_encryption" {
  command = plan

  variables {
    enable_access_logs        = true
    access_logs_bucket_config = { name = "logs", sse_algorithm = "aws:kms" }
  }

  expect_failures = [var.access_logs_bucket_config]
}

run "no_access_logs" {
  command = plan

  assert {
    condition     = length(aws_s3_bucket.access_logs) == 0 && length(aws_lb.this.access_logs) == 0
    error_message = "Without access logs there must be no bucket and no log settings."
  }
}
