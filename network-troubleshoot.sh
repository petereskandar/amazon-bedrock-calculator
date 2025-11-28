#!/bin/bash

# Network Troubleshooting Agent Script
# Analizza problemi di rete tra SOURCE_IP e DESTINATION_IP

set -e

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# Configuration
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

if [ -z "$1" ] || [ -z "$2" ]; then
    echo "Usage: $0 <SOURCE_IP> <DESTINATION_IP>"
    echo "   Example: $0 10.0.1.50 10.0.2.100"
    exit 1
fi

SOURCE_IP="$1"
DESTINATION_IP="$2"
REGIONS=("eu-south-1" "eu-central-1")

echo "========================================"
echo "Network Troubleshooting Agent"
echo "========================================"
echo "Source IP: ${SOURCE_IP}"
echo "Destination IP: ${DESTINATION_IP}"
echo "Regions: ${REGIONS[@]}"
echo ""

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# FASE 1: Identificazione Network Interface
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

echo "========================================"
echo "FASE 1: Identificazione Network Interface"
echo "========================================"

ENI_INFO=""
REGION=""

for reg in "${REGIONS[@]}"; do
    echo "Cerco ENI in regione: $reg"
    
    ENI_TEMP=$(aws ec2 describe-network-interfaces \
        --region "$reg" \
        --filters "Name=addresses.private-ip-address,Values=${DESTINATION_IP}" \
        --query 'NetworkInterfaces[0]' \
        --output json 2>/dev/null || echo "null")
    
    if [ "$ENI_TEMP" != "null" ] && [ -n "$ENI_TEMP" ]; then
        REGION="$reg"
        ENI_INFO="$ENI_TEMP"
        echo "Network Interface trovata in $REGION"
        break
    fi
done

if [ -z "$ENI_INFO" ] || [ "$ENI_INFO" == "null" ]; then
    echo "ERRORE: Network Interface con IP ${DESTINATION_IP} non trovata in nessuna regione!"
    exit 1
fi

# Estrai dettagli
ENI_ID=$(echo "$ENI_INFO" | jq -r '.NetworkInterfaceId')
VPC_ID=$(echo "$ENI_INFO" | jq -r '.VpcId')
SUBNET_ID=$(echo "$ENI_INFO" | jq -r '.SubnetId')
SECURITY_GROUP_IDS=$(echo "$ENI_INFO" | jq -r '.Groups[].GroupId' | tr '\n' ' ')
INTERFACE_TYPE=$(echo "$ENI_INFO" | jq -r '.InterfaceType')
ENI_DESCRIPTION=$(echo "$ENI_INFO" | jq -r '.Description')

echo ""
echo "Dettagli ENI:"
echo "   ENI ID: $ENI_ID"
echo "   VPC ID: $VPC_ID"
echo "   Subnet ID: $SUBNET_ID"
echo "   Security Groups: $SECURITY_GROUP_IDS"
echo "   Interface Type: $INTERFACE_TYPE"
echo "   Description: $ENI_DESCRIPTION"
echo ""

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# FASE 2: Security Group Analysis
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

echo "========================================"
echo "FASE 2: Security Group Analysis"
echo "========================================"

