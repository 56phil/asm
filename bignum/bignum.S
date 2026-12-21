// bignum.S — arbitrary-precision unsigned integer arithmetic, AArch64 assembly.
//
// A "bn" is a heap block:
//   [0]    u64 len        limbs in use (len == 0 means zero)
//   [8]    u64 cap        limbs allocated
//   [16+]  u64 limbs      little-endian: limbs[0] is least significant
//
// Invariants: values are normalized (no leading-zero limbs). Public
// operations allocate their result. Unsigned only: bn_sub requires a >= b;
// bn_divmod requires b != 0. Division is schoolbook bitwise long division —
// correct, not fast. Subtraction tracks the borrow in a register (no
// sbb/sbc: carry-flag conventions differ between GNU as and llvm-mc).
//
// Portable: one source builds on macOS (Mach-O) and Linux (ELF); SYM
// prefixes symbols on macOS. libc supplies malloc/free. Build:
//   macOS:  clang -o prog bignum.S your_main.S
//   Linux:  gcc   -o prog bignum.S your_main.S
//
// API:
//   bn_alloc(cap)    -> x0 = bn*        len = 0, limbs zeroed; NULL on OOM
//   bn_free(bn)
//   bn_add(a, b)     -> x0 = bn*        a + b
//   bn_sub(a, b)     -> x0 = bn*        a - b    (requires a >= b)
//   bn_mul(a, b)     -> x0 = bn*        a * b
//   bn_divmod(a, b)  -> x0 = q, x1 = r           a / b, a % b  (requires b != 0)
//   bn_cmp(a, b)     -> x0 = -1 / 0 / 1
//   bn_to_dec(a)     -> x0 = char*               decimal string, malloc'd, NUL-terminated
//   bn_from_dec(s)   -> x0 = bn*                 parses ASCII digits, no sign support

#ifdef __APPLE__
# define SYM(x) _##x
#else
# define SYM(x) x
#endif

        .text

// --------------------------------------------------------------- allocation

        .globl  SYM(bn_alloc)
