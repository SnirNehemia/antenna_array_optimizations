#!/bin/bash
# [M8-PRE] Run MATLAB jobs one after another in a batch MATLAB (R2026a), logging each exit code.
# usage: run_chain.sh <chain name> "<matlab expression>" ...   Start four chains at most (memory).
# example: run_chain.sh c1 "w12_shard(1, 'onset', 7)" "w12_steady_shard(1, 2)"
cd "$(dirname "$0")"
mkdir -p results/logs
chain="$1"; shift
for job in "$@"; do
  tag=$(echo "$job" | tr -c 'A-Za-z0-9_\n' '_')
  /d/MATLAB/bin/matlab.exe -batch "$job" > "results/logs/${tag}.log" 2>&1
  rc=$?
  echo "$(date '+%F %T') $chain $job exit $rc" >> results/logs/chains.log
done
echo "$(date '+%F %T') $chain DONE" >> results/logs/chains.log
