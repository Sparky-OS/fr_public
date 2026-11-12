// bridge: Farbrausch's texture operators behind a plain C interface.
//
// The operators are Werkkzeug4's wz3_bitmap_code.cpp (fr_public, altona_wz4/wz4/wz4frlib; BSD 2-clause,
// Copyright (c) 2002-2012 Dierk Ohlerich, Fabian Giesen, Thomas Mahlke, Christoph Muetze, Tammo Hinrichs,
// Bastian Zuehlke, 49Games GmbH): the portable C++ form of werkkzeug3's texture generator. The file is
// compiled as Farbrausch published it, not one byte changed; the headers in shim/ stand in for Altona.
// The calls below follow werkkzeug3's Bitmap_* functions (werkkzeug3/genbitmap.cpp) parameter for
// parameter, as the edition's earlier texture work did (wzrender, ORDER 473x; the stereo texture module,
// ORDER 503).
//
// What this file adds: an operator is named by its werkkzeug3 class id; the size of every answer is
// checked against a memory limit before anything is allocated; a failed check inside the operator code
// ends that operator with a sentence; and every operator this build cannot draw is refused by name.
#include "wz3_bitmap_code.cpp"
#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
// WebAssembly has no setjmp without an extension the runtimes do not all carry. There a failed check inside
// the operator code says its sentence on standard error and ends the module (a trap), which the WebAssembly
// host reports; the bridge's own checks (sizes, memory, inputs) come first and still refuse with a sentence.
#ifdef __wasm__
typedef int jmp_buf;
#define setjmp(x) 0
#define longjmp(x, v) do { fprintf(stderr, "stereo-werkkzeug: %s\n", g_fail); abort(); } while (0)
#else
#include <setjmp.h>
#endif
#include <stdint.h>
#include <stdio.h>
#include <wchar.h>

static size_t g_live = 0;                    // bytes of bitmaps alive
static size_t g_peak = 0;
static size_t g_limit = (size_t) 256 << 20;  // the most the bitmaps of one drawing may hold at once
static char g_fail[200];

// A refusal of the bridge is a sentence in English and, for a front end that says it in the person's language,
// the sentence's template with the values that stood in its places. Every template is kept in the program's
// catalogue section, beside the core's own (src/msg.zig).
static const char *g_said_template = "";
static char g_said_value[4][128];
static int g_said_count = 0;
#define SWZ_TEMPLATE(text) (__extension__({ static const char kept[] __attribute__((section("swz_msgs"), used)) = text; kept; }))

// Writes the sentence into dst like snprintf, for templates whose places are %d and %s (with a precision).
static void swzb_say(char *dst, size_t n, const char *tpl, ...)
{
  va_list ap;
  va_start(ap, tpl);
  g_said_template = tpl;
  g_said_count = 0;
  size_t at = 0;
  if (n) dst[0] = 0;
  for (const char *p = tpl; *p; p++) {
    if (*p != '%') { if (at + 1 < n) { dst[at++] = *p; dst[at] = 0; } continue; }
    char spec[16]; size_t k = 0;
    int wide = 0;
    spec[k++] = *p++;
    while (*p && (*p == '.' || *p == 'l' || (*p >= '0' && *p <= '9')) && k < sizeof spec - 2) { if (*p == 'l') wide++; spec[k++] = *p++; }
    spec[k++] = *p; spec[k] = 0;
    char piece[128];
    if (*p == 's') snprintf(piece, sizeof piece, spec, va_arg(ap, const char *));
    else if (wide >= 2) snprintf(piece, sizeof piece, spec, va_arg(ap, long long));
    else snprintf(piece, sizeof piece, spec, va_arg(ap, int));   // %d and %x
    if (g_said_count < 4) { snprintf(g_said_value[g_said_count], sizeof g_said_value[0], "%s", piece); g_said_count++; }
    for (const char *q = piece; *q; q++) if (at + 1 < n) { dst[at++] = *q; dst[at] = 0; }
  }
  va_end(ap);
}
extern "C" const char *swzb_said_template(void) { return g_said_template; }
extern "C" int swzb_said_count(void) { return g_said_count; }
extern "C" const char *swzb_said_value(int i) { return i >= 0 && i < g_said_count ? g_said_value[i] : ""; }
static jmp_buf g_jb;
static int g_jb_on = 0;
static int g_fatal = 0;
static char g_fatal_text[120];

