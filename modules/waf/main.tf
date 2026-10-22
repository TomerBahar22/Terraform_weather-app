resource "aws_wafv2_web_acl" "this" {
  name        = var.name
  description = "WAF for 2 albs"
  scope       = "REGIONAL" 

  default_action {
    allow {}
  }

    #block for AWSManagedRulesAmazonIpReputationList which are is a list of known bad IP addresses .
    rule {
    name     = "ip-reputation"
    priority = 10
    override_action {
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

  # block for AWSManagedRulesCommonRuleSet which is a set of common rules that protect against common web exploits.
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

        scope_down_statement {
          or_statement {
            dynamic "statement" {
              for_each = var.app_hosts   # ["weather.tomerbahar.click", "stage.tomerbahar.click"]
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

  visibility_config {
    cloudwatch_metrics_enabled = true
    sampled_requests_enabled   = true
    metric_name                = var.name
  }

}

# ALBs Terraform owns (today: the infra ALB)
resource "aws_wafv2_web_acl_association" "infra" {
  resource_arn = var.alb_arn
  web_acl_arn  = aws_wafv2_web_acl.this.arn
}




