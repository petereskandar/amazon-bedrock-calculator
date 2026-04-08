# GitLab Issue: Security Group Validation for Network Troubleshooting

## 🎯 Issue Title
**Feature Request: Automatic Security Group Traffic Validation for Network Troubleshooting Agent**

---

## 📋 Issue Description

### Summary
The network troubleshooting agent should be enhanced to automatically validate whether Security Groups attached to an Elastic Network Interface (ENI) or Load Balancer permit traffic from a specific source IP address (typically from on-premises networks).

Currently, the agent **does not list or analyze Security Groups at all**. It only identifies the destination ENI but provides no Security Group information or traffic validation.

### Current Behavior
When analyzing network connectivity issues, the agent:
- ✅ Identifies the destination ENI associated with `DESTINATION_IP`
- ✅ Extracts basic ENI information (VPC, Subnet, Interface Type)
- ❌ Does NOT list Security Groups attached to the destination ENI
- ❌ Does NOT display inbound and outbound rules
- ❌ Does NOT validate if the source IP is permitted by those rules
- ❌ Does NOT resolve Security Group references in rules
- ❌ Does NOT provide a clear verdict (ALLOWED/BLOCKED)

Example current output:
```
Dettagli ENI:
   ENI ID: eni-0abc123def456789
   VPC ID: vpc-0123456789abcdef
   Subnet ID: subnet-0987654321fedcba
   Security Groups: sg-0fe18f008d0ec59ae sg-backend-app
   Interface Type: interface
   Description: ELB app/my-alb/abc123
```

**That's it!** No Security Group rules are displayed, no validation is performed.

The user must manually:
1. Run `aws ec2 describe-security-groups` for each SG
2. Check if `SOURCE_IP` matches any CIDR range
3. Verify inbound rules permit the traffic
4. Check if Security Group references need resolution

### Desired Behavior
The agent should automatically:
1. **List Security Groups**: Display all SGs attached to destination ENI/Load Balancer
2. **Display rules**: Show inbound and outbound rules in readable format
3. **Validate CIDR matches**: Check if `SOURCE_IP` falls within allowed CIDR ranges (e.g., does `10.50.1.100` match `10.50.0.0/16`?)
4. **Handle 0.0.0.0/0 rules**: Recognize "allow all" rules
5. **Validate inbound traffic**: Check if destination SG allows traffic from source IP
6. **Provide clear verdict**: Display ✅ ALLOWED or ❌ BLOCKED with detailed reasoning

**Note**: Validation focuses **only on destination side** (ENI, ALB, NLB) Security Groups. No source-side checks needed.

Example desired output:
```
========================================
Security Group Analysis
========================================

Security Group: sg-0fe18f008d0ec59ae
Name: chatbot-alb-sg
Description: Security group for Chatbot ALB

INBOUND RULES:
----------------------------------------
FromPort  ToPort  Protocol  CIDR           Security Group
80        80      tcp       0.0.0.0/0      -
443       443     tcp       0.0.0.0/0      -
8000      8000    tcp       10.50.0.0/16   -
3000      3000    tcp       -              sg-backend-app

OUTBOUND RULES:
----------------------------------------
FromPort  ToPort  Protocol  CIDR           Security Group
All       All     -1        0.0.0.0/0      -

━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
🔍 Traffic Validation for Source IP: 10.50.1.100
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

📥 INBOUND (traffic to 10.0.2.100):
✅ Rule ALLOWS traffic from any IP (0.0.0.0/0)
   Protocol: tcp | Ports: 80-80

✅ Rule ALLOWS traffic from 10.50.1.100 (matches CIDR 10.50.0.0/16)
   Protocol: tcp | Ports: 8000-8000

ℹ️  Rule references Security Group: sg-backend-app
   Protocol: tcp | Ports: 3000-3000
   ⚠️  Security Group reference - cannot validate against IP address

✅ VERDICT INBOUND: TRAFFIC ALLOWED
   Rules allowing traffic:
   - 0.0.0.0/0 (tcp ports 80-80)
   - 10.50.0.0/16 (tcp ports 8000-8000)

📤 OUTBOUND (response from 10.0.2.100):
✅ Rule ALLOWS response to any IP (0.0.0.0/0)
   Protocol: -1 | Ports: All-All

✅ VERDICT OUTBOUND: RESPONSE ALLOWED

🎯 FINAL VERDICT: ✅ TRAFFIC ALLOWED (bidirectional)
```

---

## 🔧 Technical Requirements

### 1. Destination Security Groups Extraction
The agent must extract Security Groups from the destination ENI or Load Balancer.

