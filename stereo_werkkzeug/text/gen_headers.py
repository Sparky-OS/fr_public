#!/usr/bin/env python3
"""The headers the font libraries are compiled with: gen_headers.py LIBS_DIR OUT_DIR

They are the ones the fitter's own build makes (../fitter/pixels/build.sh), so that the core and the fitter
compile FreeType, HarfBuzz and the Text renderer the same way and draw the same bytes:
  ublocks.h         Unicode's blocks (LIBS_DIR/Blocks.txt), for the font index's coverage column
  uvariant.h        which characters are presentation variants, specialist letters, or drawings (general
                    categories So and Sm, and private use, where icon fonts put their pictures), from this
                    Python's Unicode data
and one more for the core's own question "is this a font of drawings":
  udrawblocks.h     the Unicode blocks at least half of whose assigned characters are drawings by that same rule
  ftmodule-p2p.h    FreeType with every font driver and the SVG module
  ftoption-p2p.h    FreeType's options with zlib, PNG and Brotli switched on
  pnglibconf.h      libpng's prebuilt configuration
and one source file, made from plutovg's own:
  plutovg-ft-raster.c   plutovg's rasteriser without a long jump (see raster_without_long_jump below)
Licence: BSD 2-clause, see ../LICENSE.txt.
"""
import glob, os, re, shutil, sys, unicodedata


def one(pattern):
    found = sorted(p for p in glob.glob(pattern) if os.path.isdir(p))
    if not found:
        sys.exit("gen_headers.py: not found: " + pattern)
    return found[0]


def main():
    libs, out = sys.argv[1], sys.argv[2]
    os.makedirs(out, exist_ok=True)
    ft = one(os.path.join(libs, "freetype-*"))
    png = one(os.path.join(libs, "libpng-*"))
    blocks = os.path.join(libs, "Blocks.txt")
    if not os.path.isfile(blocks):
        sys.exit("gen_headers.py: no Blocks.txt (Unicode's block list) in " + libs)

    rows = []
    for line in open(blocks, encoding="utf-8"):
        m = re.match(r"^([0-9A-F]+)\.\.([0-9A-F]+); (.+)$", line.strip())
        if m:
            rows.append((int(m.group(1), 16), int(m.group(2), 16), m.group(3)))
    with open(os.path.join(out, "ublocks.h"), "w") as f:
        f.write("static const struct { unsigned lo, hi; const char *name; } ublocks[] = {\n")
        for lo, hi, n in rows:
            f.write('  { 0x%X, 0x%X, "%s" },\n' % (lo, hi, n))
        f.write("};\n")

    def ranges(test):
        got, start = [], None
        for c in range(0x110000):
            v = test(chr(c))
            if v and start is None:
                start = c
            if not v and start is not None:
                got.append((start, c - 1))
                start = None
        if start is not None:
            got.append((start, 0x10FFFF))
        return got

    def variant(ch):
        cat = unicodedata.category(ch)
        return cat in ("Mn", "Me", "Lm", "Sk") or (cat not in ("Cn", "Cs", "Co") and unicodedata.normalize("NFKC", ch) != ch)

    special = [(0x180, 0x24F), (0x250, 0x2AF), (0x1D00, 0x1DBF), (0xA720, 0xA7FF), (0xAB30, 0xAB6F), (0x10780, 0x107BF), (0x1DF00, 0x1DFFF),
               (0xA640, 0xA69F), (0x1C80, 0x1C8F), (0x1E030, 0x1E08F)]
    with open(os.path.join(out, "uvariant.h"), "w") as f:
        f.write("/* generated from Python %s unicodedata (Unicode %s) */\n" % (sys.version.split()[0], unicodedata.unidata_version))
        f.write("static const unsigned uvariant_ranges[][2] = {\n")
        for a, b in ranges(variant):
            f.write("  { 0x%X, 0x%X },\n" % (a, b))
        f.write("};\nstatic const unsigned uspecial_ranges[][2] = {\n")
        for a, b in special:
            f.write("  { 0x%X, 0x%X },\n" % (a, b))
        f.write("};\nstatic const unsigned udrawing_ranges[][2] = {\n")
        for a, b in ranges(lambda ch: unicodedata.category(ch) in ("So", "Sm", "Co")):
            f.write("  { 0x%X, 0x%X },\n" % (a, b))
        f.write("};\n")

    def drawing(ch):
        return unicodedata.category(ch) in ("So", "Sm", "Co")

    with open(os.path.join(out, "udrawblocks.h"), "w") as f:
        f.write("/* generated from Python %s unicodedata (Unicode %s) and Blocks.txt */\n" % (sys.version.split()[0], unicodedata.unidata_version))
        f.write("static const char *const udrawblocks[] = {\n")
        for lo, hi, n in rows:
            assigned = sum(1 for c in range(lo, hi + 1) if unicodedata.category(chr(c)) not in ("Cn", "Cs"))
            draw = sum(1 for c in range(lo, hi + 1) if drawing(chr(c)))
            if assigned and 2 * draw >= assigned:
                f.write('  "%s",\n' % n)
        f.write("  0\n};\n")

    with open(os.path.join(out, "ftmodule-p2p.h"), "w") as f:
        for kind, name in (("FT_Driver_ClassRec", "tt_driver_class"), ("FT_Driver_ClassRec", "t1_driver_class"),
                           ("FT_Driver_ClassRec", "cff_driver_class"), ("FT_Driver_ClassRec", "t1cid_driver_class"),
                           ("FT_Driver_ClassRec", "pfr_driver_class"), ("FT_Driver_ClassRec", "t42_driver_class"),
                           ("FT_Driver_ClassRec", "winfnt_driver_class"), ("FT_Driver_ClassRec", "pcf_driver_class"),
                           ("FT_Driver_ClassRec", "bdf_driver_class"), ("FT_Module_Class", "psaux_module_class"),
                           ("FT_Module_Class", "psnames_module_class"), ("FT_Module_Class", "pshinter_module_class"),
                           ("FT_Module_Class", "sfnt_module_class"), ("FT_Renderer_Class", "ft_smooth_renderer_class"),
                           ("FT_Renderer_Class", "ft_svg_renderer_class")):
            f.write("FT_USE_MODULE( %s, %s )\n" % (kind, name))

    opt = open(os.path.join(ft, "include/freetype/config/ftoption.h"), encoding="utf-8", errors="replace").read()
    for o in ("SYSTEM_ZLIB", "USE_PNG", "USE_BROTLI"):
        opt, n = re.subn(r"(?m)^/\* #define FT_CONFIG_OPTION_%s \*/" % o, "#define FT_CONFIG_OPTION_" + o, opt)
        if n != 1:
            sys.exit("gen_headers.py: FreeType's ftoption.h has no commented line for FT_CONFIG_OPTION_" + o)
    if not re.search(r"(?m)^#define FT_CONFIG_OPTION_SVG", opt):
        sys.exit("gen_headers.py: FreeType's ftoption.h does not switch FT_CONFIG_OPTION_SVG on")
    with open(os.path.join(out, "ftoption-p2p.h"), "w", encoding="utf-8") as f:
        f.write(opt)
    shutil.copyfile(os.path.join(png, "scripts/pnglibconf.h.prebuilt"), os.path.join(out, "pnglibconf.h"))
    raster_without_long_jump(one(os.path.join(libs, "*plutovg-*")), out)


