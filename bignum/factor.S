// factor.S — print the prime factors of a decimal integer from argv[1].
//
// Trial division: strip factors of 2, then odd divisors d = 3,5,7,... while
// d*d <= remaining. Each factor is printed on its own line in ascending order.
// Uses bn_divmod, bn_mul, bn_cmp, bn_add. Correct for any n; cost is O(sqrt n)
// division steps, so it is fast for numbers whose factors are not two huge
// primes (a semiprime of two ~10^9 primes needs ~5·10^8 steps).
//
// Builds on macOS (clang) and Linux (aarch64 gcc).
//   macOS:  clang -o factor bignum/bignum.S bignum/factor.S
//   Linux:  gcc   -o factor bignum/bignum.S bignum/factor.S
// Usage: ./factor <integer>

#ifdef __APPLE__
# define SYM(x)    _##x
# define B_FROMDEC _bn_from_dec
# define B_ADD     _bn_add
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

        cmp     w0, #2
        b.lt    .Lusage
        ldr     x0, [x1, #8]           // argv[1]
        cbz     x0, .Lusage
        bl      B_FROMDEC
        mov     x19, x0               // remaining

        LOAD_ADDR x0, s_one
        bl      B_FROMDEC
        mov     x22, x0               // one
        LOAD_ADDR x0, s_two
        bl      B_FROMDEC
        mov     x21, x0               // two
        LOAD_ADDR x0, s_three
        bl      B_FROMDEC
        mov     x20, x0               // d = 3
        LOAD_ADDR x0, s_two
        bl      B_FROMDEC
        mov     x23, x0               // step = 2

        // n < 2  ->  no prime factors
        mov     x0, x19
        mov     x1, x21
        bl      B_CMP
        cmp     x0, #0
        b.lt    .Lfinish

        // ---- strip factors of 2 ----
.Ltwo:
        mov     x0, x19
        mov     x1, x22
        bl      B_CMP
        cbz     x0, .Lfinish          // remaining == 1
        mov     x0, x19
        mov     x1, x21
        bl      B_DIVMOD              // q=x0, r=x1
        mov     x25, x0
        mov     x26, x1
        ldr     x0, [x26]
        cbnz    x0, .Ltwodone         // not divisible by 2
        mov     x0, x21
        bl      B_TODEC
        bl      B_PUTS                // print 2
        mov     x0, x19
        bl      B_FREE
        mov     x19, x25              // remaining = q
        mov     x0, x26
        bl      B_FREE
        b       .Ltwo
.Ltwodone:
        mov     x0, x25
        bl      B_FREE
        mov     x0, x26
        bl      B_FREE

        // ---- odd divisors d = 3,5,7,... ----
.Lodd:
        mov     x0, x20
        mov     x1, x20
        bl      B_MUL                 // d*d
        mov     x24, x0
        mov     x0, x24
        mov     x1, x19
        bl      B_CMP
        mov     x27, x0
        mov     x0, x24
        bl      B_FREE
        cmp     x27, #0
        b.gt    .Ltail                // d*d > remaining
        mov     x0, x19
        mov     x1, x20
        bl      B_DIVMOD
        mov     x25, x0
        mov     x26, x1
        ldr     x0, [x26]
        cbnz    x0, .Loddnondiv
        mov     x0, x20
        bl      B_TODEC
        bl      B_PUTS                // print d
        mov     x0, x19
        bl      B_FREE
        mov     x19, x25              // remaining = q
        mov     x0, x26
        bl      B_FREE
        b       .Lodd
.Loddnondiv:
        mov     x0, x25
        bl      B_FREE
        mov     x0, x26
        bl      B_FREE
        mov     x0, x20
        mov     x1, x23
        bl      B_ADD                 // d += step
        mov     x25, x0
        mov     x0, x20
        bl      B_FREE
        mov     x20, x25
        b       .Lodd

.Ltail:
        mov     x0, x19
        mov     x1, x22
        bl      B_CMP
        cmp     x0, #0
        b.le    .Lfinish
        mov     x0, x19
        bl      B_TODEC
        bl      B_PUTS                // remaining is prime
.Lfinish:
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
s_one:   .asciz "1"
s_two:   .asciz "2"
s_three: .asciz "3"
s_usage: .asciz "usage: factor <integer>"
