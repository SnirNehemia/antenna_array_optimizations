#!/bin/bash
# Gating study (2026-12-13): run gating_shard jobs one after another in a batch MATLAB.
# usage: run_gating_chain.sh array:study:cell ...   Start four chains at most (memory).
cd "$(dirname "$0")"
mkdir -p results/logs
for job in "$@"; do
  IFS=: read -r a s c <<< "$job"
  /d/MATLAB/bin/matlab.exe -batch "gating_shard($a, '$s', $c)" > "results/logs/gating_${a}_${s}_${c}.log" 2>&1
  rc=$?
  echo "$(date '+%F %T') gating $a:$s:$c exit $rc" >> results/logs/gating_chains.log
done
