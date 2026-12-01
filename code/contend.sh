#!/bin/bash
cd ~/dvbs2/build || exit 1
sudo -v || exit 1
trap 'pkill yes; sudo pkill scx_lavd; sudo rm -f /sys/fs/bpf/pipe_ops' EXIT
run(){ for n in 0 1 2 4; do
  for i in $(seq $n); do yes > /dev/null & done
  echo "== $1, $n busy threads"; ~/sched/bench.sh $2
  pkill yes; sleep 2
done; }
run EEVDF
sudo ~/scx/target/release/scx_lavd > /dev/null 2>&1 & sleep 3
run LAVD
sudo pkill scx_lavd; sleep 3
sudo bpftool struct_ops register ~/sched/pipe.bpf.o /sys/fs/bpf
run planB "0 1 2 4 5 6 7 3 0"
