// Hello, World! — Linux aarch64 (ELF), raw syscalls, no libc
        .text
        .globl _start
_start:
        mov     x0, #1                  // fd = stdout
        adrp    x1, msg
        add     x1, x1, :lo12:msg       // x1 = buf
        mov     x2, #14                 // len ("Hello, World!\n")
        mov     x8, #64                 // __NR_write
        svc     #0
        mov     x0, #0                  // exit code
        mov     x8, #93                 // __NR_exit
        svc     #0

        .section .rodata
msg:    .ascii  "Hello, World!\n"
