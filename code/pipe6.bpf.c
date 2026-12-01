// scx_pipe step 6: pipe4 + when a pipeline thread is queued on a core a stranger holds, preempt the stranger.
// Like pipe3 (busy -> free core of the same type), but a thread moves only when its
// planned core is running a NON-pipeline task. If a pipeline sibling is there, it waits its turn.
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
struct {
	__uint(type, BPF_MAP_TYPE_ARRAY);
	__uint(max_entries, 64);
	__type(key, u32);   // CPU
	__type(value, u32); // 1 = a non-pipeline task is running there
} stranger SEC(".maps");
static s32 planned_cpu(struct task_struct *p)
{
	u32 tid = p->pid;
	s32 *cpu = bpf_map_lookup_elem(&plan, &tid);
	if (cpu && bpf_cpumask_test_cpu(*cpu, p->cpus_ptr))
		return *cpu;
	return -1;
}
static void mark(u32 cpu, u32 v)
{
	u32 *s = bpf_map_lookup_elem(&stranger, &cpu);
	if (s)
		*s = v;
}
SEC("struct_ops/pipe_select_cpu")
s32 BPF_PROG(pipe_select_cpu, struct task_struct *p, s32 prev_cpu, u64 wake_flags)
{
	s32 cpu = planned_cpu(p);
	bool idle = false;
	if (cpu >= 0) {
		u32 k = cpu;
		u32 *s = bpf_map_lookup_elem(&stranger, &k);
		s32 base = cpu & ~3; // M2: 0-3 E-cores, 4-7 P-cores
		if (scx_bpf_test_and_clear_cpu_idle(cpu)) {
			scx_bpf_dsq_insert(p, SCX_DSQ_LOCAL, SCX_SLICE_DFL, 0);
			return cpu;
		}
		if (s && *s) // a stranger holds our core: try a free core of the same type
			for (s32 c = base; c < base + 4; c++)
				if (bpf_cpumask_test_cpu(c, p->cpus_ptr) && scx_bpf_test_and_clear_cpu_idle(c)) {
					scx_bpf_dsq_insert(p, SCX_DSQ_LOCAL, SCX_SLICE_DFL, 0);
					return c;
				}
		return cpu; // sibling there, or nothing free: wait on the planned core
	}
	cpu = scx_bpf_select_cpu_dfl(p, prev_cpu, wake_flags, &idle);
	if (idle)
		scx_bpf_dsq_insert(p, SCX_DSQ_LOCAL, SCX_SLICE_DFL, 0);
	return cpu;
}
SEC("struct_ops/pipe_enqueue")
void BPF_PROG(pipe_enqueue, struct task_struct *p, u64 enq_flags)
{
	s32 cpu = planned_cpu(p);
	if (cpu >= 0) {
		scx_bpf_dsq_insert(p, SCX_DSQ_LOCAL_ON | cpu, SCX_SLICE_DFL, enq_flags);
		{ u32 k = cpu; u32 *s = bpf_map_lookup_elem(&stranger, &k); scx_bpf_kick_cpu(cpu, s && *s ? SCX_KICK_PREEMPT : SCX_KICK_IDLE); } // stranger on our core: kick it off
		return;
	}
	scx_bpf_dsq_insert(p, SCX_DSQ_GLOBAL, SCX_SLICE_DFL, enq_flags);
}
SEC("struct_ops/pipe_running")
void BPF_PROG(pipe_running, struct task_struct *p)
{
	u32 tid = p->pid;
	mark(bpf_get_smp_processor_id(), bpf_map_lookup_elem(&plan, &tid) ? 0 : 1);
}
SEC("struct_ops/pipe_stopping")
void BPF_PROG(pipe_stopping, struct task_struct *p, bool runnable)
{
	mark(bpf_get_smp_processor_id(), 0);
}
SEC(".struct_ops.link")
struct sched_ext_ops pipe6_ops = {
	.select_cpu = (void *)pipe_select_cpu,
	.enqueue    = (void *)pipe_enqueue,
	.running    = (void *)pipe_running,
	.stopping   = (void *)pipe_stopping,
	.flags      = SCX_OPS_ENQ_LAST,
	.name       = "pipe6",
};
