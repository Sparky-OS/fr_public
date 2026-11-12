#!/bin/sh
# Build Stereo Werkkzeug's core: the wz command, the static library with its C interface, the C test, the
# partners' server (swz-mcp), the front library (the panel and the partners' tools for a front end with a
# window) and the drawing process of a live preview (swz-draw). The KDE editor is built by editor/CMakeLists.txt
# from these.
#
#   build.sh OUTDIR [FR_PUBLIC_DIR]
#
# FR_PUBLIC_DIR is the tree this folder sits in (the default) or another checkout of fr_public; Farbrausch's
# operator file and tables are read from it as they are. Needs Zig 0.16 (ZIG, or zig on the PATH).
#
#   SWZ_TARGET   x86_64-linux-gnu (the default), x86_64-linux-musl (static programs) or wasm32-wasi.
#                For wasm32-wasi only the command is built, as OUTDIR/wz.wasm: the library, the C test and the
#                partners' server are not built for WebAssembly yet, and the build says so.
#   SWZ_WASM_CPU the WebAssembly processor, mvp+simd128 by default; mvp gives a module without SIMD.
#   SWZ_RUN      when set, is put in front of the one program the build runs (the table generator), for
#                example a command that runs it in a container.
#
# Every build draws with the same maths: maths/ carries musl's sinf, cosf, powf and atan2f, compiled into each
# program, so the same procedure gives the same bytes with glibc, with musl and in WebAssembly
# (tests/same-bytes.sh compares the three).
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mkdir -p "$1" && cd "$1" && pwd)
FR=$(cd "${2:-$HERE/..}" && pwd)
ZIG=${ZIG:-zig}
OPS=$FR/altona_wz4/wz4/wz4frlib
[ -f "$OPS/wz3_bitmap_code.cpp" ] || { echo "build.sh: $FR is not a checkout of fr_public (no altona_wz4/wz4/wz4frlib/wz3_bitmap_code.cpp)" >&2; exit 1; }
[ -f "$FR/ktg/gentexture.cpp" ] || { echo "build.sh: $FR has no ktg/gentexture.cpp (OpenKTG)" >&2; exit 1; }
[ -f "$FR/werkkzeug3/werkops.cpp" ] || { echo "build.sh: $FR has no werkkzeug3/werkops.cpp" >&2; exit 1; }
TARGET=${SWZ_TARGET:-x86_64-linux-gnu}
MODE=${SWZ_MODE:-ReleaseSafe}
export ZIG_GLOBAL_CACHE_DIR="${ZIG_GLOBAL_CACHE_DIR:-$OUT/zigcache}" ZIG_LOCAL_CACHE_DIR="${ZIG_LOCAL_CACHE_DIR:-$OUT/zigcache/local}"
mkdir -p "$OUT/gen"

# 0. the carried maths is musl's, unchanged: the checksums of the release's files are beside it
(cd "$HERE/maths/musl" && sha256sum -c --quiet ../musl-1.2.6.sha256) || { echo "build.sh: a file of maths/musl is not the file of musl 1.2.6" >&2; exit 1; }

# 1. the operator table, made from Farbrausch's own sources by a program for this machine (static, so that it
#    also runs inside a plain container)
"$ZIG" build-exe "$HERE/tools/gen_optable.zig" -target x86_64-linux-musl -O ReleaseSafe -lc -femit-bin="$OUT/gen_optable"
${SWZ_RUN:-} "$OUT/gen_optable" "$FR" "$OUT/gen/optable.zig"

# 2. the compiler's words.
#    The maths: no contraction of a*b+c into one rounding (a processor that has such an instruction would round
#    differently from one that has not), no errno.
#    Farbrausch's operators, compiled as published (the stand-in headers of shim/ come first on the include
#    path). x86 has SSE2; elsewhere shim/portable/emmintrin.h stands in for it with plain vector arithmetic.
#    For WebAssembly the processor is named without the saturating float-to-integer conversions: the operator
#    code converts numbers too large for an integer (Cell's power, for one), which C leaves undefined; x86 then
#    gives the lowest integer, and so does the conversion the compiler writes for the first WebAssembly
#    processor, while the saturating one gives the highest and draws another picture.
MATHS="-O2 -ffp-contract=off -fno-math-errno -w -I $HERE/maths -I $HERE/maths/musl -include $HERE/maths/swzm_prefix.h"
CXX="-fno-exceptions -fno-rtti -w -fno-strict-aliasing -fno-sanitize=undefined -O2 -ffp-contract=off -fno-math-errno -I $HERE/shim -I $HERE/maths -I $OPS -I $FR/altona_wz4/wz4 -I $HERE/extra/pr108"
# OpenKTG (fr_public's ktg/, public domain), compiled as published, for the ColorMatrix operator
KTG="-fno-exceptions -fno-rtti -w -fno-sanitize=undefined -O2 -ffp-contract=off -fno-math-errno -I $FR/ktg"
case "$TARGET" in
  wasm32-*) CXX="$CXX -I $HERE/shim/portable"; CPU="-mcpu=${SWZ_WASM_CPU:-mvp+simd128}" ;;
  x86_64-*) CXX="$CXX -msse2"; CPU="" ;;
  *) echo "build.sh: $TARGET is not a target this build knows (x86_64-linux-gnu, x86_64-linux-musl, wasm32-wasi)" >&2; exit 1 ;;