for SG_ID in $SECURITY_GROUP_IDS; do
    echo ""
    echo "========================================"
    echo "Security Group: $SG_ID"
    echo "========================================"
    
    # Get SG basic info
    SG_INFO=$(aws ec2 describe-security-groups \
        --region "${REGION}" \
        --group-ids "${SG_ID}" \
        --output json)
    
    SG_NAME=$(echo "$SG_INFO" | jq -r '.SecurityGroups[0].GroupName')
    SG_DESC=$(echo "$SG_INFO" | jq -r '.SecurityGroups[0].Description')
    
    echo "Name: $SG_NAME"
    echo "Description: $SG_DESC"
    
    echo ""
    echo "INBOUND RULES:"
    echo "----------------------------------------"
    
    # Get inbound rules as JSON and format manually
    INBOUND_RULES=$(aws ec2 describe-security-groups \
        --region "${REGION}" \
        --group-ids "${SG_ID}" \
        --query 'SecurityGroups[0].IpPermissions' \
        --output json)
    
    if [ "$INBOUND_RULES" == "[]" ] || [ -z "$INBOUND_RULES" ]; then
        echo "No inbound rules defined"
    else
        printf "%-10s %-10s %-15s %-20s %-30s\n" "FromPort" "ToPort" "Protocol" "CIDR" "Security Group"
        echo "----------------------------------------"
        
        echo "$INBOUND_RULES" | jq -r '.[] | 
            .FromPort as $from | 
            .ToPort as $to | 
            .IpProtocol as $proto |
            if (.IpRanges | length) > 0 then
                .IpRanges[] | "\($from // "All")\t\($to // "All")\t\($proto)\t\(.CidrIp)\t-"
            elif (.UserIdGroupPairs | length) > 0 then
                .UserIdGroupPairs[] | "\($from // "All")\t\($to // "All")\t\($proto)\t-\t\(.GroupId)"
            else
                "\($from // "All")\t\($to // "All")\t\($proto)\t-\t-"
            end' | column -t -s $'\t'
    fi
    
    echo ""
    echo "OUTBOUND RULES:"
    echo "----------------------------------------"
    
    # Get outbound rules as JSON and format manually
    OUTBOUND_RULES=$(aws ec2 describe-security-groups \
        --region "${REGION}" \
        --group-ids "${SG_ID}" \
        --query 'SecurityGroups[0].IpPermissionsEgress' \
        --output json)
    
    if [ "$OUTBOUND_RULES" == "[]" ] || [ -z "$OUTBOUND_RULES" ]; then
        echo "No outbound rules defined"
    else
        printf "%-10s %-10s %-15s %-20s %-30s\n" "FromPort" "ToPort" "Protocol" "CIDR" "Security Group"
        echo "----------------------------------------"
        
        echo "$OUTBOUND_RULES" | jq -r '.[] | 
            .FromPort as $from | 
            .ToPort as $to | 
            .IpProtocol as $proto |
            if (.IpRanges | length) > 0 then
                .IpRanges[] | "\($from // "All")\t\($to // "All")\t\($proto)\t\(.CidrIp)\t-"
            elif (.UserIdGroupPairs | length) > 0 then
                .UserIdGroupPairs[] | "\($from // "All")\t\($to // "All")\t\($proto)\t-\t\(.GroupId)"
            else
                "\($from // "All")\t\($to // "All")\t\($proto)\t-\t-"
            end' | column -t -s $'\t'
    fi
done

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# FASE 2.5: Security Group Validation
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

echo ""
echo "========================================"
echo "FASE 2.5: Security Group Validation"
echo "========================================"
echo ""
echo "Analizzo se il traffico da ${SOURCE_IP} verso ${DESTINATION_IP} è permesso..."
echo ""

# Funzione per verificare se un IP è in un CIDR range
ip_in_cidr() {
    local ip="$1"
    local cidr="$2"
    
    # Converti IP in numero
    IFS=. read -r i1 i2 i3 i4 <<< "$ip"
    ip_num=$((i1 * 256**3 + i2 * 256**2 + i3 * 256 + i4))
    
    # Estrai network e netmask dal CIDR
    IFS=/ read -r network netmask <<< "$cidr"
    IFS=. read -r n1 n2 n3 n4 <<< "$network"
    network_num=$((n1 * 256**3 + n2 * 256**2 + n3 * 256 + n4))
    
    # Calcola mask
    mask=$((0xFFFFFFFF << (32 - netmask) & 0xFFFFFFFF))
    
    # Verifica se IP è nella subnet
    [ $((ip_num & mask)) -eq $((network_num & mask)) ]
}

SG_VALIDATION_RESULTS=""
OVERALL_VERDICT="✅ PERMESSO"