**For ENI - AWS CLI Command:**
```bash
# Get Security Groups attached to ENI
aws ec2 describe-network-interfaces \
    --region eu-central-1 \
    --filters "Name=addresses.private-ip-address,Values=10.0.2.100" \
    --query 'NetworkInterfaces[0].Groups[*].[GroupId,GroupName]' \
    --output json
```

**Expected Output:**
```json
[
  ["sg-0fe18f008d0ec59ae", "chatbot-alb-sg"],
  ["sg-backend-app", "chatbot-backend-sg"]
]
```

**For Load Balancer - AWS CLI Command:**
```bash
# Get Load Balancer Security Groups
aws elbv2 describe-load-balancers \
    --region eu-central-1 \
    --load-balancer-arns arn:aws:elasticloadbalancing:eu-central-1:123456789012:loadbalancer/app/my-alb/50dc6c495c0c9188 \
    --query 'LoadBalancers[0].SecurityGroups' \
    --output json
```

**Expected Output:**
```json
["sg-alb-public", "sg-alb-backend"]
```

### 2. Security Group Rules Listing
Display all inbound and outbound rules in a clear, readable format.

**AWS CLI Command (Inbound Rules):**
```bash
aws ec2 describe-security-groups \
    --region eu-central-1 \
    --group-ids sg-0fe18f008d0ec59ae \
    --query 'SecurityGroups[0].IpPermissions[*].[IpProtocol,FromPort,ToPort,IpRanges[].CidrIp,UserIdGroupPairs[].GroupId]' \
    --output json
```

**Expected Output:**
```json
[
  ["tcp", 80, 80, ["0.0.0.0/0"], []],
  ["tcp", 443, 443, ["0.0.0.0/0"], []],
  ["tcp", 8000, 8000, ["10.50.0.0/16"], []],
  ["tcp", 3000, 3000, [], ["sg-backend-app"]]
]
```

**AWS CLI Command (Outbound Rules):**
```bash
aws ec2 describe-security-groups \
    --region eu-central-1 \
    --group-ids sg-0fe18f008d0ec59ae \
    --query 'SecurityGroups[0].IpPermissionsEgress[*].[IpProtocol,FromPort,ToPort,IpRanges[].CidrIp,UserIdGroupPairs[].GroupId]' \
    --output json
```

### 3. CIDR Range Validation
Check if `SOURCE_IP` falls within a CIDR range (e.g., does `10.50.1.100` match `10.50.0.0/16`?).

**Bash Function Example:**
```bash
ip_in_cidr() {
    local ip="$1"
    local cidr="$2"
    
    # Convert IP to integer
    IFS=. read -r i1 i2 i3 i4 <<< "$ip"
    ip_num=$((i1 * 256**3 + i2 * 256**2 + i3 * 256 + i4))
    
    # Extract network and netmask from CIDR
    IFS=/ read -r network netmask <<< "$cidr"
    IFS=. read -r n1 n2 n3 n4 <<< "$network"
    network_num=$((n1 * 256**3 + n2 * 256**2 + n3 * 256 + n4))
    
    # Calculate mask
    mask=$((0xFFFFFFFF << (32 - netmask) & 0xFFFFFFFF))
    
    # Check if IP is in subnet
    [ $((ip_num & mask)) -eq $((network_num & mask)) ]
}

# Usage
if ip_in_cidr "10.0.1.50" "10.0.0.0/16"; then
    echo "IP is in CIDR range"
fi
```

### 4. Security Group Reference Handling
When a rule references another Security Group, the agent should note it but cannot validate against an IP address.

**Example Output:**
```bash
ℹ️  Rule references Security Group: sg-backend-app
   Protocol: tcp | Ports: 3000-3000
   ⚠️  Security Group reference - cannot validate against IP address
   💡 This rule allows traffic from resources with sg-backend-app attached
```

### 5. Special Cases
- **0.0.0.0/0**: Matches ANY IP address (allow all)
- **Protocol -1**: Matches ALL protocols
- **Port range "All"**: When FromPort and ToPort are not specified

---

## 📊 Validation Logic Flow

