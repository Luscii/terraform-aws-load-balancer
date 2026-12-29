---
name: luscii-load-balancer
description: Makes an AWS Application Load Balancer with a redirect from HTTP to HTTPS and optional access logs in S3. Use it when a service at Luscii needs its own load balancer, when turning on access logs for one, when a load balancer made by this module doesn't answer on HTTPS or can't write its logs, or when reviewing such a configuration. It makes no HTTPS listener, certificate, target group, security group or DNS record. Not for Network Load Balancers.
license: MIT
---

# Using the load balancer module

The module makes the load balancer, a listener on port 80 that redirects to HTTPS, and
optionally a bucket for the access logs. **You make the HTTPS listener yourself.** Without
it, visitors are redirected to a port where nothing listens.

## Example

```hcl
module "load_balancer" {
  source  = "registry.connectstudios.com/luscii/load-balancer/aws"
  version = "~> 0.2.0"

  name    = "orders"
  context = module.label.context

  subnet_ids          = var.public_subnet_ids
  security_groups_ids = [aws_security_group.load_balancer.id]

  enable_deletion_protection = true
  enable_access_logs         = true
}

resource "aws_lb_listener" "https" {
  load_balancer_arn = module.load_balancer.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = var.certificate_arn

  default_action {
    type             = "forward"
    target_group_arn = aws_lb_target_group.this.arn
  }
}
```

`module.label` is a CloudPosse label (`cloudposse/label/null`), which is what the module
expects. The security group must allow ports 80 and 443 in, and the service's port out.

It needs Terraform 1.3 and version 4.9 of the AWS provider, or later.

## Inputs

| Input | What it does |
|---|---|
| `name` (required) | Last part of the load balancer's name. |
| `subnet_ids` (required) | At least two, in different availability zones. |
| `security_groups_ids` (required) | Note the spelling: `groups_ids`. |
| `context`, `attributes` | For the name and tags. |
| `internal` | `false` by default, so the load balancer is **on the internet**. |
| `redirect_http_to_https` | `true` by default. |
| `idle_timeout` | 60 seconds by default. |
| `enable_deletion_protection` | `false` by default. |
| `enable_access_logs` | `false` by default. |
| `create_access_logs_bucket` | `true` by default, but only used with `enable_access_logs`. |
| `access_logs_bucket_name` | An existing bucket. Only used with `create_access_logs_bucket = false`. |
| `access_logs_prefix` | A folder in the bucket. |
| `access_logs_bucket_config` | The name of the module's own bucket: `{ name = "logs" }`. Leave the encryption fields out. |
| `use_legacy_access_log_principal` | Leave it `false`: AWS advises against the old form. |

Outputs: `arn` for listeners, `dns_name` and `zone_id` for a DNS record, `arn_suffix` for
CloudWatch metrics, `id`, and `access_logs_bucket_arn`, `access_logs_bucket_id` and
`access_logs_bucket_policy`.

## Mistakes to look for

1. **No HTTPS listener.** See above.
2. **An internal load balancer without `internal = true`.** Changing it later replaces
   the load balancer, and with it the DNS name.
3. **An existing bucket without a policy.** The module only sets a policy on a bucket
   that it makes. For your own bucket, use the output `access_logs_bucket_policy`, and
   apply it before the logs are turned on, or AWS refuses them.
4. **KMS for the access logs.** AWS only supports `AES256` (SSE-S3) for these logs. The
   module refuses anything else for its own bucket, but can't check an existing one.
5. **A name over 32 characters.** The module shortens it and adds a hash. The bucket's
   name gets the same limit. Changing the name of a load balancer replaces it.
6. **Access logs that pile up.** The module sets no expiry on its bucket. Add an
   `aws_s3_bucket_lifecycle_configuration` for `access_logs_bucket_id`.
7. **Version 0.1.0 with access logs.** They don't work there. Use 0.2.0 or later.