for SG_ID in $SECURITY_GROUP_IDS; do
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    echo "🔍 Validazione: $SG_ID"
    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
    
    # Get SG name
    SG_NAME=$(aws ec2 describe-security-groups \
        --region "${REGION}" \
        --group-ids "${SG_ID}" \
        --query 'SecurityGroups[0].GroupName' \
        --output text)
    
    echo "Nome: $SG_NAME"
    echo ""
    
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # INBOUND VALIDATION
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    
    echo "📥 INBOUND (traffico verso ${DESTINATION_IP}):"
    echo "----------------------------------------"
    
    INBOUND_RULES=$(aws ec2 describe-security-groups \
        --region "${REGION}" \
        --group-ids "${SG_ID}" \
        --query 'SecurityGroups[0].IpPermissions' \
        --output json)
    
    INBOUND_ALLOWED=false
    ALLOWED_RULES=""
    
    if [ "$INBOUND_RULES" == "[]" ] || [ -z "$INBOUND_RULES" ]; then
        echo "❌ Nessuna regola inbound definita - TRAFFICO BLOCCATO"
        OVERALL_VERDICT="❌ BLOCCATO"
    else
        # Analizza ogni regola
        while IFS= read -r rule; do
            if [ -z "$rule" ] || [ "$rule" == "null" ]; then
                continue
            fi
            
            PROTOCOL=$(echo "$rule" | jq -r '.IpProtocol')
            FROM_PORT=$(echo "$rule" | jq -r '.FromPort // "All"')
            TO_PORT=$(echo "$rule" | jq -r '.ToPort // "All"')
            
            # Verifica CIDR ranges
            CIDR_RANGES=$(echo "$rule" | jq -r '.IpRanges[]?.CidrIp // empty')
            
            for CIDR in $CIDR_RANGES; do
                if [ "$CIDR" == "0.0.0.0/0" ]; then
                    echo "✅ Regola PERMETTE traffico da qualsiasi IP (0.0.0.0/0)"
                    echo "   Protocol: $PROTOCOL | Ports: $FROM_PORT-$TO_PORT"
                    INBOUND_ALLOWED=true
                    ALLOWED_RULES="${ALLOWED_RULES}\n   - 0.0.0.0/0 ($PROTOCOL ports $FROM_PORT-$TO_PORT)"
                elif ip_in_cidr "$SOURCE_IP" "$CIDR"; then
                    echo "✅ Regola PERMETTE traffico da ${SOURCE_IP} (match con $CIDR)"
                    echo "   Protocol: $PROTOCOL | Ports: $FROM_PORT-$TO_PORT"
                    INBOUND_ALLOWED=true
                    ALLOWED_RULES="${ALLOWED_RULES}\n   - $CIDR ($PROTOCOL ports $FROM_PORT-$TO_PORT)"
                fi
            done
            
            # Verifica Security Group references
            SG_REFS=$(echo "$rule" | jq -r '.UserIdGroupPairs[]?.GroupId // empty')
            
            for REF_SG in $SG_REFS; do
                echo "ℹ️  Regola riferisce Security Group: $REF_SG"
                echo "   Protocol: $PROTOCOL | Ports: $FROM_PORT-$TO_PORT"
                echo "   ⚠️  Verifica manualmente se ${SOURCE_IP} è coperto da $REF_SG"
            done
            
        done < <(echo "$INBOUND_RULES" | jq -c '.[]')
        
        if [ "$INBOUND_ALLOWED" = true ]; then
            echo ""
            echo "✅ VERDETTO INBOUND: TRAFFICO PERMESSO"
            echo "   Regole che permettono il traffico:$ALLOWED_RULES"
        else
            echo ""
            echo "❌ VERDETTO INBOUND: TRAFFICO BLOCCATO"
            echo "   ${SOURCE_IP} non matcha nessuna regola inbound"
            OVERALL_VERDICT="❌ BLOCCATO"
        fi
    fi
    
    echo ""
    
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # OUTBOUND VALIDATION
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    
    echo "📤 OUTBOUND (risposta da ${DESTINATION_IP}):"
    echo "----------------------------------------"
    
    OUTBOUND_RULES=$(aws ec2 describe-security-groups \
        --region "${REGION}" \
        --group-ids "${SG_ID}" \
        --query 'SecurityGroups[0].IpPermissionsEgress' \
        --output json)
    
    OUTBOUND_ALLOWED=false
    ALLOWED_OUT_RULES=""
    
    if [ "$OUTBOUND_RULES" == "[]" ] || [ -z "$OUTBOUND_RULES" ]; then
        echo "❌ Nessuna regola outbound definita - RISPOSTA BLOCCATA"
        OVERALL_VERDICT="❌ BLOCCATO"
    else
        # Analizza ogni regola
        while IFS= read -r rule; do
            if [ -z "$rule" ] || [ "$rule" == "null" ]; then
                continue
            fi
            
            PROTOCOL=$(echo "$rule" | jq -r '.IpProtocol')
            FROM_PORT=$(echo "$rule" | jq -r '.FromPort // "All"')
            TO_PORT=$(echo "$rule" | jq -r '.ToPort // "All"')
            
            # Verifica CIDR ranges
            CIDR_RANGES=$(echo "$rule" | jq -r '.IpRanges[]?.CidrIp // empty')
            
            for CIDR in $CIDR_RANGES; do
                if [ "$CIDR" == "0.0.0.0/0" ]; then
                    echo "✅ Regola PERMETTE risposta verso qualsiasi IP (0.0.0.0/0)"
                    echo "   Protocol: $PROTOCOL | Ports: $FROM_PORT-$TO_PORT"
                    OUTBOUND_ALLOWED=true
                    ALLOWED_OUT_RULES="${ALLOWED_OUT_RULES}\n   - 0.0.0.0/0 ($PROTOCOL ports $FROM_PORT-$TO_PORT)"
                elif ip_in_cidr "$SOURCE_IP" "$CIDR"; then
                    echo "✅ Regola PERMETTE risposta verso ${SOURCE_IP} (match con $CIDR)"
                    echo "   Protocol: $PROTOCOL | Ports: $FROM_PORT-$TO_PORT"
                    OUTBOUND_ALLOWED=true
                    ALLOWED_OUT_RULES="${ALLOWED_OUT_RULES}\n   - $CIDR ($PROTOCOL ports $FROM_PORT-$TO_PORT)"
                fi
            done
            
            # Verifica Security Group references
            SG_REFS=$(echo "$rule" | jq -r '.UserIdGroupPairs[]?.GroupId // empty')
            
            for REF_SG in $SG_REFS; do
                echo "ℹ️  Regola riferisce Security Group: $REF_SG"
                echo "   Protocol: $PROTOCOL | Ports: $FROM_PORT-$TO_PORT"
                echo "   ⚠️  Verifica manualmente se ${SOURCE_IP} è coperto da $REF_SG"
            done
            
        done < <(echo "$OUTBOUND_RULES" | jq -c '.[]')
        
        if [ "$OUTBOUND_ALLOWED" = true ]; then
            echo ""
            echo "✅ VERDETTO OUTBOUND: RISPOSTA PERMESSA"
            echo "   Regole che permettono la risposta:$ALLOWED_OUT_RULES"
        else
            echo ""
            echo "❌ VERDETTO OUTBOUND: RISPOSTA BLOCCATA"
            echo "   ${SOURCE_IP} non matcha nessuna regola outbound"
            OVERALL_VERDICT="❌ BLOCCATO"
        fi
    fi
    
    echo ""
    
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    # VERDETTO FINALE PER QUESTO SG
    # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
    
    if [ "$INBOUND_ALLOWED" = true ] && [ "$OUTBOUND_ALLOWED" = true ]; then
        echo "🎯 VERDETTO FINALE ($SG_NAME): ✅ TRAFFICO PERMESSO (bidirezionale)"
        SG_VALIDATION_RESULTS="${SG_VALIDATION_RESULTS}\n✅ $SG_NAME ($SG_ID): PERMESSO"
    elif [ "$INBOUND_ALLOWED" = true ]; then
        echo "⚠️  VERDETTO FINALE ($SG_NAME): ⚠️  INBOUND OK ma OUTBOUND BLOCCATO"
        SG_VALIDATION_RESULTS="${SG_VALIDATION_RESULTS}\n⚠️  $SG_NAME ($SG_ID): INBOUND OK, OUTBOUND BLOCCATO"
        OVERALL_VERDICT="❌ BLOCCATO"
    elif [ "$OUTBOUND_ALLOWED" = true ]; then
        echo "⚠️  VERDETTO FINALE ($SG_NAME): ⚠️  OUTBOUND OK ma INBOUND BLOCCATO"
        SG_VALIDATION_RESULTS="${SG_VALIDATION_RESULTS}\n⚠️  $SG_NAME ($SG_ID): INBOUND BLOCCATO, OUTBOUND OK"
        OVERALL_VERDICT="❌ BLOCCATO"
    else
        echo "❌ VERDETTO FINALE ($SG_NAME): ❌ TRAFFICO BLOCCATO (inbound e outbound)"
        SG_VALIDATION_RESULTS="${SG_VALIDATION_RESULTS}\n❌ $SG_NAME ($SG_ID): BLOCCATO"
        OVERALL_VERDICT="❌ BLOCCATO"
    fi
    
    echo ""