extern "C" void swzb_check_failed(const char *what, int line)
{
  swzb_say(g_fail, sizeof g_fail, SWZ_TEMPLATE("the operator code stopped on its own check (%.120s, wz3_bitmap_code.cpp line %d)"), what, line);
  if (g_jb_on) longjmp(g_jb, 1);
  fprintf(stderr, "stereo-werkkzeug: %s\n", g_fail);   // only outside swzb_apply, which never happens in the library
  abort();
}

extern "C" void swzb_fatal(const wchar_t *what)
{
  g_fatal++;
  size_t i = 0;
  for (; what && what[i] && i < sizeof g_fatal_text - 1; i++) g_fatal_text[i] = what[i] < 128 ? (char) what[i] : '?';
  g_fatal_text[i] = 0;
}

#define refuse_unbuilt(what) refuse_unbuilt_say(SWZ_TEMPLATE(what " is not built into this version"))
static void refuse_unbuilt_say(const char *sentence)
{
  swzb_say(g_fail, sizeof g_fail, sentence);
  if (g_jb_on) longjmp(g_jb, 1);
  fprintf(stderr, "stereo-werkkzeug: %s\n", g_fail);
  abort();
}

// The classes of Altona that only the never-called functions use (see shim/base/types.hpp).
sImage::sImage() : SizeX(0), SizeY(0), Data(0) {}
sImage::sImage(sInt, sInt) : SizeX(0), SizeY(0), Data(0) { refuse_unbuilt("Altona's image class"); }
sImage::~sImage() {}
void sImage::Init(sInt, sInt) { refuse_unbuilt("Altona's image class"); }
void sImage::Fill(sU32) { refuse_unbuilt("Altona's image class"); }
sBool sImage::Load(const sChar *) { refuse_unbuilt("loading an image file"); return 0; }
void sImage::BlitFrom(const sImage *, sInt, sInt, sInt, sInt, sInt, sInt) { refuse_unbuilt("Altona's image class"); }
void sImageI16::Init(sInt, sInt) { refuse_unbuilt("Altona's image class"); }
sBool sCheckFile(const sChar *) { refuse_unbuilt("loading an image file"); return 0; }
sFont2D::sFont2D(const sChar *, sInt, sInt, sInt) { refuse_unbuilt("the font renderer (the Text operator)"); }
sFont2D::~sFont2D() {}
sInt sFont2D::GetHeight() { return 0; }
sInt sFont2D::GetWidth(const sChar *, sInt) { return 0; }
void sFont2D::SetColor(sInt, sInt) {}
void sFont2D::Print(sInt, sInt, sInt, const sChar *, sInt) {}
void sRender2DBegin(sInt, sInt) { refuse_unbuilt("the font renderer (the Text operator)"); }
void sRender2DEnd() {}
void sRender2DGet(sU32 *) {}
void sRect2D(sInt, sInt, sInt, sInt, sInt) {}
void sSetColor2D(sInt, sU32) {}
// Werkkzeug4's vector rasteriser (wz4frlib/genvector.cpp) needs more of Altona; until it is built too, the
// Vector operator's calls end here.
Vectorizer::VectorRasterizer::VectorRasterizer(GenBitmap *) { refuse_unbuilt("Werkkzeug4's vector rasteriser"); }
void Vectorizer::VectorRasterizer::line(const sVector2 &, const sVector2 &) {}
void Vectorizer::VectorRasterizer::cubic(const sVector2 &, const sVector2 &, const sVector2 &, const sVector2 &) {}
void Vectorizer::VectorRasterizer::rasterizeAll(sU32, sBool) {}

extern "C" void swzb_init(void) { xInitPerlin(); }
extern "C" void swzb_set_limit(size_t bytes) { g_limit = bytes; }
extern "C" size_t swzb_live(void) { return g_live; }
extern "C" size_t swzb_peak(void) { return g_peak; }
extern "C" void swzb_reset_peak(void) { g_peak = g_live; }

static GenBitmap *clone(GenBitmap *in)
{
  GenBitmap *o = new GenBitmap;
  o->Init(in->XSize, in->YSize);
  memcpy(o->Data, in->Data, sizeof(sU64) * in->Size);
  return o;
}

