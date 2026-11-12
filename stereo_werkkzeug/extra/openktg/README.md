# OpenKTG in Stereo Werkkzeug

**For** whoever asks why one operator of OpenKTG is here and twelve are not.

OpenKTG is the texture generator Fabian "ryg" Giesen wrote in 2007 and placed in the public domain ("ktg code written 2007 by Fabian "ryg" Giesen. I hereby place this code in the public domain.", `ktg/LICENSE` in Farbrausch's `fr_public`).
It is read from the `fr_public` checkout the core is built against (`ktg/gentexture.cpp`), compiled as published, never copied into this tree.

## Carried: the colour matrix

`ColorMatrix` (class `0x5310`, `src/ops/colormatrix.zig`) is OpenKTG's `GenTexture::ColorMatrixTransform`, called through `src/ktg_bridge.cpp`.
It multiplies each pixel's red, green, blue and alpha by a four by four matrix: a channel mixer, a hue turn, a sepia, any grey.
Nothing else in the table does the general case.
The bridge carries werkkzeug's fifteen bits a channel into OpenKTG's sixteen and back without loss (the unit matrix gives the picture back byte for byte, which `tests/run-all.sh` checks).

## Not carried, each with the operator that already does its work

| OpenKTG | Already here |
|---|---|
| `Noise` | werkkzeug3's Perlin with Range, the fitter's Noise with Ramp |
| `GlowRect` | werkkzeug3's GlowRect |
| `Cells` | werkkzeug3's Cell, the fitter's Cells |
| `CoordMatrixTransform` | werkkzeug3's Transform and RotZoom |
| `ColorRemap` | pull request #108's Curve, the fitter's Ramp |
| `CoordRemap` | werkkzeug3's Distort, Warp |
| `Derive` | werkkzeug3's Normals, pull request #108's Sobel |
| `Blur` | werkkzeug3's Blur |
| `Ternary` | werkkzeug3's Mask, Blend with a mask |
| `Paste` | werkkzeug3's Paste |
| `Bump` | werkkzeug3's Bump and Light, the fitter's Shade |
| `LinearCombine` | werkkzeug3's Merge, Blend |

An operator earns its place by what a person can make with it today; an ancestor of an operator that is already here would only be a second name for the same picture.
If a person needs one of them for an old OpenKTG procedure, the bridge is the place to add it.
