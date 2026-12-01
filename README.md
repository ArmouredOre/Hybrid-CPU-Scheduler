# Hybrid-CPU-Scheduler
A sched_ext (eBPF) scheduler for Apple M2 hybrid CPUs that takes a streaming pipeline's core plan as a hint. Heavy stages go to P-cores and light stages to E-cores, and threads adapt when cores are busy. Built on LAVD, it runs 18% faster than Linux's default EEVDF scheduler under load.

OS research project by **Swaraj Mandar Rane** (Reg. No. 24BCT0086), guided by **Prof. Suresh P**.

Base paper: Idouar et al., *Energy-Aware Scheduling Strategies for Partially-Replicable Task Chains on Heterogeneous Processors*, [arXiv 2502.10000](https://arxiv.org/abs/2502.10000).

## Setup
MacBook Air M2 (CPUs 0-3 E-cores, 4-7 P-cores), Fedora Asahi Remix, kernel 7.1.6 with sched_ext.
Workload: StreamPU DVB-S2 receiver, 833 frames per run, built in `~/dvbs2/build`.
Scripts expect to live in `~/sched`; LAVD is built from [scx](https://github.com/sched-ext/scx) in `~/scx`.

## Files
| File | What it is |
|---|---|
| `code/plan_hint.h` | The LAVD patch: a `plan` BPF map (thread id -> CPU) and `plan_cpu()` |
| `code/plan.sh` | Fills the `plan` map with one CPU per receiver thread |
| `code/bench.sh` | Runs the receiver 3 times, prints each time |
| `code/demo.sh` | Final-review demo: EEVDF vs pipe3 vs LAVD+plan with 4 busy threads |
| `code/pipe*.bpf.c` | Our standalone sched_ext schedulers (pipe3 = best) |
| `code/contend*.sh`, `code/ebench.sh`, `code/*pin.sh` | Contention, energy and pinning experiments |
| `code/sched*.json` | Fixed pipeline schedule for the receiver (`-T FILE -J sched.json`) |
| `code/slack.sh` | Userspace slack controller (did not help, kept as a negative result) |
| `code/energy.py`, `code/esweep.sh` | Battery-based energy measurement |
| `results/` | Summary tables; `results/raw/` = raw logs from the M2 |

## LAVD patch
`code/lavd-plan-hint.patch` is the real 2-line change to LAVD's `main.bpf.c` (include `plan_hint.h`, then in `lavd_select_cpu` use the planned CPU if it is idle, else LAVD's own pick):
```c
cpu_id = plan_cpu(p); if (cpu_id >= 0) found_idle = true; else cpu_id = pick_idle_cpu(&ictx, true, &found_idle);
```
Apply and build:
```
cp code/plan_hint.h ~/scx/scheds/rust/scx_lavd/src/bpf/
cd ~/scx && patch -p1 < /path/to/code/lavd-plan-hint.patch
cargo build --release -p scx_lavd
```
The standalone `pipe*.bpf.c` schedulers need `vmlinux.h`: `bpftool btf dump file /sys/kernel/btf/vmlinux format c > vmlinux.h`

## Run
```
cd ~/dvbs2/build
sudo ~/scx/target/release/scx_lavd &
sudo ~/sched/bench.sh 0 1 2 4 5 6 7 3 0
```
`bench.sh` starts `plan.sh` with the given plan (plan B: decoders on P-cores 4-7). With no plan, the loaded scheduler decides alone.
Full demo (asks for sudo once): `bash ~/sched/demo.sh`

## Key results (4 busy background threads)
| Scheduler | s / run (median of 3) | mJ / frame |
|---|---|---|
| Linux default (EEVDF) | 7.78 | 120.7 |
| Our standalone scheduler (pipe3) | 7.10 | 132.9 |
| LAVD + our plan hint | **6.37** | **107.7** |

LAVD + plan hint is 18% faster than EEVDF and uses 11% less energy per frame (energy = average of 3 sessions, idle power subtracted). EEVDF slows by 75% from 0 to 4 busy threads; the plan-driven schedulers stay flat. Details and negative results: `results/final-2026-10-29.md`.
