// Mark Internet sockets at creation, before Linux selects a source address or route.
#include <bpf/bpf.h>
#include <fcntl.h>
#include <stddef.h>
#include <stdio.h>
#include <unistd.h>

int main(void)
{
    int group = open(QBIT_CGROUP, O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (group < 0) {
        perror("open qBittorrent slice");
        return 1;
    }

    const struct bpf_insn program[] = {
        { .code = BPF_ST | BPF_W | BPF_MEM, .dst_reg = BPF_REG_1,
          .off = offsetof(struct bpf_sock, mark), .imm = QBIT_MARK },
        { .code = BPF_ALU64 | BPF_MOV | BPF_K, .dst_reg = BPF_REG_0, .imm = 1 },
        { .code = BPF_JMP | BPF_EXIT },
    };
    struct bpf_prog_load_opts opts = {
        .sz = sizeof(opts),
        .expected_attach_type = BPF_CGROUP_INET_SOCK_CREATE,
    };
    int fd = bpf_prog_load(BPF_PROG_TYPE_CGROUP_SOCK, "qbit_direct", "GPL",
                           program, sizeof(program) / sizeof(program[0]), &opts);
    if (fd < 0 || bpf_prog_attach(fd, group, BPF_CGROUP_INET_SOCK_CREATE, 0) < 0) {
        perror("install qBittorrent socket mark");
        return 1;
    }
    return 0;
}
