#!/bin/bash
# E2: run loading_ofdm_shard(array, snr) one after another in a batch MATLAB.
# usage: run_ofdm_chain.sh array:snr array:snr ...   (start four chains at most)
cd "$(dirname "$0")"
mkdir -p results/ofdm
for job in "$@"; do
  a=${job%%:*}; s=${job##*:}
  /d/MATLAB/bin/matlab.exe -batch "loading_ofdm_shard($a, $s)" > "results/ofdm/shard_${a}_${s}.log" 2>&1
  echo "shard $a:$s exit $?" >> results/ofdm/chains.log
done
