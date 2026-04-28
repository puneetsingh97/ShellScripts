#!/bin/bash

USER="user"
PASS="password"
SERVERLIST="iplist.txt"
OUTPUT="login_$(date +%d-%m-%Y_%H%M).csv"

#echo "Server,Status" > "$OUTPUT"

#while IFS= read -r server
#do
#    if [ -z "$server" ]; then
#        continue
#    fi
#
#    sshpass -p "$PASS" ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 "$USER@$server" "exit" >/dev/null 2>&1
#
#    if [ $? -eq 0 ]; then
#        echo "$server,Success" >> "$OUTPUT"
#    else
#        echo "$server,Failed" >> "$OUTPUT"
#    fi
#done < "$SERVERLIST"
#
#echo "✅ SSH check completed. Results saved in $OUTPUT"


echo "Server,Status" > "$OUTPUT"

# Open file descriptor 3 for reading
exec 3< "$SERVERLIST"

while IFS= read -r server <&3
do
    if [ -z "$server" ]; then
        continue
    fi

    sshpass -p "$PASS" ssh -o StrictHostKeyChecking=no -o ConnectTimeout=10 "$USER@$server" "exit" >/dev/null 2>&1

    if [ $? -eq 0 ]; then
        echo "$server,Success" >> "$OUTPUT"
    else
        echo "$server,Failed" >> "$OUTPUT"
    fi
done

# Close FD
exec 3<&-

echo "✅ SSH check completed. Results saved in $OUTPUT"
