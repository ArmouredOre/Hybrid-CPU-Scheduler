// Smallest possible sched_ext scheduler: only a name, no callbacks.
// With no callbacks, sched_ext uses its defaults (one global FIFO queue).
// Build: bpftool btf dump file /sys/kernel/btf/vmlinux format c > vmlinux.h
//        clang -O2 -g -target bpf -c hello.bpf.c -o hello.bpf.o
// Load:  sudo bpftool struct_ops register hello.bpf.o /sys/fs/bpf
// Stop:  sudo rm /sys/fs/bpf/hello_ops
#include "vmlinux.h"
#include <bpf/bpf_helpers.h>

char _license[] SEC("license") = "GPL";

SEC(".struct_ops.link")
struct sched_ext_ops hello_ops = {
	.name = "hello",
};
