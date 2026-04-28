#!/bin/bash
# =====================================================
# RHOCP Cluster Health Check Script - CSV Report
# =====================================================

CLUSTER_URL="https://api.dc.example.com:6443"
USER="clusteradmin"
PASS="password"

TS=$(date +%F_%H-%M-%S)
REPORT_CSV="/tmp/rhocp_cluster_health_report_${TS}.csv"
ARTIFACTS="/tmp/rhocp_cluster_health_artifacts_${TS}.txt"
oc_version=$(oc version | grep "Server" | awk '{print $3}')

# CSV Header
echo "Check Description,Status,Health Check Component & Commands,Expected Output" > $REPORT_CSV

# Artifact Header
echo "=====================================================" > $ARTIFACTS
echo "   RHOCP Cluster Health Check Artifacts - $TS" >> $ARTIFACTS
echo "=====================================================" >> $ARTIFACTS
echo "" >> $ARTIFACTS

# ------------------------------------------------------
# Function for running checks
# $1 = description
# $2 = command
# $3 = expected output
# $4 = special type (optional: "ceph" / "threshold" / "operators" / "pods_status" / "clusterversion_status")
# ------------------------------------------------------
run_check() {
  local desc="$1"
  local cmd="$2"
  local expected="$3"
  local type="$4"

  echo "---- $desc ----" >> $ARTIFACTS
  echo "Command: $cmd" >> $ARTIFACTS
  output=$(eval "$cmd" 2>&1)
  echo "$output" >> $ARTIFACTS
  echo "" >> $ARTIFACTS

  local status="OK"

  if [ "$type" == "ceph" ]; then
      # Ceph cluster health from rook - get exact HEALTH_* status
      ceph_health=$(echo "$output" | grep -o "HEALTH_[A-Z]*" | head -1)
      ceph_health="${ceph_health:-HEALTH_ERR}"  # fallback if parsing fails

      # Map Ceph status to CSV Status
      case "$ceph_health" in
          HEALTH_OK)
              status="OK"
              ;;
          HEALTH_WARN)
              status="WARN"
              ;;
          HEALTH_ERR)
              status="ERROR"
              ;;
          *)
              status="ERROR"
              ;;
      esac

  elif [ "$type" == "threshold" ]; then
      # CPU/Memory threshold check (75%)
      if echo "$output" | awk '{
          gsub(/%/,"",$2); gsub(/%/,"",$4);
          if($2>75 || $4>75) exit 1
      }'; then
          status="OK"
      else
          status="NOK"
      fi

  elif [ "$type" == "vms_status" ]; then
      total_vms=$(echo "$output" | awk 'NR>1 {print $4}' | wc -l)
      running_vms=$(echo "$output" | awk 'NR>1 {if($4=="Running") run++} END{print run+0}')
      stopped_vms=$((total_vms - running_vms))
      status="Running:$running_vms Stopped:$stopped_vms"


  elif [ "$type" == "operators" ]; then
      if echo "$output" | awk 'NR>1 {avail=$3; prog=$4; if(avail!="True" || prog!="False"){exit 1}}'; then
          status="OK"
      else
          status="NOK"
      fi

  elif [ "$type" == "pods_status" ]; then
      total_pods=$(echo "$output" | awk 'NR>1 {print $4}' | wc -l)
      ok_pods=$(echo "$output" | awk 'NR>1 {if($4=="Running" || $4=="Completed") ok++} END{print ok+0}')
      notok_pods=$((total_pods - ok_pods))
      status="OK:$ok_pods NotOK:$notok_pods"

  elif [ "$type" == "clusterversion_status" ]; then
      if echo "$output" | awk 'NR>1 {avail=$3; if(avail=="True"){ok=1}else{ok=0}} END{exit !ok}'; then
          status="OK"
      else
          status="NOK"
      fi

  else
      # Generic status detection
      if echo "$output" | grep -qiE "error|fail|not ready|CrashLoopBackOff|Degraded|Unavailable"; then
          status="NOK"
      elif echo "$output" | grep -qiE "warn|pending|progressing"; then
          status="WARN"
      else
          status="OK"
      fi
  fi

  echo "\"$desc\",$status,\"$cmd\",\"$expected\"" >> $REPORT_CSV
}

