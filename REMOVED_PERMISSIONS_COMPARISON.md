# IAM Permission Boundary - Removed Permissions Summary

## 📊 Quick Summary

**Total Services Removed**: ~34 specialized services  
**Key Changes**: WAF removed, CI/CD simplified (CloudFormation only), Amazon Prometheus ADDED BACK  
**Services Changed to Read-Only**: CloudTrail, Config, Security Hub, GuardDuty, Detective, Inspector  
**Overall Permission Reduction**: ~60%  
**New Controls Added**: 10 Deny statements for cost/compliance/security

---

## 📋 All Services Permissions Status

| Service | Permission | Status | Notes |
|---------|-----------|--------|-------|
| **access-analyzer** | `access-analyzer:*` | ✅ KEPT | Full access |
| **acm** | `acm:*` | ✅ KEPT | Full access |
| **apigateway** | `apigateway:*` | ✅ KEPT | Full access |
| **application-autoscaling** | `application-autoscaling:*` | ✅ KEPT | Full access |
| **applicationinsights** | `applicationinsights:*` | ✅ KEPT | Full access |
| **appmesh** | `appmesh:List*, Describe*` | ✅ KEPT | Read-only |
| **appsync** | `appsync:ListGraphqlApis` | ✅ KEPT | Read-only |
| **aps** | `aps:*` | ✅ KEPT | Amazon Prometheus - Full access |
| **athena** | `athena:*` | ✅ KEPT | Full access |
| **autoscaling** | `autoscaling:*` | ✅ KEPT | Full access |
| **backup** | `backup:*` | ✅ KEPT | Full access |
| **batch** | `batch:*` | ✅ KEPT | Full access |
| **bedrock** | `bedrock:*` | ✅ KEPT | Full access |
| **budgets** | `budgets:*` | ✅ KEPT | Full access |
| **cassandra** | `cassandra:*` | ✅ KEPT | Full access |
| **ce** | `ce:*` | ✅ KEPT | Cost Explorer |
| **chatbot** | `chatbot:*` | ❌ REMOVED | Slack/Teams notifications |
| **cloudformation** | `cloudformation:*` | ✅ KEPT | Full access |
| **clouddirectory** | `clouddirectory:*` | ❌ REMOVED | Directory service |
| **cloudfront** | `cloudfront:*` | ✅ KEPT | Full access |
| **cloudhsm** | `cloudhsm:*` | ❌ REMOVED | Hardware security modules |
| **cloudsearch** | `cloudsearch:*` | ❌ REMOVED | Legacy search |
| **cloudtrail** | `cloudtrail:Describe*, Get*, List*, LookupEvents` | ✅ KEPT | Read-only |
| **cloudwatch** | `cloudwatch:*` | ✅ KEPT | Full access |
| **codebuild** | `codebuild:*` | ❌ REMOVED | Build projects |
| **codecommit** | `codecommit:*` | ❌ REMOVED | Git repositories |
| **codedeploy** | `codedeploy:*` | ❌ REMOVED | Deployment automation |
| **codeguru-reviewer** | `codeguru-reviewer:*` | ❌ REMOVED | Code review |
| **codepipeline** | `codepipeline:*` | ❌ REMOVED | CI/CD pipelines |
| **codestar-notifications** | `codestar-notifications:*` | ❌ REMOVED | Build/deploy notifications |
| **cognito-identity** | `cognito-identity:*` | ✅ KEPT | Full access |
| **cognito-idp** | `cognito-idp:*` | ✅ KEPT | Full access |
| **cognito-sync** | `cognito-sync:*` | ✅ KEPT | Full access |
| **comprehend** | `comprehend:*` | ✅ KEPT | Full access |
| **compute-optimizer** | `compute-optimizer:GetEnrollmentStatus` | ❌ REMOVED | Optimization |
| **config** | `config:Describe*, Get*, List*` | ✅ KEPT | Read-only |
| **connect** | `connect:*` | ❌ REMOVED | Contact center |
| **cur** | `cur:*` | ✅ KEPT | Cost/usage reports |
| **databrew** | `databrew:*` | ✅ KEPT | Full access |
| **datapipeline** | `datapipeline:*` | ✅ KEPT | Full access |
| **dax** | `dax:*` | ✅ KEPT | DynamoDB Accelerator |
| **dbqms** | `dbqms:*` | ❌ REMOVED | Query metadata |
| **detective** | `detective:Get*, List*` | ✅ KEPT | Read-only |
| **devicefarm** | `devicefarm:*` | ❌ REMOVED | Mobile testing |
| **dms** | `dms:*` | ❌ REMOVED | Database migration |
| **dynamodb** | `dynamodb:*` | ✅ KEPT | Full access |
| **ebs** | `ebs:*` | ✅ KEPT | Full access |
| **ec2** | `ec2:Describe*, Get*, various` | ✅ KEPT | Full with restrictions |
| **ec2-instance-connect** | `ec2-instance-connect:*` | ✅ KEPT | Full access |
| **ec2messages** | `ec2messages:*` | ✅ KEPT | Full access |
| **ecr** | `ecr:*` | ✅ KEPT | Full access |
| **ecs** | `ecs:*` | ✅ KEPT | Full access |
| **eks** | `eks:*` | ✅ KEPT | Full access |
| **elasticache** | `elasticache:*` | ✅ KEPT | Full access |
| **elasticbeanstalk** | `elasticbeanstalk:*` | ✅ KEPT | Full access |
| **elasticfilesystem** | `elasticfilesystem:*` | ✅ KEPT | EFS |
| **elasticloadbalancing** | `elasticloadbalancing:*` | ✅ KEPT | Full access |
| **elasticmapreduce** | `emr:*` | ✅ KEPT | EMR |
| **elastictranscoder** | `elastictranscoder:*` | ❌ REMOVED | Legacy media |
| **es** | `es:*` | ✅ KEPT | Elasticsearch |
| **events** | `events:*` | ✅ KEPT | EventBridge |
| **firehose** | `firehose:*` | ✅ KEPT | Full access |
| **fms** | `fms:List*` | ❌ REMOVED | Firewall Manager |
| **forecast** | `forecast:*` | ✅ KEPT | Full access |
| **freertos** | `freertos:*` | ❌ REMOVED | IoT OS |
| **fsx** | `fsx:*` | ✅ KEPT | Full access |
| **glacier** | `glacier:*` | ✅ KEPT | Full access |
| **glue** | `glue:*` | ✅ KEPT | Full access |
| **groundtruthlabeling** | `groundtruthlabeling:*` | ❌ REMOVED | ML labeling |
| **guardduty** | `guardduty:Get*, List*` | ✅ KEPT | Read-only |
| **health** | `health:*` | ✅ KEPT | Full access |
| **iam** | `iam:Get*, List*, Simulate*, Generate*, PassRole, *ServiceLinkedRole` | ✅ KEPT | Read + PassRole |
| **iam** | `iam:*SSHPublicKey` | ❌ REMOVED | SSH keys |
| **iam** | `iam:*AccessKey` | ❌ REMOVED | Access keys |
| **imagebuilder** | `imagebuilder:*` | ❌ REMOVED | AMI automation |
| **inspector** | `inspector:Describe*, Get*, List*, Preview*` | ✅ KEPT | Read-only |
| **kendra** | `kendra:*` | ✅ KEPT | Full access |
| **kinesis** | `kinesis:*` | ✅ KEPT | Full access |
| **kinesisanalytics** | `kinesisanalytics:*` | ✅ KEPT | Full access |
| **kms** | `kms:*` | ✅ KEPT | Full access |
| **lambda** | `lambda:*` | ✅ KEPT | Full access |
| **lex** | `lex:*` | ✅ KEPT | Full access |
| **license-manager** | `license-manager:List*` | ❌ REMOVED | License tracking |
| **logs** | `logs:*` | ✅ KEPT | CloudWatch Logs |
| **machinelearning** | `machinelearning:*` | ❌ REMOVED | Legacy ML |
| **macie2** | `macie2:*` | ❌ REMOVED | Data scanning |
| **mediaconvert** | `mediaconvert:*` | ❌ REMOVED | Video transcoding |
| **mediastore** | `mediastore:*` | ❌ REMOVED | Video storage |
| **mobileanalytics** | `mobileanalytics:*` | ❌ REMOVED | Mobile analytics |
| **opsworks** | `opsworks:*` | ❌ REMOVED | Legacy config |
| **organizations** | `organizations:Describe*, List*` | ✅ KEPT | Read-only |
| **pi** | `pi:*` | ❌ REMOVED | Performance Insights |
| **polly** | `polly:*` | ✅ KEPT | Full access |
| **pricing** | `pricing:*` | ✅ KEPT | Full access |
| **qldb** | `qldb:*` | ❌ REMOVED | Ledger database |
| **quicksight** | `quicksight:*` | ✅ KEPT | Full access |
| **ram** | `ram:Get*, List*` | ✅ KEPT | Read-only |
| **rds** | `rds:*` | ✅ KEPT | Full access |
| **rds-data** | `rds-data:*` | ✅ KEPT | Full access |
| **rds-db** | `rds-db:*` | ✅ KEPT | Full access |
| **redshift** | `redshift:*` | ✅ KEPT | Full access |
| **rekognition** | `rekognition:*` | ✅ KEPT | Full access |
| **resource-groups** | `resource-groups:*` | ✅ KEPT | Full access |
| **route53** | `route53:*` | ✅ KEPT | Full access |
| **s3** | `s3:*` | ✅ KEPT | Full access |
| **sagemaker** | `sagemaker:*` | ✅ KEPT | Full access |
| **schemas** | `schemas:*` | ✅ KEPT | EventBridge Schemas |
| **secretsmanager** | `secretsmanager:*` | ✅ KEPT | Full access |
| **securityhub** | `securityhub:Describe*, Get*, List*` | ✅ KEPT | Read-only |
| **servicequotas** | `servicequotas:Get*` | ✅ KEPT | Read-only |
| **ses** | `ses:*` | ✅ KEPT | Email service |
| **signer** | `signer:*` | ❌ REMOVED | Code signing |
| **sns** | `sns:*` | ✅ KEPT | Full access |
| **sqs** | `sqs:*` | ✅ KEPT | Full access |
| **ssm** | `ssm:*` | ✅ KEPT | Systems Manager |
| **ssmmessages** | `ssmmessages:*` | ✅ KEPT | Full access |
| **states** | `states:*` | ✅ KEPT | Step Functions |
| **storagegateway** | `storagegateway:*` | ❌ REMOVED | Hybrid storage |
| **sts** | `sts:AssumeRole, TagSession, DecodeAuthorizationMessage` | ✅ KEPT | AssumeRole |
| **support** | `support:Describe*, CreateCase` | ✅ KEPT | Read + CreateCase |
| **swf** | `swf:*` | ❌ REMOVED | Legacy workflow |
| **synthetics** | `synthetics:*` | ✅ KEPT | CloudWatch Synthetics |
| **tag** | `tag:*` | ✅ KEPT | Resource tagging |
| **textract** | `textract:*` | ✅ KEPT | Full access |
| **timestream** | `timestream:*` | ✅ KEPT | Full access |
| **transcribe** | `transcribe:*` | ✅ KEPT | Full access |
| **transfer** | `transfer:*` | ❌ REMOVED | SFTP/FTPS |
| **translate** | `translate:*` | ✅ KEPT | Full access |
| **trustedadvisor** | `trustedadvisor:*` | ✅ KEPT | Full access |
| **waf** | `waf:*` | ❌ REMOVED | WAF Classic |
| **waf-regional** | `waf-regional:*` | ❌ REMOVED | WAF Regional |
| **wafv2** | `wafv2:*` | ❌ REMOVED | WAF v2 |
| **wellarchitected** | `wellarchitected:*` | ✅ KEPT | Full access |
| **xray** | `xray:*` | ✅ KEPT | Full access |

---

**Summary:**
- ✅ **KEPT**: ~90 services (full or read-only access)
- ❌ **REMOVED**: ~34 services
