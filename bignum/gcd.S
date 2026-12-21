// gcd.S — greatest common divisor via the Euclidean algorithm, using the
// bignum toolbox (bn_divmod for remainders).
//
// Builds on macOS (clang) and Linux (aarch64 gcc).
//   macOS:  clang -o gcd bignum/bignum.S bignum/gcd.S
//   Linux:  gcc   -o gcd bignum/bignum.S bignum/gcd.S
// Usage: ./gcd <a> <b>          (unsigned; gcd(0,0)=0)

#ifdef __APPLE__
# define SYM(x)    _##x
# define B_FROMDEC _bn_from_dec
# define B_DIVMOD  _bn_divmod
# define B_FREE    _bn_free
# define B_TODEC   _bn_to_dec
# define B_PUTS    _puts
#else
# define SYM(x)    x
# define B_FROMDEC bn_from_dec
# define B_DIVMOD  bn_divmod
# define B_FREE    bn_free
# define B_TODEC   bn_to_dec
# define B_PUTS    puts
#endif

        .macro  LOAD_ADDR reg, lbl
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

        cmp     w0, #3
        b.lt    .Lusage
        ldr     x0, [x1, #8]           // argv[1]
        cbz     x0, .Lusage
        ldr     x21, [x1, #16]         // argv[2] (save before clobbering x1)
        cbz     x21, .Lusage
        bl      B_FROMDEC
        mov     x19, x0               // a
        mov     x0, x21
        bl      B_FROMDEC
        mov     x20, x0               // b

.Lloop:
        ldr     x0, [x20]
        cbz     x0, .Ldone            // b == 0 -> gcd = a
        mov     x0, x19
        mov     x1, x20
        bl      B_DIVMOD              // q=x0, r=x1
        mov     x21, x0               // q
        mov     x22, x1               // r
        mov     x0, x21
        bl      B_FREE               // free q
        mov     x0, x19
        bl      B_FREE               // free old a
        mov     x19, x20              // a = b
        mov     x20, x22              // b = r
        b       .Lloop

.Ldone:
        mov     x0, x19
        bl      B_TODEC
        bl      B_PUTS
        mov     x0, x19
        bl      B_FREE
        mov     x0, x20
        bl      B_FREE
        mov     x0, #0
        b       .Lret
.Lusage:
        LOAD_ADDR x0, s_usage
        bl      B_PUTS
        mov     x0, #1
.Lret:
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #64
        ret

#ifdef __APPLE__
        .section __TEXT,__const
#else
        .section .rodata
#endif
s_usage: .asciz "usage: gcd <a> <b>"