def raster_without_long_jump(pvg, out):
    """plutovg's rasteriser (FreeType's grey rasteriser as plutovg carries it) leaves a band whose cells do not
    fit its pool by a long jump out of the middle of the outline, back to where the band is then halved. The
    WebAssembly builds have no long jump (WASI's C library refuses setjmp without the exception proposal), so an
    SVG glyph with enough detail stopped the module there, while glibc and musl drew it. This copy keeps the
    overflow as a flag instead: the cell that does not fit is the pool's first one (its values no longer matter),
    the rest of the outline is walked, and the band is halved as before. The cells of a band that fits are
    recorded exactly as before, so the picture is the same; every target is built from this copy.
    It is FreeType's own way: its rasteriser (src/smooth/ftgrays.c, 2.14.3) has no long jump any more and sends
    cells that do not fit to a last cell "used as dumpster and limit" (cell_null).
    plutovg's main branch still jumps here (checked 13 November 2026; its issue 27, "Use of longjmp()/setjmp()",
    was closed without a rasteriser that does not)."""
    path = os.path.join(pvg, "source/plutovg-ft-raster.c")
    src = open(path, encoding="utf-8").read()
    edits = (
        ("    pvg_ft_jmp_buf  jump_buffer;\n",
         "    pvg_ft_jmp_buf  jump_buffer;\n    int             overflow;   /* a band's cells did not fit the pool (Stereo Werkkzeug: no long jump) */\n"),
        ("    if ( ras.num_cells >= ras.max_cells )\n      pvg_ft_longjmp( ras.jump_buffer, 1 );\n",
         "    if ( ras.num_cells >= ras.max_cells )\n    {\n      /* Stereo Werkkzeug: no long jump; the band is halved once the outline has been walked */\n"
         "      ras.overflow = 1;\n      return ras.cells;\n    }\n"),
        ("    if ( pvg_ft_setjmp( ras.jump_buffer ) == 0 )\n    {\n      error = PVG_FT_Outline_Decompose( &ras.outline, &ras );\n"
         "      if ( !ras.invalid )\n        gray_record_cell( RAS_VAR );\n    }\n    else\n    {\n      error = ErrRaster_Memory_Overflow;\n    }\n",
         "    ras.overflow = 0;\n    error = PVG_FT_Outline_Decompose( &ras.outline, &ras );\n    if ( !ras.invalid )\n      gray_record_cell( RAS_VAR );\n"
         "    if ( ras.overflow )\n      error = ErrRaster_Memory_Overflow;\n"),
    )
    for old, new in edits:
        if src.count(old) != 1:
            sys.exit("gen_headers.py: plutovg's rasteriser (%s) is not the one this build knows how to carry without a long jump: "
                     "%d places match %r" % (path, src.count(old), old.splitlines()[0].strip()))
        src = src.replace(old, new)
    if "pvg_ft_longjmp( ras" in src:
        sys.exit("gen_headers.py: plutovg's rasteriser still jumps somewhere after the edits")
    with open(os.path.join(out, "plutovg-ft-raster.c"), "w", encoding="utf-8") as f:
        f.write("/* Made by text/gen_headers.py from plutovg's source/plutovg-ft-raster.c: the same rasteriser without a long jump. */\n" + src)


main()
