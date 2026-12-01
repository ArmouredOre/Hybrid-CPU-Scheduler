# Hybrid-CPU-Scheduler
A sched_ext (eBPF) scheduler for Apple M2 hybrid CPUs that takes a streaming pipeline's core plan as a hint. Heavy stages go to P-cores and light stages to E-cores, and threads adapt when cores are busy. Built on LAVD, it runs 18% faster than Linux's default EEVDF scheduler under load.
