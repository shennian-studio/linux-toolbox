#!/bin/bash
# 整机总功耗 = BAT1 电池 energy_now 1s 差值（仅拔电时放电有值；插电时恒 0）
b1=$(cat /sys/class/power_supply/BAT1/energy_now 2>/dev/null)
sleep 1
b2=$(cat /sys/class/power_supply/BAT1/energy_now 2>/dev/null)
# 差值取绝对值（放电 energy 减小，b2<b1）
awk -v a="$b1" -v b="$b2" 'BEGIN{
  if(a=="" || b=="") exit
  d=b-a
  if(d<0) d=-d
  if(d>0) printf "%.2fW\n", d/1e3
}'
