# asm

Minimal AArch64 assembly demos using raw syscalls — no libc. One demo per
platform; both print `Hello, World!` and exit 0.

| File | Platform | Object format | Entry point | Syscall trap |
|------|----------|---------------|-------------|--------------|
| `hello.s` | macOS (Apple silicon) | Mach-O | `_main` | `svc #0x80`, number in `x16` |
| `linux-hello.s` | Linux (aarch64) | ELF | `_start` | `svc #0`, number in `x8` |

## Syscall reference

| | macOS | Linux |
|---|---|---|
| `write` | 4 | 64 |
| `exit` | 1 | 93 |
| Number register | `x16` | `x8` |
| Trap instruction | `svc #0x80` | `svc #0` |

## Building

### macOS

```sh
clang -o hello hello.s
./hello
```

### Linux (aarch64)

Any Linux aarch64 toolchain works (binutils `as`/`ld`, or `gcc`/`clang`):

```sh
as -o linux-hello.o linux-hello.s
ld -o linux-hello linux-hello.o
./linux-hello
```

On an Apple Silicon Mac without a Linux machine, a native-speed VM via
[Lima](https://lima-vm.io) works well (no emulation):

```sh
limactl start --name=linux-arm64 --mount-only '~:w'
limactl shell linux-arm64    # $HOME is mounted at the same path inside
```

## License

MIT — see [LICENSE](LICENSE).
