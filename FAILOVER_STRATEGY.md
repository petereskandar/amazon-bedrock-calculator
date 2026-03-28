# Multi-Cloud Failover Strategy: Azure Front Door → AWS CloudFront

## 🎯 Architecture Overview

```
┌─────────────────────────────────────────────────────────────────┐
│                    DNS Layer (Route 53 / Azure DNS)             │
│                   app.example.com (Health-based routing)        │
└────────────────────┬────────────────────────┬───────────────────┘
                     │                        │
            ┌────────▼────────┐      ┌───────▼──────────┐
            │  Azure Front Door│      │  AWS CloudFront  │
            │   (PRIMARY) ✅   │      │  (SECONDARY) 💤  │
            │                  │      │                  │
            │  - WAF Enabled   │      │  - WAF Enabled   │
            │  - Custom Rules  │      │  - Synced Rules  │
            └────────┬─────────┘      └────────┬─────────┘
                     │                         │
                     └─────────┬───────────────┘
                               │
                    ┌──────────▼──────────┐
                    │  Azure App Gateway  │
                    │    (Origin/Backend) │
                    │                     │
                    │  - Public Endpoint  │
                    │  - Or VPN/ExpressR. │
                    └─────────────────────┘
```

---

## 🔧 Solution Components

### **1. DNS Failover Configuration**

Use **AWS Route 53** (or Azure Traffic Manager) with health checks for automatic failover.

#### **Route 53 Configuration:**
```json
{
  "Name": "app.example.com",
  "Type": "A",
  "SetIdentifier": "Primary-AzureFrontDoor",
  "Failover": "PRIMARY",
  "HealthCheckId": "health-afd-check",
  "AliasTarget": {
    "DNSName": "myapp-afd.azurefd.net",
    "HostedZoneId": "Z2FDTNDATAQYW2"
  }
}

{
  "Name": "app.example.com",
  "Type": "A",
  "SetIdentifier": "Secondary-CloudFront",
  "Failover": "SECONDARY",
  "AliasTarget": {
    "DNSName": "d1234567890.cloudfront.net",
    "HostedZoneId": "Z2FDTNDATAQYW2"
  }
}
```

#### **Health Check Configuration:**
```json
{
  "Type": "HTTPS",
  "ResourcePath": "/health",
  "FullyQualifiedDomainName": "myapp-afd.azurefd.net",
  "Port": 443,
  "RequestInterval": 30,
  "FailureThreshold": 3,
  "MeasureLatency": true,
  "EnableSNI": true
}
```

---

### **2. CloudFront Configuration for Azure App Gateway Origin**

CloudFront needs to reach your Azure Application Gateway. You have **3 options**:

#### **Option A: Public Endpoint (Simplest)** ✅ RECOMMENDED
```yaml
CloudFront Origin:
  DomainName: myappgw.eastus.cloudapp.azure.com
  OriginProtocol: HTTPS
  OriginSSLProtocols: [TLSv1.2]
  OriginPath: ""
  
Security:
  # Restrict App Gateway to accept only CloudFront traffic
  - Use CloudFront IP ranges in App Gateway NSG
  - Validate X-Forwarded-For header
  - Use shared secret in custom header
```

**App Gateway NSG Rules:**
```bash
# Allow CloudFront IP ranges
az network nsg rule create \
  --resource-group myRG \
  --nsg-name appgw-nsg \
  --name Allow-CloudFront \
  --priority 100 \
  --source-address-prefixes $(curl https://ip-ranges.amazonaws.com/ip-ranges.json | jq -r '.prefixes[] | select(.service=="CLOUDFRONT") | .ip_prefix') \
  --destination-port-ranges 443 \
  --protocol Tcp \
  --access Allow
```

#### **Option B: Azure Private Link + AWS PrivateLink** (Most Secure)
```
CloudFront → AWS PrivateLink → VPN/ExpressRoute → Azure Private Link → App Gateway
```

**Pros:** Fully private, no internet exposure  
**Cons:** Complex setup, higher cost, latency overhead

