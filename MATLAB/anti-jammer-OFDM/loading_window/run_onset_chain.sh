#!/bin/bash
# E3 onset: run loading_onset_shard(array, cell) one after another in a batch MATLAB.
# usage: run_onset_chain.sh array:cell array:cell ...   (start four chains at most)
cd "$(dirname "$0")"
mkdir -p results/onset
for job in "$@"; do
  a=${job%%:*}; c=${job##*:}
  /d/MATLAB/bin/matlab.exe -batch "loading_onset_shard($a, $c)" > "results/onset/shard_${a}_${c}.log" 2>&1
  echo "shard $a:$c exit $?" >> results/onset/chains.log
done
