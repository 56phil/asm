// Hello, World! — macOS arm64 (Mach-O), raw syscalls, no libc
        .section __TEXT,__text,regular,pure_instructions
        .globl  _main
_main:
        mov     x0, #1                  // fd = stdout
        adrp    x1, msg@PAGE
        add     x1, x1, msg@PAGEOFF     // x1 = buf
        mov     x2, #14                 // len ("Hello, World!\n")
        mov     x16, #4                 // __NR_write
        svc     #0x80
        mov     x0, #0                  // exit code
        mov     x16, #1                 // __NR_exit
        svc     #0x80

        .section __TEXT,__const
msg:    .ascii  "Hello, World!\n"
