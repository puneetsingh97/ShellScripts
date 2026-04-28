#!/bin/bash

SERVER_LIST="servers.txt"
SSH_USER="user"
SSH_PASS="password"
OUTPUT_FILE="user_access_report_$(date +%F).csv"


PARALLEL_JOBS=10

echo "Server,Hostname,Username,UID,User_Type,Sudo_Access,Passwordless_Sudo,Last_Login" > "$OUTPUT_FILE"

audit_server() {

SERVER=$1

RESULT=$(sshpass -p "$SSH_PASS" ssh -o StrictHostKeyChecking=no -o ConnectTimeout=5 ${SSH_USER}@${SERVER} '
HOST=$(hostname)

while IFS=: read USER x UID x x HOME SHELL
do

USER_TYPE="Normal_User"
SUDO="NO"
NOPASSWD="NO"

if [ "$UID" -eq 0 ]; then
USER_TYPE="Root_User"
elif [ "$UID" -lt 1000 ]; then
USER_TYPE="System_User"
fi

SUDO_INFO=$(sudo -l -U "$USER" 2>/dev/null)

echo "$SUDO_INFO" | grep -q "may run" && SUDO="YES"
echo "$SUDO_INFO" | grep -q "NOPASSWD" && NOPASSWD="YES"

LASTLOGIN=$(lastlog -u "$USER" | awk "NR==2 {print \$4,\$5,\$6,\$7}")

echo "'$SERVER',$HOST,$USER,$UID,$USER_TYPE,$SUDO,$NOPASSWD,$LASTLOGIN"

done < /etc/passwd
' 2>/dev/null)

if [ -z "$RESULT" ]; then
echo "$SERVER,UNREACHABLE,N/A,N/A,N/A,N/A,N/A,N/A"
else
echo "$RESULT"
fi
}

export -f audit_server
export SSH_USER SSH_PASS

cat "$SERVER_LIST" | xargs -I {} -P $PARALLEL_JOBS bash -c 'audit_server "$@"' _ {} >> "$OUTPUT_FILE"

echo "======================================="
echo "Audit Completed"
echo "Report saved to: $OUTPUT_FILE"
echo "======================================="