done

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# RIEPILOGO SECURITY GROUPS
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "📊 RIEPILOGO VALIDAZIONE SECURITY GROUPS"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo ""
echo "Source IP: ${SOURCE_IP}"
echo "Destination IP: ${DESTINATION_IP}"
echo ""
echo "Security Groups analizzati:"
echo -e "$SG_VALIDATION_RESULTS"
echo ""
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
echo "🎯 VERDETTO COMPLESSIVO: ${OVERALL_VERDICT}"
echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"

if [ "$OVERALL_VERDICT" == "❌ BLOCCATO" ]; then
    echo ""
    echo "💡 RACCOMANDAZIONI:"
    echo "   1. Aggiungi ${SOURCE_IP} (o il suo CIDR) alle regole inbound"
    echo "   2. Verifica che le regole outbound permettano risposta a ${SOURCE_IP}"
    echo "   3. Se usi Security Group references, verifica la catena di SG"
    echo ""
    echo "📝 Esempio comando per aggiungere regola inbound (porta 80):"
    echo "   aws ec2 authorize-security-group-ingress \\"
    echo "       --region ${REGION} \\"
    echo "       --group-id <SG_ID> \\"
    echo "       --protocol tcp \\"
    echo "       --port 80 \\"
    echo "       --cidr ${SOURCE_IP}/32"
fi

echo ""

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# FASE 3: Route Table Check
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

echo "========================================"
echo "FASE 3: Route Table Check"
echo "========================================"

ROUTE_TABLE_ID=$(aws ec2 describe-route-tables \
    --region "${REGION}" \
    --filters "Name=association.subnet-id,Values=${SUBNET_ID}" \
    --query 'RouteTables[0].RouteTableId' \
    --output text 2>/dev/null || echo "None")