#### **Option C: Site-to-Site VPN** (Hybrid)
```
CloudFront → AWS VPC → VPN Tunnel → Azure VNet → App Gateway (Private IP)
```

**Pros:** Secure, lower cost than PrivateLink  
**Cons:** VPN throughput limits, maintenance overhead

---

### **3. WAF Rules Synchronization**

#### **Architecture:**
```
┌──────────────────────────────────────────────────────────────┐
│               WAF Rules Sync Pipeline (Automated)            │
└──────────────────────────────────────────────────────────────┘

Azure Front Door WAF                    AWS WAF (CloudFront)
┌─────────────────┐                    ┌──────────────────┐
│ Custom Rules    │───────┐            │ Managed Rules    │
│ Managed Rules   │       │            │ IP Sets          │
│ Rate Limits     │       │            │ Regex Sets       │
│ Geo Blocking    │       │            │ Custom Rules     │
└─────────────────┘       │            └──────────────────┘
                          │
                   ┌──────▼──────┐
                   │  Sync Lambda │
                   │  (Scheduler) │
                   │              │
                   │ • Terraform  │
                   │ • Python SDK │
                   │ • Event-based│
                   └──────────────┘
```

#### **Implementation Options:**

##### **Option 1: Terraform-based Sync** ✅ RECOMMENDED
```hcl
# terraform/waf_rules_sync.tf

# Azure Front Door WAF Policy (Source of Truth)
data "azurerm_frontdoor_firewall_policy" "source" {
  name                = "afd-waf-policy"
  resource_group_name = "myRG"
}

# AWS WAFv2 Web ACL (CloudFront)
resource "aws_wafv2_web_acl" "cloudfront" {
  name  = "cloudfront-waf-synced"
  scope = "CLOUDFRONT"

  default_action {
    allow {}
  }

  # Sync custom rules from Azure
  dynamic "rule" {
    for_each = local.azure_waf_rules
    content {
      name     = rule.value.name
      priority = rule.value.priority

      statement {
        # Convert Azure rule to AWS syntax
        dynamic "byte_match_statement" {
          for_each = rule.value.match_conditions
          content {
            field_to_match {
              uri_path {}
            }
            positional_constraint = "CONTAINS"
            search_string        = byte_match_statement.value
            text_transformation {
              priority = 0
              type     = "LOWERCASE"
            }
          }
        }
      }

      action {
        block {}
      }

      visibility_config {
        cloudwatch_metrics_enabled = true
        metric_name               = rule.value.name
        sampled_requests_enabled  = true
      }
    }
  }

  # Managed rule groups
  rule {
    name     = "AWS-AWSManagedRulesCommonRuleSet"
    priority = 1

    override_action {
      none {}
    }

    statement {
      managed_rule_group_statement {
        name        = "AWSManagedRulesCommonRuleSet"
        vendor_name = "AWS"
      }
    }

    visibility_config {
      cloudwatch_metrics_enabled = true
      metric_name               = "AWSManagedRulesCommonRuleSet"
      sampled_requests_enabled  = true
    }
  }

  visibility_config {
    cloudwatch_metrics_enabled = true
    metric_name               = "cloudfront-waf-synced"
    sampled_requests_enabled  = true
  }
}

# Associate WAF with CloudFront
resource "aws_cloudfront_distribution" "main" {
  # ... other config ...

  web_acl_id = aws_wafv2_web_acl.cloudfront.arn
}

# Local values for Azure WAF rules mapping
locals {
  azure_waf_rules = jsondecode(data.external.azure_waf_export.result["rules"])
}

# Export Azure WAF rules to JSON
data "external" "azure_waf_export" {
  program = ["python3", "${path.module}/scripts/export_azure_waf.py"]
}
```

