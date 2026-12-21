// bignum_test.S — test harness for the bignum toolbox.
//
// Builds and runs on macOS (clang) and Linux (aarch64 gcc). The exit code is
// the number of failed checks. Each check prints "ok N - ..." or a FAIL block
// with got/expected. stdout is unbuffered so progress is visible on pipes.

#ifdef __APPLE__
# define SYM(x)     _##x
# define T_FROMDEC  _bn_from_dec
# define T_ADD      _bn_add
# define T_SUB      _bn_sub
# define T_MUL      _bn_mul
# define T_DIVMOD   _bn_divmod
# define T_CMP      _bn_cmp
# define T_TODEC    _bn_to_dec
# define T_PUTS     _puts
# define T_STRCMP   _strcmp
#else
# define SYM(x)     x
# define T_FROMDEC  bn_from_dec
# define T_ADD      bn_add
# define T_SUB      bn_sub
# define T_MUL      bn_mul
# define T_DIVMOD   bn_divmod
# define T_CMP      bn_cmp
# define T_TODEC    bn_to_dec
# define T_PUTS     puts
# define T_STRCMP   strcmp
#endif

// x19 = failures; x20 = got; x21 = expected; x22/x23 = operands; x24 = scratch.
// All callee-saved, so they survive bl.

        .macro  LOAD_STR reg, lbl
#ifdef __APPLE__
        adrp    \reg, \lbl@PAGE
        add     \reg, \reg, \lbl@PAGEOFF
#else
        adrp    \reg, \lbl
        add     \reg, \reg, :lo12:\lbl
#endif
        .endm

        .macro  PARSE_OPERANDS a, b
        LOAD_STR x0, \a
        bl      T_FROMDEC
        mov     x22, x0
        LOAD_STR x0, \b
        bl      T_FROMDEC
        mov     x23, x0
        .endm

// Check op(a, b), decimal-converted, compared against exp.
        .macro  TEST_ARITH op, a, b, exp, mok, mfl
        PARSE_OPERANDS \a, \b
        mov     x0, x22
        mov     x1, x23
        bl      \op
        bl      T_TODEC
        mov     x20, x0
        LOAD_STR x21, \exp
        mov     x0, x20
        mov     x1, x21
        bl      T_STRCMP
        cbnz    x0, 90f
        LOAD_STR x0, \mok
        bl      T_PUTS
        b       99f
90:     add     x19, x19, #1
        LOAD_STR x0, \mfl
        bl      T_PUTS
        LOAD_STR x0, sg
        bl      T_PUTS
        mov     x0, x20
        bl      T_PUTS
        LOAD_STR x0, se
        bl      T_PUTS
        mov     x0, x21
        bl      T_PUTS
99:
        .endm

// Check divmod(a, b): quotient against eq, remainder against er.
        .macro  TEST_DIVMOD a, b, eq, er, mok, mfl
        PARSE_OPERANDS \a, \b
        mov     x0, x22
        mov     x1, x23
        bl      T_DIVMOD
        mov     x20, x0                // q
        mov     x24, x1                // r
        bl      T_TODEC
        mov     x20, x0
        LOAD_STR x21, \eq
        mov     x0, x20
        mov     x1, x21
        bl      T_STRCMP
        cbnz    x0, 90f
        mov     x0, x24
        bl      T_TODEC
        mov     x20, x0
        LOAD_STR x21, \er
        mov     x0, x20
        mov     x1, x21
        bl      T_STRCMP
        cbnz    x0, 90f
        LOAD_STR x0, \mok
        bl      T_PUTS
        b       99f
90:     add     x19, x19, #1
        LOAD_STR x0, \mfl
        bl      T_PUTS
        LOAD_STR x0, sg
        bl      T_PUTS
        mov     x0, x20
        bl      T_PUTS
        LOAD_STR x0, se
        bl      T_PUTS
        mov     x0, x21
        bl      T_PUTS
99:
        .endm

