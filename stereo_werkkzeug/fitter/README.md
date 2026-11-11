# The fitter: procedures from pixels

**For** whoever builds or replaces the fitter that Stereo Werkkzeug's Fit tool starts.

This folder is a copy of the edition's "procedures from pixels" work: the program that reads a picture's pixels and finds a procedure that draws a picture like it, and the nine modern operators it builds with (`pixels/ops/`: Noise, Cells, Tiles, Ramp, Layer, Shade, Scatter, Wear, Tint).
It is carried as it was written, in the layout of its own home (the public skill `stereo-two-cameras`, folder `references/procedural-texture-fit`, of [Sparky Stereo OS](https://github.com/Sparky-OS/sparky-stereo-os)), so that its next version takes this one's place by replacing the folder.
Not one file here is changed.

| Part | What it is | Who uses it |
|---|---|---|
| `pixels/ops/*.zig`, `pixels/modern.zig` | the modern operators and their parameter tables | the core draws with them (`../src/modern.zig`) |
| `pixels/p2p.zig`, `mfit.zig`, `close.zig`, `readings.zig` and the C parts | the fitter | built apart, started by `swz-fit` |
| `pixels/build.sh`, `werkkzeug/patch_wz3.py` | the fitter's own build | you |

## Build the fitter

```sh
pixels/build.sh OUTDIR FR_PUBLIC_DIR FREETYPE_DIR LIBS_DIR    # see the head of pixels/build.sh for what LIBS_DIR holds
```

It needs Zig 0.16, Python 3, and the unpacked sources of FreeType 2.14.3, HarfBuzz, SheenBidi, plutovg, plutosvg, libpng, zlib and Brotli (the Text operator draws through them).
The program it makes, `OUTDIR/p2p`, is installed as `swz-p2p` beside `swz-fit` (the editor's CMake file does that when it is given `-DSWZ_FITTER=OUTDIR/p2p`).

## The interface the window knows

The window and the partners' server never start the fitter themselves.
They start `swz-fit` (`../src/fitrun.zig`), the one program that knows how the fitter is started and what it writes, and read its lines: `note`, `step`, `procedure`, `done`, `refused`.
A `procedure` line carries the window of the picture the procedure draws, so a fitter that answers with several procedures for one picture needs a change in `swz-fit` only.

## Licence and credits

The fitter and the modern operators are the edition's own code, BSD 2-clause like the rest of this tree.
It builds on Farbrausch's `wz3_bitmap_code.cpp`, compiled as published.
`tests/fake-fitter.sh` in the tree above is a stand-in for the proofs; it fits nothing.