if [ -z "$ROUTE_TABLE_ID" ] || [ "$ROUTE_TABLE_ID" == "None" ]; then
    ROUTE_TABLE_ID=$(aws ec2 describe-route-tables \
        --region "${REGION}" \
        --filters "Name=vpc-id,Values=${VPC_ID}" "Name=association.main,Values=true" \
        --query 'RouteTables[0].RouteTableId' \
        --output text)
    echo "Usando Main Route Table: $ROUTE_TABLE_ID"
else
    echo "Route Table: $ROUTE_TABLE_ID"
fi

echo ""
echo "Routes:"
aws ec2 describe-route-tables \
    --region "${REGION}" \
    --route-table-ids "${ROUTE_TABLE_ID}" \
    --query 'RouteTables[0].Routes[*].[DestinationCidrBlock,GatewayId,NatGatewayId,State]' \
    --output table

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# FASE 4: Network ACL Check
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

echo "========================================"
echo "FASE 4: Network ACL Check"
echo "========================================"

NACL_ID=$(aws ec2 describe-network-acls \
    --region "${REGION}" \
    --filters "Name=association.subnet-id,Values=${SUBNET_ID}" \
    --query 'NetworkAcls[0].NetworkAclId' \
    --output text)

echo "Network ACL: $NACL_ID"
echo ""
echo "INBOUND RULES:"
aws ec2 describe-network-acls \
    --region "${REGION}" \
    --network-acl-ids "${NACL_ID}" \
    --query 'NetworkAcls[0].Entries[?Egress==`false`].[RuleNumber,Protocol,RuleAction,CidrBlock,PortRange.From,PortRange.To]' \
    --output table

echo ""
echo "OUTBOUND RULES:"
aws ec2 describe-network-acls \
    --region "${REGION}" \
    --network-acl-ids "${NACL_ID}" \
    --query 'NetworkAcls[0].Entries[?Egress==`true`].[RuleNumber,Protocol,RuleAction,CidrBlock,PortRange.From,PortRange.To]' \
    --output table

# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
# FASE 5: Load Balancer Detection
# ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

echo "========================================"
echo "FASE 5: Load Balancer Detection"
echo "========================================"