// Check cmp(a, b) == expect (-1 / 0 / 1).
        .macro  TEST_CMP a, b, expect, mok, mfl
        PARSE_OPERANDS \a, \b
        mov     x0, x22
        mov     x1, x23
        bl      T_CMP
        cmp     x0, \expect
        b.ne    90f
        LOAD_STR x0, \mok
        bl      T_PUTS
        b       99f
90:     add     x19, x19, #1
        LOAD_STR x0, \mfl
        bl      T_PUTS
99:
        .endm

// Check round trip: to_dec(from_dec(s)) == s.
        .macro  TEST_RT s, mok, mfl
        LOAD_STR x0, \s
        bl      T_FROMDEC
        mov     x22, x0
        mov     x0, x22
        bl      T_TODEC
        mov     x20, x0
        LOAD_STR x21, \s
        mov     x0, x20
        mov     x1, x21
        bl      T_STRCMP
        cbnz    x0, 90f
        LOAD_STR x0, \mok
        bl      T_PUTS
        b       99f
90:     add     x19, x19, #1
        LOAD_STR x0, \mfl
        bl      T_PUTS
        LOAD_STR x0, sg
        bl      T_PUTS
        mov     x0, x20
        bl      T_PUTS
        LOAD_STR x0, se
        bl      T_PUTS
        mov     x0, x21
        bl      T_PUTS
99:
        .endm

        .text
        .globl  SYM(main)
