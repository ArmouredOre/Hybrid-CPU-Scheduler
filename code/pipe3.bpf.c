// scx_pipe step 5b: busy-aware plan, same core type. If a thread's planned CPU is busy
// when it wakes, it runs on a free core of the same type (P or E) instead.
// scx_pipe step 3a: plan-as-hint scheduler.
// A BPF map "plan" holds  thread id -> CPU. Threads in the plan always run on
// their planned CPU; every other thread goes to one shared global queue.
// Build: clang -O2 -g -target bpf -c pipe.bpf.c -o pipe.bpf.o   (needs vmlinux.h)
// Load:  sudo bpftool struct_ops register pipe.bpf.o /sys/fs/bpf
// Stop:  sudo rm /sys/fs/bpf/pipe3_ops
#include "vmlinux.h"
#include <bpf/bpf_helpers.h>
#include <bpf/bpf_tracing.h>

char _license[] SEC("license") = "GPL";

s32 scx_bpf_select_cpu_dfl(struct task_struct *p, s32 prev_cpu, u64 wake_flags, bool *is_idle) __ksym;
void scx_bpf_dsq_insert(struct task_struct *p, u64 dsq_id, u64 slice, u64 enq_flags) __ksym;
void scx_bpf_kick_cpu(s32 cpu, u64 flags) __ksym;
bool bpf_cpumask_test_cpu(u32 cpu, const struct cpumask *cpumask) __ksym;
bool scx_bpf_test_and_clear_cpu_idle(s32 cpu) __ksym;

struct {
	__uint(type, BPF_MAP_TYPE_HASH);
	__uint(max_entries, 1024);
	__type(key, u32);   // thread id
	__type(value, s32); // planned CPU
} plan SEC(".maps");
// ponytail: entries are never removed when a thread exits; clear the map between runs

// planned CPU for p, or -1 if p is not in the plan (or not allowed on that CPU)
static s32 planned_cpu(struct task_struct *p)
{
	u32 tid = p->pid;
	s32 *cpu = bpf_map_lookup_elem(&plan, &tid);

	if (cpu && bpf_cpumask_test_cpu(*cpu, p->cpus_ptr))
		return *cpu;
	return -1;
}

SEC("struct_ops/pipe_select_cpu")
s32 BPF_PROG(pipe_select_cpu, struct task_struct *p, s32 prev_cpu, u64 wake_flags)
{
	s32 cpu = planned_cpu(p);
	bool idle = false;

	if (cpu >= 0) {
		s32 base = cpu & ~3; // M2: 0-3 E-cores, 4-7 P-cores
		if (scx_bpf_test_and_clear_cpu_idle(cpu)) { // planned CPU is free: follow the plan
			scx_bpf_dsq_insert(p, SCX_DSQ_LOCAL, SCX_SLICE_DFL, 0);
			return cpu;
		}
		for (s32 c = base; c < base + 4; c++) // busy: try a free core of the SAME type
			if (bpf_cpumask_test_cpu(c, p->cpus_ptr) && scx_bpf_test_and_clear_cpu_idle(c)) {
				scx_bpf_dsq_insert(p, SCX_DSQ_LOCAL, SCX_SLICE_DFL, 0);
				return c;
			}
		return cpu; // none free: enqueue queues it on the planned CPU
	}
	cpu = scx_bpf_select_cpu_dfl(p, prev_cpu, wake_flags, &idle);
	if (idle) // free CPU found: run there right away
		scx_bpf_dsq_insert(p, SCX_DSQ_LOCAL, SCX_SLICE_DFL, 0);
	return cpu;
}

SEC("struct_ops/pipe_enqueue")
void BPF_PROG(pipe_enqueue, struct task_struct *p, u64 enq_flags)
{
	s32 cpu = planned_cpu(p);

	if (cpu >= 0) {
		scx_bpf_dsq_insert(p, SCX_DSQ_LOCAL_ON | cpu, SCX_SLICE_DFL, enq_flags);
		scx_bpf_kick_cpu(cpu, SCX_KICK_IDLE); // wake that CPU if it is idle
		return;
	}
	scx_bpf_dsq_insert(p, SCX_DSQ_GLOBAL, SCX_SLICE_DFL, enq_flags);
}

SEC(".struct_ops.link")
struct sched_ext_ops pipe3_ops = {
	.select_cpu = (void *)pipe_select_cpu,
	.enqueue    = (void *)pipe_enqueue,
	.flags      = SCX_OPS_ENQ_LAST, // re-check the plan even when a thread is alone on its CPU
	.name       = "pipe3",
};