##### **Option 2: Lambda-based Sync (Event-Driven)**
```python
# lambda/waf_sync/handler.py
import boto3
import json
from azure.identity import DefaultAzureCredential
from azure.mgmt.frontdoor import FrontDoorManagementClient

def lambda_handler(event, context):
    """
    Triggered by:
    - EventBridge schedule (every 15 minutes)
    - SNS notification from Azure (via webhook)
    """
    
    # 1. Fetch Azure Front Door WAF rules
    azure_rules = fetch_azure_waf_rules()
    
    # 2. Convert Azure rules to AWS format
    aws_rules = convert_rules(azure_rules)
    
    # 3. Update AWS WAF
    update_aws_waf(aws_rules)
    
    # 4. Verify sync
    verify_sync(azure_rules, aws_rules)
    
    return {
        'statusCode': 200,
        'body': json.dumps('WAF rules synced successfully')
    }

def fetch_azure_waf_rules():
    """Fetch rules from Azure Front Door WAF"""
    credential = DefaultAzureCredential()
    client = FrontDoorManagementClient(credential, SUBSCRIPTION_ID)
    
    policy = client.policies.get(
        resource_group_name=RESOURCE_GROUP,
        policy_name=AFD_WAF_POLICY_NAME
    )
    
    return {
        'custom_rules': [
            {
                'name': rule.name,
                'priority': rule.priority,
                'rule_type': rule.rule_type,
                'match_conditions': [
                    {
                        'match_variable': mc.match_variable,
                        'operator': mc.operator,
                        'match_value': mc.match_value
                    }
                    for mc in rule.match_conditions
                ],
                'action': rule.action
            }
            for rule in policy.custom_rules.rules
        ],
        'managed_rules': [
            {
                'type': mr.rule_set_type,
                'version': mr.rule_set_version,
                'exclusions': mr.exclusions
            }
            for mr in policy.managed_rules.managed_rule_sets
        ]
    }

def convert_rules(azure_rules):
    """Convert Azure WAF rules to AWS WAF format"""
    aws_rules = []
    
    for rule in azure_rules['custom_rules']:
        aws_rule = {
            'Name': rule['name'],
            'Priority': rule['priority'],
            'Statement': convert_match_conditions(rule['match_conditions']),
            'Action': convert_action(rule['action']),
            'VisibilityConfig': {
                'SampledRequestsEnabled': True,
                'CloudWatchMetricsEnabled': True,
                'MetricName': rule['name']
            }
        }
        aws_rules.append(aws_rule)
    
    return aws_rules

def convert_match_conditions(conditions):
    """Convert Azure match conditions to AWS syntax"""
    # Mapping table
    FIELD_MAPPING = {
        'RequestUri': 'UriPath',
        'RequestHeader': 'SingleHeader',
        'QueryString': 'QueryString',
        'RemoteAddr': 'SingleHeader',  # X-Forwarded-For
        'RequestMethod': 'Method',
        'RequestBody': 'Body'
    }
    
    OPERATOR_MAPPING = {
        'Equal': 'EXACTLY',
        'Contains': 'CONTAINS',
        'BeginsWith': 'STARTS_WITH',
        'EndsWith': 'ENDS_WITH',
        'RegEx': 'REGEX'
    }
    
    statements = []
    for condition in conditions:
        field = FIELD_MAPPING.get(condition['match_variable'])
        operator = OPERATOR_MAPPING.get(condition['operator'])
        
        if field and operator:
            statements.append({
                'ByteMatchStatement': {
                    'FieldToMatch': {field: {}},
                    'PositionalConstraint': operator,
                    'SearchString': condition['match_value'],
                    'TextTransformations': [
                        {'Priority': 0, 'Type': 'LOWERCASE'}
                    ]
                }
            })
    
    # Combine with AND logic if multiple conditions
    if len(statements) > 1:
        return {'AndStatement': {'Statements': statements}}
    return statements[0] if statements else {}

def update_aws_waf(rules):
    """Update AWS WAF with converted rules"""
    wafv2 = boto3.client('wafv2', region_name='us-east-1')
    
    # Get current WAF ACL
    response = wafv2.get_web_acl(
        Name=WAF_ACL_NAME,
        Scope='CLOUDFRONT',
        Id=WAF_ACL_ID
    )
    
    lock_token = response['LockToken']
    
    # Update rules
    wafv2.update_web_acl(
        Name=WAF_ACL_NAME,
        Scope='CLOUDFRONT',
        Id=WAF_ACL_ID,
        DefaultAction={'Allow': {}},
        Rules=rules,
        LockToken=lock_token,
        VisibilityConfig={
            'SampledRequestsEnabled': True,
            'CloudWatchMetricsEnabled': True,
            'MetricName': WAF_ACL_NAME
        }
    )

def verify_sync(azure_rules, aws_rules):
    """Verify sync was successful"""
    # Compare rule counts
    if len(azure_rules['custom_rules']) != len(aws_rules):
        raise Exception('Rule count mismatch!')
    
    # Send CloudWatch metric
    cloudwatch = boto3.client('cloudwatch')
    cloudwatch.put_metric_data(
        Namespace='WAF/Sync',
        MetricData=[
            {
                'MetricName': 'SyncSuccess',
                'Value': 1,
                'Unit': 'Count'
            }
        ]
    )
```

