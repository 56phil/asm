// binom.S — binomial coefficient C(n,k) using the bignum toolbox.
//
// Reads n and k from argv[1], argv[2] and prints C(n,k). Uses the multiplicative
// formula  C(n,k) = prod_{i=1..k} (n-k+i) / i  (exact integer at every step),
// exercising bn_sub, bn_add, bn_mul and bn_divmod. C(n,k)=0 when k>n.
//
// Builds on macOS (clang) and Linux (aarch64 gcc).
//   macOS:  clang -o binom bignum/bignum.S bignum/binom.S
//   Linux:  gcc   -o binom bignum/bignum.S bignum/binom.S
// Usage: ./binom <n> <k>

#ifdef __APPLE__
# define SYM(x)    _##x
# define B_FROMDEC _bn_from_dec
# define B_ADD     _bn_add
# define B_SUB     _bn_sub
# define B_MUL     _bn_mul
# define B_DIVMOD  _bn_divmod
# define B_CMP     _bn_cmp
# define B_FREE    _bn_free
# define B_TODEC   _bn_to_dec
# define B_PUTS    _puts
#else
# define SYM(x)    x
# define B_FROMDEC bn_from_dec
# define B_ADD     bn_add
# define B_SUB     bn_sub
# define B_MUL     bn_mul
# define B_DIVMOD  bn_divmod
# define B_CMP     bn_cmp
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
        stp     x29, x30, [sp, #-112]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        stp     x25, x26, [sp, #64]
        stp     x27, x28, [sp, #80]

        cmp     w0, #3
        b.lt    .Lusage
        ldr     x0, [x1, #8]           // argv[1] (n string)
        cbz     x0, .Lusage
        ldr     x28, [x1, #16]         // argv[2] (k string)
        cbz     x28, .Lusage

        bl      B_FROMDEC             // n
        mov     x19, x0
        mov     x0, x28
        bl      B_FROMDEC             // k (bn)
        mov     x20, x0

        // parse k as a native counter
        mov     x24, xzr
        mov     x0, x28
.Lpk:
        ldrb    w1, [x0]
        sub     w2, w1, #48
        cmp     w2, #9
        b.hi    .Lpkd
        mov     x3, #10
        mul     x24, x24, x3
        add     x24, x24, x2
        add     x0, x0, #1
        b       .Lpk
.Lpkd:
        // k > n  =>  0
        mov     x0, x20
        mov     x1, x19
        bl      B_CMP
        cmp     x0, #0
        b.gt    .Lzero

        // base = n - k
        mov     x0, x19
        mov     x1, x20
        bl      B_SUB
        mov     x21, x0               // base
        mov     x0, x20
        bl      B_FREE               // free k
        LOAD_ADDR x0, s_one
        bl      B_FROMDEC
        mov     x20, x0               // C = 1
        LOAD_ADDR x0, s_one
        bl      B_FROMDEC
        mov     x22, x0               // one
        LOAD_ADDR x0, s_zero
        bl      B_FROMDEC
        mov     x23, x0               // i = 0

        mov     x27, xzr              // counter
.Lloop:
        cmp     x27, x24
        b.ge    .Ldone
        mov     x0, x23
        mov     x1, x22
        bl      B_ADD                 // i += 1
        mov     x25, x0
        mov     x0, x23
        bl      B_FREE
        mov     x23, x25
        mov     x0, x21
        mov     x1, x23
        bl      B_ADD                 // term = base + i = n-k+i
        mov     x25, x0
        mov     x0, x20
        mov     x1, x25
        bl      B_MUL                 // C *= term
        mov     x26, x0
        mov     x0, x20
        bl      B_FREE
        mov     x20, x26
        mov     x0, x25
        bl      B_FREE               // free term
        mov     x0, x20
        mov     x1, x23
        bl      B_DIVMOD              // q=C/i, r=0
        mov     x25, x0
        mov     x26, x1
        mov     x0, x26
        bl      B_FREE               // free r
        mov     x0, x20
        bl      B_FREE               // free old C
        mov     x20, x25              // C = q
        add     x27, x27, #1
        b       .Lloop

.Ldone:
        mov     x0, x20
        bl      B_TODEC
        bl      B_PUTS
        mov     x0, x19
        bl      B_FREE
        mov     x0, x20
        bl      B_FREE
        mov     x0, x21
        bl      B_FREE
        mov     x0, x22
        bl      B_FREE
        mov     x0, x23
        bl      B_FREE
        mov     x0, #0
        b       .Lret
.Lzero:
        LOAD_ADDR x0, s_zero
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
        ldp     x27, x28, [sp, #80]
        ldp     x25, x26, [sp, #64]
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #112
        ret

#ifdef __APPLE__
        .section __TEXT,__const
#else
        .section .rodata
#endif
s_zero:  .asciz "0"
s_one:   .asciz "1"
s_usage: .asciz "usage: binom <n> <k>"