SYM(main):
        stp     x29, x30, [sp, #-64]!
        stp     x19, x20, [sp, #16]
        stp     x21, x22, [sp, #32]
        stp     x23, x24, [sp, #48]
        mov     x19, xzr               // failures

        TEST_ARITH T_ADD, s_1, s_1, s_2, ok_1, fl_1
        TEST_ARITH T_ADD, s_264m1, s_1, s_264, ok_2, fl_2
        TEST_ARITH T_ADD, s_n40, s_1, s_10e40, ok_3, fl_3
        TEST_ARITH T_SUB, s_264, s_1, s_264m1, ok_4, fl_4
        TEST_ARITH T_SUB, s_p20, s_p20, s_0, ok_5, fl_5
        TEST_ARITH T_MUL, s_264m1, s_264m1, s_sq, ok_6, fl_6
        TEST_ARITH T_MUL, s_p20, s_p19, s_prod, ok_7, fl_7
        TEST_ARITH T_ADD, s_0, s_0, s_0, ok_8, fl_8
        TEST_DIVMOD s_10e30, s_7, s_q10e30, s_r10e30, ok_9, fl_9
        TEST_DIVMOD s_100, s_7, s_14, s_2, ok_10, fl_10
        TEST_DIVMOD s_n40, s_mod, s_qn40, s_rn40, ok_11, fl_11
        TEST_CMP s_007, s_7, 0, ok_12, fl_12
        TEST_CMP s_2, s_10, -1, ok_13, fl_13
        TEST_CMP s_10, s_2, 1, ok_14, fl_14
        TEST_RT s_2e256, ok_15, fl_15
        TEST_RT s_0, ok_16, fl_16
        TEST_DIVMOD s_264, s_264m1, s_1, s_1, ok_17, fl_17
        TEST_CMP s_2_63, s_1, 1, ok_18, fl_18
        TEST_ARITH T_SUB, s_264m1, s_2_63, s_2_63m1, ok_19, fl_19
        TEST_ARITH T_SUB, s_264, s_2_63, s_2_63, ok_20, fl_20

        mov     x0, x19                // exit code = failures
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
sg:      .asciz "  got:      "
se:      .asciz "  expected: "

ok_1:    .asciz "ok 1 - add: 1 + 1 = 2"
fl_1:    .asciz "FAIL 1 - add: 1 + 1 = 2"
ok_2:    .asciz "ok 2 - add: carry across limb boundary"
fl_2:    .asciz "FAIL 2 - add: carry across limb boundary"
ok_3:    .asciz "ok 3 - add: (10^40 - 1) + 1"
fl_3:    .asciz "FAIL 3 - add: (10^40 - 1) + 1"
ok_4:    .asciz "ok 4 - sub: borrow across limb boundary"
fl_4:    .asciz "FAIL 4 - sub: borrow across limb boundary"
ok_5:    .asciz "ok 5 - sub: a - a = 0"
fl_5:    .asciz "FAIL 5 - sub: a - a = 0"
ok_6:    .asciz "ok 6 - mul: (2^64 - 1)^2"
fl_6:    .asciz "FAIL 6 - mul: (2^64 - 1)^2"
ok_7:    .asciz "ok 7 - mul: 20-digit x 20-digit"
fl_7:    .asciz "FAIL 7 - mul: 20-digit x 20-digit"
ok_8:    .asciz "ok 8 - add: 0 + 0 = 0"
fl_8:    .asciz "FAIL 8 - add: 0 + 0 = 0"
ok_9:    .asciz "ok 9 - divmod: 10^30 / 7"
fl_9:    .asciz "FAIL 9 - divmod: 10^30 / 7"
ok_10:   .asciz "ok 10 - divmod: 100 / 7 = 14 remainder 2"
fl_10:   .asciz "FAIL 10 - divmod: 100 / 7 = 14 remainder 2"
ok_11:   .asciz "ok 11 - divmod: (10^40 - 1) / 999999999"
fl_11:   .asciz "FAIL 11 - divmod: (10^40 - 1) / 999999999"
ok_12:   .asciz "ok 12 - cmp: 007 == 7 (normalized)"
fl_12:   .asciz "FAIL 12 - cmp: 007 == 7 (normalized)"
ok_13:   .asciz "ok 13 - cmp: 2 < 10"
fl_13:   .asciz "FAIL 13 - cmp: 2 < 10"
ok_14:   .asciz "ok 14 - cmp: 10 > 2"
fl_14:   .asciz "FAIL 14 - cmp: 10 > 2"
ok_15:   .asciz "ok 15 - round trip: 2^256 + 12345"
fl_15:   .asciz "FAIL 15 - round trip: 2^256 + 12345"
ok_16:   .asciz "ok 16 - round trip: 0"
fl_16:   .asciz "FAIL 16 - round trip: 0"
ok_17:   .asciz "ok 17 - divmod: 2^64 / (2^64-1) = 1 r 1 (top-bit divisor)"
fl_17:   .asciz "FAIL 17 - divmod: 2^64 / (2^64-1) = 1 r 1 (top-bit divisor)"
ok_18:   .asciz "ok 18 - cmp: 2^63 > 1 (top-bit limb)"
fl_18:   .asciz "FAIL 18 - cmp: 2^63 > 1 (top-bit limb)"
ok_19:   .asciz "ok 19 - sub: (2^64-1) - 2^63 (top-bit borrow)"
fl_19:   .asciz "FAIL 19 - sub: (2^64-1) - 2^63 (top-bit borrow)"
ok_20:   .asciz "ok 20 - sub: 2^64 - 2^63 = 2^63"
fl_20:   .asciz "FAIL 20 - sub: 2^64 - 2^63 = 2^63"

s_0:     .asciz "0"
s_1:     .asciz "1"
s_2:     .asciz "2"
s_7:     .asciz "7"
s_10:    .asciz "10"
s_14:    .asciz "14"
s_100:   .asciz "100"
s_007:   .asciz "007"
s_264m1: .asciz "18446744073709551615"
s_264:   .asciz "18446744073709551616"
s_n40:   .asciz "9999999999999999999999999999999999999999"
s_10e40: .asciz "10000000000000000000000000000000000000000"
s_p20:   .asciz "12345678901234567890"
s_p19:   .asciz "98765432109876543210"
s_sq:    .asciz "340282366920938463426481119284349108225"
s_prod:  .asciz "1219326311370217952237463801111263526900"
s_10e30: .asciz "1000000000000000000000000000000"
s_q10e30:.asciz "142857142857142857142857142857"
s_r10e30:.asciz "1"
s_mod:   .asciz "999999999"
s_qn40:  .asciz "10000000010000000010000000010000"
s_rn40:  .asciz "9999"
s_2e256: .asciz "115792089237316195423570985008687907853269984665640564039457584007913129652281"
s_2_63:  .asciz "9223372036854775808"
s_2_63m1:.asciz "9223372036854775807"
