# The maths the operators draw with

Farbrausch's texture operators call four functions whose results the C standard leaves to each library: sine, cosine, power and the two-argument arc tangent, in single precision.
Two C libraries round a few of their values differently, and then one procedure draws two pictures: of the 854 named textures of `kkrieger.k`, six differed between a program using glibc's functions and one using Zig's and musl's.
So the core carries one implementation and compiles it into every program it builds.

- **Which:** musl's `sinf`, `cosf`, `powf`, `atan2f` and `logf` (the natural logarithm, which the operators of pull request #108 call), release 1.2.6, with the files they need (23 source files, `libm.h`, `fp_arch.h`). They are in `musl/`, not one byte changed; `musl-1.2.6.sha256` lists their checksums, and `build.sh` stops when a file differs.
- **From where:** `https://musl.libc.org/releases/musl-1.2.6.tar.gz`, SHA-256 `d585fd3b613c66151fc3249e8ed44f77020cb5e6c1e635a616d3f9f82460512a`, signature checked against musl's published key on 11 November 2026.
- **Licence:** musl's, the MIT licence; `musl/COPYRIGHT` is its whole text, and each file keeps its own notice (Sun Microsystems for the files that came from FreeBSD's msun, Arm Limited for `powf` and `logf`).
- **How it is kept apart:** `swzm_prefix.h` is put in front of every file when it is compiled and gives every function and table a name of the core's own (`swzm_sinf`, ...), so the carried functions never meet the C library's. `swzm.h` declares the five the operators call; `shim/base/types.hpp` calls only those.
- **How it is compiled:** `-ffp-contract=off` (a multiply and an add are never fused into one rounding) and `-fno-math-errno`, the same for every target.
- **What stays the processor's:** square root, absolute value and rounding up, which IEEE 754 defines exactly.

`tests/same-bytes.sh` draws the 854 textures with the glibc build, the musl build and the WebAssembly build and compares every byte.
`tests/reference/glibc-differences.tsv` lists the six textures that changed against the first reference, which drew with glibc 2.43's own functions: 1 to 17 bytes of 786,432 each, every one by a single step.

Credit, as the files and musl's `COPYRIGHT` name them: Rich Felker and the musl contributors; Sun Microsystems (SunPro), Ian Lance Taylor and Bruce D. Evans for the single-precision sine, cosine and arc tangent, which came from FreeBSD's msun; Arm Limited for `powf` and `logf`.
