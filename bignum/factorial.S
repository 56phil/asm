// factorial.S — 100! using the bignum toolbox.
//
// Builds on macOS (clang) and Linux (aarch64 gcc). Prints 100! in decimal.
//   macOS:  clang -o factorial bignum/bignum.S bignum/factorial.S
//   Linux:  gcc   -o factorial bignum/bignum.S bignum/factorial.S

#ifdef __APPLE__
# define SYM(x)   _##x
# define F_FROMDEC _bn_from_dec
# define F_MUL     _bn_mul
# define F_ALLOC   _bn_alloc
# define F_FREE    _bn_free
# define F_TODEC   _bn_to_dec
# define F_PUTS    _puts
#else
# define SYM(x)   x
# define F_FROMDEC bn_from_dec
# define F_MUL     bn_mul
# define F_ALLOC   bn_alloc
# define F_FREE    bn_free
# define F_TODEC   bn_to_dec
# define F_PUTS    puts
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

        // acc = 1
        LOAD_STR x0, s_one
        bl      F_FROMDEC
        mov     x19, x0                // acc (bn*)

        // small = alloc(1); reused as the multiplier for each i
        mov     x0, #1
        bl      F_ALLOC
        mov     x20, x0                // small (bn*, cap 1)

        mov     x21, #2                // i = 2
.Lloop:
        cmp     x21, #100
        b.gt    .Ldone
        mov     x1, #1
        str     x1, [x20]              // small.len = 1
        str     x21, [x20, #16]        // small.limbs[0] = i
        mov     x0, x19
        mov     x1, x20
        bl      F_MUL                  // acc2 = acc * i
        mov     x22, x0
        mov     x0, x19
        bl      F_FREE                 // free old acc
        mov     x19, x22               // acc = acc2
        add     x21, x21, #1
        b       .Lloop

.Ldone:
        mov     x0, x19
        bl      F_TODEC                // x0 = decimal string
        bl      F_PUTS
        mov     x0, x19
        bl      F_FREE
        mov     x0, x20
        bl      F_FREE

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
s_one:  .asciz "1"
