# Network Troubleshooting Agent - AWS CLI Commands

Comandi AWS CLI per diagnosticare problemi di rete tra un IP sorgente e un IP destinazione.

Regioni: eu-south-1 (Milano) e eu-central-1 (Frankfurt)

## Quick Reference

| Comando AWS CLI | Funzione | Output |
|----------------|----------|--------|
| `aws ec2 describe-network-interfaces` | Trova ENI associata a un IP privato | NetworkInterfaceId, VpcId, SubnetId, SecurityGroups |
| `aws ec2 describe-vpcs` | Ottiene dettagli VPC | VpcId, CidrBlock, IsDefault |
| `aws ec2 describe-security-groups` | Analizza regole inbound/outbound Security Group | IpPermissions, IpPermissionsEgress |
| `aws ec2 describe-subnets` | Ottiene dettagli subnet | SubnetId, CidrBlock, AvailabilityZone, VpcId |
| `aws ec2 describe-route-tables` | Analizza route table associata a subnet | Routes (Destination, Gateway, State) |
| `aws ec2 describe-network-acls` | Analizza regole NACL (stateless) | Entries (RuleNumber, Protocol, Action, CidrBlock) |
| `aws elbv2 describe-load-balancers` | Trova Load Balancer per nome | LoadBalancerArn, DNSName, State, Type |
| `aws elbv2 describe-load-balancer-attributes` | Verifica se logs sono abilitati | access_logs.s3.* (ALB), connection_logs.s3.* (NLB) |
| `aws sts get-caller-identity` | Ottiene Account ID AWS | Account, UserId, Arn |
| `aws s3 ls` | Lista log files in S3 bucket | Lista files con date e dimensioni |

## Setup

```bash
SOURCE_IP="10.0.1.50"
DESTINATION_IP="10.0.2.100"
REGION="eu-south-1"
```

---

## FASE 1: Identificazione Network Interface

Cerca ENI per DESTINATION_IP:

```bash
aws ec2 describe-network-interfaces \
    --region eu-south-1 \
    --filters "Name=addresses.private-ip-address,Values=${DESTINATION_IP}" \
    --query 'NetworkInterfaces[0]' \
    --output json
```

Se non trovata in eu-south-1, prova eu-central-1.

Estrai dettagli con jq:

```bash
ENI_ID=$(echo $ENI_INFO | jq -r '.NetworkInterfaceId')
VPC_ID=$(echo $ENI_INFO | jq -r '.VpcId')
SUBNET_ID=$(echo $ENI_INFO | jq -r '.SubnetId')
SECURITY_GROUP_IDS=$(echo $ENI_INFO | jq -r '.Groups[].GroupId')
```

---

## FASE 2: Security Group Analysis

Describe VPC:

```bash
aws ec2 describe-vpcs \
    --region ${REGION} \
    --vpc-ids ${VPC_ID} \
    --query 'Vpcs[0].[VpcId,CidrBlock,IsDefault]'
```

Describe Security Group:

```bash
aws ec2 describe-security-groups \
    --region ${REGION} \
    --group-ids ${SG_ID} \
    --output json
```

Parse inbound rules con jq (gestisce null FromPort/ToPort):

```bash
echo "$SG_JSON" | jq -r '.SecurityGroups[0].IpPermissions[] | 
    "\(.FromPort // "All")\t\(.ToPort // "All")\t\(.IpProtocol)\t\(.IpRanges[].CidrIp)"'
```

---

## FASE 3: Route Table Analysis

Describe Subnet:

```bash
aws ec2 describe-subnets \
    --region ${REGION} \
    --subnet-ids ${SUBNET_ID} \
    --query 'Subnets[0].[SubnetId,CidrBlock,AvailabilityZone,VpcId]'
```

Describe Route Table:

```bash
aws ec2 describe-route-tables \
    --region ${REGION} \
    --filters "Name=association.subnet-id,Values=${SUBNET_ID}" \
    --query 'RouteTables[0].Routes[].[DestinationCidrBlock,GatewayId,State]'
```

Se non trovata, usa main route table:

```bash
aws ec2 describe-route-tables \
    --region ${REGION} \
    --filters "Name=vpc-id,Values=${VPC_ID}" "Name=association.main,Values=true" \
    --query 'RouteTables[0].RouteTableId'
```

---

## FASE 4: Network ACL Analysis

Describe NACL:

```bash
aws ec2 describe-network-acls \
    --region ${REGION} \
    --filters "Name=association.subnet-id,Values=${SUBNET_ID}" \
    --query 'NetworkAcls[0].NetworkAclId'
```

