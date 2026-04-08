# Feature Request: Add Connection Logs Analysis to Network Troubleshooting Agent

## Summary

Add automated Connection Logs analysis to the agent. When Connection Logs are detected as enabled on ALB/NLB, the agent should download, decompress, and analyze logs to verify connectivity from SOURCE_IP to DESTINATION_IP.

## Current State

The agent currently:
- Detects if Connection Logs are enabled (ALB/NLB)
- Retrieves S3 bucket and prefix configuration

Missing:
- Automatic download and analysis of logs
- Diagnostic output based on findings

## Expected Behavior

When Connection Logs are enabled, the agent should:
1. Download logs from S3 (last hour)
2. Decompress .gz files
3. Search for connections from SOURCE_IP
4. Filter connections reaching DESTINATION_IP
5. Provide diagnostic output
6. Clean up temp files

### Step 1: Construct S3 Path

Handle empty prefix to avoid double-slash in path:

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query 'Account' --output text)
CURRENT_DATE=$(date +%Y/%m/%d)

if [ -n "$CONNECTION_LOGS_PREFIX" ] && [ "$CONNECTION_LOGS_PREFIX" != "None" ]; then
    S3_LOG_PREFIX="${CONNECTION_LOGS_PREFIX}/AWSLogs/${ACCOUNT_ID}/elasticloadbalancing/${REGION}/${CURRENT_DATE}/"
else
    S3_LOG_PREFIX="AWSLogs/${ACCOUNT_ID}/elasticloadbalancing/${REGION}/${CURRENT_DATE}/"
fi
```

### Step 2: Download Only Recent Logs (Last Hour)

Filter and download only logs from the last hour using time-based filtering:

```bash
LOG_DIR="/tmp/connection_logs_$$"
mkdir -p "${LOG_DIR}"

# Calculate cutoff time (1 hour ago)
CUTOFF_TIME=$(date -u -d '1 hour ago' '+%Y-%m-%dT%H:%M:%S' 2>/dev/null || date -u -v-1H '+%Y-%m-%dT%H:%M:%S' 2>/dev/null)

echo "Searching for files modified after: ${CUTOFF_TIME}"

# List and filter files by LastModified timestamp
RECENT_FILES=$(aws s3api list-objects-v2 \
    --bucket "${CONNECTION_LOGS_BUCKET}" \
    --prefix "${S3_LOG_PREFIX}" \
    --query "Contents[?LastModified>'${CUTOFF_TIME}'].Key" \
    --output json 2>/dev/null | jq -r '.[]' 2>/dev/null)

# Count recent files
RECENT_COUNT=$(echo "$RECENT_FILES" | grep -c . || echo "0")

if [ "$RECENT_COUNT" -eq 0 ] || [ -z "$RECENT_FILES" ]; then
    echo "No recent files found in last hour"
    # Fallback: download all files from today
    aws s3 cp "s3://${CONNECTION_LOGS_BUCKET}/${S3_LOG_PREFIX}" "${LOG_DIR}/" --recursive --quiet 2>/dev/null
else
    echo "Found ${RECENT_COUNT} recent files"
    
    # Download only recent files
    while IFS= read -r file; do
        if [ -n "$file" ]; then
            FILE_NAME=$(basename "$file")
            echo "Downloading ${FILE_NAME}..."
            aws s3 cp "s3://${CONNECTION_LOGS_BUCKET}/${file}" "${LOG_DIR}/${FILE_NAME}" 2>&1 | grep -v "^download:"
        fi
    done <<< "$RECENT_FILES"
fi

# Decompress all .gz files
gunzip "${LOG_DIR}"/*.gz 2>/dev/null
```

### Step 3: Analyze Connections

Two-level analysis:

```bash
# Level 1: Check if SOURCE_IP reaches Load Balancer
SOURCE_MATCHES=$(grep -h "${SOURCE_IP}" "${LOG_DIR}"/* 2>/dev/null)
SOURCE_COUNT=$(echo "$SOURCE_MATCHES" | grep -c "." || echo "0")

if [ "$SOURCE_COUNT" -eq 0 ]; then
    echo "No connections found from ${SOURCE_IP}"
    echo "Possible causes: Security Groups, NACLs, wrong IP"
    exit 1
fi

# Level 2: Check if traffic reaches DESTINATION_IP
TARGET_MATCHES=$(echo "$SOURCE_MATCHES" | grep "${DESTINATION_IP}")
TARGET_COUNT=$(echo "$TARGET_MATCHES" | grep -c "." || echo "0")

if [ "$TARGET_COUNT" -eq 0 ]; then
    echo "Client reaches LB but traffic NOT forwarded to target"
    echo "Possible causes: Unhealthy target, Target SG, wrong port"
    exit 1
fi

echo "Found ${TARGET_COUNT} connections: ${SOURCE_IP} -> ${DESTINATION_IP}"
```

### Step 4: Cleanup

```bash
rm -rf "${LOG_DIR}"
```

## Connection Log Format

**ALB/NLB Format:**
```
timestamp client:port target:port connection_id sent_bytes received_bytes duration
```

**Example:**
```
2025-11-04T10:15:30.123456Z 10.0.1.50:54321 10.0.2.100:8000 conn-abc123 1024 2048 2.5
```

## Expected Diagnostic Output

**Scenario 1: Success**
```
Found 127 connections: 10.0.1.50 -> 10.0.2.100
```

**Scenario 2: Client cannot reach LB**
```
No connections found from 10.0.1.50
Possible causes: Security Groups, NACLs, wrong IP
```

**Scenario 3: LB not forwarding to target**
```
Client reaches LB but traffic NOT forwarded to target
Possible causes: Unhealthy target, Target SG, wrong port
```

## Testing

```bash
# Manual test with time-based filtering
BUCKET="my-logs-bucket"
PREFIX="connection-logs"
ACCOUNT_ID="123456789012"
REGION="eu-central-1"
DATE=$(date +%Y/%m/%d)
SOURCE_IP="10.0.1.50"
DEST_IP="10.0.2.100"

# Build S3 path
if [ -n "$PREFIX" ]; then
    S3_PATH="${PREFIX}/AWSLogs/${ACCOUNT_ID}/elasticloadbalancing/${REGION}/${DATE}/"
else
    S3_PATH="AWSLogs/${ACCOUNT_ID}/elasticloadbalancing/${REGION}/${DATE}/"
fi

# Calculate cutoff time (1 hour ago)
CUTOFF_TIME=$(date -u -d '1 hour ago' '+%Y-%m-%dT%H:%M:%S')

# List recent files
RECENT_FILES=$(aws s3api list-objects-v2 \
    --bucket "${BUCKET}" \
    --prefix "${S3_PATH}" \
    --query "Contents[?LastModified>'${CUTOFF_TIME}'].Key" \
    --output json | jq -r '.[]')

# Download recent files
mkdir -p /tmp/test_logs
echo "$RECENT_FILES" | while IFS= read -r file; do
    if [ -n "$file" ]; then
        aws s3 cp "s3://${BUCKET}/${file}" /tmp/test_logs/
    fi
done

# Decompress and analyze
gunzip /tmp/test_logs/*.gz
grep "${SOURCE_IP}" /tmp/test_logs/* | grep "${DEST_IP}"
rm -rf /tmp/test_logs
```

