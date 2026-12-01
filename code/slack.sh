#!/bin/bash
# Slack controller v2 = plan.sh + runtime correction.
# Every 0.5 s: find the planned thread that waited longest in a run queue (someone else
# had its core). If it waited >100 ms and a core of the SAME type (P/E) was idle at
# least 20% of the last 0.5 s, move it there by updating the "plan" BPF map.
# Only ONE move per round, so threads don't all pile onto the same "idle" core (v1 bug).
# usage: sudo ./slack.sh 0 1 2 4 5 6 7 3 0     (same arguments as plan.sh)
b(){ printf '%d %d %d %d' $(($1&255)) $(($1>>8&255)) $(($1>>16&255)) $(($1>>24&255)); }
declare -A cpu wait idle d

until P=$(pgrep -o -f bin/dvbs2_rx); do sleep 0.05; done   # wait for the receiver
while [ -d /proc/$P ]; do
	# idle time of each CPU since the last round (jiffies, max 50 per 0.5 s)
	while read c v; do d[$c]=$((v - ${idle[$c]:-$v})); idle[$c]=$v; done \
		< <(awk '/^cpu[0-9]/{print substr($1,4), $5+$6}' /proc/stat)
	i=1; worst=; wmax=100000000   # only threads that waited >100 ms
	for t in $(ls /proc/$P/task 2>/dev/null | sort -n); do   # thread ids, oldest first
		if [ -z "${cpu[$t]}" ] && [ -n "${!i}" ]; then     # new thread: apply the plan
			cpu[$t]=${!i}
			bpftool map update name plan key $(b $t) value $(b ${cpu[$t]}) 2>/dev/null
		fi
		i=$((i+1))
		[ -z "${cpu[$t]}" ] && continue
		{ read _ w _ < /proc/$P/task/$t/schedstat; } 2>/dev/null || continue
		dw=$((w - ${wait[$t]:-$w})); wait[$t]=$w
		[ $dw -gt $wmax ] && { worst=$t; wmax=$dw; }
	done
	if [ -n "$worst" ]; then
		old=${cpu[$worst]}; best=$old
		for c in $(seq $((old & ~3)) $((old | 3))); do   # M2: 0-3 E, 4-7 P
			[ "${d[$c]:-0}" -gt "${d[$best]:-0}" ] && best=$c
		done
		if [ $best != $old ] && [ "${d[$best]:-0}" -ge 10 ]; then   # >=20% idle
			cpu[$worst]=$best
			bpftool map update name plan key $(b $worst) value $(b $best) 2>/dev/null
			echo "move $worst: $old -> $best (waited $((wmax/1000000)) ms, core idle ${d[$best]}/50)" >&2
		fi
	fi
	sleep 0.5   # ponytail: fixed threshold/period; tune if it moves too much or too little
done