```
┌─────────────────────────────────────────────────────────────┐
│ 1. Find Destination ENI/Load Balancer Security Groups      │
│    • Query ENI or ALB/NLB for attached Security Groups     │
└───────────────────┬─────────────────────────────────────────┘
                    │
                    ▼
┌─────────────────────────────────────────────────────────────┐
│ 2. List All Security Group Rules                           │
│    • Display inbound rules (CIDR, SG refs, protocols)      │
│    • Display outbound rules                                │
└───────────────────┬─────────────────────────────────────────┘
                    │
                    ▼
┌─────────────────────────────────────────────────────────────┐
│ 3. Validate INBOUND Rules (Destination SG)                 │
│    ├─ Check CIDR ranges: Is SOURCE_IP in allowed CIDR?     │
│    ├─ Check 0.0.0.0/0: Allow all traffic                   │
│    └─ Note SG references: Cannot validate against IP       │
└───────────────────┬─────────────────────────────────────────┘
                    │
                    ▼
┌─────────────────────────────────────────────────────────────┐
│ 4. Validate OUTBOUND Rules (Destination SG)                │
│    ├─ Check if destination can send responses              │
│    └─ Most common: 0.0.0.0/0 allows all outbound           │
└───────────────────┬─────────────────────────────────────────┘
                    │
                    ▼
┌─────────────────────────────────────────────────────────────┐
│ 5. Generate Verdict                                         │
│    ├─ ✅ ALLOWED: Inbound permits SOURCE_IP                 │
│    ├─ ⚠️  PARTIAL: Inbound OK but outbound restricted       │
│    └─ ❌ BLOCKED: No matching inbound rule                  │
└─────────────────────────────────────────────────────────────┘
```

---

## 🧪 Test Scenarios

### Scenario 1: CIDR-based Rule (ALLOWED)
**Setup:**
- Source IP: `10.50.1.100` (on-premises network)
- Destination SG Inbound Rule: `tcp/80 from 10.50.0.0/16`
- Destination SG Outbound Rule: `all traffic to 0.0.0.0/0`

**Expected Result:**
```
✅ VERDICT: TRAFFIC ALLOWED
   - Source IP 10.50.1.100 matches CIDR 10.50.0.0/16
   - Inbound: tcp/80 permitted
   - Outbound: all traffic permitted
```

### Scenario 2: Allow All Rule (ALLOWED)
**Setup:**
- Source IP: `203.0.113.45` (any public IP)
- Destination SG Inbound Rule: `tcp/443 from 0.0.0.0/0`
- Destination SG Outbound Rule: `all traffic to 0.0.0.0/0`

**Expected Result:**
```
✅ VERDICT: TRAFFIC ALLOWED
   - Source IP matches 0.0.0.0/0 (allow all)
   - Inbound: tcp/443 permitted from any source
   - Outbound: all traffic permitted
```

### Scenario 3: CIDR Mismatch (BLOCKED)
**Setup:**
- Source IP: `10.50.1.100` (on-premises)
- Destination SG Inbound Rule: `tcp/80 from 192.168.0.0/16`
- Destination SG Outbound Rule: `all traffic to 0.0.0.0/0`

**Expected Result:**
```
❌ VERDICT: TRAFFIC BLOCKED
   - Source IP 10.50.1.100 does NOT match CIDR 192.168.0.0/16
   - No matching inbound rule found
   
💡 RECOMMENDATION:
   Add inbound rule to allow traffic from source:
   
   aws ec2 authorize-security-group-ingress \
       --region eu-central-1 \
       --group-id sg-destination \
       --protocol tcp \
       --port 80 \
       --cidr 10.50.1.100/32
```

### Scenario 4: Security Group Reference (INFORMATIONAL)
**Setup:**
- Source IP: `10.50.1.100`
- Destination SG Inbound Rule 1: `tcp/8000 from sg-backend-app`
- Destination SG Inbound Rule 2: `tcp/80 from 0.0.0.0/0`

**Expected Result:**
```
📥 INBOUND RULES:
   ✅ tcp/80 from 0.0.0.0/0 → ALLOWS traffic from 10.50.1.100
   
   ℹ️  tcp/8000 from sg-backend-app
       ⚠️  Security Group reference - cannot validate against IP address
       💡 This rule allows traffic from resources with sg-backend-app attached

🎯 VERDICT: ✅ TRAFFIC ALLOWED on tcp/80
            ℹ️  Cannot validate tcp/8000 (Security Group reference)
```

### Scenario 5: No Matching Rules (BLOCKED)
**Setup:**
- Source IP: `10.50.1.100`
- Destination SG Inbound Rules:
  - `tcp/22 from 10.0.0.0/8`
  - `tcp/3389 from 10.0.0.0/8`
  - (no rule for desired port 80)

**Expected Result:**
```
❌ VERDICT: TRAFFIC BLOCKED
   - Source IP 10.50.1.100 matches CIDR 10.0.0.0/8
   - But NO inbound rule permits the required port/protocol
   - Available ports: tcp/22, tcp/3389
   
💡 RECOMMENDATION:
   Add inbound rule for required port:
   
   aws ec2 authorize-security-group-ingress \
       --region eu-central-1 \
       --group-id sg-destination \
       --protocol tcp \
       --port 80 \
       --cidr 10.50.0.0/16
```

