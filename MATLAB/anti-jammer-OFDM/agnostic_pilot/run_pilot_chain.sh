#!/bin/bash
# Protocol-agnostic pilot: run shards one after another in a batch MATLAB.
# usage: run_pilot_chain.sh kind:array:index ...   kind = steady (index = snr_index) or onset (cell_index)
# Start four chains at most (memory: 4 batch MATLABs is this machine's limit).
cd "$(dirname "$0")"
mkdir -p results/logs
for job in "$@"; do
  IFS=: read -r kind a i <<< "$job"
  /d/MATLAB/bin/matlab.exe -batch "agnostic_${kind}_shard($a, $i)" > "results/logs/${kind}_${a}_${i}.log" 2>&1
  echo "$(date '+%F %T') $kind $a:$i exit $?" >> results/logs/chains.log
done