##### **Option 3: GitHub Actions CI/CD Pipeline**
```yaml
# .github/workflows/waf-sync.yml
name: WAF Rules Sync

on:
  schedule:
    - cron: '*/15 * * * *'  # Every 15 minutes
  workflow_dispatch:  # Manual trigger

jobs:
  sync-waf-rules:
    runs-on: ubuntu-latest
    
    steps:
      - name: Checkout code
        uses: actions/checkout@v3
      
      - name: Setup Python
        uses: actions/setup-python@v4
        with:
          python-version: '3.11'
      
      - name: Install dependencies
        run: |
          pip install azure-mgmt-frontdoor boto3 azure-identity
      
      - name: Export Azure WAF Rules
        env:
          AZURE_SUBSCRIPTION_ID: ${{ secrets.AZURE_SUBSCRIPTION_ID }}
          AZURE_TENANT_ID: ${{ secrets.AZURE_TENANT_ID }}
          AZURE_CLIENT_ID: ${{ secrets.AZURE_CLIENT_ID }}
          AZURE_CLIENT_SECRET: ${{ secrets.AZURE_CLIENT_SECRET }}
        run: |
          python scripts/export_azure_waf.py > azure_waf_rules.json
      
      - name: Convert to AWS format
        run: |
          python scripts/convert_waf_rules.py azure_waf_rules.json aws_waf_rules.json
      
      - name: Update AWS WAF
        env:
          AWS_ACCESS_KEY_ID: ${{ secrets.AWS_ACCESS_KEY_ID }}
          AWS_SECRET_ACCESS_KEY: ${{ secrets.AWS_SECRET_ACCESS_KEY }}
          AWS_REGION: us-east-1
        run: |
          python scripts/update_aws_waf.py aws_waf_rules.json
      
      - name: Verify Sync
        run: |
          python scripts/verify_waf_sync.py
      
      - name: Notify on Failure
        if: failure()
        uses: 8398a7/action-slack@v3
        with:
          status: ${{ job.status }}
          text: 'WAF sync failed!'
          webhook_url: ${{ secrets.SLACK_WEBHOOK }}
```

---

### **4. Automated Failover Detection & Response**

#### **EventBridge Rule for Health Check Failures**
```json
{
  "source": ["aws.route53"],
  "detail-type": ["Route 53 Health Check Status Change"],
  "detail": {
    "status": ["FAILURE"],
    "healthCheckId": ["health-afd-check"]
  }
}
```

