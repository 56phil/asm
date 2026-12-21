// fibn.S — print the n-th Fibonacci number, n taken from argv[1].
//
// Builds on macOS (clang) and Linux (aarch64 gcc).
//   macOS:  clang -o fibn bignum/bignum.S bignum/fibn.S
//   Linux:  gcc   -o fibn bignum/bignum.S bignum/fibn.S
// Usage: ./fibn <n>          (F(0)=0, F(1)=1)

#ifdef __APPLE__
# define SYM(x)    _##x
# define B_FROMDEC _bn_from_dec
# define B_ADD     _bn_add
# define B_FREE    _bn_free
# define B_TODEC   _bn_to_dec
# define B_PUTS    _puts
#else
# define SYM(x)    x
# define B_FROMDEC bn_from_dec
# define B_ADD     bn_add
# define B_FREE    bn_free
# define B_TODEC   bn_to_dec
# define B_PUTS    puts
#endif

        .macro  LOAD_STR reg, lbl
#ifdef __APPLE__
        adrp    \reg, \lbl@PAGE
        add     \reg, \reg, \lbl@PAGEOFF
#else
        adrp    \reg, \lbl
        add     \reg, \reg, :lo12:\lbl
#endif
        .endm

        .text
        .globl  SYM(main)
SYM(main):
        stp     x29, x30, [sp, #-64]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]

        // argc in w0, argv in x1
        cmp     w0, #2
        b.lt    .Lusage
        ldr     x0, [x1, #8]           // argv[1]
        cbz     x0, .Lusage

        // parse decimal argv[1] -> x23
        mov     x23, xzr
.Lparse:
        ldrb    w2, [x0]
        sub     w3, w2, #48
        cmp     w3, #9
        b.hi    .Lparsed
        mov     x4, #10
        mul     x23, x23, x4
        add     x23, x23, x3
        add     x0, x0, #1
        b       .Lparse
.Lparsed:
        // a = 0, b = 1
        LOAD_STR x0, s_zero
        bl      B_FROMDEC
        mov     x19, x0               // a
        LOAD_STR x0, s_one
        bl      B_FROMDEC
        mov     x20, x0               // b
        mov     x21, #0               // i
.Lloop:
        cmp     x21, x23
        b.ge    .Ldone
        mov     x0, x19
        mov     x1, x20
        bl      B_ADD                 // c = a + b
        mov     x22, x0
        mov     x0, x19
        bl      B_FREE                // free old a
        mov     x19, x20              // a = b
        mov     x20, x22              // b = c
        add     x21, x21, #1
        b       .Lloop
.Ldone:
        mov     x0, x19
        bl      B_TODEC               // F(n) in decimal
        bl      B_PUTS
        mov     x0, x19
        bl      B_FREE
        mov     x0, x20
        bl      B_FREE
        mov     x0, #0
        b       .Lret
.Lusage:
        LOAD_STR x0, s_usage
        bl      B_PUTS
        mov     x0, #1
.Lret:
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #64
        ret

#ifdef __APPLE__
        .section __TEXT,__const
#else
        .section .rodata
#endif
s_zero:  .asciz "0"
s_one:   .asciz "1"
s_usage: .asciz "usage: fibn <n>"
