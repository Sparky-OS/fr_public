# The font libraries in the core

**For** whoever builds Stereo Werkkzeug's core, or wants to know what draws its text.

The Text operator draws through FreeType and HarfBuzz.
They are compiled into the core from their sources, for every target the core is built for, so that a text draws the same bytes with glibc, with musl and in WebAssembly: no system font library is asked.
The renderer on top of them is the edition's own, from the "procedures from pixels" work (ORDER 508): `../fitter/pixels/wzfont.c` (werkkzeug3's own Text, as werkkzeug3 drew it with Windows GDI), `wztext2.c` (version 2: any font file, any character) and `wzfontindex.c` (the font index).
Those three files are compiled as they are; not one byte is changed.

| File | What it is |
|---|---|
| `gen_headers.py` | makes the headers the libraries are compiled with: the same ones the fitter's own build makes, and `udrawblocks.h`, the Unicode blocks whose characters are drawings |
| `swzt_v1.c` | holds `wzfont.c` for the core: the core says where a font map is, and can ask for a fresh start |
| `swzt_v2.c` | holds `wztext2.c` for the core: the core says which font index is read, and asks a font its PostScript name, its characters and its glyphs' names |
| `swzt_wasm.c` | WebAssembly only: the long jump FreeType and libpng ask for after an error says the error and stops the module |

## Build

`../build.sh` needs `SWZ_FONT_LIBS`, a folder with the unpacked sources.
Debian forky's source packages were used:

| Library | Version | Its licence | Who made it (from its own records) |
|---|---|---|---|
| FreeType | 2.14.3 | the FreeType License (`docs/FTL.TXT`; the GNU GPL version 2 is its other choice) | David Turner, Robert Wilhelm, Werner Lemberg and the FreeType contributors |
| HarfBuzz | 14.4.0 | "Old MIT" (`COPYING`) | Behdad Esfahbod and the HarfBuzz contributors (Google, Mozilla, Red Hat and others, as `COPYING` lists) |
| SheenBidi | 3.0.0 | Apache License 2.0 | Muhammad Tayyab Akram |
| plutovg | 1.3.3 | MIT | Samuel Ugochukwu |
| plutosvg | 0.0.8 | MIT | Samuel Ugochukwu |
| libpng | 1.6.59 | the PNG Reference Library License version 2 | Glenn Randers-Pehrson, Cosmin Truta and the libpng authors |
| zlib | 1.3.2 | the zlib licence | Jean-loup Gailly and Mark Adler |
| Brotli | 1.2.0 | MIT | the Brotli authors (Google) |

and Unicode's `Blocks.txt`.
The build copies each library's licence text into `OUTDIR/licences/`, and the editor's package installs them.
Portions of this software are copyright © 2026 The FreeType Project (www.freetype.org). All rights reserved.

A program that also links a library under the GNU GPL (the editor links the edition's stereo-layer, GPL-2.0-or-later) is distributed under version 3 or later of that licence: the FreeType License and the Apache License 2.0 do not go with version 2.

## What draws the same bytes, and what was not compared

`../tests/same-bytes.sh` draws the 25 graphs of `../tests/text` with the glibc build, the musl build and two WebAssembly builds and compares every byte: werkkzeug3's own Text, and version 2 with TrueType and CFF outlines, a CFF2 variable font, a TrueType variable font, Type 1, WOFF and WOFF2, a colour bitmap (CBDT), Arabic, Devanagari and Thai shaped by HarfBuzz, right-to-left runs, seeds, and a procedure that calls a seed.
The font index each build writes is compared too.
COLR layers and paint graphs, SVG glyphs and `sbix` pictures are drawn by the same code, but no font with them was among the test's fonts: they are not compared between the builds.

## Licence

The four files of this folder are BSD 2-clause, like the tree (`../LICENSE.txt`).