#### **Lambda Function for Failover Actions**
```python
# lambda/failover_handler.py

def lambda_handler(event, context):
    """
    Triggered when Azure Front Door health check fails
    """
    
    # 1. Verify CloudFront is healthy
    if not check_cloudfront_health():
        alert('CRITICAL: CloudFront also unhealthy!')
        return
    
    # 2. DNS failover happens automatically via Route 53
    # But we trigger additional actions:
    
    # 3. Scale up CloudFront (if using Lambda@Edge)
    scale_cloudfront_resources()
    
    # 4. Warm up CloudFront cache
    warm_cloudfront_cache()
    
    # 5. Update monitoring dashboards
    update_grafana_dashboard(active_cdn='cloudfront')
    
    # 6. Send notifications
    send_notifications({
        'event': 'FAILOVER',
        'from': 'Azure Front Door',
        'to': 'AWS CloudFront',
        'timestamp': datetime.now().isoformat(),
        'health_check': event['detail']
    })
    
    # 7. Trigger WAF rule sync (immediate)
    invoke_waf_sync_lambda()
    
    return {'status': 'failover_complete'}

def warm_cloudfront_cache():
    """Warm CloudFront cache for critical paths"""
    critical_paths = [
        '/',
        '/api/health',
        '/static/css/main.css',
        '/static/js/bundle.js'
    ]
    
    cloudfront_url = 'd1234567890.cloudfront.net'
    
    for path in critical_paths:
        requests.get(f'https://{cloudfront_url}{path}')
```

---

### **5. Monitoring & Alerting**

#### **CloudWatch Dashboard**
```json
{
  "widgets": [
    {
      "type": "metric",
      "properties": {
        "title": "Active CDN",
        "metrics": [
          ["AWS/Route53", "HealthCheckStatus", {"stat": "Average"}],
          ["Custom/CDN", "ActiveCDN", {"stat": "Average"}]
        ]
      }
    },
    {
      "type": "metric",
      "properties": {
        "title": "WAF Sync Status",
        "metrics": [
          ["WAF/Sync", "SyncSuccess", {"stat": "Sum"}],
          ["WAF/Sync", "RuleCount", {"stat": "Average"}]
        ]
      }
    },
    {
      "type": "metric",
      "properties": {
        "title": "CloudFront Requests",
        "metrics": [
          ["AWS/CloudFront", "Requests", {"stat": "Sum"}],
          [".", "BytesDownloaded", {"stat": "Sum"}]
        ]
      }
    }
  ]
}
```

---

## 📋 Implementation Checklist

### **Phase 1: Foundation (Week 1)**
- [ ] Set up CloudFront distribution pointing to Azure App Gateway
- [ ] Configure App Gateway NSG to allow CloudFront IP ranges
- [ ] Test connectivity: CloudFront → App Gateway
- [ ] Set up Route 53 with failover routing
- [ ] Configure health checks for Azure Front Door

### **Phase 2: WAF Sync (Week 2)**
- [ ] Export Azure WAF rules to JSON
- [ ] Create rule conversion script (Azure → AWS)
- [ ] Deploy Lambda function for WAF sync
- [ ] Set up EventBridge schedule (every 15 min)
- [ ] Test WAF rule sync manually
- [ ] Verify AWS WAF blocks same threats as Azure

### **Phase 3: Automation (Week 3)**
- [ ] Deploy failover detection Lambda
- [ ] Configure EventBridge rules for health check failures
- [ ] Implement cache warming script
- [ ] Set up SNS notifications (Slack, Email, PagerDuty)
- [ ] Create CloudWatch dashboard

### **Phase 4: Testing (Week 4)**
- [ ] Perform manual failover test (disable Azure Front Door)
- [ ] Verify DNS switches to CloudFront
- [ ] Verify WAF rules are active on CloudFront
- [ ] Test application functionality through CloudFront
- [ ] Measure failover time (target: < 2 minutes)
- [ ] Document runbook for manual failover

### **Phase 5: Production Readiness**
- [ ] Set up automated failover testing (monthly)
- [ ] Configure alerting thresholds
- [ ] Create disaster recovery runbook
- [ ] Train team on failover procedures
- [ ] Schedule quarterly DR drills

---

## 🎯 Key Success Metrics

