# asm

Two minimal raw-syscall `Hello, World!` demos (no libc), plus an arbitrary-
precision integer ("bignum") toolbox and demos built on it (the toolbox uses
libc `malloc`/`free`).

| File | Platform | Object format | Entry point | Syscall trap |
|------|----------|---------------|-------------|--------------|
| `hello.s` | macOS (Apple silicon) | Mach-O | `_main` | `svc #0x80`, number in `x16` |
| `linux-hello.s` | Linux (aarch64) | ELF | `_start` | `svc #0`, number in `x8` |

## Syscall reference

| | macOS | Linux |
|---|---|---|
| `write` | 4 | 64 |
| `exit` | 1 | 93 |
| Number register | `x16` | `x8` |
| Trap instruction | `svc #0x80` | `svc #0` |

## Building

### macOS

```sh
clang -o hello hello.s
./hello
```

### Linux (aarch64)

Any Linux aarch64 toolchain works (binutils `as`/`ld`, or `gcc`/`clang`):

```sh
as -o linux-hello.o linux-hello.s
ld -o linux-hello linux-hello.o
./linux-hello
```

On an Apple Silicon Mac without a Linux machine, a native-speed VM via
[Lima](https://lima-vm.io) works well (no emulation):

```sh
limactl start --name=linux-arm64 --mount-only '~:w'
limactl shell linux-arm64    # $HOME is mounted at the same path inside
```

## Bignum toolbox

`bignum/bignum.S` is an arbitrary-precision unsigned integer library in AArch64
assembly, depending only on libc `malloc`/`free`. A single source builds on both
macOS (Mach-O) and Linux (ELF) through the `SYM` symbol-prefix macro.

Numbers are heap blocks of little-endian 64-bit limbs, kept normalized (no
leading-zero limbs). The API (documented in the file header): `bn_alloc`,
`bn_free`, `bn_add`, `bn_sub`, `bn_mul`, `bn_divmod`, `bn_cmp`, `bn_to_dec`,
`bn_from_dec`. Operations are unsigned; subtraction requires `a >= b`, division
requires a nonzero divisor. Division is schoolbook bitwise long division —
correct, not fast.

Build and run the test suite (20 checks; exit code = number of failures):

```sh
# macOS
clang -o bignum/bignum_test bignum/bignum.S bignum/bignum_test.S
./bignum/bignum_test

# Linux (aarch64)
gcc -o bignum/bignum_test bignum/bignum.S bignum/bignum_test.S
./bignum/bignum_test
```

The `bignum/factorial.S` demo computes 100! by repeated `bn_mul` and prints it
in decimal (158 digits):

```sh
clang -o bignum/factorial bignum/bignum.S bignum/factorial.S
./bignum/factorial
```

The `bignum/fibonacci.S` demo prints the first 100 Fibonacci numbers (F0..F99)
using repeated `bn_add`:

```sh
clang -o bignum/fibonacci bignum/bignum.S bignum/fibonacci.S
./bignum/fibonacci
```

The `bignum/fibn.S` demo prints the n-th Fibonacci number, n read from argv[1]:

```sh
clang -o bignum/fibn bignum/bignum.S bignum/fibn.S
./bignum/fibn 100        # 354224848179261915075
```

The `bignum/prime.S` demo tests an integer from argv[1] for primality by trial
division (using `bn_mul` for `d*d`, `bn_cmp`, and `bn_divmod`), printing
`prime` or `composite`:

```sh
clang -o bignum/prime bignum/bignum.S bignum/prime.S
./bignum/prime 2147483647     # prime
```

The `bignum/mr.S` demo is a fast Miller-Rabin primality test (12 fixed bases,
first primes 2..37 — deterministic below 3.3e24, i.e. all 64-bit inputs;
probabilistic above). It runs in O(k·log³n) modular operations via `bn_mul`
and `bn_divmod`, versus trial division's O(√n):

```sh
clang -o bignum/mr bignum/bignum.S bignum/mr.S
./bignum/mr 18446744073709551557     # prime
./bignum/mr 18446744073709551615     # composite
```

The `bignum/gcd.S` demo prints gcd(a, b) for two integers from argv[1] and
argv[2], using the Euclidean algorithm (repeated `bn_divmod`):

```sh
clang -o bignum/gcd bignum/bignum.S bignum/gcd.S
./bignum/gcd 12 18        # 6
```

The `bignum/binom.S` demo prints the binomial coefficient C(n,k) from
argv[1], argv[2] using the multiplicative formula C(n,k)=∏(n−k+i)/i (exact at
each step via `bn_mul` + `bn_divmod`):

```sh
clang -o bignum/binom bignum/bignum.S bignum/binom.S
./bignum/binom 52 5       # 2598960
```

The `bignum/factor.S` demo prints the prime factors of its argument (one per
line, ascending), by trial division (strip 2s, then odd `d` while `d*d <= n`):

```sh
clang -o bignum/factor bignum/bignum.S bignum/factor.S
./bignum/factor 600851475143    # 71 839 1471 6857
```

For large numbers, `bignum/rho.S` uses Miller-Rabin + Pollard's rho (heuristic
O(n^1/4) per split) instead of trial division, so it factors inputs with big
prime factors that trial division cannot:

```sh
clang -o bignum/rho bignum/bignum.S bignum/rho.S
./bignum/rho 170141183460469231731687303715884105727   # 2^127-1 (prime)
./bignum/rho 1000000016000000063                         # 1000000007 1000000009
```

The `bignum/pf.S` demo prints a compact factorization in the same form as the
Forth `factor.fs`: the input, `=`, then factors ascending with repeated primes
grouped as `p^e` (exponent omitted when 1). It uses the same Miller-Rabin +
Pollard's rho engine as `rho.S`:

```sh
clang -o bignum/pf bignum/bignum.S bignum/pf.S
./bignum/pf 100                      # 100 = 2^2 * 5^2
./bignum/pf 600851475143             # 600851475143 = 71 * 839 * 1471 * 6857
./bignum/pf 1000000016000000063      # 1000000016000000063 = 1000000007 * 1000000009
```

## License

MIT — see [LICENSE](LICENSE).
