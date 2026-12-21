// prime.S — primality test by trial division, using the bignum toolbox.
//
// Reads a decimal integer from argv[1] and prints "prime" or "composite".
// Exercises bn_from_dec, bn_mul (d*d), bn_cmp (d*d vs n), bn_divmod (n mod d).
//
// Builds on macOS (clang) and Linux (aarch64 gcc).
//   macOS:  clang -o prime bignum/bignum.S bignum/prime.S
//   Linux:  gcc   -o prime bignum/bignum.S bignum/prime.S
// Usage: ./prime <integer>            (trial division up to sqrt(n))

#ifdef __APPLE__
# define SYM(x)    _##x
# define B_FROMDEC _bn_from_dec
# define B_ADD     _bn_add
# define B_MUL     _bn_mul
# define B_DIVMOD  _bn_divmod
# define B_CMP     _bn_cmp
# define B_FREE    _bn_free
# define B_PUTS    _puts
#else
# define SYM(x)    x
# define B_FROMDEC bn_from_dec
# define B_ADD     bn_add
# define B_MUL     bn_mul
# define B_DIVMOD  bn_divmod
# define B_CMP     bn_cmp
# define B_FREE    bn_free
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

        cmp     w0, #2
        b.lt    .Lusage
        ldr     x0, [x1, #8]           // argv[1]
        cbz     x0, .Lusage

        bl      B_FROMDEC              // n = argv[1]
        mov     x19, x0               // n
        LOAD_STR x0, s_two
        bl      B_FROMDEC
        mov     x20, x0               // d = 2
        LOAD_STR x0, s_one
        bl      B_FROMDEC
        mov     x21, x0               // one

        // n < 2 => not prime
        mov     x0, x19
        mov     x1, x20
        bl      B_CMP
        cmp     x0, #0
        b.lt    .Lnotprime

.Lloop:
        // d*d  vs  n
        mov     x0, x20
        mov     x1, x20
        bl      B_MUL
        mov     x22, x0               // d2 = d*d
        mov     x0, x22
        mov     x1, x19
        bl      B_CMP
        mov     x23, x0
        mov     x0, x22
        bl      B_FREE               // free d2
        cmp     x23, #0
        b.gt    .Lprime              // d*d > n: no divisor -> prime

        // r = n mod d
        mov     x0, x19
        mov     x1, x20
        bl      B_DIVMOD
        mov     x22, x0               // q
        mov     x23, x1               // r
        mov     x0, x22
        bl      B_FREE               // free q
        ldr     x0, [x23]
        cbz     x0, .Ldivisible      // r == 0 -> composite

        mov     x0, x23
        bl      B_FREE               // free r
        // d = d + 1
        mov     x0, x20
        mov     x1, x21
        bl      B_ADD
        mov     x22, x0
        mov     x0, x20
        bl      B_FREE
        mov     x20, x22
        b       .Lloop

.Ldivisible:
        mov     x0, x23
        bl      B_FREE               // free r
        b       .Lnotprime
.Lprime:
        LOAD_STR x0, s_prime
        bl      B_PUTS
        b       .Lcleanup
.Lnotprime:
        LOAD_STR x0, s_comp
        bl      B_PUTS
.Lcleanup:
        mov     x0, x19
        bl      B_FREE
        mov     x0, x20
        bl      B_FREE
        mov     x0, x21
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
s_one:   .asciz "1"
s_two:   .asciz "2"
s_prime: .asciz "prime"
s_comp:  .asciz "composite"
s_usage: .asciz "usage: prime <integer>"