| Metric | Target | Current |
|--------|--------|---------|
| **Failover Time (DNS TTL)** | < 60 seconds | - |
| **Failover Time (Full)** | < 2 minutes | - |
| **WAF Sync Lag** | < 15 minutes | - |
| **Health Check Frequency** | 30 seconds | - |
| **False Positive Rate** | < 0.1% | - |
| **Availability (Combined)** | 99.99% | - |

---

## 💰 Cost Estimate (Monthly)

| Component | Cost |
|-----------|------|
| CloudFront (standby, minimal traffic) | ~$5-20 |
| Route 53 (health checks) | ~$1/check × 1 = $1 |
| Lambda (WAF sync) | ~$1 (2880 invocations/month) |
| CloudWatch (logs + metrics) | ~$10 |
| EventBridge | ~$1 |
| **Total (Standby)** | **~$20-35/month** |
| **During Failover** | Variable (CloudFront data transfer) |

---

## ⚠️ Considerations & Risks

### **Risks:**
1. **WAF Rule Parity**: Not all Azure WAF features have AWS equivalents
2. **Latency**: CloudFront → Azure App Gateway adds latency vs Front Door → App Gateway
3. **Geo-Restrictions**: Different PoP locations may affect performance
4. **Cost**: Data transfer from Azure to AWS (egress charges)
5. **Certificate Management**: Need wildcard cert or multi-domain cert

### **Mitigations:**
1. **Regular Testing**: Monthly automated failover tests
2. **Rule Validation**: Compare WAF logs from both CDNs
3. **Performance Monitoring**: Track latency during standby tests
4. **Cost Optimization**: Use CloudFront regional caching
5. **Cert Automation**: Use AWS Certificate Manager + Azure Key Vault sync

---

## 🚀 Quick Start Commands

### **1. Deploy CloudFront + WAF**
```bash
cd terraform/
terraform init
terraform plan -out=tfplan
terraform apply tfplan
```

### **2. Test Failover Manually**
```bash
# Disable Azure Front Door health endpoint
az network frontdoor update \
  --name myapp-afd \
  --resource-group myRG \
  --backend-pools-settings '{"enforceCertificateNameCheck":"Disabled","sendRecvTimeoutSeconds":30}'

# Watch Route 53 health check
aws route53 get-health-check-status --health-check-id health-afd-check

# Verify CloudFront receives traffic
aws cloudwatch get-metric-statistics \
  --namespace AWS/CloudFront \
  --metric-name Requests \
  --start-time $(date -u -d '5 minutes ago' +%Y-%m-%dT%H:%M:%S) \
  --end-time $(date -u +%Y-%m-%dT%H:%M:%S) \
  --period 60 \
  --statistics Sum
```

### **3. Sync WAF Rules Manually**
```bash
# Export Azure WAF
python scripts/export_azure_waf.py > azure_waf.json

# Convert to AWS format
python scripts/convert_waf_rules.py azure_waf.json aws_waf.json

# Apply to AWS
python scripts/update_aws_waf.py aws_waf.json
```

---

## 📚 Additional Resources

- [AWS CloudFront Origins Best Practices](https://docs.aws.amazon.com/cloudfront/latest/dev/origin-best-practices.html)
- [Azure Front Door Backend Health](https://docs.microsoft.com/azure/frontdoor/health-probes)
- [AWS WAFv2 Rule Syntax](https://docs.aws.amazon.com/waf/latest/developerguide/waf-rule-statement-type.html)
- [Route 53 Failover Routing](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/routing-policy-failover.html)

---

## 💡 My Recommendations

1. **Start with Option A (Public Endpoint)** - Simplest, fastest to implement
2. **Use Terraform for WAF sync** - Infrastructure as Code, auditable
3. **Schedule failover tests monthly** - Ensure system works when needed
4. **Monitor both CDNs always** - Even in standby mode
5. **Consider Active-Active** - Route 53 weighted routing (80/20) for real-world testing

Would you like me to generate the Terraform code or Python scripts for any specific component? 🚀
