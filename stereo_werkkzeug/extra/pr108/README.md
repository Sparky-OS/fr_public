# The bitmap operators of fr_public pull request #108

**For** whoever updates, reviews or removes the thirty texture operators that Stereo Werkkzeug carries from another person's open pull request.

## Whose work this is

The three files in `wz4frlib/` are the work of **wangxin** (wxthss82 on GitHub), from the pull request ["61 new operators for the gaps in the bitmap and mesh sets"](https://github.com/farbrausch/fr_public/pull/108) to Farbrausch's `fr_public`.
The pull request was opened on 20 August 2026 and is open and unreviewed upstream; its author tested it on macOS.
Each file's head says "This file is distributed under a BSD license. See LICENSE.txt for details.", which is the licence of the tree the files were written for: `altona_wz4/LICENSE.txt`, BSD 2-clause, copyright Dierk Ohlerich, Fabian Giesen, Thomas Mahlke, Christoph Muetze, Tammo Hinrichs, Bastian Zuehlke and 49Games GmbH.
The files are carried under that licence, with their heads as their author wrote them.

## What is carried, and from where

| File | What it is | SHA-256 |
|---|---|---|
| `wz4frlib/wz4_extra_bitmap.cpp` | the thirty bitmap operators, as plain functions over a buffer of pixels | in `SHA256SUMS` |
| `wz4frlib/wz4_extra_bitmap.hpp` | their declarations | in `SHA256SUMS` |
| `wz4frlib/wz4_extra_ops.ops` | Werkkzeug4's operator declarations: each operator's parameters, ranges, defaults and calling code | in `SHA256SUMS` |

They were fetched on 11 November 2026 from the pull request's head commit, `1aa8eae3aee6a98d1a97ec07419d7157bc65c896` ("feat(wz4): 40 more operators, for 61 in total", 21 August 2026) of `wxthss82/fr_public-macos`, over HTTPS from `raw.githubusercontent.com`.
Not one byte is changed; `tests/run-all.sh` checks the three files against `SHA256SUMS`.

## How they are used

`tools/gen_extra.py` reads the pull request's own operator file and makes `src/extra_gen.zig` (the table: names, parameters, ranges, defaults, choices) and `src/extra_gen.inc` (for each operator, the pull request's own code block around a parameter structure filled from the operator's words).
`src/bridge.cpp` includes the second and compiles with the first file above; `src/extra.zig` gives the operators their classes, `0x5400` to `0x541d`, in the order of the operator file.
The generated files are kept in the tree, so the core builds without Python; `tests/run-all.sh` makes them again where Python is there and compares.

What the generator changes in the form, never in the arithmetic:

- a Werkkzeug4 `flags` choice is one cycle word; the two halves of `Size` are a width and a height;
- `Curve`'s channel mask is one off or on word for each channel;
- an `array` (the stops of `ShapeGradient`, the points of `Curve`) is a count and eight rows;
- a value outside the range its author gave is refused with a sentence, where Werkkzeug4's panel would not let it be typed;
- two names that the fitter's operators already have are changed: the pull request's `Noise` is `WhiteNoise` here, its `Scatter` is `ScatterSample`.

The code calls the natural logarithm, so `maths/` carries musl's `logf` beside the four functions it had: the thirty operators draw the same bytes with glibc, with musl and in both WebAssembly builds (`tests/same-bytes.sh`, step 7).

## What is left out, and why

- **The 31 mesh operators** of the same pull request (`wz4_extra_mesh.cpp`): Stereo Werkkzeug makes textures and has no mesh pipeline.
- **The first three parts of the stack** the pull request sits on (#105 to #107: building outside MSVC, the OpenGL 2 renderer, the native macOS build): they are about running Werkkzeug4 itself.

## If upstream changes it

When the pull request is reviewed, changed or merged, take the files from its new head (or from `fr_public` itself), write the new checksums, run the generator and `tests/same-bytes.sh` with `SWZ_WRITE_REFERENCE=1` once, and look at every picture whose checksum changed.
Nothing here has been said, reviewed or posted upstream.
