// OpenKTG's colour matrix for the ColorMatrix operator (src/ops/colormatrix.zig).
//
// OpenKTG is Fabian "ryg" Giesen's texture generator of 2007, in fr_public's ktg/ folder, placed in the public
// domain by its author (ktg/LICENSE). Its file gentexture.cpp is compiled as published; this file only carries a
// picture of werkkzeug's (15 bits a channel: blue, green, red, alpha) into OpenKTG's (16 bits: red, green, blue,
// alpha) and back. It is a translation unit of its own, because OpenKTG's types.hpp and Altona's give the same
// names to their own types.
// Licence of this file: BSD 2-clause, see LICENSE.txt.
#include "gentexture.hpp"

extern "C" int swzk_color_matrix(const uint16_t *src, uint16_t *dst, int w, int h, const float *m16, int clamp_premult)
{
  const int n = w * h;
  GenTexture in, out;
  in.Data = new Pixel[n];
  out.Data = new Pixel[n];
  in.XRes = out.XRes = w;
  in.YRes = out.YRes = h;
  in.NPixels = out.NPixels = n;
  for (int i = 0; i < n; i++) {
    const uint16_t *q = src + 4 * i;
    Pixel &p = in.Data[i];
    // fifteen bits to sixteen: the top bit is repeated below the others, so 0x7fff becomes 0xffff
    #define UP(x) ((sU16) ((((x) > 0x7fff ? 0x7fff : (x)) << 1) | (((x) > 0x7fff ? 0x7fff : (x)) >> 14)))
    p.r = UP(q[2]); p.g = UP(q[1]); p.b = UP(q[0]); p.a = UP(q[3]);
    #undef UP
  }
  Matrix44 m;
  for (int i = 0; i < 4; i++)
    for (int j = 0; j < 4; j++)
      m[i][j] = m16[4 * i + j];
  out.ColorMatrixTransform(in, m, clamp_premult != 0);
  for (int i = 0; i < n; i++) {
    uint16_t *q = dst + 4 * i;
    const Pixel &p = out.Data[i];
    q[2] = p.r >> 1; q[1] = p.g >> 1; q[0] = p.b >> 1; q[3] = p.a >> 1;
  }
  delete[] in.Data;
  delete[] out.Data;
  in.Data = 0;
  out.Data = 0;
  return 0;
}
