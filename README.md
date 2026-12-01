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
| `code/slack.sh` | Userspace slack controller (did not help, kept as a negative result) |
| `code/energy.py`, `code/esweep.sh` | Battery-based energy measurement |
| `results/` | All measured numbers |

## LAVD patch
Copy `plan_hint.h` to `~/scx/scheds/rust/scx_lavd/src/bpf/`, `#include "plan_hint.h"` in `main.bpf.c`, then make one change in LAVD's select_cpu: try the planned CPU first and fall back to LAVD's own pick.
```c
cpu_id = plan_cpu(p);
if (cpu_id < 0)
	cpu_id = pick_idle_cpu(...);   /* LAVD's original call, unchanged */
```
Build: `cd ~/scx && cargo build --release -p scx_lavd`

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
