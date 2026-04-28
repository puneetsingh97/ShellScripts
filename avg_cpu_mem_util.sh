#!/bin/bash

# Shell scripts fetch the cpu mem utilization - Collects average CPU and Memory utilization over samples
# Duration and interval for sampling
SAMPLES=5
INTERVAL=1

echo "Collecting average CPU and Memory utilization over $SAMPLES samples..."

# CPU Calculation using mpstat
if ! command -v mpstat &> /dev/null; then
    echo "mpstat not found! Please install sysstat package."
    exit 1
fi

# Memory Calculation using free
if ! command -v free &> /dev/null; then
    echo "free command not found!"
    exit 1
fi

# Collect CPU idle values over samples
CPU_IDLE_SUM=0
for ((i=1; i<=SAMPLES; i++)); do
    IDLE=$(mpstat 1 1 | awk '/Average:/ && $12 ~ /[0-9.]+/ { print $12 }')
    CPU_IDLE_SUM=$(echo "$CPU_IDLE_SUM + $IDLE" | bc)
done

CPU_IDLE_AVG=$(echo "scale=2; $CPU_IDLE_SUM / $SAMPLES" | bc)
CPU_UTIL_AVG=$(echo "scale=2; 100 - $CPU_IDLE_AVG" | bc)

# Memory calculation (single snapshot)
MEM_TOTAL=$(free -m | awk '/Mem:/ {print $2}')
MEM_USED=$(free -m | awk '/Mem:/ {print $3}')
MEM_UTIL=$(echo "scale=2; $MEM_USED * 100 / $MEM_TOTAL" | bc)

echo ""
echo "========= Average Utilization ========="
echo "Average CPU Utilization : $CPU_UTIL_AVG %"
echo "Average Memory Utilization : $MEM_UTIL %"

