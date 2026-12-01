#!/bin/bash
# Feed a CPU plan for dvbs2_rx's threads into the "plan" BPF map of pipe.bpf.c.
# usage: sudo ./plan.sh CPU_FOR_THREAD1 CPU_FOR_THREAD2 ...   (threads in creation order)
# e.g.   sudo ./plan.sh 0 1 1
b(){ printf '%d %d %d %d' $(($1&255)) $(($1>>8&255)) $(($1>>16&255)) $(($1>>24&255)); }

until P=$(pgrep -o -f bin/dvbs2_rx); do sleep 0.05; done   # wait for the receiver
while [ -n "$P" ] && [ -d /proc/$P ]; do
	i=1
	for t in $(ls /proc/$P/task | sort -n); do                       # thread ids, oldest first
		cpu=${!i}
		[ -n "$cpu" ] && bpftool map update name plan key $(b $t) value $(b $cpu) 2>/dev/null
		i=$((i+1))
	done
	sleep 0.2   # ponytail: polls for new threads; a BPF hook on thread creation would be instant
done
