# Regional web ACL: AWS IP reputation list for all traffic; the Common rule set
# only for the app hosts (GitLab and Jenkins are left out)
resource "aws_wafv2_web_acl" "this" {
  name        = var.name
  description = "WAF for 2 albs"
  scope       = "REGIONAL"

  default_action { # allow unless a rule blocks
    allow {}
  }

  # Blocks known bad IPs (AWS-managed list)
  rule {
    name     = "ip-reputation"
    priority = 10
    override_action { # none = keep the rule group's own block actions
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesAmazonIpReputationList"
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      sampled_requests_enabled   = true
      metric_name                = "ip-reputation"
    }
  }

  # Common web exploits (OWASP-style), scoped down to the app hosts
  rule {
    name     = "common"
    priority = 20
    override_action {
      none {}
    }
    statement {
      managed_rule_group_statement {
        vendor_name = "AWS"
        name        = "AWSManagedRulesCommonRuleSet"

        scope_down_statement { # only requests whose Host is one of app_hosts
          or_statement {
            dynamic "statement" {
              for_each = var.app_hosts # ["weather.tomerbahar.click", "stage.tomerbahar.click"]
              content {
                byte_match_statement {
                  search_string         = statement.value
                  positional_constraint = "EXACTLY"
                  field_to_match {
                    single_header {
                      name = "host"
                    }
                  }
                  text_transformation {
                    priority = 0
                    type     = "LOWERCASE"
                  }
                }
              }
            }
          }
        }
      }
    }
    visibility_config {
      cloudwatch_metrics_enabled = true
      sampled_requests_enabled   = true
      metric_name                = "common"
    }
  }

  visibility_config { # metrics for the ACL as a whole
    cloudwatch_metrics_enabled = true
    sampled_requests_enabled   = true
    metric_name                = var.name
  }
}

# ALBs Terraform owns (the infra ALB); the app ALB gets the ACL from its Gateway
resource "aws_wafv2_web_acl_association" "infra" {
  resource_arn = var.alb_arn
  web_acl_arn  = aws_wafv2_web_acl.this.arn
}
