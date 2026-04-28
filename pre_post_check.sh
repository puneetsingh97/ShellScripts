#!/bin/bash
OUTPUT="linux_Pre_Post_$(date +%F).txt"

hostname >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
hostname -I | awk "{print \$1}" >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
cat /etc/os-release | grep PRETTY_NAME | cut -d= -f2 | tr -d "\"" >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
uname -r >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
lscpu | grep "Model name" | cut -d: -f2 | xargs >> $OUTPUT >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
free -g >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
lsblk -o NAME,SIZE,TYPE >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
cat /etc/resolv.conf | grep nameserver >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
rpm -qa | wc -l >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
systemctl list-units --type=service --state=running >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
ss -tulnp >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
crontab -l >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
mount >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT
df -h --output=source,pcent >> $OUTPUT
echo "++++++++++++++++++++++++++++++++++++++++++++++++" >> $OUTPUT

echo "Check completed. Output in $OUTPUT"
