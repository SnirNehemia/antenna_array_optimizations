#!/bin/bash
# usage: run_chain.sh idx1 idx2 ...
cd "$(dirname "$0")"
for i in "$@"; do
  /d/MATLAB/bin/matlab.exe -batch "loading_window_shard($i)" > "results/shard_$i.log" 2>&1
  echo "shard $i exit $?" >> results/chains.log
done
