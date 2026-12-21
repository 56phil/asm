// mr.S — Miller-Rabin probabilistic primality test using the bignum toolbox.
//
// Reads a decimal integer from argv[1], prints "prime" or "composite".
// Fast: O(k · log^3 n) modular operations for k = 12 fixed bases, instead of
// O(sqrt(n)) trial division. With the first 12 primes as bases this is
// DETERMINISTIC for n < 3.3e24 (covers all 64-bit values); above that it is
// probabilistic (Monte-Carlo error bound 4^-12 per the base set).
//
// Builds on macOS (clang) and Linux (aarch64 gcc).
//   macOS:  clang -o mr bignum/bignum.S bignum/mr.S
//   Linux:  gcc   -o mr bignum/bignum.S bignum/mr.S
// Usage: ./mr <integer>

#ifdef __APPLE__
# define SYM(x)    _##x
# define B_FROMDEC _bn_from_dec
# define B_ADD     _bn_add
# define B_SUB     _bn_sub
# define B_MUL     _bn_mul
# define B_DIVMOD  _bn_divmod
# define B_CMP     _bn_cmp
# define B_FREE    _bn_free
# define B_ALLOC   _bn_alloc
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
# define B_ALLOC   bn_alloc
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

// mk_small: x0 = v (1..) -> x0 = bn* with value v (cap 1).
.Lmk_small:
        stp     x29, x30, [sp, #-32]!
        stp     x19, x20, [sp, #16]
        mov     x19, x0
        mov     x0, #1
        bl      B_ALLOC
        mov     x1, #1
        str     x1, [x0]               // len = 1
        str     x19, [x0, #16]         // limbs[0] = v
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #32
        ret

// mulmod: x0=a, x1=b, x2=n -> x0 = (a*b) mod n  (new bn)
.Lmulmod:
        stp     x29, x30, [sp, #-48]!
        stp     x19, x20, [sp, #16]
        str     x21, [sp, #32]
        mov     x19, x2               // n
        bl      B_MUL                 // prod = a*b
        mov     x20, x0               // prod
        mov     x0, x20
        mov     x1, x19
        bl      B_DIVMOD              // q=x0, r=x1
        mov     x21, x1               // r (result)
        bl      B_FREE               // free q
        mov     x0, x20
        bl      B_FREE               // free prod
        mov     x0, x21
        ldr     x21, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #48
        ret

// sqrmod: x0=x, x1=n -> x0 = x*x mod n
.Lsqrmod:
        mov     x2, x1
        mov     x1, x0
        b       .Lmulmod

// powmod: x0=base, x1=e, x2=n -> x0 = base^e mod n  (new bn)
.Lpowmod:
        stp     x29, x30, [sp, #-96]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        stp     x25, x26, [sp, #64]
        mov     x19, x0               // base
        mov     x20, x1               // e
        mov     x21, x2               // n
        mov     x0, #1
        bl      .Lmk_small
        mov     x22, x0               // result = 1
        ldr     x23, [x20]            // e.len
        cbz     x23, .Lpm_end
        sub     x24, x23, #1
        add     x25, x20, #16
        ldr     x26, [x25, x24, lsl #3]// top limb
        clz     x26, x26
        lsl     x23, x23, #6
        sub     x23, x23, x26         // bitlen
        sub     x23, x23, #1          // i = bitlen-1
.Lpm_loop:
        mov     x0, x22
        mov     x1, x21
        bl      .Lsqrmod
        mov     x24, x0
        mov     x0, x22
        bl      B_FREE
        mov     x22, x24              // result = result^2
        lsr     x24, x23, #6          // limb index
        and     x25, x23, #63         // bit position
        add     x26, x20, #16
        ldr     x26, [x26, x24, lsl #3]
        lsr     x26, x26, x25
        and     x26, x26, #1          // bit i of e
        cbz     x26, .Lpm_next
        mov     x0, x22
        mov     x1, x19
        mov     x2, x21
        bl      .Lmulmod
        mov     x24, x0
        mov     x0, x22
        bl      B_FREE
        mov     x22, x24              // result *= base
.Lpm_next:
        subs    x23, x23, #1
        b.ge    .Lpm_loop
.Lpm_end:
        mov     x0, x22
        ldp     x25, x26, [sp, #64]
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #96
        ret

// mr: x0=a, x1=d, x2=n, x3=nm1, x4=s -> x0 = 1 (probably prime) / 0 (witness)
.Lmr:
        stp     x29, x30, [sp, #-112]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        stp     x25, x26, [sp, #64]
        stp     x27, x28, [sp, #80]
        mov     x19, x0               // a
        mov     x20, x1               // d
        mov     x21, x2               // n
        mov     x22, x3               // nm1
        mov     x23, x4               // s
        mov     x0, x19
        mov     x1, x20
        mov     x2, x21
        bl      .Lpowmod              // x = a^d mod n
        mov     x24, x0
        mov     x0, #1
        bl      .Lmk_small
        mov     x25, x0               // one
        mov     x0, x24
        mov     x1, x22
        bl      B_CMP
        cbz     x0, .Lmr_pass         // x == n-1
        mov     x0, x24
        mov     x1, x25
        bl      B_CMP
        cbz     x0, .Lmr_pass         // x == 1
        mov     x26, #1               // j
.Lmr_loop:
        cmp     x26, x23
        b.ge    .Lmr_witness          // squared s-1 times, no n-1
        mov     x0, x24
        mov     x1, x21
        bl      .Lsqrmod
        mov     x27, x0
        mov     x0, x24
        bl      B_FREE
        mov     x24, x27              // x = x^2 mod n
        mov     x0, x24
        mov     x1, x22
        bl      B_CMP
        cbz     x0, .Lmr_pass         // x == n-1
        add     x26, x26, #1
        b       .Lmr_loop
.Lmr_pass:
        mov     x0, x24
        bl      B_FREE
        mov     x0, x25
        bl      B_FREE
        mov     x0, #1
        b       .Lmr_ret
.Lmr_witness:
        mov     x0, x24
        bl      B_FREE
        mov     x0, x25
        bl      B_FREE
        mov     x0, #0
.Lmr_ret:
        ldp     x27, x28, [sp, #80]
        ldp     x25, x26, [sp, #64]
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #112
        ret

// main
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

        bl      B_FROMDEC             // n
        mov     x19, x0
        mov     x0, #1
        bl      .Lmk_small
        mov     x20, x0               // one
        mov     x0, #2
        bl      .Lmk_small
        mov     x21, x0               // two

        // n < 2 => composite
        mov     x0, x19
        mov     x1, x21
        bl      B_CMP
        cmp     x0, #0
        b.lt    .Lnotprime

        // even? (n >= 2, len > 0)
        ldr     x0, [x19, #16]
        and     x0, x0, #1
        cbnz    x0, .Lodd
        mov     x0, x19
        mov     x1, x21
        bl      B_CMP
        cbz     x0, .Lprime           // n == 2
        b       .Lnotprime
.Lodd:
        // nm1 = n - 1
        mov     x0, x19
        mov     x1, x20
        bl      B_SUB
        mov     x22, x0               // nm1
        // factor nm1 = 2^s * d
        mov     x23, x22              // cur = nm1 (kept alive)
        mov     x24, #0               // s
.Lfactor:
        ldr     x0, [x23]
        cbz     x0, .Lfac_done
        ldr     x0, [x23, #16]
        and     x0, x0, #1
        cbnz    x0, .Lfac_done        // cur odd
        mov     x0, x23
        mov     x1, x21               // two
        bl      B_DIVMOD              // q=x0, r=x1
        mov     x28, x0               // q
        mov     x0, x1
        bl      B_FREE               // free r
        cmp     x23, x22
        b.eq    .Lfac_nofree
        mov     x0, x23
        bl      B_FREE               // free previous cur
.Lfac_nofree:
        mov     x23, x28              // cur = q
        add     x24, x24, #1          // s++
        b       .Lfactor
.Lfac_done:
        // d = x23, s = x24
        LOAD_ADDR x27, bases
        mov     x25, #0               // base index
.Lbase_loop:
        ldr     x0, [x27, x25, lsl #3]
        cbz     x0, .Lprime           // all bases pass => probable prime
        mov     x26, x0
        mov     x0, x26
        bl      .Lmk_small
        mov     x26, x0               // a
        mov     x0, x26
        mov     x1, x19
        bl      B_CMP
        cmp     x0, #0
        b.ge    .Lskip               // base >= n: skip
        mov     x0, x26
        mov     x1, x23
        mov     x2, x19
        mov     x3, x22
        mov     x4, x24
        bl      .Lmr
        mov     x28, x0
        mov     x0, x26
        bl      B_FREE
        cbz     x28, .Lnotprime       // witness => composite
        b       .Lnext_base
.Lskip:
        mov     x0, x26
        bl      B_FREE
.Lnext_base:
        add     x25, x25, #1
        b       .Lbase_loop

.Lprime:
        LOAD_ADDR x0, s_prime
        bl      B_PUTS
        b       .Lcleanup
.Lnotprime:
        LOAD_ADDR x0, s_comp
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
bases:   .quad 2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 0
s_prime: .asciz "prime"
s_comp:  .asciz "composite"
s_usage: .asciz "usage: mr <integer>"
