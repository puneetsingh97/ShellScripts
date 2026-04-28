#!/bin/bash

OUTFILE="/home/user/ocp_reports/npm_cluster_hc_report_$(date +%F_%H%M).csv"
export KUBECONFIG=/home/user/.kube/config
PATH=/usr/bin:/usr/local/bin:/bin

API="https://api.example.com:6443"
USER="user"
PASS="password"
oc login "$API" -u "$USER" -p "$PASS" --insecure-skip-tls-verify &>/dev/null || exit 1

mkdir -p /home/user/ocp_reports

########################################
# MASTER NODES HEALTH
########################################
oc get nodes --no-headers | grep masts | awk '{print "MASTER,"$1","$2","""}' >> "$OUTFILE"

########################################
# WORKER NODES HEALTH
########################################
oc get nodes --no-headers | grep works | awk '{print "WORKER,"$1","$2","""}' >> "$OUTFILE"

########################################
# WORKER NODES HEALTH
########################################
oc get co --no-headers | awk '{print "OPERATOR,"$1","$5","""}' >> "$OUTFILE"

########################################
# ETCD PODS
########################################
oc get pods -n openshift-etcd | awk 'NR>1 {print "ETCD POD,"$1","$3","""}' >> "$OUTFILE"

########################################
# ETCD PODS
########################################
ls -lrth /etcd_backup | tail -n1 | awk '{print "ETCD BACKUP,LATEST FILES,"$9}' >> "$OUTFILE"

########################################
# ETCD ENDPOINT HEALTH
########################################
oc get pods -n openshift-etcd -o name | grep '^pod/etcd-' | grep -v guard | while read p; do
    STATUS=$(oc exec -n openshift-etcd $p -c etcd -- etcdctl endpoint health 2>/dev/null | awk -F',' '{print $2}' | xargs)
    echo "ETCD ENDPOINT,$p,$STATUS," >> "$OUTFILE"
done

########################################
# API HEALTH
########################################
API_STATUS=$(curl -k -s https://api.npmahm416.vodafoneidea.com:6443/healthz)
echo "API,$API_STATUS,," >> "$OUTFILE"

########################################
# NODE UTILIZATION
########################################
oc adm top nodes --no-headers | awk '{print "NODE UTIL,"$1","$3","$5}' >> "$OUTFILE"

########################################
# NODE NTP SYNC STATUS
########################################
oc get nodes -o name | sed 's|node/||' | while read node; do
  status=$(oc debug node/$node -- chroot /host timedatectl 2>/dev/null | awk -F: '/System clock synchronized/ {gsub(/ /,"",$2); print $2}')
  [ "$status" = "yes" ] && state="Active" || state="Not_Synced"
  echo "NTP SYNC STATUS,$node,$state"
done  >> "$OUTFILE"

########################################
# NODE NIC STATUS
########################################
oc get nodes -l node-role.kubernetes.io/worker -o name | sed 's|node/||' | while read node; do
  oc debug node/$node -- chroot /host bash -c '
    for i in $(ls /sys/class/net | grep -v lo); do
      state=$(cat /sys/class/net/$i/operstate 2>/dev/null)
      rx_err=$(cat /sys/class/net/$i/statistics/rx_errors 2>/dev/null)
      tx_err=$(cat /sys/class/net/$i/statistics/tx_errors 2>/dev/null)
      echo "NIC STATUS,'"$node"',$i,$state,RX_Errors=$rx_err,TX_Errors=$tx_err"
    done
  ' 2>/dev/null
done >>  "$OUTFILE"

########################################
# VMS
########################################
oc get vm -A | awk 'NR>1 {print "VM,"$2","$3","$4}' >> "$OUTFILE"

TOTAL_VMS=$(oc get vm -A --no-headers | wc -l)
RUNNING_VMS=$(oc get vm -A | grep Running | wc -l)
NOT_RUNNING_VMS=$(oc get vm -A | grep -v Running | wc -l)
ERROR_VMS=$(oc get pods -A | egrep -i 'ImagePull|ErrImagePull|BackOff' | wc -l)

echo "VM SUMMARY,TOTAL-$TOTAL_VMS,RUNNING-$RUNNING_VMS,NOT RUNNING-$NOT_RUNNING_VMS,ERROR-$ERROR_VMS" >> "$OUTFILE"
#echo "VM SUMMARY,RUNNING,$RUNNING_VMS," >> "$OUTFILE"
#echo "VM SUMMARY,NOT RUNNING,$NOT_RUNNING_VMS," >> "$OUTFILE"
#echo "VM SUMMARY,ERROR,$ERROR_VMS," >> "$OUTFILE"

########################################
# SNAPSHOTS
########################################

oc get vmsnapshots --all-namespaces --no-headers | awk '{print "SNAPSHOTS,"$1","$2","$4","$7}' >> "$OUTFILE"
oc get vmsnapshots --all-namespaces --no-headers | awk '$7 ~ /^[3-9]d/ || $7 ~ /^[1-9][0-9]+d/' | awk '{print "SNAPSHOTS>3DAYS,"$1","$2","$4","$7}' >> "$OUTFILE"
oc get vmsnapshots --all-namespaces --no-headers | awk '{print $1}' | sort | uniq -c | awk '{print "SNAPSHOT COUNTS,"$2","$1}' >> "$OUTFILE"
########################################
# CEPH STATUS
########################################

CEPH_HEALTH=$(oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph -s | grep health: | awk -F': ' '/health/ {print $2}')
TOTAL_OSD=$(oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd ls | wc -l)
OSD_IN=$(oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd dump | grep " in " | wc -l)
OSD_UP=$(oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd dump | grep " up " | wc -l)
OSD_DOWN=$(oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph osd dump | grep " down " | wc -l)
UTIL=$(oc -n openshift-storage exec deploy/rook-ceph-tools -- ceph df | grep TOTAL | awk '{print $10}')

echo "CEPH,HEALTH,$CEPH_HEALTH," >> "$OUTFILE"
echo "CEPH_OSDs,TOTAL-$TOTAL_OSD,IN-$OSD_IN,UP-$OSD_UP,DOWN-$OSD_DOWN" >> "$OUTFILE"
#echo "CEPH,OSD_IN,$OSD_IN," >> "$OUTFILE"
#echo "CEPH,OSD_UP,$OSD_UP," >> "$OUTFILE"
#echo "CEPH,OSD_DOWN,$OSD_DOWN," >> "$OUTFILE"
echo "CEPH,UTILIZATION,$UTIL," >> "$OUTFILE"


########################################
# CEPH LOGS
########################################

for pod in $(oc get pods -n openshift-storage -o name | grep -E 'rook-ceph-osd-[0-9]+-'); do
  osd_id=$(echo $pod | sed -E 's/.*osd-([0-9]+)-.*/\1/')
  count_slow=$(oc logs -n openshift-storage -c osd $pod 2>/dev/null | grep -i "slow request" | wc -l)
  count_blocked=$(oc logs -n openshift-storage -c osd $pod 2>/dev/null | grep -i "blocked" | wc -l)
  count_waiting=$(oc logs -n openshift-storage -c osd $pod 2>/dev/null | grep -i "waiting" | wc -l)
  echo "OSD_LOGS,osd$osd_id,$count_slow Slow,$count_blocked Blocked,$count_waiting Waiting" >> "$OUTFILE"
done


########################################
# DONE
########################################
echo "Health Check Report Generated: $OUTFILE"

cd /home/user/ocp_reports
find /home/user/ocp_reports -type f -mtime +7 -delete