if [[ $ENI_DESCRIPTION == *"ELB"* ]]; then
    echo "ENI associato a Load Balancer"
    echo "Description: $ENI_DESCRIPTION"
    
    # Extract LB name - cerca pattern tipo "app/my-alb-name/xxxxx"
    if [[ $ENI_DESCRIPTION =~ ([a-z]+)/([a-zA-Z0-9-]+)/([a-zA-Z0-9]+) ]]; then
        LB_TYPE="${BASH_REMATCH[1]}"
        LB_NAME="${BASH_REMATCH[2]}"
        
        echo "LB Type: $LB_TYPE"
        echo "LB Name: $LB_NAME"
        
        # Cerca Load Balancer per nome
        LB_ARN=$(aws elbv2 describe-load-balancers \
            --region "${REGION}" \
            --query "LoadBalancers[?LoadBalancerName=='${LB_NAME}'].LoadBalancerArn" \
            --output text 2>/dev/null || echo "")
        
        if [ -n "$LB_ARN" ]; then
            echo "Load Balancer ARN: $LB_ARN"
            
            echo ""
            echo "Load Balancer Details:"
            aws elbv2 describe-load-balancers \
                --region "${REGION}" \
                --load-balancer-arns "${LB_ARN}" \
                --query 'LoadBalancers[0].[LoadBalancerName,DNSName,State.Code,Type,Scheme]' \
                --output table
            
            # Verifica Connection Logs per entrambi ALB e NLB
            echo ""
            echo "Verifico Connection Logs (${LB_TYPE^^})..."
            
            CONNECTION_LOGS_ENABLED=$(aws elbv2 describe-load-balancer-attributes \
                --region "${REGION}" \
                --load-balancer-arn "${LB_ARN}" \
                --query "Attributes[?Key=='connection_logs.s3.enabled'].Value" \
                --output text)
            
            CONNECTION_LOGS_BUCKET=$(aws elbv2 describe-load-balancer-attributes \
                --region "${REGION}" \
                --load-balancer-arn "${LB_ARN}" \
                --query "Attributes[?Key=='connection_logs.s3.bucket'].Value" \
                --output text)
            
            CONNECTION_LOGS_PREFIX=$(aws elbv2 describe-load-balancer-attributes \
                --region "${REGION}" \
                --load-balancer-arn "${LB_ARN}" \
                --query "Attributes[?Key=='connection_logs.s3.prefix'].Value" \
                --output text)
            
            echo "Connection Logs Enabled: $CONNECTION_LOGS_ENABLED"
            
            if [ "$CONNECTION_LOGS_ENABLED" == "true" ]; then
                echo "Connection Logs abilitati per ${LB_TYPE^^}"
                echo "S3 Bucket: $CONNECTION_LOGS_BUCKET"
                echo "S3 Prefix: $CONNECTION_LOGS_PREFIX"
                
                # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
                # FASE 6: Connection Logs Analysis
                # ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━
                
                echo ""
                echo "========================================"
                echo "FASE 6: Connection Logs Analysis (${LB_TYPE^^})"
                echo "========================================"
                
                ACCOUNT_ID=$(aws sts get-caller-identity --query 'Account' --output text)
                CURRENT_DATE=$(date +%Y/%m/%d)
                
                # Costruisci S3 path gestendo prefix vuoto o non configurato
                if [ -n "$CONNECTION_LOGS_PREFIX" ] && [ "$CONNECTION_LOGS_PREFIX" != "None" ]; then
                    # Prefix configurato - includi prefix
                    S3_LOG_PREFIX="${CONNECTION_LOGS_PREFIX}/AWSLogs/${ACCOUNT_ID}/elasticloadbalancing/${REGION}/${CURRENT_DATE}/"
                else
                    # Prefix vuoto o non configurato - usa path standard senza prefix
                    S3_LOG_PREFIX="AWSLogs/${ACCOUNT_ID}/elasticloadbalancing/${REGION}/${CURRENT_DATE}/"
                fi
                
                echo "S3 Path: s3://${CONNECTION_LOGS_BUCKET}/${S3_LOG_PREFIX}"
                echo ""
                echo "Ultimi log files (oggi):"
                
                aws s3 ls "s3://${CONNECTION_LOGS_BUCKET}/${S3_LOG_PREFIX}" --recursive 2>/dev/null | tail -10 || echo "Nessun log trovato per oggi"
                
                echo ""
                echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                echo "📥 DOWNLOAD E ANALISI AUTOMATICA DEI LOGS"
                echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                echo ""
                
                # Crea directory temporanea
                LOG_DIR="/tmp/connection_logs_$$"
                mkdir -p "${LOG_DIR}"
                
                echo "📂 Directory temporanea: ${LOG_DIR}"
                echo ""
                echo "⏬ Scaricamento logs da S3 (ultimi 10 minuti)..."
                
                # Usa AWS CLI per scaricare solo file modificati negli ultimi 10 minuti
                # S3 sync con --size-only non funziona per time-based filtering
                # Quindi usiamo l'approccio list + filter + download
                
                CUTOFF_TIME=$(date -u -d '10 minutes ago' '+%Y-%m-%dT%H:%M:%S' 2>/dev/null || date -u -v-10M '+%Y-%m-%dT%H:%M:%S' 2>/dev/null)
                
                echo "🔍 Ricerca file modificati dopo: ${CUTOFF_TIME}"
                
                # Lista tutti i file con lastModified e filtra - usa json output per separare correttamente
                RECENT_FILES=$(aws s3api list-objects-v2 \
                    --bucket "${CONNECTION_LOGS_BUCKET}" \
                    --prefix "${S3_LOG_PREFIX}" \
                    --query "Contents[?LastModified>'${CUTOFF_TIME}'].Key" \
                    --output json 2>/dev/null | jq -r '.[]' 2>/dev/null)
                
                # Conta i file recenti trovati (ogni file su una riga)
                RECENT_COUNT=$(echo "$RECENT_FILES" | grep -c . || echo "0")
                
                if [ "$RECENT_COUNT" -eq 0 ] || [ -z "$RECENT_FILES" ]; then
                    echo "⚠️  Nessun file recente trovato negli ultimi 10 minuti"
                    echo "ℹ️  Provo a scaricare tutti i file di oggi..."
                    
                    # Fallback: scarica tutti i file di oggi
                    aws s3 cp "s3://${CONNECTION_LOGS_BUCKET}/${S3_LOG_PREFIX}" "${LOG_DIR}/" \
                        --recursive \
                        --quiet 2>/dev/null
                else
                    echo "✅ Trovati ${RECENT_COUNT} file recenti"
                    echo ""
                    
                    # Scarica solo i file recenti (usa while loop senza pipe per evitare subshell)
                    while IFS= read -r file; do
                        if [ -n "$file" ]; then
                            FILE_NAME=$(basename "$file")
                            echo "  ⬇ Downloading ${FILE_NAME}..."
                            aws s3 cp "s3://${CONNECTION_LOGS_BUCKET}/${file}" "${LOG_DIR}/${FILE_NAME}" 2>&1 | grep -v "^download:"
                            if [ -f "${LOG_DIR}/${FILE_NAME}" ]; then
                                echo "  ✅ Downloaded successfully"
                            else
                                echo "  ❌ Download failed"
                            fi
                        fi
                    done <<< "$RECENT_FILES"
                    
                    echo ""
                fi
                
                # Conta i file scaricati
                echo "📊 Verifica file scaricati..."
                FILE_COUNT=$(find "${LOG_DIR}" -type f 2>/dev/null | wc -l)
                echo "ℹ️  File trovati nella directory: ${FILE_COUNT}"
                echo ""
                
                if [ "$FILE_COUNT" -eq 0 ]; then
                    echo "⚠️  Nessun log file trovato per oggi (${CURRENT_DATE})"
                    echo ""
                    echo "💡 Suggerimenti:"
                    echo "   1. I logs potrebbero non essere ancora stati generati"
                    echo "   2. Verifica che ci sia stato traffico oggi"
                    echo "   3. Prova a cercare logs degli ultimi giorni:"
                    echo ""
                    echo "   # Ultimi 7 giorni"
                    for i in {1..7}; do
                        PAST_DATE=$(date -d "$i days ago" +%Y/%m/%d 2>/dev/null || date -v-${i}d +%Y/%m/%d 2>/dev/null)
                        if [ -n "$PAST_DATE" ]; then
                            PAST_PREFIX="${CONNECTION_LOGS_PREFIX:+${CONNECTION_LOGS_PREFIX}/}AWSLogs/${ACCOUNT_ID}/elasticloadbalancing/${REGION}/${PAST_DATE}/"
                            echo "   aws s3 ls s3://${CONNECTION_LOGS_BUCKET}/${PAST_PREFIX}"
                        fi
                    done
                else
                    echo "✅ Scaricati ${FILE_COUNT} file di log"
                    echo ""
                    echo "📦 Decompressione logs..."
                    
                    # Decomprimi tutti i file .gz
                    GZ_COUNT=$(find "${LOG_DIR}" -name "*.gz" | wc -l)
                    if [ "$GZ_COUNT" -gt 0 ]; then
                        gunzip "${LOG_DIR}"/*.gz 2>/dev/null
                        echo "✅ Decompressi ${GZ_COUNT} file"
                    else
                        echo "ℹ️  Nessun file compresso trovato"
                    fi
                    
                    echo ""
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo "🔍 ANALISI CONNESSIONI"
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo ""
                    
                    # Cerca connessioni dal SOURCE_IP
                    echo "1️⃣  Connessioni da ${SOURCE_IP}:"
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    
                    SOURCE_MATCHES=$(grep -h "${SOURCE_IP}" "${LOG_DIR}"/* 2>/dev/null | head -20)
                    
                    if [ -n "$SOURCE_MATCHES" ]; then
                        SOURCE_COUNT=$(grep -h "${SOURCE_IP}" "${LOG_DIR}"/* 2>/dev/null | wc -l)
                        echo "✅ Trovate ${SOURCE_COUNT} connessioni da ${SOURCE_IP}"
                        echo ""
                        echo "Prime 20 connessioni:"
                        echo "$SOURCE_MATCHES"
                    else
                        echo "❌ Nessuna connessione trovata da ${SOURCE_IP}"
                        echo ""
                        echo "⚠️  Possibili cause:"
                        echo "   - Il client non ha raggiunto il Load Balancer"
                        echo "   - Security Groups bloccano il traffico"
                        echo "   - Network ACL blocca il traffico"
                        echo "   - IP sorgente diverso da quello atteso"
                    fi
                    
                    echo ""
                    echo "2️⃣  Connessioni da ${SOURCE_IP} verso ${DESTINATION_IP}:"
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    
                    TARGET_MATCHES=$(grep -h "${SOURCE_IP}" "${LOG_DIR}"/* 2>/dev/null | grep "${DESTINATION_IP}" | head -20)
                    
                    if [ -n "$TARGET_MATCHES" ]; then
                        TARGET_COUNT=$(grep -h "${SOURCE_IP}" "${LOG_DIR}"/* 2>/dev/null | grep "${DESTINATION_IP}" | wc -l)
                        echo "✅ Trovate ${TARGET_COUNT} connessioni complete (${SOURCE_IP} → ${DESTINATION_IP})"
                        echo ""
                        echo "Prime 20 connessioni:"
                        echo "$TARGET_MATCHES"
                    else
                        echo "❌ Nessuna connessione trovata da ${SOURCE_IP} verso ${DESTINATION_IP}"
                        echo ""
                        if [ -n "$SOURCE_MATCHES" ]; then
                            echo "⚠️  Il client raggiunge il Load Balancer ma NON viene inoltrato al target!"
                            echo ""
                            echo "Possibili cause:"
                            echo "   - Target non è healthy (verifica Target Group health)"
                            echo "   - Security Group del target blocca traffico dal LB"
                            echo "   - Target non risponde sulla porta specificata"
                            echo "   - Network ACL blocca traffico tra LB e target"
                        fi
                    fi
                    
                    echo ""
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo "📊 STATISTICHE"
                    echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                    echo ""
                    
                    TOTAL_CONNECTIONS=$(cat "${LOG_DIR}"/* 2>/dev/null | wc -l)
                    UNIQUE_CLIENTS=$(cat "${LOG_DIR}"/* 2>/dev/null | awk '{print $2}' | cut -d':' -f1 | sort -u | wc -l)
                    
                    echo "Totale connessioni nei logs: ${TOTAL_CONNECTIONS}"
                    echo "Client unici: ${UNIQUE_CLIENTS}"
                    
                    if [ "$SOURCE_COUNT" -gt 0 ]; then
                        PERCENTAGE=$(awk "BEGIN {printf \"%.2f\", ($SOURCE_COUNT / $TOTAL_CONNECTIONS) * 100}")
                        echo "Percentuale traffico da ${SOURCE_IP}: ${PERCENTAGE}%"
                    fi
                fi
                
                echo ""
                echo "🧹 Pulizia file temporanei..."
                rm -rf "${LOG_DIR}"
                echo "✅ Directory temporanea rimossa"
                
                echo ""
                echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                echo "📋 FORMATO CONNECTION LOGS"
                echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
                echo ""
                if [ "$LB_TYPE" == "network" ]; then
                    echo "NLB Connection Log Fields:"
                    echo "  timestamp client:port target:port connection_id tcp_flags"
                    echo "  sent_bytes received_bytes connection_establishment_time"
                    echo "  connection_termination_time tls_cipher tls_protocol_version"
                    echo ""
                    echo "Esempio:"
                    echo "  2024-11-04T10:15:30.123456Z 10.0.1.50:54321 10.0.2.100:8000"
                    echo "  conn-abc123 SYN,ACK 1024 2048 150 500 ECDHE-RSA-AES128-GCM-SHA256 TLSv1.3"
                else
                    echo "ALB Connection Log Fields:"
                    echo "  timestamp client:port target:port connection_id"
                    echo "  sent_bytes received_bytes connection_duration"
                    echo ""
                    echo "Esempio:"
                    echo "  2024-11-04T10:15:30.123456Z 10.0.1.50:54321 10.0.2.100:3000"
                    echo "  conn-abc123 1024 2048 2.5"
                fi
                echo ""
                echo "━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━"
            else
                echo "❌ Connection Logs NON abilitati per ${LB_TYPE^^}"
                echo ""
                echo "📝 Per abilitare i Connection Logs:"
                echo ""
                echo "  # Step 1: Crea un S3 bucket per i logs (se non esiste)"
                echo "  aws s3 mb s3://my-loadbalancer-logs-bucket --region ${REGION}"
                echo ""
                echo "  # Step 2: Configura bucket policy per permettere scrittura da ELB"
                echo "  # Vedi: https://docs.aws.amazon.com/elasticloadbalancing/latest/application/enable-connection-logging.html"
                echo ""
                echo "  # Step 3: Abilita Connection Logs"
                echo "  aws elbv2 modify-load-balancer-attributes \\"
                echo "      --region ${REGION} \\"
                echo "      --load-balancer-arn ${LB_ARN} \\"
                echo "      --attributes \\"
                echo "          Key=connection_logs.s3.enabled,Value=true \\"
                echo "          Key=connection_logs.s3.bucket,Value=my-loadbalancer-logs-bucket \\"
                echo "          Key=connection_logs.s3.prefix,Value=connection-logs"
                echo ""
                echo "  ⚠️  Nota: Connection Logs supportati da:"
                echo "      - Application Load Balancer (ALB)"
                echo "      - Network Load Balancer (NLB)"
            fi
        else
            echo "Load Balancer non trovato con nome: $LB_NAME"
        fi
    else
        echo "Non riesco a estrarre nome Load Balancer dalla description"
    fi
else
    echo "ENI non associato a Load Balancer"
fi

echo ""
echo "========================================"
echo "Analisi completata!"
echo "========================================"
echo ""
echo "RIEPILOGO:"
echo "  ENI ID: $ENI_ID"
echo "  VPC ID: $VPC_ID"
echo "  Subnet ID: $SUBNET_ID"
echo "  Route Table: $ROUTE_TABLE_ID"
echo "  Network ACL: $NACL_ID"
echo "  Security Groups: $SECURITY_GROUP_IDS"
echo ""
echo "Verifica manualmente:"
echo "  1. Security Groups permettono traffico da ${SOURCE_IP}"
echo "  2. Network ACL permette traffico da ${SOURCE_IP} (inbound e outbound)"
echo "  3. Route Table ha route corretta per raggiungere ${SOURCE_IP}"
echo "  4. Se Load Balancer, verifica Target Groups sono healthy"
