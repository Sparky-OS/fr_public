#!/bin/sh
# Build Stereo Werkkzeug's core: the wz command, the static library with its C interface, the C test, the
# partners' server (swz-mcp), the front library (the panel and the partners' tools for a front end with a
# window) and the drawing process of a live preview (swz-draw). The KDE editor is built by editor/CMakeLists.txt
# from these.
#
#   build.sh OUTDIR [FR_PUBLIC_DIR]
#
# FR_PUBLIC_DIR is the tree this folder sits in (the default) or another checkout of fr_public; Farbrausch's
# operator file and tables are read from it as they are. Needs Zig 0.16 (ZIG, or zig on the PATH) and python3.
#
#   SWZ_FONT_LIBS  the folder that holds the unpacked sources of the libraries the Text operator draws with, the
#                same ones the fitter's build takes (fitter/pixels/build.sh): freetype-2.14.3, harfbuzz-14.4.0,
#                sheenbidi-3.0.0, plutovg, plutosvg, libpng-1.6.59, zlib, brotli, and Unicode's Blocks.txt
#                (Debian forky's source packages were used). They are compiled into the core for every target,
#                so that a text draws the same bytes with glibc, with musl and in WebAssembly.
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
[ -n "${SWZ_FONT_LIBS:-}" ] || { echo "build.sh: set SWZ_FONT_LIBS to the folder with the sources of FreeType, HarfBuzz, SheenBidi, plutovg, plutosvg, libpng, zlib and Brotli and the Unicode block list Blocks.txt: the Text operator draws through them" >&2; exit 1; }
L=$SWZ_FONT_LIBS
one() { set -- $1; [ -e "$1" ] || { echo "build.sh: not found: $1" >&2; exit 1; }; echo "$1"; }
FT=$(one "$L/freetype-*"); HB=$(one "$L/harfbuzz-*"); SB=$(one "$L/sheenbidi-*"); PVG=$(one "$L/*plutovg-*"); PSVG=$(one "$L/*plutosvg-*")
PNG=$(one "$L/libpng-*"); ZL=$(one "$L/zlib-*"); BR=$(one "$L/*brotli-*")
[ -f "$FT/src/base/ftbase.c" ] || { echo "build.sh: no FreeType source in $FT" >&2; exit 1; }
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

# the core's sentences in the ten languages, from the editor's catalogues: the partners' server says a drawing's notes
# with them, and wz and the server say how they are used (src/help.zig). The generator stops when a language lacks one.
python3 "$HERE/editor/tools/gen-note-translations.py" "$HERE/editor/po" > "$OUT/gen/note-translations.zig"

# 2b. the font libraries, once for this target, as one archive every program links: FreeType with every font
#     driver, HarfBuzz with its raster library, SheenBidi, plutovg and plutosvg, libpng, zlib and Brotli, and the
#     edition's Text renderer on them (fitter/pixels/wzfont.c, wztext2.c and wzfontindex.c, not one byte changed;
#     text/swzt_v1.c and swzt_v2.c hold them and say which font index is read). The words are the fitter's own
#     build's; none of this code may be compiled with a rounding of its own (no contraction), like the maths.
#     WebAssembly: fitter/pixels/wasm/setjmp.h stands in for the C library's (which WASI refuses), and
#     wasi-libc's emulations serve where a library maps a file or asks for the process's clock.
GENF=$OUT/gen/fonts
python3 "$HERE/text/gen_headers.py" "$L" "$GENF"
case "$TARGET" in
  wasm32-*) WINC="-I $HERE/fitter/pixels/wasm -D_WASI_EMULATED_MMAN -D_WASI_EMULATED_PROCESS_CLOCKS -D_WASI_EMULATED_SIGNAL"
            WLINK="--stack 16777216 -lwasi-emulated-mman -lwasi-emulated-process-clocks -lwasi-emulated-signal"; WSRC="$HERE/text/swzt_wasm.c" ;;
  *) WINC=""; WLINK=""; WSRC="" ;;
