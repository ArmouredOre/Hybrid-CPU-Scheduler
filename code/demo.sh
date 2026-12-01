#!/bin/bash
# Final-review demo. Press Enter before each step (~4 min). Live speed runs; energy shown from saved measurements.
# usage: bash ~/sched/demo.sh     (not with sudo; it asks for the password once)
cd ~/dvbs2/build || exit 1
sudo -v || exit 1
trap 'pkill yes; sudo pkill scx_lavd; sudo rm -f /sys/fs/bpf/pipe3_ops' EXIT   # always back to EEVDF
PLAN="0 1 2 4 5 6 7 3 0"   # plan B: decoders on P-cores 4-7

step(){ echo; echo "================ $1 ================"; read -rp "[press Enter]" _; }
# sudo puts the terminal in raw mode while it runs, so add \r or lines staircase
where(){ (sleep 3; { echo "-- which core each receiver thread is on (PSR):"
	ps -L -o tid,psr,pcpu,comm -p "$(pgrep -o -f '[b]in/dvbs2_rx')"; } | sed 's/$/\r/') & }
run(){ sudo "$HOME/sched/bench.sh" "$@"; }   # 3 receiver runs, prints each time

step "Machine: Apple M2, CPUs 0-3 E-cores, 4-7 P-cores"
lscpu -e=CPU,MAXMHZ; uname -r; echo "sched_ext: $(cat /sys/kernel/sched_ext/state)"

step "Start 4 background programs that compete for the cores"
for i in 1 2 3 4; do yes > /dev/null & done; sleep 1; ps -C yes -o pid,psr,pcpu

step "1) Linux default scheduler (EEVDF)"
run

step "2) Our eBPF scheduler (pipe3) + the paper's plan"
sudo bpftool struct_ops register ~/sched/pipe3.bpf.o /sys/fs/bpf > /dev/null
echo "loaded: $(cat /sys/kernel/sched_ext/root/ops)"
where; run $PLAN
sudo rm -f /sys/fs/bpf/pipe3_ops; sleep 1

step "3) LAVD with our plan hint built in"
sudo ~/scx/target/release/scx_lavd > /dev/null 2>&1 & sleep 3
echo "loaded: $(cat /sys/kernel/sched_ext/root/ops)"
where; run $PLAN

step "Back to Linux default"
sudo pkill scx_lavd; pkill yes; sleep 2; echo "sched_ext: $(cat /sys/kernel/sched_ext/state)"

step "Saved energy measurements (battery, 4 busy, 10 runs each)"
grep -rhE "4busy" ~/sched ~/dvbs2/build --include='*.txt' 2>/dev/null | tail -15

step "Summary of measured results (4 busy, median of many runs)"
printf '%-24s %10s %16s\n' "Scheduler" "s / run" "mJ / frame" \
	"Linux default (EEVDF)" "7.78" "120.7" \
	"Our scheduler (pipe3)" "7.10" "132.9" \
	"LAVD + our plan hint" "6.37" "107.7" \
	"  vs Linux default" "-18%" "-11%"
echo "(energy: idle power subtracted, 3 x 10 runs each; LAVD + plan = average of 3 separate sessions)"
