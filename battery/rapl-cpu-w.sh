#!/bin/bash
# CPU package power (RAPL package domain), real-time, needs sudo
sudo -n bash -c '
e1=$(cat /sys/class/powercap/intel-rapl:0/energy_uj 2>/dev/null)
sleep 1
e2=$(cat /sys/class/powercap/intel-rapl:0/energy_uj 2>/dev/null)
awk -v a="$e1" -v b="$e2" "BEGIN{if(a!=\"\" && b!=\"\" && (b-a)>=0) printf \"%.2fW\n\",(b-a)/1e6}"
' 2>/dev/null
