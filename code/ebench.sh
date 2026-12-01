#!/bin/bash
# usage (from ~/dvbs2/build, unplugged): sudo ~/sched/ebench.sh LABEL [CPU plan...]
D=$(dirname "$0"); L=$1; shift
RX="./bin/dvbs2_rx --sim-stats --src-type USER --src-path ../conf/src/K_14232.src --rad-type USER_BIN --rad-rx-file-path out_tx_noisy.bin -F 8 --mod-cod QPSK-S_8/9 --dec-implem NMS --dec-ite 10 --dec-simd INTER --snk-path /dev/null --rad-rx-no-loop --no-wl-phases -P 5 -T FILE -J sched.json"
for i in 1 2 3; do
	if [ $# -gt 0 ]; then (while true; do "$D/plan.sh" "$@"; done) & PL=$!; fi
	r=$(python3 "$D/energy.py" bash -c "for k in 1 2 3 4 5 6 7 8 9 10; do $RX; done")
	if [ $# -gt 0 ]; then kill $PL; pkill -f plan.sh; fi
	echo "$r" | awk -v l="$L" -v i=$i -v idle=8.73 '{printf "%s run %d: %s | %.1f mJ/frame\n", l, i, $0, ($7-idle)*$2/8330*1000}'
done
