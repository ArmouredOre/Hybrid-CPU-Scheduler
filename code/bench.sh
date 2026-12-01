#!/bin/bash
# Run the DVB-S2 receiver 3 times and print each wall time.
# usage (from ~/dvbs2/build):  ~/sched/bench.sh [CPU plan...]    e.g. ~/sched/bench.sh 0 1 1
# With no plan, whatever scheduler is loaded (EEVDF or pipe) decides placement.
for i in 1 2 3; do
	[ $# -gt 0 ] && sudo ${PLANNER:-$HOME/sched/plan.sh} "$@" &
	s=$(date +%s.%N)
	./bin/dvbs2_rx --sim-stats --src-type USER --src-path ../conf/src/K_14232.src --rad-type USER_BIN \
		--rad-rx-file-path out_tx_noisy.bin -F 8 --mod-cod QPSK-S_8/9 --dec-implem NMS --dec-ite 10 \
		--dec-simd INTER --snk-path /dev/null --rad-rx-no-loop --no-wl-phases -P 5 > /dev/null 2>&1
	e=$(date +%s.%N)
	wait
	awk "BEGIN { printf \"run $i: %.2f s\n\", $e - $s }"
done
