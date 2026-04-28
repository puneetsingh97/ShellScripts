#!/bin/bash
# Copt file to multiple server IP containing in serverlist.txt

SERVER_LIST="serverlist.txt"
USER="root"
PASSWORD="password"
SOURCE_FILE="/home/user/local_rhel9.repo"
DEST_PATH="/path/to/file"

LOG_FILE="./copy_summary.log"

> "$LOG_FILE"

# Ensure file exists
if [[ ! -f "$SOURCE_FILE" ]]; then
    echo "❌ Source file $SOURCE_FILE not found!"
    exit 1
fi

# Remove Windows carriage returns if file was edited on Windows
sed -i 's/\r$//' "$SERVER_LIST"

# Read servers into an array
mapfile -t SERVERS < "$SERVER_LIST"

for SERVER in "${SERVERS[@]}"; do
    [[ -z "$SERVER" || "$SERVER" =~ ^# ]] && continue

    echo "===== Copying to $SERVER ====="

    sshpass -p "$PASSWORD" scp -o StrictHostKeyChecking=no -o ConnectTimeout=10 \
        "$SOURCE_FILE" "$USER@$SERVER:$DEST_PATH"

    if [[ $? -eq 0 ]]; then
        echo "SUCCESS: Copied to $SERVER" | tee -a "$LOG_FILE"
    else
        echo "FAILED: Could not copy to $SERVER" | tee -a "$LOG_FILE"
    fi
done

echo "✅ Copy operation finished. See $LOG_FILE for results."