# ------------------------------------------------------
# Login to Cluster (only artifacts)
# ------------------------------------------------------
echo "---- Cluster Login ----" >> $ARTIFACTS
if ! oc login $CLUSTER_URL -u $USER -p $PASS --insecure-skip-tls-verify >> $ARTIFACTS 2>&1; then
  echo "Cluster login failed! Exiting." | tee -a $ARTIFACTS
  exit 1
fi
echo "" >> $ARTIFACTS

# ------------------------------------------------------
# Health Checks
# ------------------------------------------------------
run_check "Cluster Version" "oc version" "$oc_version"
run_check "Overall Cluster Status" "oc get clusterversion" "Cluster should be Available=True" "clusterversion_status"
run_check "Nodes Status" "oc get nodes -o wide" "All nodes should be Ready"
run_check "Node Resource Utilization" "oc adm top nodes --no-headers" "CPU/Memory usage < 75%" "threshold"
run_check "Pods Status (All NS)" "oc get pods -A" "All pods should be Running/Completed" "pods_status"
run_check "Pod Resource Utilization" "oc adm top pods -A --no-headers" "CPU/Memory usage < 75%" "threshold"
run_check "Storage Cluster" "oc get storagecluster -n openshift-storage" "Storage cluster should be healthy"
run_check "Ceph Cluster Health" \
"oc -n openshift-storage rsh \$(oc -n openshift-storage get pod -l app=rook-ceph-tools -o name | head -1) ceph status" \
"Ceph health should be HEALTH_OK" \
"ceph"
run_check "Available Storage Capacity" "oc -n openshift-storage rsh \$(oc -n openshift-storage get pod -l app=rook-ceph-tools -o name | head -1) ceph df" "Sufficient free space available"
run_check "Cluster Network" "oc get network cluster -o yaml" "Cluster network configuration should be correct"
run_check "Recent Cluster Events" "oc get events -A --sort-by=.metadata.creationTimestamp | tail -20" "No critical/warning events should be recent"
run_check "Projects" "oc get projects" "Projects should be listed"
run_check "Cluster Operators" "oc get co" "All operators should be Available=True, Progressing=False" "operators"
run_check "Ingress Controller" "oc get ingresscontroller -n openshift-ingress-operator" "Ingress should be Available"
run_check "Cluster Config" "oc get cm -n openshift-config" "Cluster config maps should be retrievable"
run_check "Virtual Machines (CNV)" "oc get vms -A --no-headers" "VMs (if CNV enabled) should be Running" "vms_status"

# ------------------------------------------------------
# Append Summary Row
# ------------------------------------------------------
total=$(tail -n +2 "$REPORT_CSV" | wc -l)
ok=$(grep -c ",OK," "$REPORT_CSV")
warn=$(grep -c ",WARN," "$REPORT_CSV")
nok=$(grep -c ",NOK," "$REPORT_CSV")
error=$(grep -c ",ERROR," "$REPORT_CSV")
pod_counts=$(grep ",OK:" "$REPORT_CSV"| awk -F',' '{print $2}')
vm_counts=$(grep ",Running:" "$REPORT_CSV"| awk -F',' '{print $2}')
echo "\"Summary\",\"Total: $total | OK: $ok | WARN: $warn | NOK: $nok | ERROR: $error | POD Counts: $pod_counts | VMs: $vm_counts\",\"N/A\",\"Overall health summary\"" >> $REPORT_CSV

# ------------------------------------------------------
# Footer
echo "=====================================================" >> $ARTIFACTS
echo "Report Generated (CSV): $REPORT_CSV" >> $ARTIFACTS
echo "Artifacts Saved        : $ARTIFACTS" >> $ARTIFACTS
echo "=====================================================" >> $ARTIFACTS

echo "✅ Health check completed!"
echo "CSV Report   : $REPORT_CSV"
echo "Artifacts    : $ARTIFACTS"