SYM(bn_alloc):                         // x0 = cap -> x0 = bn* (NULL on OOM)
        stp     x29, x30, [sp, #-32]!
        stp     x19, x20, [sp, #16]
        mov     x19, x0                // cap
        lsl     x0, x0, #3
        add     x0, x0, #16
        bl      SYM(malloc)
        cbz     x0, .Lalloc_out
        str     xzr, [x0]              // len = 0
        str     x19, [x0, #8]          // cap
        add     x2, x0, #16            // limbs
        mov     x20, xzr
.Lalloc_zero:
        cmp     x20, x19
        b.ge    .Lalloc_out
        str     xzr, [x2, x20, lsl #3]
        add     x20, x20, #1
        b       .Lalloc_zero
.Lalloc_out:
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #32
        ret

        .globl  SYM(bn_free)
SYM(bn_free):                          // x0 = bn
        b       SYM(free)              // tail call; bn pointer == block start

// ---------------------------------------------------------------------- add

        .globl  SYM(bn_add)
SYM(bn_add):                           // x0 = a, x1 = b -> x0 = a + b
        stp     x29, x30, [sp, #-32]!
        stp     x19, x20, [sp, #16]
        mov     x19, x0                // a
        mov     x20, x1                // b
        ldr     x1, [x19]              // alen
        ldr     x2, [x20]              // blen
        cmp     x1, x2
        csel    x0, x1, x2, gt         // max(alen, blen)
        add     x0, x0, #1             // cap = max + 1
        bl      SYM(bn_alloc)          // x0 = r
        add     x2, x0, #16            // r limbs
        add     x3, x19, #16           // a limbs
        add     x4, x20, #16           // b limbs
        ldr     x5, [x19]              // alen
        ldr     x6, [x20]              // blen
        cmp     x5, x6
        csel    x7, x5, x6, lt         // min(alen, blen)
        mov     x8, xzr                // i
        mov     x9, xzr                // carry
.Ladd_main:
        cmp     x8, x7
        b.ge    .Ladd_tail
        ldr     x10, [x3, x8, lsl #3]  // la
        ldr     x11, [x4, x8, lsl #3]  // lb
        adds    x12, x10, x11          // s1 = la + lb (adds: sets C)
        adc     x13, xzr, xzr          // x13 = carry out of s1
        adds    x12, x12, x9           // s = s1 + carry in (adds: sets C)
        adc     x13, x13, xzr          // x13 = total carry out
        str     x12, [x2, x8, lsl #3]
        mov     x9, x13
        add     x8, x8, #1
        b       .Ladd_main
.Ladd_tail:
        cmp     x5, x6
        csel    x10, x3, x4, ge        // longer operand's limbs
        csel    x11, x5, x6, ge        // its length
.Ladd_tail_loop:
        cmp     x8, x11
        b.ge    .Ladd_carry
        ldr     x13, [x10, x8, lsl #3]
        adds    x13, x13, x9           // adds: sets C for adc below
        adc     x9, xzr, xzr           // carry out
        str     x13, [x2, x8, lsl #3]
        add     x8, x8, #1
        b       .Ladd_tail_loop
.Ladd_carry:
        cbz     x9, .Ladd_len
        str     x9, [x2, x11, lsl #3]  // final carry limb
        add     x11, x11, #1
.Ladd_len:
        str     x11, [x0]              // r.len (no strip needed: top limb nonzero)
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #32
        ret

// ---------------------------------------------------------------------- sub

        .globl  SYM(bn_sub)
SYM(bn_sub):                           // x0 = a, x1 = b -> x0 = a - b (requires a >= b)
        stp     x29, x30, [sp, #-32]!
        stp     x19, x20, [sp, #16]
        mov     x19, x0
        mov     x20, x1
        ldr     x0, [x19]              // cap = alen
        bl      SYM(bn_alloc)
        add     x2, x0, #16            // r limbs
        add     x3, x19, #16           // a limbs
        add     x4, x20, #16           // b limbs
        ldr     x5, [x19]              // alen
        ldr     x6, [x20]              // blen
        mov     x7, #1                 // one
        mov     x8, xzr                // i
        mov     x9, xzr                // borrow (0/1)
.Lsub_main:
        cmp     x8, x6
        b.ge    .Lsub_tail
        ldr     x10, [x3, x8, lsl #3]  // la
        ldr     x11, [x4, x8, lsl #3]  // lb
        sub     x12, x10, x11          // la - lb
        sub     x12, x12, x9           // - borrow in
        str     x12, [x2, x8, lsl #3]
        cmp     x10, x11
        csel    x12, xzr, x7, hi       // la > lb (unsigned) -> borrow 0; else tentative 1
        csel    x9, x9, x12, eq        // la == lb -> borrow in; else tentative
        add     x8, x8, #1
        b       .Lsub_main
.Lsub_tail:
        cmp     x8, x5
        b.ge    .Lsub_done
        ldr     x10, [x3, x8, lsl #3]  // la (b exhausted)
        sub     x12, x10, x9           // la - borrow in
        str     x12, [x2, x8, lsl #3]
        cmp     x10, x9
        csel    x9, x7, xzr, lo        // la < borrow in (unsigned) -> borrow 1
        add     x8, x8, #1
        b       .Lsub_tail
.Lsub_done:
        str     x5, [x0]               // len = alen
        bl      .Lstrip
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #32
        ret

// ---------------------------------------------------------------------- mul

        .globl  SYM(bn_mul)
SYM(bn_mul):                           // x0 = a, x1 = b -> x0 = a * b
        stp     x29, x30, [sp, #-48]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        mov     x19, x0                // a
        mov     x20, x1                // b
        ldr     x1, [x19]              // alen
        ldr     x2, [x20]              // blen
        add     x0, x1, x2             // cap = alen + blen
        bl      SYM(bn_alloc)          // x0 = r (limbs zeroed)
        add     x21, x0, #16           // r limbs
        ldr     x1, [x19]              // alen
        ldr     x2, [x20]              // blen
        add     x3, x19, #16           // a limbs
        add     x4, x20, #16           // b limbs
        mov     x5, xzr                // i
.Lmul_row:
        cmp     x5, x1
        b.ge    .Lmul_done
        mov     x6, xzr                // carry
        mov     x7, xzr                // j
.Lmul_col:
        cmp     x7, x2
        b.ge    .Lmul_row_carry
        ldr     x8, [x3, x5, lsl #3]   // a[i]
        ldr     x9, [x4, x7, lsl #3]   // b[j]
        mul     x10, x8, x9            // lo
        umulh   x11, x8, x9            // hi
        mov     x12, x5
        add     x12, x12, x7           // k = i + j
        ldr     x13, [x21, x12, lsl #3]// r[k]
        adds    x10, x10, x13          // adds: sets C for adc
        adc     x11, x11, xzr
        adds    x10, x10, x6           // adds: sets C for adc
        adc     x11, x11, xzr
        str     x10, [x21, x12, lsl #3]
        mov     x6, x11
        add     x7, x7, #1
        b       .Lmul_col
.Lmul_row_carry:
        mov     x12, x5
        add     x12, x12, x2           // k = i + blen
.Lmul_rc:
        cbz     x6, .Lmul_row_next
        ldr     x13, [x21, x12, lsl #3]
        adds    x13, x13, x6           // adds: sets C for adc
        adc     x6, xzr, xzr
        str     x13, [x21, x12, lsl #3]
        add     x12, x12, #1
        b       .Lmul_rc
.Lmul_row_next:
        add     x5, x5, #1
        b       .Lmul_row
.Lmul_done:
        ldr     x1, [x19]
        ldr     x2, [x20]
        add     x3, x1, x2
        str     x3, [x0]               // r.len = alen + blen
        bl      .Lstrip
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #48
        ret

// ---------------------------------------------------------------------- cmp

        .globl  SYM(bn_cmp)
SYM(bn_cmp):                           // x0 = a, x1 = b -> x0 = -1 / 0 / 1 (normalized inputs)
        ldr     x2, [x0]               // alen
        ldr     x3, [x1]               // blen
        cmp     x2, x3
        b.eq    .Lcmp_limbs
        b.hi    .Lcmp_one              // more limbs (normalized) => a > b
        mvn     x0, xzr                // -1
        ret
.Lcmp_one:
        mov     x0, #1
        ret
.Lcmp_limbs:
        cbz     x2, .Lcmp_eq           // both zero
        add     x4, x0, #16            // a limbs
        add     x5, x1, #16            // b limbs
        mov     x6, x2
        sub     x6, x6, #1             // i = alen - 1
.Lcmp_loop:
        ldr     x7, [x4, x6, lsl #3]
        ldr     x8, [x5, x6, lsl #3]
        cmp     x7, x8
        b.hi    .Lcmp_one
        b.lo    .Lcmp_mone             // unsigned lower (b.lt is signed and misfires)
        subs    x6, x6, #1             // C=0 on underflow (i was 0)
        b.cc    .Lcmp_eq               // all limbs equal => equal
        b       .Lcmp_loop
.Lcmp_mone:
        mvn     x0, xzr
        ret
.Lcmp_eq:
        mov     x0, xzr
        ret

// -------------------------------------------------------------------- divmod

        .globl  SYM(bn_divmod)
SYM(bn_divmod):                        // x0 = a, x1 = b (b != 0) -> x0 = q, x1 = r
        stp     x29, x30, [sp, #-64]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        mov     x19, x0                // a
        mov     x20, x1                // b
        ldr     x0, [x19]              // alen
        bl      SYM(bn_alloc)          // q = alloc(alen)
        mov     x21, x0                // q
        ldr     x0, [x20]              // blen
        add     x0, x0, #1             // cap = blen + 1
        bl      SYM(bn_alloc)          // r = alloc(blen + 1)
        mov     x22, x0                // r
        ldr     x1, [x19]              // alen
        cbz     x1, .Ldiv_out          // a == 0 => q = r = 0
        lsl     x23, x1, #6            // nbits = alen * 64
        sub     x23, x23, #1           // i = nbits - 1
.Ldiv_bit:
        mov     x0, x22
        bl      .Lshl1                 // r <<= 1
        mov     x0, x23                // i
        and     x1, x0, #63            // bit position
        lsr     x2, x0, #6             // limb index
        add     x3, x19, #16
        ldr     x4, [x3, x2, lsl #3]   // a's limb
        mov     x5, #1
        lsl     x5, x5, x1             // mask
        and     x4, x4, x5             // bit i of a
        lsr     x4, x4, x1             // normalize to bit (0/1)
        ldr     x6, [x22, #16]         // r.limbs[0]
        orr     x6, x6, x4
        str     x6, [x22, #16]
        ldr     x6, [x22]
        cbnz    x6, .Ldiv_cmp
        mov     x6, #1
        str     x6, [x22]              // first bit set: len = 1
.Ldiv_cmp:
        mov     x0, x22
        mov     x1, x20
        bl      SYM(bn_cmp)
        cmp     x0, #0
        b.lt    .Ldiv_next             // r < b
        mov     x0, x22
        mov     x1, x20
        bl      .Lsub_ip               // r -= b
        mov     x0, x23                // set bit i of q
        and     x1, x0, #63
        lsr     x2, x0, #6
        mov     x3, #1
        lsl     x3, x3, x1
        add     x4, x21, #16
        ldr     x5, [x4, x2, lsl #3]
        orr     x5, x5, x3
        str     x5, [x4, x2, lsl #3]
.Ldiv_next:
        subs    x23, x23, #1
        b.ge    .Ldiv_bit              // while i >= 0
        mov     x0, x21
        ldr     x1, [x19]
        str     x1, [x0]               // q.len = alen
        bl      .Lstrip
        mov     x0, x22
        bl      .Lstrip                // normalize remainder (len 0 for zero)
.Ldiv_out:
        mov     x0, x21                // q
        mov     x1, x22                // r
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #64
        ret

// ------------------------------------------------------- in-place helpers

.Lstrip:                               // x0 = bn; strip leading zero limbs
        ldr     x1, [x0]               // len
.Lstrip_loop:
        subs    x2, x1, #1             // len - 1; C=0 on underflow (len == 0)
        b.cc    .Lstrip_ret
        add     x3, x0, #16
        ldr     x4, [x3, x2, lsl #3]   // limb[len-1]
        cbnz    x4, .Lstrip_ret
        str     x2, [x0]               // len--
        mov     x1, x2
        b       .Lstrip_loop
.Lstrip_ret:
        ret

.Lshl1:                                // x0 = bn; x <<= 1 in place (capacity sufficient)
        ldr     x1, [x0]
        cbz     x1, .Lshl1_ret
        add     x2, x0, #16
        mov     x3, xzr                // carry
        mov     x4, xzr                // i
.Lshl1_loop:
        ldr     x5, [x2, x4, lsl #3]
        mov     x6, x5
        lsr     x6, x6, #63            // carry out
        lsl     x5, x5, #1
        orr     x5, x5, x3
        str     x5, [x2, x4, lsl #3]
        mov     x3, x6
        add     x4, x4, #1
        cmp     x4, x1
        b.lt    .Lshl1_loop
        cbz     x3, .Lshl1_ret
        str     x3, [x2, x1, lsl #3]   // carry limb at index len
        add     x1, x1, #1
        str     x1, [x0]
.Lshl1_ret:
        ret

.Lsub_ip:                              // x0 = r, x1 = b; r -= b in place (r >= b)
        ldr     x2, [x0]               // rlen
        ldr     x3, [x1]               // blen
        add     x4, x0, #16
        add     x5, x1, #16
        mov     x7, #1                 // one
        mov     x6, xzr                // i
        mov     x8, xzr                // borrow (0/1)
.Lsubip_main:
        cmp     x6, x3
        b.ge    .Lsubip_tail
        ldr     x9, [x4, x6, lsl #3]   // lr
        ldr     x10, [x5, x6, lsl #3]  // lb
        sub     x11, x9, x10           // lr - lb
        sub     x11, x11, x8           // - borrow in
        str     x11, [x4, x6, lsl #3]
        cmp     x9, x10
        csel    x11, xzr, x7, hi       // lr > lb (unsigned) -> borrow 0; else tentative 1
        csel    x8, x8, x11, eq        // lr == lb -> borrow in; else tentative
        add     x6, x6, #1
        b       .Lsubip_main
.Lsubip_tail:
        cmp     x6, x2
        b.ge    .Lsubip_done
        ldr     x9, [x4, x6, lsl #3]
        sub     x11, x9, x8            // lr - borrow in
        str     x11, [x4, x6, lsl #3]
        cmp     x9, x8
        csel    x8, x7, xzr, lo        // lr < borrow in (unsigned) -> borrow 1
        add     x6, x6, #1
        b       .Lsubip_tail
.Lsubip_done:
        str     x2, [x0]               // len = rlen
        b       .Lstrip

.Lmul_small:                           // x0 = bn, x1 = m (< 2^32); x *= m in place
        ldr     x2, [x0]
        cbz     x2, .Lms_ret           // 0 * m = 0
        add     x3, x0, #16
        mov     x4, xzr                // carry
        mov     x5, xzr                // i
.Lms_loop:
        ldr     x6, [x3, x5, lsl #3]
        mul     x7, x6, x1             // lo
        umulh   x8, x6, x1             // hi (< m)
        adds    x7, x7, x4             // adds: sets C for adc
        adc     x8, x8, xzr
        str     x7, [x3, x5, lsl #3]
        mov     x4, x8
        add     x5, x5, #1
        cmp     x5, x2
        b.lt    .Lms_loop
        cbz     x4, .Lms_ret
        str     x4, [x3, x2, lsl #3]   // carry limb (capacity sufficient)
        add     x2, x2, #1
        str     x2, [x0]
.Lms_ret:
        ret

.Ladd_small:                           // x0 = bn, x1 = d (< 2^32); x += d in place
        ldr     x2, [x0]
        cbnz    x2, .Las_nz
        cbz     x1, .Las_ret           // 0 + 0 = 0
        str     x1, [x0, #16]
        mov     x3, #1
        str     x3, [x0]
        ret
.Las_nz:
        add     x3, x0, #16
        ldr     x4, [x3]
        adds    x4, x4, x1             // adds: sets C
        str     x4, [x3]
        adc     x5, xzr, xzr
        cbz     x5, .Las_ret
        mov     x6, #1
.Las_loop:
        cmp     x6, x2
        b.ge    .Las_grow
        ldr     x4, [x3, x6, lsl #3]
        adds    x4, x4, x5             // adds: sets C
        str     x4, [x3, x6, lsl #3]
        adc     x5, xzr, xzr
        cbz     x5, .Las_ret
        add     x6, x6, #1
        b       .Las_loop
.Las_grow:
        str     x5, [x3, x2, lsl #3]   // carry limb (capacity sufficient)
        add     x2, x2, #1
        str     x2, [x0]
.Las_ret:
        ret

// --------------------------------------------------------------- decimal I/O

        .globl  SYM(bn_to_dec)
SYM(bn_to_dec):                        // x0 = a -> x0 = char* (malloc'd, NUL-terminated)
        stp     x29, x30, [sp, #-80]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        stp     x25, x26, [sp, #64]
        mov     x19, x0                // a
        ldr     x0, [x19]              // alen
        lsl     x21, x0, #4            // size = alen * 20 + 2
        add     x21, x21, x0, lsl #2
        add     x21, x21, #2
        mov     x0, x21
        bl      SYM(malloc)
        mov     x20, x0                // buf
        ldr     x1, [x19]
        cbz     x1, .Ltd_zero
        sub     x22, x21, #2           // pos: digits written downward from here
        mov     x23, x19               // cur = a
        mov     x25, xzr               // prev = 0
.Ltd_loop:
        ldr     x1, [x23]
        cbz     x1, .Ltd_done
#ifdef __APPLE__
        adrp    x1, bn_ten@PAGE
        add     x1, x1, bn_ten@PAGEOFF
#else
        adrp    x1, bn_ten
        add     x1, x1, :lo12:bn_ten
#endif
        mov     x0, x23
        bl      SYM(bn_divmod)         // x0 = q, x1 = r
        mov     x24, x0                // q
        ldr     x2, [x1, #16]          // r.limbs[0] (< 10)
        add     x2, x2, #48
        strb    w2, [x20, x22]
        subs    x22, x22, #1
        mov     x0, x1
        bl      SYM(bn_free)           // free r
        cbz     x25, .Ltd_noprev
        mov     x0, x25
        bl      SYM(bn_free)           // free previous q
.Ltd_noprev:
        mov     x23, x24               // cur = q
        mov     x25, x24               // prev = q
        b       .Ltd_loop
.Ltd_done:
        mov     x0, x23
        bl      SYM(bn_free)           // free final q (len 0)
        sub     x0, x21, #1            // size-1: one past the highest digit
        strb    wzr, [x20, x0]         // NUL-terminate after the digits
        add     x0, x20, x22           // string starts at buf + pos + 1
        add     x0, x0, #1
        b       .Ltd_ret
.Ltd_zero:
        mov     x22, #48
        strb    w22, [x20]
        strb    wzr, [x20, #1]
        mov     x0, x20
.Ltd_ret:
        ldp     x25, x26, [sp, #64]
        ldp     x23, x24, [sp, #48]
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #80
        ret

        .globl  SYM(bn_from_dec)
SYM(bn_from_dec):                      // x0 = s (ASCII digits) -> x0 = bn*
        stp     x29, x30, [sp, #-48]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        mov     x19, x0                // s
        mov     x22, xzr               // index
.Lfd_scan:
        ldrb    w2, [x19, x22]
        cbz     w2, .Lfd_scanned
        add     x22, x22, #1
        b       .Lfd_scan
.Lfd_scanned:
        mov     x2, #19
        udiv    x0, x22, x2            // n / 19
        add     x0, x0, #2             // cap = n/19 + 2
        bl      SYM(bn_alloc)
        mov     x20, x0                // val
        mov     x22, xzr               // index
.Lfd_loop:
        ldrb    w2, [x19, x22]
        sub     w3, w2, #48
        cmp     w3, #9
        b.hi    .Lfd_done              // NUL or non-digit: stop
        mov     x21, x3                // digit
        mov     x0, x20
        mov     x1, #10
        bl      .Lmul_small            // val *= 10
        mov     x0, x20
        mov     x1, x21
        bl      .Ladd_small            // val += digit
        add     x22, x22, #1           // index++
        b       .Lfd_loop
.Lfd_done:
        mov     x0, x20
        bl      .Lstrip
        mov     x0, x20
        ldp     x21, x22, [sp, #32]
        ldp     x19, x20, [sp, #16]
        ldp     x29, x30, [sp], #48
        ret

// ---------------------------------------------------------- read-only data

#ifdef __APPLE__
        .section __TEXT,__const
#else
        .section .rodata
#endif
bn_ten:
        .quad   1                      // len
        .quad   1                      // cap
        .quad   10                     // limbs[0] = 10