esac

# 3. the command. The options stand before the modules: Zig applies an option only to the modules named after it,
#    and a -target after -Mroot is not seen (the build then looks for the host's own C headers).
case "$TARGET" in wasm32-*) WZ=$OUT/wz.wasm ;; *) WZ=$OUT/wz ;; esac
# shellcheck disable=SC2086
"$ZIG" build-exe -target "$TARGET" $CPU -O "$MODE" -lc -lc++ -cflags $CXX -- "$HERE/src/bridge.cpp" "$HERE/extra/pr108/wz4frlib/wz4_extra_bitmap.cpp" -cflags $KTG -- "$HERE/src/ktg_bridge.cpp" "$FR/ktg/gentexture.cpp" -cflags $MATHS -- "$HERE"/maths/musl/*.c \
  --dep optable --dep modernops -Mroot="$HERE/src/wz.zig" -Moptable="$OUT/gen/optable.zig" -Mmodernops="$HERE/fitter/pixels/modern.zig" -femit-bin="$WZ"
case "$TARGET" in wasm32-*)
  echo "build.sh: built $WZ; the library, the C test and the partners' server are not built for WebAssembly"
  exit 0 ;;
esac

# 4. the library and its C interface. Zig's own helper functions (compiler-rt) go into the archive, so that a
#    program linked by another compiler (the KDE editor, by g++) finds them.
# shellcheck disable=SC2086
"$ZIG" build-lib -target "$TARGET" -O "$MODE" -lc -lc++ -fPIC -fcompiler-rt -cflags $CXX -- "$HERE/src/bridge.cpp" "$HERE/extra/pr108/wz4frlib/wz4_extra_bitmap.cpp" -cflags $KTG -- "$HERE/src/ktg_bridge.cpp" "$FR/ktg/gentexture.cpp" -cflags $MATHS -- "$HERE"/maths/musl/*.c \
  --dep optable --dep modernops -Mroot="$HERE/src/capi.zig" -Moptable="$OUT/gen/optable.zig" -Mmodernops="$HERE/fitter/pixels/modern.zig" -femit-bin="$OUT/libstereo_werkkzeug.a"
cp "$HERE/include/stereo_werkkzeug.h" "$OUT/"

# 5. the C test of the interface
"$ZIG" cc -std=c11 -Wall -Wextra -Werror -O1 -I "$HERE/include" "$HERE/tests/capi_test.c" "$OUT/libstereo_werkkzeug.a" \
  -target "$TARGET" -lc++ -o "$OUT/capi_test"

# 6. the partners' server, over the C interface only
"$ZIG" build-exe -target "$TARGET" -O "$MODE" -lc -lc++ -I "$HERE/include" "$HERE/src/mcp.zig" "$OUT/libstereo_werkkzeug.a" -femit-bin="$OUT/swz-mcp"

# 7. the front library: the panel and the partners' tools for a front end with a window, over the C interface only
"$ZIG" build-lib -target "$TARGET" -O "$MODE" -lc -fPIC -fcompiler-rt -I "$HERE/include" "$HERE/src/front.zig" -femit-bin="$OUT/libswz_front.a"
cp "$HERE/include/stereo_werkkzeug_front.h" "$OUT/"
"$ZIG" cc -std=c11 -Wall -Wextra -Werror -O1 -I "$HERE/include" "$HERE/tests/front_test.c" "$OUT/libswz_front.a" "$OUT/libstereo_werkkzeug.a" \
  -target "$TARGET" -lc++ -o "$OUT/front_test"

# 8. the drawing process of a front end's live preview
"$ZIG" build-exe -target "$TARGET" -O "$MODE" -lc -lc++ -I "$HERE/include" "$HERE/src/draw.zig" "$OUT/libstereo_werkkzeug.a" -femit-bin="$OUT/swz-draw"
# 9. the fitter's adapter: the one program that knows how the fitter is started and what it writes. The fitter
#    itself (swz-p2p) is built apart by fitter/pixels/build.sh, which needs FreeType's and HarfBuzz's sources.
"$ZIG" build-exe -target "$TARGET" -O "$MODE" -lc "$HERE/src/fitrun.zig" -femit-bin="$OUT/swz-fit"
echo "build.sh: built $OUT/wz, $OUT/libstereo_werkkzeug.a, $OUT/libswz_front.a, $OUT/capi_test, $OUT/swz-mcp, $OUT/swz-draw and $OUT/swz-fit"