extern "C" void swzb_free(void *p)
{
  GenBitmap *b = (GenBitmap *) p;
  if (!b) return;
  g_live -= (size_t) b->Size * sizeof(sU64);
  delete b;
}

// An empty picture for a modern operator (src/modern.zig draws into it), inside the same limit, and its pixels:
// four 15-bit channels each, blue, green, red, alpha.
extern "C" void *swzb_new(int xs, int ys)
{
  if (xs < 1 || ys < 1 || (long long) xs * ys > (1LL << 27)) return 0;
  if ((size_t) xs * ys * sizeof(sU64) + g_live > g_limit) return 0;
  GenBitmap *o = new GenBitmap;
  o->Init(xs, ys);
  memset(o->Data, 0, sizeof(sU64) * o->Size);
  g_live += (size_t) o->Size * sizeof(sU64);
  if (g_live > g_peak) g_peak = g_live;
  return o;
}
extern "C" uint16_t *swzb_data(void *p) { return (uint16_t *) ((GenBitmap *) p)->Data; }

extern "C" int swzb_width(void *p) { return ((GenBitmap *) p)->XSize; }
extern "C" int swzb_height(void *p) { return ((GenBitmap *) p)->YSize; }

// RGBA8 from werkkzeug3's 15-bit channels (0..0x7fff; stored blue, green, red, alpha): shift by 7 and clamp,
// which is GenBitmap::CopyTo's own rule.
extern "C" void swzb_rgba(void *p, uint8_t *dst)
{
  GenBitmap *b = (GenBitmap *) p;
  for (int i = 0; i < b->Size; i++) {
    const sU16 *q = (const sU16 *) &b->Data[i];
    for (int c = 0; c < 3; c++) { int x = q[2 - c] >> 7; dst[4 * i + c] = x > 255 ? 255 : x; }
    int a = q[3] >> 7; dst[4 * i + 3] = a > 255 ? 255 : a;
  }
}

// The whole picture as the operators hold it: 16 bits per channel, blue, green, red, alpha.
extern "C" void swzb_raw16(void *p, uint16_t *dst)
{
  GenBitmap *b = (GenBitmap *) p;
  memcpy(dst, b->Data, (size_t) b->Size * sizeof(sU64));
}

#define SETERR(text, ...) do { swzb_say(err, errlen, SWZ_TEMPLATE(text), ##__VA_ARGS__); return 1; } while (0)

// werkkzeug3 class ids (werkkzeug3/werkops.cpp, WerkClasses[])
enum {
  C_FLAT = 0x21, C_PERLIN = 0x22, C_COLOR = 0x23, C_MERGE = 0x24, C_FORMAT = 0x25, C_RENDERTARGET = 0x26, C_GLOWRECTOLD = 0x27,
  C_DOTS = 0x28, C_BLUR = 0x29, C_MASK = 0x2a, C_HSCB = 0x2b, C_TRANSFORM = 0x2c, C_DISTORT = 0x2d, C_NORMALS = 0x2e,
  C_LIGHT = 0x2f, C_BUMP = 0x30, C_TEXT = 0x31, C_CELL = 0x32, C_WAVELET = 0x33, C_GRADIENT = 0x34, C_RANGE = 0x35,
  C_TRANSFORMMUL = 0x36, C_TWIRL = 0x37, C_SHARPEN = 0x38, C_GLOWRECT = 0x39, C_IMPORT = 0x3a, C_COLORBALANCE = 0x3b,
  C_UNWRAP = 0x3c, C_BRICKS = 0x3d, C_BULGE = 0x3e, C_RENDER = 0x3f, C_RENDERAUTO = 0x40, C_EXPORT = 0x41, C_IMPORT2 = 0x42,
  C_PASTE = 0x43, C_VECTORPATH = 0x44, C_GELOETTEX = 0x190
};

// ---- the bitmap operators of fr_public pull request #108 (extra/pr108, by wangxin), carried unchanged -----------
// Their classes follow 0x5400 in the order of the pull request's operator file; src/extra_gen.inc (made by
// tools/gen_extra.py from that file) fills each one's parameters from its words and runs the pull request's own code.
#include "extra_gen.inc"
enum { C_EXTRA = 0x5400, EXTRA_COUNT = (int) (sizeof extra_ops / sizeof extra_ops[0]) };

