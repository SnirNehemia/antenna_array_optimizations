#!/bin/bash
# Wait until point 4's scheduler shards are gone (two checks 2 min apart, so a
# chain's gap between jobs is not mistaken for the end), then run the pilot's
# four chains and the analysis.
cd "$(dirname "$0")"
mkdir -p results/logs
count() { powershell -NoProfile -ExecutionPolicy Bypass -File count_scheduler.ps1 | tr -d '\r '; }
echo "$(date '+%F %T') waiting for point 4" >> results/logs/chains.log
while true; do
  if [ "$(count)" = "0" ]; then
    sleep 120
    if [ "$(count)" = "0" ]; then break; fi
  fi
  sleep 300
done
echo "$(date '+%F %T') point 4 done, starting the pilot" >> results/logs/chains.log
./run_pilot_chain.sh steady:1:2 onset:1:2 &
sleep 20; ./run_pilot_chain.sh steady:1:4 onset:1:3 &
sleep 20; ./run_pilot_chain.sh steady:2:2 onset:2:2 &
sleep 20; ./run_pilot_chain.sh steady:2:4 onset:2:3 &
wait
/d/MATLAB/bin/matlab.exe -batch "analyze_preamble_pilot()" > results/logs/analysis.log 2>&1
echo "$(date '+%F %T') pilot finished, analysis exit $?" >> results/logs/chains.log