esac
FINC="$WINC -I $GENF -I $FT/include -I $ZL -I $PNG -I $BR/c/include -I $HB/src -I $SB/Headers -I $PVG/include -I $PVG/source -I $PSVG/source"
FDET="-O2 -w -ffp-contract=off -fno-math-errno -fno-sanitize=undefined"
FTD="-DFT_CONFIG_MODULES_H=<ftmodule-p2p.h> -DFT_CONFIG_OPTIONS_H=<ftoption-p2p.h>"
# _GNU_SOURCE: glibc declares nftw (the font index walks folders with it) only when asked
FTC="$FDET -D_GNU_SOURCE -DFT2_BUILD_LIBRARY $FTD $FINC"
HBC="$FDET -fno-exceptions -fno-rtti $FTD -DHAVE_FREETYPE=1 -DHAVE_PNG=1 -DHB_NO_MT -DHAVE_FT_GET_VAR_BLEND_COORDINATES -DHAVE_FT_SET_VAR_BLEND_COORDINATES -DHAVE_FT_DONE_MM_VAR -DHAVE_FT_GET_TRANSFORM $FINC"
FCC="$FDET $FTD -DSB_CONFIG_UNITY -DPLUTOVG_BUILD -DPLUTOVG_BUILD_STATIC -DPLUTOSVG_BUILD -DPLUTOSVG_BUILD_STATIC -DPLUTOSVG_HAS_FREETYPE -DPNG_ARM_NEON_OPT=0 -DPNG_INTEL_SSE_OPT=0 -DPNG_POWERPC_VSX_OPT=0 -DPNG_LOONGARCH_LSX_OPT=0 -DPNG_RISCV_RVV_OPT=0 -DPNG_MIPS_MSA_OPT=0 -DPNG_MIPS_MMI_OPT=0 $FINC"
FTSRC="$FT/src/base/ftsystem.c $FT/src/base/ftinit.c $FT/src/base/ftdebug.c $FT/src/base/ftbase.c $FT/src/base/ftbbox.c
  $FT/src/base/ftbitmap.c $FT/src/base/ftglyph.c $FT/src/base/ftmm.c $FT/src/base/fttype1.c
  $FT/src/truetype/truetype.c $FT/src/sfnt/sfnt.c $FT/src/smooth/smooth.c $FT/src/cff/cff.c $FT/src/cid/type1cid.c
  $FT/src/type1/type1.c $FT/src/type42/type42.c $FT/src/pfr/pfr.c $FT/src/winfonts/winfnt.c $FT/src/pcf/pcf.c $FT/src/bdf/bdf.c
  $FT/src/psaux/psaux.c $FT/src/pshinter/pshinter.c $FT/src/psnames/psnames.c $FT/src/svg/svg.c
  $FT/src/gzip/ftgzip.c $FT/src/lzw/ftlzw.c"