static int extra_apply(int k, const uint32_t *w, int nwords, int nin, void **inp, void **out, char *err, int errlen)
{
  const char *name = extra_ops[k].name;
  if (nwords < extra_ops[k].count) SETERR("%s has %d parameter words; this operator reads %d", name, nwords, extra_ops[k].count);
  if (nin < extra_ops[k].min_in || nin > extra_ops[k].max_in) SETERR("%s takes %d to %d input(s) and has %d", name, extra_ops[k].min_in, extra_ops[k].max_in, nin);
  for (int i = 0; i < extra_ops[k].count; i++) {
    const ExtraWord &x = extra_words[extra_ops[k].first + i];
    double v;
    if (x.kind == 'c') continue;
    if (x.kind == 'f') { float f; memcpy(&f, &w[i], 4); v = f; } else v = (double) (int32_t) w[i];
    if (!(v >= x.lo && v <= x.hi)) {
      // the sentence's places are words: the numbers are written first
      char nv[32], nlo[32], nhi[32];
      snprintf(nv, sizeof nv, "%g", v);
      snprintf(nlo, sizeof nlo, "%g", x.lo);
      snprintf(nhi, sizeof nhi, "%g", x.hi);
      SETERR("%s: %s %s is outside %s..%s", name, x.label, nv, nlo, nhi);
    }
  }
  GenBitmap **I = (GenBitmap **) inp;
  for (int i = 1; i < nin; i++)
    if (I[i]->XSize != I[0]->XSize || I[i]->YSize != I[0]->YSize)
      SETERR("%s: input %d is %d by %d pixels and input 1 is %d by %d; its inputs are pictures of one size", name, i + 1, I[i]->XSize, I[i]->YSize, I[0]->XSize, I[0]->YSize);
  // how big the answer will be: checked before anything is allocated (a maker has its width and height in its
  // first two words, anything else answers at the size of its first input)
  long long px = nin > 0 ? (long long) I[0]->XSize * I[0]->YSize : (1LL << (w[0] & 31)) * (1LL << (w[1] & 31));
  if (px > (1LL << 27) || (size_t) px * sizeof(sU64) + g_live > g_limit)
    SETERR("%s: a picture of %d megapixels does not fit the memory limit", name, (int) (px >> 20));
  GenBitmap *o = extra_ops[k].run(w, I, nin);
  if (!o) SETERR("%s gave nothing for these values", name);
  g_live += (size_t) o->Size * sizeof(sU64);
  if (g_live > g_peak) g_peak = g_live;
  *out = o;
  return 0;
}

// 1 when this build draws the class, 0 when it refuses it by name.
extern "C" int swzb_draws(int cls)
{
  if (cls >= C_EXTRA && cls < C_EXTRA + EXTRA_COUNT) return 1;
  switch (cls) {
    case C_FLAT: case C_PERLIN: case C_COLOR: case C_MERGE: case C_FORMAT: case C_GLOWRECTOLD: case C_DOTS: case C_BLUR:
    case C_MASK: case C_HSCB: case C_TRANSFORM: case C_DISTORT: case C_NORMALS: case C_LIGHT: case C_BUMP: case C_CELL:
    case C_WAVELET: case C_GRADIENT: case C_RANGE: case C_TRANSFORMMUL: case C_TWIRL: case C_SHARPEN: case C_GLOWRECT:
    case C_COLORBALANCE: case C_UNWRAP: case C_BRICKS: case C_BULGE: case C_EXPORT: case C_PASTE:
      return 1;
  }
  return 0;
}