---

## 🎯 Acceptance Criteria

### Must Have
- [ ] Agent lists all Security Groups attached to destination ENI/Load Balancer
- [ ] Agent displays inbound rules in readable table format (Protocol, Ports, CIDR, SG refs)
- [ ] Agent displays outbound rules in readable table format
- [ ] Agent validates CIDR-based rules (IP-in-CIDR calculation)
- [ ] Agent handles `0.0.0.0/0` (allow all) rules correctly
- [ ] Agent provides clear verdict: ✅ ALLOWED, ⚠️ PARTIAL, or ❌ BLOCKED
- [ ] Agent displays which specific rules allow/block traffic
- [ ] Agent provides actionable recommendations when blocked
- [ ] Agent notes Security Group references but doesn't validate them against IPs

### Should Have
- [ ] Agent handles multiple Security Groups on same ENI/Load Balancer
- [ ] Agent handles protocol `-1` (all protocols) correctly
- [ ] Agent provides AWS CLI commands to fix blocked traffic
- [ ] Agent summarizes all Security Group verdicts at the end
- [ ] Agent checks both inbound and outbound rules
- [ ] Agent provides port-specific guidance (e.g., "allowed on 80, blocked on 8000")

### Nice to Have
- [ ] Agent supports IPv6 CIDR ranges (`::/0`)
- [ ] Agent visualizes rule matching process
- [ ] Agent suggests most permissive fix (e.g., add to existing CIDR range vs new rule)
- [ ] Agent warns about overly permissive rules (0.0.0.0/0 on sensitive ports)

---

## 📝 Example Commands Reference

### Get Destination ENI Security Groups
```bash
aws ec2 describe-network-interfaces \
    --region eu-central-1 \
    --filters "Name=addresses.private-ip-address,Values=10.0.2.100" \
    --query 'NetworkInterfaces[0].Groups[*].[GroupId,GroupName]' \
    --output json
```

### Get Security Group Details
```bash
aws ec2 describe-security-groups \
    --region eu-central-1 \
    --group-ids sg-0fe18f008d0ec59ae \
    --output json
```

### Get Inbound Rules Only
```bash
aws ec2 describe-security-groups \
    --region eu-central-1 \
    --group-ids sg-0fe18f008d0ec59ae \
    --query 'SecurityGroups[0].IpPermissions' \
    --output json
```

### Get Outbound Rules Only
```bash
aws ec2 describe-security-groups \
    --region eu-central-1 \
    --group-ids sg-0fe18f008d0ec59ae \
    --query 'SecurityGroups[0].IpPermissionsEgress' \
    --output json
```

### Get Load Balancer Security Groups
```bash
aws elbv2 describe-load-balancers \
    --region eu-central-1 \
    --load-balancer-arns <ARN> \
    --query 'LoadBalancers[0].SecurityGroups' \
    --output json
```

### Add Inbound Rule (Fix Blocked Traffic)
```bash
aws ec2 authorize-security-group-ingress \
    --region eu-central-1 \
    --group-id sg-0fe18f008d0ec59ae \
    --protocol tcp \
    --port 80 \
    --cidr 10.50.1.100/32
```

### Check if IP is in CIDR (Python)
```python
import ipaddress

def ip_in_cidr(ip: str, cidr: str) -> bool:
    return ipaddress.ip_address(ip) in ipaddress.ip_network(cidr)

# Example
print(ip_in_cidr("10.0.1.50", "10.0.0.0/16"))  # True
print(ip_in_cidr("192.168.1.1", "10.0.0.0/16"))  # False
```

---

## 🔗 Related Issues
- Connection Logs Analysis Issue (predecessor)
- Network ACL Validation (future enhancement)
- Route Table Validation (future enhancement)

---

## 🏷️ Labels
`enhancement`, `network-troubleshooting`, `security-groups`, `aws`, `agent`, `automation`

---

## 👤 Reporter
**Your Name**  
Date: November 9, 2025

---

## 💬 Additional Notes

This feature significantly improves the network troubleshooting workflow by:
1. **Visibility**: Agent now displays Security Groups and their rules (currently missing!)
2. **Reducing manual work**: No need to manually run AWS CLI commands for each SG
3. **Preventing errors**: Automated CIDR validation is more accurate than manual checks
4. **Faster diagnosis**: Immediate verdicts instead of trial-and-error
5. **Better UX**: Clear, actionable feedback with fix recommendations
6. **Simplified approach**: Focus only on destination-side validation

The implementation should follow the same pattern as the Connection Logs analysis feature, maintaining consistency in the agent's output format and user experience.