Inbound rules:

```bash
aws ec2 describe-network-acls \
    --region ${REGION} \
    --network-acl-ids ${NACL_ID} \
    --query 'NetworkAcls[0].Entries[?Egress==`false`].[RuleNumber,Protocol,RuleAction,CidrBlock]'
```

Outbound rules:

```bash
aws ec2 describe-network-acls \
    --region ${REGION} \
    --network-acl-ids ${NACL_ID} \
    --query 'NetworkAcls[0].Entries[?Egress==`true`].[RuleNumber,Protocol,RuleAction,CidrBlock]'
```

Nota: Le NACL sono STATELESS

---

## FASE 5: Load Balancer Detection

Controlla ENI description:

```bash
aws ec2 describe-network-interfaces \
    --region ${REGION} \
    --network-interface-ids ${ENI_ID} \
    --query 'NetworkInterfaces[0].Description'
```

Pattern description: "ELB app/my-alb/..." o "ELB net/my-nlb/..."

Describe Load Balancer:

```bash
aws elbv2 describe-load-balancers \
    --region ${REGION} \
    --query "LoadBalancers[?LoadBalancerName=='${LB_NAME}']"
```

Check logs enabled:

```bash
aws elbv2 describe-load-balancer-attributes \
    --region ${REGION} \
    --load-balancer-arn ${LB_ARN}
```

Nota: ALB usa `access_logs.s3.*`, NLB usa `connection_logs.s3.*`

---

## FASE 6: Connection Logs Analysis

Get account ID:

```bash
aws sts get-caller-identity --query Account --output text
```

Lista log files:

```bash
S3_LOG_PREFIX="AWSLogs/${ACCOUNT_ID}/elasticloadbalancing/${REGION}/$(date +%Y/%m/%d)"
aws s3 ls "s3://${BUCKET}/${PREFIX}/${S3_LOG_PREFIX}/" --recursive
```

Download logs:

```bash
aws s3 cp "s3://${ACCESS_LOGS_BUCKET}/${S3_LOG_PREFIX}" /tmp/alb_logs/ --recursive
gunzip /tmp/alb_logs/*.gz
```

Cerca SOURCE_IP nei logs:

```bash
grep "${SOURCE_IP}" /tmp/alb_logs/*
```

---

## AWS CLI Reference

### describe-network-interfaces

Cerca ENI per private IP address:

```bash
aws ec2 describe-network-interfaces \
    --filters "Name=addresses.private-ip-address,Values=DESTINATION_IP" \
    --region REGION
```

Estrai dettagli con jq:

```bash
jq -r '.NetworkInterfaces[0] | {ENI_ID:.NetworkInterfaceId, VPC_ID:.VpcId, SUBNET_ID:.SubnetId, SG_IDS:.Groups[].GroupId}'
```

---

### describe-security-groups

```bash
aws ec2 describe-security-groups \
    --group-ids SG_ID \
    --region REGION \
    --output json | jq -r '.SecurityGroups[0].IpPermissions[] | 
        "\(.FromPort // "All")\t\(.ToPort // "All")\t\(.IpProtocol)\t\(.IpRanges[].CidrIp)"'
```

Nota: Usa jq per gestire null values in FromPort/ToPort.

---

### describe-route-tables

```bash
aws ec2 describe-route-tables \
    --filters "Name=association.subnet-id,Values=SUBNET_ID" \
    --region REGION \
    --query 'RouteTables[0].Routes[].[DestinationCidrBlock,GatewayId,State]'
```

Se non trovata, usa main route table del VPC.

---

### describe-network-acls

```bash
aws ec2 describe-network-acls \
    --filters "Name=association.subnet-id,Values=SUBNET_ID" \
    --region REGION \
    --query 'NetworkAcls[0].Entries[?Egress==`false`].[RuleNumber,Protocol,RuleAction,CidrBlock]'
```

---

### describe-load-balancers

```bash
aws elbv2 describe-load-balancers \
    --query "LoadBalancers[?LoadBalancerName=='LB_NAME']" \
    --region REGION
```

---

### describe-load-balancer-attributes

```bash
aws elbv2 describe-load-balancer-attributes \
    --load-balancer-arn LB_ARN \
    --region REGION | jq -r '.Attributes[] | select(.Key | contains("logs.s3")) | "\(.Key): \(.Value)"'
```

Nota: ALB usa `access_logs.s3.*`, NLB usa `connection_logs.s3.*`.

---

### s3 ls

```bash
aws s3 ls s3://BUCKET/PREFIX/ --recursive
```