static int apply_inner(int cls, const uint32_t *w32, int nwords, int nin, void **inp, void **out, char *err, int errlen)
{
  GenBitmap **I = (GenBitmap **) inp;
  uint32_t w[32];
  memset(w, 0, sizeof w);
  if (nwords < 0 || nwords > 32) SETERR("%d parameter words; a texture operator has at most 32", nwords);
  memcpy(w, w32, (size_t) nwords * 4);
  if (cls >= C_EXTRA && cls < C_EXTRA + EXTRA_COUNT) return extra_apply(cls - C_EXTRA, w, nwords, nin, inp, out, err, errlen);
  #define U(i) (w[i])
  #define N(i) ((sInt) w[i])
  #define F(i) (*(sF32 *) &w[i])
  #define IS(c) (cls == (c))
  #define NEED(n) if (nin != (n)) SETERR("takes %d input(s) and has %d", n, nin)
  #define WORDS(n) if (nwords < (n)) SETERR("has %d parameter words; this operator reads %d", nwords, n)

  // how big the answer will be: checked before anything is allocated
  long long xs = 0, ys = 0;
  if (IS(C_FLAT) || IS(C_PERLIN) || IS(C_CELL) || IS(C_BRICKS) || IS(C_GRADIENT)) {
    if (nin != 0) SETERR("takes no input and has %d", nin);
    WORDS(2);
    if (N(0) < 0 || N(0) > 13 || N(1) < 0 || N(1) > 13) SETERR("size exponents %d and %d are outside 0..13 (a side of 1 to 8192 pixels)", N(0), N(1));
    xs = 1LL << N(0); ys = 1LL << N(1);
  } else if (nin >= 1 && I[0]) {
    xs = I[0]->XSize; ys = I[0]->YSize;
    if (IS(C_TRANSFORM)) {
      WORDS(8);
      if (N(6) < 0 || N(6) > 14 || N(7) < 0 || N(7) > 14) SETERR("new size %d, %d is outside 0..14", N(6), N(7));
      if (N(6)) xs = 1LL << (N(6) - 1);
      if (N(7)) ys = 1LL << (N(7) - 1);
    }
  } else SETERR("takes at least one input and has none");
  // the answer, and for most operators one more picture of the same size while they work
  if (xs * ys * 8 * 2 + (long long) g_live > (long long) g_limit)
    SETERR("a %lldx%lld picture needs about %lld MB while it is made and the drawing already holds %lld MB; the limit is %lld MB",
           xs, ys, (xs * ys * 8 * 2) >> 20, (long long) (g_live >> 20), (long long) (g_limit >> 20));
  if (xs * ys < 4 || (xs * ys & 3)) SETERR("a %lldx%lld picture is too small for the operators (they work four pixels at a time)", xs, ys);
  for (int i = 0; i < nin; i++) if (!I[i]) SETERR("input %d is missing", i);

  GenBitmap *o = 0;
  int fatal_expected = 0;
  if (IS(C_FLAT)) { WORDS(3); o = new GenBitmap; o->Init(1 << N(0), 1 << N(1)); o->Flat(U(2)); }
  else if (IS(C_PERLIN)) {
    WORDS(11);
    if (N(2) < 0 || N(2) > 16 || N(3) < 0 || N(3) > 16) SETERR("frequency %d and octaves %d are outside 0..16", N(2), N(3));
    o = new GenBitmap; o->Init(1 << N(0), 1 << N(1)); o->Perlin(N(2), N(3), F(4), N(5), N(6), F(7), F(8), U(9), U(10));
  }
  else if (IS(C_CELL)) { WORDS(13); o = new GenBitmap; o->Init(1 << N(0), 1 << N(1)); o->Cell(U(2), U(3), U(4), N(5), N(6), F(7), F(8), N(9), F(10), N(11), F(12)); }
  else if (IS(C_GRADIENT)) { WORDS(8); o = Bitmap_Gradient(N(0), N(1), U(2), U(3), F(4), F(5), F(6), N(7)); }
  else if (IS(C_BRICKS)) { WORDS(14); o = new GenBitmap; o->Init(1 << N(0), 1 << N(1)); o->Bricks(1 << N(0), 1 << N(1), U(2), U(3), U(4), F(5), F(6), N(7), N(8), N(9), N(10), N(11), F(12), F(13)); }
  else if (IS(C_COLOR)) {
    NEED(1); WORDS(2);
    if (N(0) < 0 || N(0) > 5) SETERR("colour mode %d is outside 0..5", N(0));
    sU64 col = GenBitmap::GetColor64(U(1)); o = new GenBitmap; o->InitSize(I[0]); o->Loop(N(0) + BI_MULCOL, &col, I[0]);
  }
  else if (IS(C_RANGE)) {
    NEED(1); WORDS(3);
    sU64 cx[2] = { GenBitmap::GetColor64(U(1)), GenBitmap::GetColor64(U(2)) };
    o = new GenBitmap; o->InitSize(I[0]);
    GenBitmap *src = I[0];
    if (N(0) & 1) { o->Loop(BI_GRAY, cx, src); src = o; }
    if (N(0) & 2) { o->Loop(BI_INVERT, cx, src); src = o; }
    o->Loop(BI_RANGE, cx, src);
  }
  else if (IS(C_MERGE)) {
    if (nin < 1) SETERR("takes at least one input");
    WORDS(1);
    static const sU8 modes[] = { BI_ADD, BI_SUB, BI_MUL, BI_DIFF, BI_ALPHA, BI_BRIGHTNESS, BI_HARDLIGHT, BI_OVER, BI_ADDSMOOTH, BI_MIN, BI_MAX };
    if (N(0) < 0 || N(0) > 10) SETERR("merge mode %d is outside 0..10", N(0));
    for (int i = 1; i < nin; i++)
      if (I[i]->XSize != I[0]->XSize || I[i]->YSize != I[0]->YSize) SETERR("merge of pictures of different sizes (%dx%d and %dx%d)", I[0]->XSize, I[0]->YSize, I[i]->XSize, I[i]->YSize);
    o = clone(I[0]);
    for (int i = 1; i < nin; i++) o->Loop(modes[N(0)], I[i], o);
  }
  else if (IS(C_MASK)) {
    NEED(3); WORDS(1);
    if (I[0]->Size != I[1]->Size || I[0]->Size != I[2]->Size) SETERR("mask of pictures of different sizes");
    if (N(0) < 0 || N(0) > 3) SETERR("mask mode %d is outside 0..3", N(0));
    o = new GenBitmap; o->InitSize(I[0]);
    o->Loop(BI_GRAY, I[0], I[0]);
    switch (N(0)) {
      case 0: o->Loop(BI_MERGE, I[1], I[2]); break;
      case 1: o->Loop(BI_MUL, I[1], o); o->Loop(BI_ADD, I[2], o); break;
      case 2: o->Loop(BI_MUL, I[1], o); o->Loop(BI_SUBR, I[2], o); break;
      case 3: o->Loop(BI_MULMERGE, I[1], I[2]); break;
    }
  }
  else if (IS(C_GLOWRECT) || IS(C_GLOWRECTOLD)) { NEED(1); WORDS(11); o = clone(I[0]); o->GlowRect(F(0), F(1), F(2), F(3), F(4), F(5), U(6), F(7), F(8), N(9), N(10)); }
  else if (IS(C_DOTS)) { NEED(1); WORDS(4); o = clone(I[0]); o->Dots(U(0), U(1), N(2), N(3)); }
  else if (IS(C_BLUR)) { NEED(1); WORDS(4); o = clone(I[0]); o->Blur(N(0), F(1), F(2), F(3)); }
  else if (IS(C_SHARPEN)) { NEED(1); WORDS(4); o = new GenBitmap; o->InitSize(I[0]); o->Sharpen(I[0], N(0), F(1), F(2), F(3)); }
  else if (IS(C_HSCB)) { NEED(1); WORDS(4); o = clone(I[0]); o->HSCB(F(0), F(1), F(2), F(3)); }
  else if (IS(C_COLORBALANCE)) { NEED(1); WORDS(9); o = clone(I[0]); o->ColorBalance(sVector30(F(0), F(1), F(2)), sVector30(F(3), F(4), F(5)), sVector30(F(6), F(7), F(8))); }
  else if (IS(C_TRANSFORM)) { NEED(1); o = new GenBitmap; o->Init((sInt) xs, (sInt) ys); o->Rotate(I[0], 0.5f, 0.5f, F(0), F(1), F(2), F(3), F(4), N(5)); }
  else if (IS(C_TRANSFORMMUL)) { NEED(1); WORDS(10); o = clone(I[0]); o->RotateMul(0.5f, 0.5f, F(0), F(1), F(2), F(3), F(4), N(5), U(6), N(7), N(8), U(9)); }
  else if (IS(C_TWIRL)) { NEED(1); WORDS(7); o = new GenBitmap; o->InitSize(I[0]); o->Twirl(I[0], F(0), F(1), F(2), F(3), F(4), F(5), N(6)); }
  else if (IS(C_DISTORT)) {
    NEED(2); WORDS(2);
    if (I[0]->Size != I[1]->Size) SETERR("the map is %dx%d and the picture %dx%d; they must be the same size", I[1]->XSize, I[1]->YSize, I[0]->XSize, I[0]->YSize);
    o = new GenBitmap; o->InitSize(I[0]); o->Distort(I[0], I[1], F(0), N(1));
  }
  else if (IS(C_NORMALS)) { NEED(1); WORDS(2); o = new GenBitmap; o->InitSize(I[0]); o->Normals(I[0], F(0), N(1)); }
  else if (IS(C_LIGHT)) { NEED(1); WORDS(11); o = clone(I[0]); o->Bump(0, N(0), F(1), F(2), F(3), F(4), F(5), U(6), U(7), F(8), F(9), F(10), U(7), 0, 0); }
  else if (IS(C_BUMP)) {
    NEED(2); WORDS(14);
    if (I[0]->Size != I[1]->Size) SETERR("bump of pictures of different sizes");
    o = clone(I[0]); o->Bump(I[1], N(0), F(1), F(2), F(3), F(4), F(5), U(6), U(7), F(8), F(9), F(10), U(11), F(12), F(13));
  }
  else if (IS(C_UNWRAP)) { NEED(1); WORDS(1); o = new GenBitmap; o->InitSize(I[0]); o->Unwrap(I[0], N(0)); }
  else if (IS(C_BULGE)) { NEED(1); WORDS(1); o = new GenBitmap; o->InitSize(I[0]); o->Bulge(I[0], F(0)); }
  else if (IS(C_PASTE)) { NEED(2); WORDS(8); fatal_expected = 1; o = Bitmap_Paste(clone(I[0]), I[1], F(0), F(1), F(2), F(3), F(4), F(5), F(6), N(7)); }
  else if (IS(C_WAVELET)) {
    NEED(1); WORDS(2);
    if (N(1) < 0 || N(1) > 16) SETERR("wavelet steps %d are outside 0..16", N(1));
    if ((xs & 1) || (ys & 1)) SETERR("the wavelet needs even sides, the picture is %lldx%lld", xs, ys);
    fatal_expected = 1; o = Bitmap_Wavelet(clone(I[0]), N(0), N(1));
  }
  // Format chooses the texture's storage format on the graphics card and Export writes a file beside the
  // project: neither changes a pixel, and this library writes no file of its own accord.
  else if (IS(C_FORMAT) || IS(C_EXPORT)) { NEED(1); o = clone(I[0]); }
  else if (IS(C_TEXT)) SETERR("Text is not built yet: it needs the font renderer that comes with a later version");
  else if (IS(C_IMPORT) || IS(C_IMPORT2)) SETERR("Import reads an image file, which is not built yet");
  else if (IS(C_RENDERTARGET) || IS(C_RENDER) || IS(C_RENDERAUTO)) SETERR("this operator draws a 3D scene into the texture, which is not built yet");
  else if (IS(C_VECTORPATH)) SETERR("VectorPath is not built yet");
  else if (IS(C_GELOETTEX)) SETERR("GeloetTex is not built yet");
  else SETERR("class 0x%x is not a texture operator of werkkzeug3", cls);
  if (g_fatal != fatal_expected || (fatal_expected && strcmp(g_fatal_text, "i hate CheckBitmap") != 0)) {
    if (o) delete o;
    if (!g_fatal) SETERR("the operator code reported no fatal error where one was expected: the operator file changed");
    SETERR("the operator code reported a fatal error (%s)", g_fatal_text);
  }
  if (!o) SETERR("gave nothing");
  g_live += (size_t) o->Size * sizeof(sU64);
  if (g_live > g_peak) g_peak = g_live;
  *out = o;
  return 0;
}

// Draw one operator. cls is its werkkzeug3 class id, w its parameter words as a .k file stores them, inp its
// inputs. Returns 0 and the new picture in *out, or 1 with a sentence in err. A check that fails inside the
// operator code ends this call with 2 and its sentence; the pictures of that one call are then not freed.
extern "C" int swzb_apply(int cls, const uint32_t *w, int nwords, int nin, void **inp, void **out, char *err, int errlen)
{
  g_fatal = 0;
  g_fatal_text[0] = 0;
  g_jb_on = 1;
  if (setjmp(g_jb)) { g_jb_on = 0; snprintf(err, errlen, "%s", g_fail); return 2; }
  int r = apply_inner(cls, w, nwords, nin, inp, out, err, errlen);
  g_jb_on = 0;
  return r;
}
