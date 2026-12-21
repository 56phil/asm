// pf.S — print the prime factorization of a decimal integer >= 2 in the
// same form as the Forth factor.fs: "N = f * f^e * f^e", exponents omitted
// when 1, factors ascending and grouped.
//
// Strategy (same as rho.S): Miller-Rabin primality plus Pollard's rho
// splitting; factors are collected, sorted, then grouped during printing.
// Fast for large n with big prime factors (heuristic O(n^{1/4}) per split).
//
// Builds on macOS (clang) and Linux (aarch64 gcc).
//   macOS:  clang -o pf bignum/bignum.S bignum/pf.S
//   Linux:  gcc   -o pf bignum/bignum.S bignum/pf.S
// Usage: ./pf <integer>
// Example: ./pf 100   ->   100 = 2^2 * 5^2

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
# define B_TODEC   _bn_to_dec
# define B_PUTS    _puts
# define B_STRLEN  _strlen
# define B_WRITE   _write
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
# define B_TODEC   bn_to_dec
# define B_PUTS    puts
# define B_STRLEN  strlen
# define B_WRITE   write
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

// ---------------------------------------------------------------- output
.Lemit:                               // x0 = NUL-terminated string -> write(1,...)
        stp     x29, x30, [sp, #-32]!
        stp     x19, x20, [sp, #16]
        mov     x19, x0
        bl      B_STRLEN
        mov     x2, x0
        mov     x0, #1
        mov     x1, x19
        bl      B_WRITE
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #32
        ret

.Lput_u64:                            // x0 = value -> decimal digits
        stp     x29, x30, [sp, #-64]!
        str     x19, [sp, #16]
        add     x19, sp, #64
        strb    wzr, [x19, #-1]       // NUL terminator at the buffer end
        mov     x1, x0
        mov     x2, #10
        sub     x19, x19, #1          // pos = NUL slot
.Lpu_loop:
        udiv    x3, x1, x2
        msub    x4, x3, x2, x1        // rem = value % 10
        add     x4, x4, #48
        sub     x19, x19, #1
        strb    w4, [x19]
        mov     x1, x3
        cbnz    x1, .Lpu_loop
        mov     x0, x19
        bl      .Lemit
        ldr     x19, [sp, #16]
        ldp     x29, x30, [sp], #64
        ret

// ---------------------------------------------------------------- mk_small
.Lmk_small:                            // x0=v(>=1) -> bn*
        stp     x29, x30, [sp, #-32]!
        stp     x19, x20, [sp, #16]
        mov     x19, x0
        mov     x0, #1
        bl      B_ALLOC
        mov     x1, #1
        str     x1, [x0]
        str     x19, [x0, #16]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #32
        ret

// ---------------------------------------------------------------- bn_copy
.Lbn_copy:                             // x0=x -> new bn
        stp     x29, x30, [sp, #-48]!
        stp     x19, x20, [sp, #16]
        str     x21, [sp, #32]
        mov     x19, x0
        ldr     x20, [x19]             // len
        cbz     x20, .Lcp_zero
        mov     x0, x20
        bl      B_ALLOC
        mov     x21, x0
        add     x2, x19, #16
        add     x3, x21, #16
        mov     x4, xzr
.Lcp_loop:
        ldr     x5, [x2, x4, lsl #3]
        str     x5, [x3, x4, lsl #3]
        add     x4, x4, #1
        cmp     x4, x20
        b.lt    .Lcp_loop
        str     x20, [x21]
        mov     x0, x21
        b       .Lcp_ret
.Lcp_zero:
        mov     x0, #0
        bl      B_ALLOC
.Lcp_ret:
        ldr     x21, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #48
        ret

// ---------------------------------------------------------------- mulmod
.Lmulmod:                             // x0=a,x1=b,x2=n -> (a*b)%n new
        stp     x29, x30, [sp, #-48]!
        stp     x19, x20, [sp, #16]
        str     x21, [sp, #32]
        mov     x19, x2
        bl      B_MUL
        mov     x20, x0
        mov     x0, x20
        mov     x1, x19
        bl      B_DIVMOD
        mov     x21, x1
        bl      B_FREE                // free q
        mov     x0, x20
        bl      B_FREE                // free prod
        mov     x0, x21
        ldr     x21, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #48
        ret

// ---------------------------------------------------------------- sqrmod
.Lsqrmod:                             // x0=x,x1=n -> x*x%n
        mov     x2, x1
        mov     x1, x0
        b       .Lmulmod

// ---------------------------------------------------------------- modadd
.Lmodadd:                             // x0=a,x1=b,x2=n -> (a+b)%n new
        stp     x29, x30, [sp, #-48]!
        stp     x19, x20, [sp, #16]
        str     x21, [sp, #32]
        mov     x19, x2
        bl      B_ADD
        mov     x20, x0
        mov     x0, x20
        mov     x1, x19
        bl      B_CMP
        cmp     x0, #0
        b.lt    .Lma_ret
        mov     x0, x20
        mov     x1, x19
        bl      B_SUB
        mov     x21, x0
        mov     x0, x20
        bl      B_FREE
        mov     x20, x21
.Lma_ret:
        mov     x0, x20
        ldr     x21, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #48
        ret

// ---------------------------------------------------------------- powmod
.Lpowmod:                             // x0=base,x1=e,x2=n -> base^e%n
        stp     x29, x30, [sp, #-96]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        stp     x25, x26, [sp, #64]
        mov     x19, x0
        mov     x20, x1
        mov     x21, x2
        mov     x0, #1
        bl      .Lmk_small
        mov     x22, x0
        ldr     x23, [x20]
        cbz     x23, .Lpm_end
        sub     x24, x23, #1
        add     x25, x20, #16
        ldr     x26, [x25, x24, lsl #3]
        clz     x26, x26
        lsl     x23, x23, #6
        sub     x23, x23, x26
        sub     x23, x23, #1
.Lpm_loop:
        mov     x0, x22
        mov     x1, x21
        bl      .Lsqrmod
        mov     x24, x0
        mov     x0, x22
        bl      B_FREE
        mov     x22, x24
        lsr     x24, x23, #6
        and     x25, x23, #63
        add     x26, x20, #16
        ldr     x26, [x26, x24, lsl #3]
        lsr     x26, x26, x25
        and     x26, x26, #1
        cbz     x26, .Lpm_next
        mov     x0, x22
        mov     x1, x19
        mov     x2, x21
        bl      .Lmulmod
        mov     x24, x0
        mov     x0, x22
        bl      B_FREE
        mov     x22, x24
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

// ---------------------------------------------------------------- mr
.Lmr:                                 // x0=a,x1=d,x2=n,x3=nm1,x4=s -> 1/0
        stp     x29, x30, [sp, #-112]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        stp     x25, x26, [sp, #64]
        stp     x27, x28, [sp, #80]
        mov     x19, x0
        mov     x20, x1
        mov     x21, x2
        mov     x22, x3
        mov     x23, x4
        mov     x0, x19
        mov     x1, x20
        mov     x2, x21
        bl      .Lpowmod
        mov     x24, x0
        mov     x0, #1
        bl      .Lmk_small
        mov     x25, x0
        mov     x0, x24
        mov     x1, x22
        bl      B_CMP
        cbz     x0, .Lmr_pass
        mov     x0, x24
        mov     x1, x25
        bl      B_CMP
        cbz     x0, .Lmr_pass
        mov     x26, #1
.Lmr_loop:
        cmp     x26, x23
        b.ge    .Lmr_witness
        mov     x0, x24
        mov     x1, x21
        bl      .Lsqrmod
        mov     x27, x0
        mov     x0, x24
        bl      B_FREE
        mov     x24, x27
        mov     x0, x24
        mov     x1, x22
        bl      B_CMP
        cbz     x0, .Lmr_pass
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

// ---------------------------------------------------------------- is_prime
.Lis_prime:                           // x0=n(borrowed) -> 1/0
        stp     x29, x30, [sp, #-96]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        stp     x25, x26, [sp, #64]
        stp     x27, x28, [sp, #80]
        mov     x19, x0
        mov     x0, #2
        bl      .Lmk_small
        mov     x20, x0               // two
        mov     x0, x19
        mov     x1, x20
        bl      B_CMP
        cmp     x0, #0
        b.ge    .Lip_ge2
        mov     x27, #0
        b       .Lip_cleanup
.Lip_ge2:
        mov     x0, x19
        mov     x1, x20
        bl      B_CMP
        cbz     x0, .Lip_is2
        ldr     x0, [x19, #16]
        and     x0, x0, #1
        cbz     x0, .Lip_even
        mov     x0, #1
        bl      .Lmk_small
        mov     x21, x0               // one
        mov     x0, x19
        mov     x1, x21
        bl      B_SUB
        mov     x22, x0               // nm1
        mov     x23, x22              // cur
        mov     x24, xzr              // s
.Lip_fac:
        ldr     x0, [x23]
        cbz     x0, .Lip_facdone
        ldr     x0, [x23, #16]
        and     x0, x0, #1
        cbnz    x0, .Lip_facdone
        mov     x0, x23
        mov     x1, x20
        bl      B_DIVMOD
        mov     x25, x0
        mov     x26, x1
        mov     x0, x26
        bl      B_FREE
        cmp     x23, x22
        b.eq    .Lip_facnofree
        mov     x0, x23
        bl      B_FREE
.Lip_facnofree:
        mov     x23, x25
        add     x24, x24, #1
        b       .Lip_fac
.Lip_facdone:
        LOAD_ADDR x28, ipbases
        mov     x25, xzr
.Lip_base:
        ldr     x0, [x28, x25, lsl #3]
        cbz     x0, .Lip_prime
        bl      .Lmk_small
        mov     x26, x0
        mov     x0, x26
        mov     x1, x19
        bl      B_CMP
        cmp     x0, #0
        b.ge    .Lip_skipbase
        mov     x0, x26
        mov     x1, x23
        mov     x2, x19
        mov     x3, x22
        mov     x4, x24
        bl      .Lmr
        mov     x27, x0
        mov     x0, x26
        bl      B_FREE
        cbz     x27, .Lip_composite
        b       .Lip_nextbase
.Lip_skipbase:
        mov     x0, x26
        bl      B_FREE
.Lip_nextbase:
        add     x25, x25, #1
        b       .Lip_base
.Lip_prime:
        mov     x27, #1
        b       .Lip_cleanup2
.Lip_composite:
        mov     x27, #0
.Lip_cleanup2:
        cmp     x23, x22
        b.eq    .Lip_nodfree
        mov     x0, x23
        bl      B_FREE
.Lip_nodfree:
        mov     x0, x22
        bl      B_FREE
        mov     x0, x21
        bl      B_FREE
        b       .Lip_cleanup
.Lip_is2:
        mov     x27, #1
        b       .Lip_cleanup
.Lip_even:
        mov     x27, #0
.Lip_cleanup:
        mov     x0, x20
        bl      B_FREE
        mov     x0, x27
        ldp     x27, x28, [sp, #80]
        ldp     x25, x26, [sp, #64]
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #96
        ret

// ---------------------------------------------------------------- gcd (owned)
.Lgcd_owned:                          // x0=x(owned),x1=y(owned) -> gcd new (frees x,y)
        stp     x29, x30, [sp, #-48]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        mov     x19, x0
        mov     x20, x1
.Lgcd_loop:
        ldr     x0, [x20]
        cbz     x0, .Lgcd_done
        mov     x0, x19
        mov     x1, x20
        bl      B_DIVMOD
        mov     x21, x0               // q
        mov     x22, x1               // r
        mov     x0, x21
        bl      B_FREE
        mov     x0, x19
        bl      B_FREE
        mov     x19, x20
        mov     x20, x22
        b       .Lgcd_loop
.Lgcd_done:
        mov     x0, x20               // y (== 0), free it
        bl      B_FREE
        mov     x0, x19
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #48
        ret

// ---------------------------------------------------------------- rho
.Lrho:                                // x0=n(borrowed) -> nontrivial factor new
        stp     x29, x30, [sp, #-112]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        stp     x25, x26, [sp, #64]
        stp     x27, x28, [sp, #80]
        mov     x19, x0
        ldr     x0, [x19, #16]
        and     x0, x0, #1
        cbnz    x0, .Lrho_odd
        mov     x0, #2
        bl      .Lmk_small
        b       .Lrho_ret            // even -> factor 2
.Lrho_odd:
        mov     x0, #1
        bl      .Lmk_small
        mov     x20, x0               // c
.Lrho_retry:
        mov     x0, #2
        bl      .Lmk_small
        mov     x21, x0               // x
        mov     x0, #2
        bl      .Lmk_small
        mov     x22, x0               // y
.Lrho_loop:
        // x = f(x)
        mov     x0, x21
        mov     x1, x21
        mov     x2, x19
        bl      .Lmulmod
        mov     x27, x0
        mov     x0, x27
        mov     x1, x20
        mov     x2, x19
        bl      .Lmodadd
        mov     x28, x0
        mov     x0, x27
        bl      B_FREE
        mov     x0, x21
        bl      B_FREE
        mov     x21, x28             // x = f(x)
        // y = f(f(y))
        mov     x0, x22
        mov     x1, x22
        mov     x2, x19
        bl      .Lmulmod
        mov     x27, x0
        mov     x0, x27
        mov     x1, x20
        mov     x2, x19
        bl      .Lmodadd
        mov     x28, x0              // t1
        mov     x0, x27
        bl      B_FREE
        mov     x0, x28
        mov     x1, x28
        mov     x2, x19
        bl      .Lmulmod
        mov     x27, x0
        mov     x0, x27
        mov     x1, x20
        mov     x2, x19
        bl      .Lmodadd
        mov     x27, x0              // t2
        mov     x0, x28
        bl      B_FREE
        mov     x0, x22
        bl      B_FREE
        mov     x22, x27             // y = f(f(y))
        mov     x0, x21
        mov     x1, x22
        bl      B_CMP
        cmp     x0, #0
        blt     .Lrho_xlty
        mov     x0, x21
        mov     x1, x22
        bl      B_SUB
        mov     x23, x0              // diff = x-y
        b       .Lrho_diff
.Lrho_xlty:
        mov     x0, x22
        mov     x1, x21
        bl      B_SUB
        mov     x23, x0              // diff = y-x
.Lrho_diff:
        mov     x0, x19
        bl      .Lbn_copy
        mov     x24, x0              // ncopy
        mov     x0, x23
        mov     x1, x24
        bl      .Lgcd_owned          // d = gcd(diff,n)
        mov     x25, x0
        mov     x0, x25
        mov     x1, x19
        bl      B_CMP
        cbz     x0, .Lrho_newc         // d==n
        mov     x0, #1
        bl      .Lmk_small
        mov     x26, x0              // one
        mov     x0, x25
        mov     x1, x26
        bl      B_CMP
        mov     x27, x0
        mov     x0, x26
        bl      B_FREE
        cbz     x27, .Lrho_advance   // d==1
        mov     x0, x25
        b       .Lrho_found
.Lrho_advance:
        mov     x0, x25
        bl      B_FREE              // free d (==1)
        b       .Lrho_loop
.Lrho_newc:
        mov     x0, x21
        bl      B_FREE
        mov     x0, x22
        bl      B_FREE
        mov     x0, x25
        bl      B_FREE
        mov     x0, #1
        bl      .Lmk_small
        mov     x27, x0             // one
        mov     x0, x20
        mov     x1, x27
        bl      B_ADD
        mov     x28, x0
        mov     x0, x20
        bl      B_FREE
        mov     x0, x27
        bl      B_FREE
        mov     x20, x28           // c += 1
        b       .Lrho_retry
.Lrho_found:
        mov     x27, x0            // factor
        mov     x0, x21
        bl      B_FREE
        mov     x0, x22
        bl      B_FREE
        mov     x0, x20
        bl      B_FREE
        mov     x0, x27
.Lrho_ret:
        ldp     x27, x28, [sp, #80]
        ldp     x25, x26, [sp, #64]
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #112
        ret

// ---------------------------------------------------------------- append
.Lappend:                             // x0=bn (kept); drops if full
        stp     x29, x30, [sp, #-32]!
        str     x19, [sp, #16]
        mov     x19, x0
        LOAD_ADDR x1, g_cnt
        ldr     x2, [x1]
        cmp     x2, #4096
        b.ge    .Lap_drop
        LOAD_ADDR x3, g_ptr
        str     x19, [x3, x2, lsl #3]
        add     x2, x2, #1
        str     x2, [x1]
        b       .Lap_ret
.Lap_drop:
        mov     x0, x19
        bl      B_FREE
.Lap_ret:
        ldr     x19, [sp, #16]
        ldp     x29, x30, [sp], #32
        ret

// ---------------------------------------------------------------- factor
.Lfactor:                             // x0=n(owned) -> appends factors
        stp     x29, x30, [sp, #-64]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        mov     x19, x0
        mov     x0, #1
        bl      .Lmk_small
        mov     x20, x0              // one
.Lf_two:
        mov     x0, x19
        mov     x1, x20
        bl      B_CMP
        cbz     x0, .Lf_one          // n == 1
        ldr     x0, [x19, #16]
        and     x0, x0, #1
        cbnz    x0, .Lf_aftertwo     // odd
        mov     x0, #2
        bl      .Lmk_small
        bl      .Lappend             // append 2
        mov     x0, #2
        bl      .Lmk_small
        mov     x21, x0             // two
        mov     x0, x19
        mov     x1, x21
        bl      B_DIVMOD
        mov     x22, x0
        mov     x23, x1
        mov     x0, x23
        bl      B_FREE             // free r
        mov     x0, x21
        bl      B_FREE             // free two
        mov     x0, x19
        bl      B_FREE             // free old n
        mov     x19, x22           // n = q
        b       .Lf_two
.Lf_aftertwo:
        mov     x0, x19
        bl      .Lis_prime
        cbnz    x0, .Lf_prime
        // composite: d=rho(n); q=n/d
        mov     x0, x19
        bl      .Lrho
        mov     x21, x0            // d
        mov     x0, x19
        mov     x1, x21
        bl      B_DIVMOD
        mov     x22, x0            // q
        mov     x23, x1
        mov     x0, x23
        bl      B_FREE            // free r
        mov     x0, x19
        bl      B_FREE            // free n
        mov     x0, x21
        bl      .Lfactor           // factor(d)
        mov     x0, x22
        bl      .Lfactor           // factor(q)
        mov     x0, x20
        bl      B_FREE            // free one
        b       .Lf_ret
.Lf_prime:
        mov     x0, x19
        bl      .Lappend           // keep prime n
        mov     x0, x20
        bl      B_FREE
        b       .Lf_ret
.Lf_one:
        mov     x0, x19
        bl      B_FREE            // free n (==1)
        mov     x0, x20
        bl      B_FREE
.Lf_ret:
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #64
        ret

// ---------------------------------------------------------------- main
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
        ldr     x0, [x1, #8]
        cbz     x0, .Lusage

        // reject non-digit characters
        mov     x2, x0
.Lchk_loop:
        ldrb    w3, [x2]
        cbz     w3, .Lchk_ok
        sub     w4, w3, #48
        cmp     w4, #9
        b.hi    .Lbad
        add     x2, x2, #1
        b       .Lchk_loop
.Lchk_ok:
        bl      B_FROMDEC
        mov     x19, x0              // n

        // n < 2 -> error
        mov     x0, #2
        bl      .Lmk_small
        mov     x20, x0
        mov     x0, x19
        mov     x1, x20
        bl      B_CMP
        mov     x21, x0
        mov     x0, x20
        bl      B_FREE
        cmp     x21, #0
        b.lt    .Lbad2

        // decimal form of n, kept for the "N = " prefix
        mov     x0, x19
        bl      B_TODEC
        mov     x22, x0              // str

        mov     x0, x19
        bl      .Lfactor             // consumes n

        // ---- insertion sort g_ptr[0..cnt) ascending ----
        LOAD_ADDR x21, g_ptr
        LOAD_ADDR x23, g_cnt
        ldr     x20, [x23]           // cnt
        mov     x23, #1
.Lsort_outer:
        cmp     x23, x20
        b.ge    .Lsort_done
        ldr     x24, [x21, x23, lsl #3]   // key
        sub     x25, x23, #1
.Lsort_inner:
        cmp     x25, #0
        b.lt    .Lsort_place
        ldr     x26, [x21, x25, lsl #3]
        mov     x0, x26
        mov     x1, x24
        bl      B_CMP
        cmp     x0, #0
        b.le    .Lsort_place
        add     x27, x25, #1
        str     x26, [x21, x27, lsl #3]
        sub     x25, x25, #1
        b       .Lsort_inner
.Lsort_place:
        add     x27, x25, #1
        str     x24, [x21, x27, lsl #3]
        add     x23, x23, #1
        b       .Lsort_outer
.Lsort_done:

        // ---- print "N = f * f^e ..." ----
        mov     x0, x22
        bl      .Lemit               // N (bn_to_dec buffer: not freeable)
        LOAD_ADDR x0, s_eq
        bl      .Lemit

        mov     x23, #0              // i
.Lgrp_outer:
        cmp     x23, x20
        b.ge    .Lgrp_done
        ldr     x24, [x21, x23, lsl #3]   // cur
        mov     x25, #1                   // e
        add     x26, x23, #1              // j
.Lgrp_count:
        cmp     x26, x20
        b.ge    .Lgrp_emit
        ldr     x0, [x21, x26, lsl #3]
        mov     x1, x24
        bl      B_CMP
        cbnz    x0, .Lgrp_emit
        add     x25, x25, #1
        add     x26, x26, #1
        b       .Lgrp_count
.Lgrp_emit:
        cbz     x23, .Lgrp_nostar
        LOAD_ADDR x0, s_star
        bl      .Lemit
.Lgrp_nostar:
        mov     x0, x24
        bl      B_TODEC
        bl      .Lemit
        cmp     x25, #1
        b.eq    .Lgrp_nocaret
        LOAD_ADDR x0, s_caret
        bl      .Lemit
        mov     x0, x25
        bl      .Lput_u64
.Lgrp_nocaret:
        mov     x0, x24
        bl      B_FREE
        mov     x23, x26
        b       .Lgrp_outer
.Lgrp_done:
        LOAD_ADDR x0, s_nl
        bl      .Lemit
        mov     x0, #0
        b       .Lret

.Lbad:
        b       .Lusage
.Lbad2:
        mov     x0, x19
        bl      B_FREE
        LOAD_ADDR x0, s_bad
        bl      B_PUTS
        mov     x0, #1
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
        .section __DATA,__data
#else
        .section .data
#endif
        .p2align 3
g_cnt:  .quad 0
g_ptr:  .space 32768

#ifdef __APPLE__
        .section __TEXT,__const
#else
        .section .rodata
#endif
ipbases: .quad 2, 3, 5, 7, 11, 13, 17, 19, 23, 29, 31, 37, 0
s_eq:    .asciz " = "
s_star:  .asciz " * "
s_caret: .asciz "^"
s_nl:    .asciz "\n"
s_usage: .asciz "usage: pf <integer>"
s_bad:   .asciz "pf: N must be an integer >= 2"
