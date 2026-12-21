// fibonacci.S — first 100 Fibonacci numbers (F0..F99) using the bignum toolbox.
//
// Builds on macOS (clang) and Linux (aarch64 gcc). Each number printed in
// decimal on its own line.
//   macOS:  clang -o fibonacci bignum/bignum.S bignum/fibonacci.S
//   Linux:  gcc   -o fibonacci bignum/bignum.S bignum/fibonacci.S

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

        // a = 0, b = 1
        LOAD_STR x0, s_zero
        bl      B_FROMDEC
        mov     x19, x0                // a
        LOAD_STR x0, s_one
        bl      B_FROMDEC
        mov     x20, x0                // b

        mov     x21, #0                // i
        mov     x23, #100              // count
.Lloop:
        cmp     x21, x23
        b.ge    .Ldone
        mov     x0, x19
        bl      B_TODEC
        bl      B_PUTS                 // print a
        mov     x0, x19
        mov     x1, x20
        bl      B_ADD                  // c = a + b
        mov     x22, x0
        mov     x0, x19
        bl      B_FREE                 // free old a
        mov     x19, x20               // a = b
        mov     x20, x22               // b = c
        add     x21, x21, #1
        b       .Lloop
.Ldone:
        mov     x0, x19
        bl      B_FREE
        mov     x0, x20
        bl      B_FREE

        mov     x0, #0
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
s_zero: .asciz "0"
s_one:  .asciz "1"
