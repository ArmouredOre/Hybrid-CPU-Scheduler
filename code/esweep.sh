#!/bin/bash
# Energy under load: 4 busy `yes` threads, EEVDF vs LAVD vs pipe3 + plan B, in ONE sitting
# (battery drift makes runs from different sittings incomparable).
# usage (unplugged, not with sudo):  bash ~/sched/esweep.sh     results go to ~/sched/energy10.txt
cd ~/dvbs2/build || exit 1
sudo -v || exit 1
trap 'pkill yes; sudo pkill scx_lavd; sudo rm -f /sys/fs/bpf/pipe3_ops' EXIT
for i in 1 2 3 4; do yes > /dev/null & done

~/sched/ebench.sh eevdf-4busy

sudo ~/scx/target/release/scx_lavd > /dev/null 2>&1 &
sleep 3
~/sched/ebench.sh lavd-4busy
sudo pkill scx_lavd; sleep 3

sudo bpftool struct_ops register ~/sched/pipe3.bpf.o /sys/fs/bpf
~/sched/ebench.sh pipe3-4busy 0 1 2 4 5 6 7 3 0
