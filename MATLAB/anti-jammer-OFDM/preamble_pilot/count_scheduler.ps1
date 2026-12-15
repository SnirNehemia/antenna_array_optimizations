# Number of point-4 scheduler shards still running (batch MATLABs only).
@(Get-CimInstance Win32_Process -Filter "Name='MATLAB.exe'" | Where-Object { $_.CommandLine -like '*scheduler_shard*' }).Count