ZLSRC=$(for f in adler32 compress crc32 deflate infback inffast inflate inftrees trees uncompr zutil; do printf '%s ' "$ZL/$f.c"; done)
PNGSRC=$(for f in png pngerror pngget pngmem pngpread pngread pngrio pngrtran pngrutil pngset pngtrans pngwio pngwrite pngwtran pngwutil; do printf '%s ' "$PNG/$f.c"; done)
BRSRC=$(ls "$BR"/c/common/*.c "$BR"/c/dec/*.c | tr '\n' ' ')
# plutovg's rasteriser is compiled from the copy text/gen_headers.py makes of it: the same code without a long
# jump, which the WebAssembly builds do not have (an SVG glyph stopped the module there)
PVGSRC="$(ls "$PVG"/source/*.c | grep -v '/plutovg-ft-raster\.c$' | tr '\n' ' ') $GENF/plutovg-ft-raster.c"
FONTS=$OUT/libswz_fonts.a
# each library's own licence text beside what was built from it, for whoever ships the programs (the editor's
# CMake file installs the folder)
mkdir -p "$OUT/licences"
cp "$FT/docs/FTL.TXT" "$OUT/licences/FreeType-FTL.txt"; cp "$FT/LICENSE.TXT" "$OUT/licences/FreeType-LICENSE.txt"
cp "$HB/COPYING" "$OUT/licences/HarfBuzz-COPYING.txt"; cp "$SB/LICENSE" "$OUT/licences/SheenBidi-LICENSE.txt"
cp "$PVG/LICENSE" "$OUT/licences/plutovg-LICENSE.txt"; cp "$PSVG/LICENSE" "$OUT/licences/plutosvg-LICENSE.txt"
cp "$PNG/LICENSE" "$OUT/licences/libpng-LICENSE.txt"; cp "$ZL/LICENSE" "$OUT/licences/zlib-LICENSE.txt"; cp "$BR/LICENSE" "$OUT/licences/Brotli-LICENSE.txt"
# shellcheck disable=SC2086
"$ZIG" build-lib -target "$TARGET" $CPU -O "$MODE" -lc -lc++ -fPIC -j4 \
  -cflags $HBC -- "$HB/src/harfbuzz.cc" "$HB/src/hb-raster-image.cc" "$HB/src/hb-raster-draw.cc" "$HB/src/hb-raster-paint.cc" \
  -cflags $FTC -- "$HERE/text/swzt_v1.c" "$HERE/text/swzt_v2.c" "$HERE/fitter/pixels/wzfontindex.c" $WSRC $FTSRC \
  -cflags $FCC -I "$SB/Source" -- "$SB/Source/SheenBidi.c" \
  -cflags $FCC -- $PVGSRC "$PSVG/source/plutosvg.c" $ZLSRC $PNGSRC $BRSRC \
  -femit-bin="$FONTS"

# 3. the command. The options stand before the modules: Zig applies an option only to the modules named after it,
#    and a -target after -Mroot is not seen (the build then looks for the host's own C headers).
case "$TARGET" in wasm32-*) WZ=$OUT/wz.wasm ;; *) WZ=$OUT/wz ;; esac
# shellcheck disable=SC2086
"$ZIG" build-exe -target "$TARGET" $CPU -O "$MODE" -lc -lc++ -cflags $CXX -- "$HERE/src/bridge.cpp" "$HERE/extra/pr108/wz4frlib/wz4_extra_bitmap.cpp" -cflags $KTG -- "$HERE/src/ktg_bridge.cpp" "$FR/ktg/gentexture.cpp" -cflags $MATHS -- "$HERE"/maths/musl/*.c \
  "$FONTS" $WLINK \
  --dep optable --dep modernops --dep note_translations -Mroot="$HERE/src/wz.zig" -Moptable="$OUT/gen/optable.zig" -Mmodernops="$HERE/fitter/pixels/modern.zig" \
  -Mnote_translations="$OUT/gen/note-translations.zig" -femit-bin="$WZ"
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
"$ZIG" cc -std=c11 -Wall -Wextra -Werror -O1 -I "$HERE/include" "$HERE/tests/capi_test.c" "$OUT/libstereo_werkkzeug.a" "$FONTS" \
  -target "$TARGET" -lc++ -o "$OUT/capi_test"

# 6. the partners' server, over the C interface only
"$ZIG" build-exe "$OUT/libstereo_werkkzeug.a" "$FONTS" -target "$TARGET" -O "$MODE" -lc -lc++ -I "$HERE/include" \
  --dep note_translations -Mroot="$HERE/src/mcp.zig" -Mnote_translations="$OUT/gen/note-translations.zig" -femit-bin="$OUT/swz-mcp"

# 7. the front library: the panel and the partners' tools for a front end with a window, over the C interface only
"$ZIG" build-lib -target "$TARGET" -O "$MODE" -lc -fPIC -fcompiler-rt -I "$HERE/include" "$HERE/src/front.zig" -femit-bin="$OUT/libswz_front.a"
cp "$HERE/include/stereo_werkkzeug_front.h" "$OUT/"
"$ZIG" cc -std=c11 -Wall -Wextra -Werror -O1 -I "$HERE/include" "$HERE/tests/front_test.c" "$OUT/libswz_front.a" "$OUT/libstereo_werkkzeug.a" "$FONTS" \
  -target "$TARGET" -lc++ -o "$OUT/front_test"

# 8. the drawing process of a front end's live preview
"$ZIG" build-exe -target "$TARGET" -O "$MODE" -lc -lc++ -I "$HERE/include" "$HERE/src/draw.zig" "$OUT/libstereo_werkkzeug.a" "$FONTS" -femit-bin="$OUT/swz-draw"
# 9. the fitter's adapter: the one program that knows how the fitter is started and what it writes. The fitter
#    itself (swz-p2p) is built apart by fitter/pixels/build.sh, which needs FreeType's and HarfBuzz's sources.
"$ZIG" build-exe -target "$TARGET" -O "$MODE" -lc "$HERE/src/fitrun.zig" -femit-bin="$OUT/swz-fit"
echo "build.sh: built $OUT/wz, $OUT/libstereo_werkkzeug.a, $OUT/libswz_front.a, $OUT/capi_test, $OUT/swz-mcp, $OUT/swz-draw and $OUT/swz-fit"
