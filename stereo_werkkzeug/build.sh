#!/bin/sh
# Build the Stereo Werkkzeug core: the wz command, the static library with its C interface, and the C test.
#
#   build.sh OUTDIR [FR_PUBLIC_DIR]
#
# FR_PUBLIC_DIR is the tree this folder sits in (the default) or another checkout of fr_public; Farbrausch's
# operator file and tables are read from it as they are. Needs Zig 0.16 (ZIG, or zig on the PATH).
# SWZ_RUN, when set, is put in front of the one program the build runs (the table generator), for example
# a command that runs it in a container.
set -eu
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=$(mkdir -p "$1" && cd "$1" && pwd)
FR=$(cd "${2:-$HERE/..}" && pwd)
ZIG=${ZIG:-zig}
OPS=$FR/altona_wz4/wz4/wz4frlib
[ -f "$OPS/wz3_bitmap_code.cpp" ] || { echo "build.sh: $FR is not a checkout of fr_public (no altona_wz4/wz4/wz4frlib/wz3_bitmap_code.cpp)" >&2; exit 1; }
[ -f "$FR/werkkzeug3/werkops.cpp" ] || { echo "build.sh: $FR has no werkkzeug3/werkops.cpp" >&2; exit 1; }
# The C maths library matters: with glibc the 854 textures of kkrieger.k are byte for byte the pictures of the
# g++ reference; with musl (x86_64-linux-musl, a static program) six of them differ in 1 to 17 bytes.
TARGET=${SWZ_TARGET:-x86_64-linux-gnu}
MODE=${SWZ_MODE:-ReleaseSafe}
export ZIG_GLOBAL_CACHE_DIR="${ZIG_GLOBAL_CACHE_DIR:-$OUT/zigcache}" ZIG_LOCAL_CACHE_DIR="${ZIG_LOCAL_CACHE_DIR:-$OUT/zigcache/local}"
mkdir -p "$OUT/gen"

# 1. the operator table, made from Farbrausch's own sources
"$ZIG" build-exe "$HERE/tools/gen_optable.zig" -target "$TARGET" -O ReleaseSafe -lc -femit-bin="$OUT/gen_optable"
${SWZ_RUN:-} "$OUT/gen_optable" "$FR" "$OUT/gen/optable.zig"

# 2. Farbrausch's operators, compiled as published (the stand-in headers of shim/ come first on the include path)
CXX="-fno-exceptions -fno-rtti -w -fno-strict-aliasing -fno-sanitize=undefined -O2 -msse2 -I $HERE/shim -I $OPS -I $FR/altona_wz4/wz4"

# 3. the command. The options stand before the modules: Zig applies an option only to the modules named after it,
#    and a -target after -Mroot is not seen (the build then looks for the host's own C headers).
# shellcheck disable=SC2086
"$ZIG" build-exe -target "$TARGET" -O "$MODE" -lc -lc++ -cflags $CXX -- "$HERE/src/bridge.cpp" \
  --dep optable -Mroot="$HERE/src/wz.zig" -Moptable="$OUT/gen/optable.zig" -femit-bin="$OUT/wz"

# 4. the library and its C interface
# shellcheck disable=SC2086
"$ZIG" build-lib -target "$TARGET" -O "$MODE" -lc -lc++ -fPIC -cflags $CXX -- "$HERE/src/bridge.cpp" \
  --dep optable -Mroot="$HERE/src/capi.zig" -Moptable="$OUT/gen/optable.zig" -femit-bin="$OUT/libstereo_werkkzeug.a"
cp "$HERE/include/stereo_werkkzeug.h" "$OUT/"

# 5. the C test of the interface
"$ZIG" cc -std=c11 -Wall -Wextra -Werror -O1 -I "$HERE/include" "$HERE/tests/capi_test.c" "$OUT/libstereo_werkkzeug.a" \
  -target "$TARGET" -lc++ -o "$OUT/capi_test"
echo "build.sh: built $OUT/wz, $OUT/libstereo_werkkzeug.a and $OUT/capi_test"
