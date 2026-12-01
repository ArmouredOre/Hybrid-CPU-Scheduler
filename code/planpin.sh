#!/bin/bash
until P=$(pgrep -o -f bin/dvbs2_rx); do sleep 0.05; done
while [ -d /proc/$P ]; do
	i=1
	for t in $(ls /proc/$P/task 2>/dev/null | sort -n); do
		cpu=${!i}
		[ -n "$cpu" ] && taskset -pc $cpu $t > /dev/null 2>&1
		i=$((i+1))
	done
	sleep 0.2
done
