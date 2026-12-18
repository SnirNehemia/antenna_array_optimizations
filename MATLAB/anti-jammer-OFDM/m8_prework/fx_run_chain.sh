#!/bin/bash
# [M8-PRE fixes] Run the lines of a job file one after another, each in its own batch MATLAB (R2026a),
# logging each line's exit code. A line may hold several shard calls separated by ';'.
# usage: fx_run_chain.sh <chain name> <job file>      Start four chains at most (memory).
cd "$(dirname "$0")"
mkdir -p results/logs
chain="$1"; file="$2"; n=0
while IFS= read -r job; do
  n=$((n + 1))
  [ -z "$job" ] && continue
  /d/MATLAB/bin/matlab.exe -batch "$job" > "results/logs/fx_${chain}_${n}.log" 2>&1
  rc=$?
  echo "$(date '+%F %T') $chain line $n exit $rc: $job" >> results/logs/fx_chains.log
done < "$file"
echo "$(date '+%F %T') $chain DONE" >> results/logs/fx_chains.log
