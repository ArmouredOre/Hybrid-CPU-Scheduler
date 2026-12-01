/* Plan hint (our addition): thread id -> planned CPU, filled by plan.sh. */
struct {
	__uint(type, BPF_MAP_TYPE_HASH);
	__uint(max_entries, 1024);
	__type(key, u32);
	__type(value, s32);
} plan SEC(".maps");

/* planned CPU of @p if it is idle right now (and reserve it), else -1 */
static s32 plan_cpu(struct task_struct *p)
{
	u32 tid = p->pid;
	s32 *cpu = bpf_map_lookup_elem(&plan, &tid);

	if (cpu && *cpu >= 0 && *cpu < 64 && bpf_cpumask_test_cpu(*cpu, p->cpus_ptr) &&
	    scx_bpf_test_and_clear_cpu_idle(*cpu))
		return *cpu;
	return -1;
}
