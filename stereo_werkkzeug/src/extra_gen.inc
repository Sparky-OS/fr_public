// Made by tools/gen_extra.py from extra/pr108/wz4frlib/wz4_extra_ops.ops (fr_public pull request #108, by wangxin).
// Do not change it by hand: change the generator and run it again. Included at the end of src/bridge.cpp.
// Each function fills the operator's `para` from its words and runs the pull request's own code block.
#include "wz4frlib/wz4_extra_bitmap.hpp"
#define W(k) (w[k])
#define F(k) (wordf(w[k]))
static inline sF32 wordf(sU32 x) { sF32 f; memcpy(&f, &x, 4); return f; }
struct ExtraWord { char kind; const char *label; double lo, hi; };

struct ExtraParaChecker { sInt Size; sInt Count[2]; sF32 Offset; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Checker(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaChecker P; memset(&P, 0, sizeof(P)); ExtraParaChecker *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Count[0] = (sInt) W(2);
  P.Count[1] = (sInt) W(3);
  P.Offset = F(4);
  P.Color0 = W(5);
  P.Color1 = W(6);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Checker(out->Data,out->XSize,out->YSize,para->Count[0],para->Count[1],
            para->Offset,Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaSine { sInt Size; sInt Waves; sF32 Frequency; sF32 Angle; sF32 Spread; sF32 Phase; sF32 Amplify; sF32 Gamma; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Sine(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaSine P; memset(&P, 0, sizeof(P)); ExtraParaSine *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Waves = (sInt) W(2);
  P.Frequency = F(3);
  P.Angle = F(4);
  P.Spread = F(5);
  P.Phase = F(6);
  P.Amplify = F(7);
  P.Gamma = F(8);
  P.Color0 = W(9);
  P.Color1 = W(10);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Sine(out->Data,out->XSize,out->YSize,para->Waves,para->Frequency,
         para->Angle,para->Spread,para->Phase,para->Amplify,para->Gamma,
         Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaJulia { sInt Size; sInt Mode; sF32 C[2]; sF32 Center[2]; sF32 Zoom; sInt Iterations; sF32 Cycle; sU32 ColorIn; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Julia(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaJulia P; memset(&P, 0, sizeof(P)); ExtraParaJulia *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Mode = (sInt) W(2);
  P.C[0] = F(3);
  P.C[1] = F(4);
  P.Center[0] = F(5);
  P.Center[1] = F(6);
  P.Zoom = F(7);
  P.Iterations = (sInt) W(8);
  P.Cycle = F(9);
  P.ColorIn = W(10);
  P.Color0 = W(11);
  P.Color1 = W(12);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Julia(out->Data,out->XSize,out->YSize,para->Mode==0,para->C[0],para->C[1],
          para->Center[0],para->Center[1],para->Zoom,para->Iterations,para->Cycle,
          Wz4Extra::Color64(para->ColorIn),Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaColorize { sInt Channel; sInt Flags; };
static GenBitmap *extra_Colorize(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaColorize P; memset(&P, 0, sizeof(P)); ExtraParaColorize *para = &P; (void) para;
  P.Channel = (sInt) W(0);
  P.Flags = (sInt) W(1);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Colorize(out->Data,in0->Data,out->XSize,out->YSize,
             in1->Data,in1->XSize,para->Channel,para->Flags&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaMorphology { sInt Mode; sInt Radius; sInt Shape; sInt Border; };
static GenBitmap *extra_Morphology(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaMorphology P; memset(&P, 0, sizeof(P)); ExtraParaMorphology *para = &P; (void) para;
  P.Mode = (sInt) W(0);
  P.Radius = (sInt) W(1);
  P.Shape = (sInt) W(2);
  P.Border = (sInt) W(3);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Morphology(out->Data,in0->Data,out->XSize,out->YSize,para->Mode,
               para->Radius,para->Shape&1,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaMedian { sInt Size; sInt Border; };
static GenBitmap *extra_Median(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaMedian P; memset(&P, 0, sizeof(P)); ExtraParaMedian *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Border = (sInt) W(2);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Median(out->Data,in0->Data,out->XSize,out->YSize,para->Size+1,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaSobel { sInt Mode; sInt Channel; sF32 Angle; sF32 Amplify; sInt Border; };
static GenBitmap *extra_Sobel(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaSobel P; memset(&P, 0, sizeof(P)); ExtraParaSobel *para = &P; (void) para;
  P.Mode = (sInt) W(0);
  P.Channel = (sInt) W(1);
  P.Angle = F(2);
  P.Amplify = F(3);
  P.Border = (sInt) W(4);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Sobel(out->Data,in0->Data,out->XSize,out->YSize,para->Mode,para->Channel,
          para->Angle,para->Amplify,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaDistanceField { sInt Channel; sF32 Threshold; sF32 Range; sInt Border; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_DistanceField(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaDistanceField P; memset(&P, 0, sizeof(P)); ExtraParaDistanceField *para = &P; (void) para;
  P.Channel = (sInt) W(0);
  P.Threshold = F(1);
  P.Range = F(2);
  P.Border = (sInt) W(3);
  P.Color0 = W(4);
  P.Color1 = W(5);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::DistanceField(out->Data,in0->Data,out->XSize,out->YSize,para->Channel,
                  para->Threshold,para->Range,para->Border&1,
                  Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaKaleidoscope { sInt Sectors; sF32 Center[2]; sF32 Angle; sF32 Zoom; sInt Flags; sInt Border; };
static GenBitmap *extra_Kaleidoscope(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaKaleidoscope P; memset(&P, 0, sizeof(P)); ExtraParaKaleidoscope *para = &P; (void) para;
  P.Sectors = (sInt) W(0);
  P.Center[0] = F(1);
  P.Center[1] = F(2);
  P.Angle = F(3);
  P.Zoom = F(4);
  P.Flags = (sInt) W(5);
  P.Border = (sInt) W(6);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Kaleidoscope(out->Data,in0->Data,out->XSize,out->YSize,para->Sectors,
                 para->Center[0],para->Center[1],para->Angle,para->Zoom,
                 para->Flags&1,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaScatter { sInt Count; sInt Seed; sF32 Scale[2]; sF32 Angle[2]; sF32 Alpha; sF32 Tint; sInt Mode; sInt Border; };
static GenBitmap *extra_Scatter(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaScatter P; memset(&P, 0, sizeof(P)); ExtraParaScatter *para = &P; (void) para;
  P.Count = (sInt) W(0);
  P.Seed = (sInt) W(1);
  P.Scale[0] = F(2);
  P.Scale[1] = F(3);
  P.Angle[0] = F(4);
  P.Angle[1] = F(5);
  P.Alpha = F(6);
  P.Tint = F(7);
  P.Mode = (sInt) W(8);
  P.Border = (sInt) W(9);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Scatter(out->Data,in0->Data,out->XSize,out->YSize,
            in1->Data,in1->XSize,in1->YSize,
            para->Count,para->Seed,para->Scale[0],para->Scale[1],
            para->Angle[0],para->Angle[1],para->Alpha,para->Tint,
            para->Mode,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaNoise { sInt Size; sInt Seed; sInt Mode; sF32 Gamma; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Noise(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaNoise P; memset(&P, 0, sizeof(P)); ExtraParaNoise *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Seed = (sInt) W(2);
  P.Mode = (sInt) W(3);
  P.Gamma = F(4);
  P.Color0 = W(5);
  P.Color1 = W(6);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Noise(out->Data,out->XSize,out->YSize,para->Seed,para->Mode&1,
                    para->Gamma,Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaSpiral { sInt Size; sInt Arms; sF32 Twist; sF32 Center[2]; sF32 Sharpness; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Spiral(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaSpiral P; memset(&P, 0, sizeof(P)); ExtraParaSpiral *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Arms = (sInt) W(2);
  P.Twist = F(3);
  P.Center[0] = F(4);
  P.Center[1] = F(5);
  P.Sharpness = F(6);
  P.Color0 = W(7);
  P.Color1 = W(8);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Spiral(out->Data,out->XSize,out->YSize,para->Arms,para->Twist,
                     para->Center[0],para->Center[1],para->Sharpness,
                     Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaRays { sInt Size; sInt Count; sF32 Center[2]; sF32 Angle; sF32 Sharpness; sF32 Falloff; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Rays(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaRays P; memset(&P, 0, sizeof(P)); ExtraParaRays *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Count = (sInt) W(2);
  P.Center[0] = F(3);
  P.Center[1] = F(4);
  P.Angle = F(5);
  P.Sharpness = F(6);
  P.Falloff = F(7);
  P.Color0 = W(8);
  P.Color1 = W(9);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Rays(out->Data,out->XSize,out->YSize,para->Count,para->Center[0],
                   para->Center[1],para->Angle,para->Sharpness,para->Falloff,
                   Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaHexagon { sInt Size; sInt Count[2]; sF32 Width; sInt Seed; sF32 Variation; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Hexagon(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaHexagon P; memset(&P, 0, sizeof(P)); ExtraParaHexagon *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Count[0] = (sInt) W(2);
  P.Count[1] = (sInt) W(3);
  P.Width = F(4);
  P.Seed = (sInt) W(5);
  P.Variation = F(6);
  P.Color0 = W(7);
  P.Color1 = W(8);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Hexagon(out->Data,out->XSize,out->YSize,para->Count[0],para->Count[1],
                      para->Width,para->Seed,para->Variation,
                      Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaTruchet { sInt Size; sInt Count; sInt Seed; sF32 Width; sInt Mode; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Truchet(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaTruchet P; memset(&P, 0, sizeof(P)); ExtraParaTruchet *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Count = (sInt) W(2);
  P.Seed = (sInt) W(3);
  P.Width = F(4);
  P.Mode = (sInt) W(5);
  P.Color0 = W(6);
  P.Color1 = W(7);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Truchet(out->Data,out->XSize,out->YSize,para->Count,para->Seed,
                      para->Width,para->Mode&1,
                      Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaWeave { sInt Size; sInt Count[2]; sF32 Width; sF32 Shadow; sU32 Color0; sU32 Color1; sU32 ColorGap; };
static GenBitmap *extra_Weave(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaWeave P; memset(&P, 0, sizeof(P)); ExtraParaWeave *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Count[0] = (sInt) W(2);
  P.Count[1] = (sInt) W(3);
  P.Width = F(4);
  P.Shadow = F(5);
  P.Color0 = W(6);
  P.Color1 = W(7);
  P.ColorGap = W(8);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Weave(out->Data,out->XSize,out->YSize,para->Count[0],para->Count[1],
                    para->Width,para->Shadow,Wz4Extra::Color64(para->Color0),
                    Wz4Extra::Color64(para->Color1),Wz4Extra::Color64(para->ColorGap));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaWood { sInt Size; sF32 Rings; sF32 Turbulence; sInt Octaves; sInt Seed; sF32 Center[2]; sF32 Aspect; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Wood(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaWood P; memset(&P, 0, sizeof(P)); ExtraParaWood *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Rings = F(2);
  P.Turbulence = F(3);
  P.Octaves = (sInt) W(4);
  P.Seed = (sInt) W(5);
  P.Center[0] = F(6);
  P.Center[1] = F(7);
  P.Aspect = F(8);
  P.Color0 = W(9);
  P.Color1 = W(10);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Wood(out->Data,out->XSize,out->YSize,para->Rings,para->Turbulence,
                   para->Octaves,para->Seed,para->Center[0],para->Center[1],
                   para->Aspect,Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaMarble { sInt Size; sF32 Frequency; sF32 Turbulence; sInt Octaves; sInt Seed; sF32 Angle; sF32 Gamma; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Marble(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaMarble P; memset(&P, 0, sizeof(P)); ExtraParaMarble *para = &P; (void) para;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Frequency = F(2);
  P.Turbulence = F(3);
  P.Octaves = (sInt) W(4);
  P.Seed = (sInt) W(5);
  P.Angle = F(6);
  P.Gamma = F(7);
  P.Color0 = W(8);
  P.Color1 = W(9);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    Wz4Extra::Marble(out->Data,out->XSize,out->YSize,para->Frequency,para->Turbulence,
                     para->Octaves,para->Seed,para->Angle,para->Gamma,
                     Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaShapeGradient { sInt Size; sInt Mode; sF32 Center[2]; sF32 Radius; sF32 Angle; sInt Flags; };
struct GenBitmapArrayShapeGradient { sF32 Pos; sU32 Color; };
static GenBitmap *extra_ShapeGradient(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaShapeGradient P; memset(&P, 0, sizeof(P)); ExtraParaShapeGradient *para = &P; (void) para;
  GenBitmapArrayShapeGradient ROWS[8]; struct { sInt ArrayCount; void *Array; } CMD = { 0, ROWS }, *cmd = &CMD;
  P.Size = (sInt) (W(0) | (W(1) << 8));
  P.Mode = (sInt) W(2);
  P.Center[0] = F(3);
  P.Center[1] = F(4);
  P.Radius = F(5);
  P.Angle = F(6);
  P.Flags = (sInt) W(7);
  CMD.ArrayCount = (sInt) W(8);
  ROWS[0].Pos = F(9);
  ROWS[0].Color = W(10);
  ROWS[1].Pos = F(11);
  ROWS[1].Color = W(12);
  ROWS[2].Pos = F(13);
  ROWS[2].Color = W(14);
  ROWS[3].Pos = F(15);
  ROWS[3].Color = W(16);
  ROWS[4].Pos = F(17);
  ROWS[4].Color = W(18);
  ROWS[5].Pos = F(19);
  ROWS[5].Color = W(20);
  ROWS[6].Pos = F(21);
  ROWS[6].Color = W(22);
  ROWS[7].Pos = F(23);
  ROWS[7].Color = W(24);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->Init(1<<(para->Size&0xff),1<<((para->Size>>8)&0xff));
    if(cmd->ArrayCount<1) return 0;

    sF32 *pos = new sF32[cmd->ArrayCount];
    sU64 *col = new sU64[cmd->ArrayCount];
    GenBitmapArrayShapeGradient *a = (GenBitmapArrayShapeGradient *) cmd->Array;
    for(sInt i=0;i<cmd->ArrayCount;i++)
    {
      pos[i] = a[i].Pos;
      col[i] = Wz4Extra::Color64(a[i].Color);
    }
    Wz4Extra::ShapeGradient(out->Data,out->XSize,out->YSize,para->Mode,
                            para->Center[0],para->Center[1],para->Radius,para->Angle,
                            pos,col,cmd->ArrayCount,para->Flags&1);
    delete[] pos;
    delete[] col;
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaThreshold { sInt Channel; sF32 Threshold; sF32 Softness; sU32 Color0; sU32 Color1; };
static GenBitmap *extra_Threshold(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaThreshold P; memset(&P, 0, sizeof(P)); ExtraParaThreshold *para = &P; (void) para;
  P.Channel = (sInt) W(0);
  P.Threshold = F(1);
  P.Softness = F(2);
  P.Color0 = W(3);
  P.Color1 = W(4);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Threshold(out->Data,in0->Data,out->XSize,out->YSize,para->Channel,
                        para->Threshold,para->Softness,
                        Wz4Extra::Color64(para->Color0),Wz4Extra::Color64(para->Color1));
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaCurve { sInt Channels; };
struct GenBitmapArrayCurve { sF32 Pos; sF32 Value; };
static GenBitmap *extra_Curve(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaCurve P; memset(&P, 0, sizeof(P)); ExtraParaCurve *para = &P; (void) para;
  GenBitmapArrayCurve ROWS[8]; struct { sInt ArrayCount; void *Array; } CMD = { 0, ROWS }, *cmd = &CMD;
  P.Channels = (sInt) ((W(0) << 0) | (W(1) << 1) | (W(2) << 2) | (W(3) << 3));
  CMD.ArrayCount = (sInt) W(4);
  ROWS[0].Pos = F(5);
  ROWS[0].Value = F(6);
  ROWS[1].Pos = F(7);
  ROWS[1].Value = F(8);
  ROWS[2].Pos = F(9);
  ROWS[2].Value = F(10);
  ROWS[3].Pos = F(11);
  ROWS[3].Value = F(12);
  ROWS[4].Pos = F(13);
  ROWS[4].Value = F(14);
  ROWS[5].Pos = F(15);
  ROWS[5].Value = F(16);
  ROWS[6].Pos = F(17);
  ROWS[6].Value = F(18);
  ROWS[7].Pos = F(19);
  ROWS[7].Value = F(20);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    sF32 *pos = 0,*val = 0;
    if(cmd->ArrayCount>0)
    {
      pos = new sF32[cmd->ArrayCount];
      val = new sF32[cmd->ArrayCount];
      GenBitmapArrayCurve *a = (GenBitmapArrayCurve *) cmd->Array;
      for(sInt i=0;i<cmd->ArrayCount;i++)
      {
        pos[i] = a[i].Pos;
        val[i] = a[i].Value;
      }
    }
    Wz4Extra::Curve(out->Data,in0->Data,out->XSize,out->YSize,para->Channels,
                    pos,val,cmd->ArrayCount);
    delete[] pos;
    delete[] val;
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaSwizzle { sInt Red; sInt Green; sInt Blue; sInt Alpha; sF32 Fill[4]; };
static GenBitmap *extra_Swizzle(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaSwizzle P; memset(&P, 0, sizeof(P)); ExtraParaSwizzle *para = &P; (void) para;
  P.Red = (sInt) W(0);
  P.Green = (sInt) W(1);
  P.Blue = (sInt) W(2);
  P.Alpha = (sInt) W(3);
  P.Fill[0] = F(4);
  P.Fill[1] = F(5);
  P.Fill[2] = F(6);
  P.Fill[3] = F(7);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    GenBitmap *ins[4] = { in0,in1,in2,in3 };
    GenBitmap *first = 0;
    for(sInt i=0;i<4;i++)
      if(ins[i] && !first)
        first = ins[i];
    if(!first) return 0;

    out->InitSize(first);
    for(sInt i=0;i<4;i++)
      if(ins[i] && (ins[i]->XSize!=out->XSize || ins[i]->YSize!=out->YSize))
        return 0;

    const sU64 *src[4];
    sInt ch[4] = { para->Red,para->Green,para->Blue,para->Alpha };
    sF32 fill[4] = { para->Fill[0],para->Fill[1],para->Fill[2],para->Fill[3] };
    for(sInt i=0;i<4;i++)
      src[i] = ins[i] ? ins[i]->Data : 0;

    Wz4Extra::Swizzle(out->Data,out->XSize,out->YSize,src,ch,fill);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaDither { sInt Levels; sInt Mode; sF32 Strength; };
static GenBitmap *extra_Dither(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaDither P; memset(&P, 0, sizeof(P)); ExtraParaDither *para = &P; (void) para;
  P.Levels = (sInt) W(0);
  P.Mode = (sInt) W(1);
  P.Strength = F(2);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Dither(out->Data,in0->Data,out->XSize,out->YSize,para->Levels,
                     para->Mode,para->Strength);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaEqualize { sInt Mode; sF32 Amount; };
static GenBitmap *extra_Equalize(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaEqualize P; memset(&P, 0, sizeof(P)); ExtraParaEqualize *para = &P; (void) para;
  P.Mode = (sInt) W(0);
  P.Amount = F(1);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Equalize(out->Data,in0->Data,out->XSize,out->YSize,para->Mode&1,
                       para->Amount);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaNormalCombine { sF32 Strength; };
static GenBitmap *extra_NormalCombine(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaNormalCombine P; memset(&P, 0, sizeof(P)); ExtraParaNormalCombine *para = &P; (void) para;
  P.Strength = F(0);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    if(in0->XSize!=in1->XSize || in0->YSize!=in1->YSize) return 0;
    out->InitSize(in0);
    Wz4Extra::NormalCombine(out->Data,in0->Data,in1->Data,out->XSize,out->YSize,
                            para->Strength);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaAmbientOcclusion { sF32 Radius; sInt Samples; sF32 Height; sF32 Strength; sInt Border; };
static GenBitmap *extra_AmbientOcclusion(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaAmbientOcclusion P; memset(&P, 0, sizeof(P)); ExtraParaAmbientOcclusion *para = &P; (void) para;
  P.Radius = F(0);
  P.Samples = (sInt) W(1);
  P.Height = F(2);
  P.Strength = F(3);
  P.Border = (sInt) W(4);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::AmbientOcclusion(out->Data,in0->Data,out->XSize,out->YSize,
                               para->Radius,para->Samples,para->Height,
                               para->Strength,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaMotionBlur { sF32 Angle; sF32 Length; sInt Samples; sInt Border; };
static GenBitmap *extra_MotionBlur(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaMotionBlur P; memset(&P, 0, sizeof(P)); ExtraParaMotionBlur *para = &P; (void) para;
  P.Angle = F(0);
  P.Length = F(1);
  P.Samples = (sInt) W(2);
  P.Border = (sInt) W(3);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::MotionBlur(out->Data,in0->Data,out->XSize,out->YSize,para->Angle,
                         para->Length,para->Samples,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaRadialBlur { sF32 Center[2]; sF32 Zoom; sF32 Spin; sInt Samples; sInt Border; };
static GenBitmap *extra_RadialBlur(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaRadialBlur P; memset(&P, 0, sizeof(P)); ExtraParaRadialBlur *para = &P; (void) para;
  P.Center[0] = F(0);
  P.Center[1] = F(1);
  P.Zoom = F(2);
  P.Spin = F(3);
  P.Samples = (sInt) W(4);
  P.Border = (sInt) W(5);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::RadialBlur(out->Data,in0->Data,out->XSize,out->YSize,
                         para->Center[0],para->Center[1],para->Zoom,para->Spin,
                         para->Samples,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaChromaticAberration { sInt Mode; sF32 Center[2]; sF32 Amount; sF32 Angle; sInt Border; };
static GenBitmap *extra_ChromaticAberration(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaChromaticAberration P; memset(&P, 0, sizeof(P)); ExtraParaChromaticAberration *para = &P; (void) para;
  P.Mode = (sInt) W(0);
  P.Center[0] = F(1);
  P.Center[1] = F(2);
  P.Amount = F(3);
  P.Angle = F(4);
  P.Border = (sInt) W(5);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::ChromaticAberration(out->Data,in0->Data,out->XSize,out->YSize,
                                  para->Center[0],para->Center[1],para->Amount,
                                  para->Mode==0,para->Angle,para->Border&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

struct ExtraParaSeamless { sF32 Border; sInt Mode; };
static GenBitmap *extra_Seamless(const sU32 *w, GenBitmap **I, int nin)
{
  ExtraParaSeamless P; memset(&P, 0, sizeof(P)); ExtraParaSeamless *para = &P; (void) para;
  P.Border = F(0);
  P.Mode = (sInt) W(1);
  GenBitmap *in0 = nin > 0 ? I[0] : 0; (void) in0;
  GenBitmap *in1 = nin > 1 ? I[1] : 0; (void) in1;
  GenBitmap *in2 = nin > 2 ? I[2] : 0; (void) in2;
  GenBitmap *in3 = nin > 3 ? I[3] : 0; (void) in3;
  GenBitmap *out = new GenBitmap;
  GenBitmap *made = [&]() -> GenBitmap * {

    out->InitSize(in0);
    Wz4Extra::Seamless(out->Data,in0->Data,out->XSize,out->YSize,para->Border,
                       para->Mode&1);
    return out;
  }();
  if (!made) delete out;
  return made;
}

static const ExtraWord extra_words[] = {
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'i', "count 1", 1.0, 256.0 },
  { 'i', "count 2", 1.0, 256.0 },
  { 'f', "offset", -4.0, 4.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'i', "waves", 1.0, 16.0 },
  { 'f', "frequency", 0.0, 64.0 },
  { 'f', "angle", -1.0, 1.0 },
  { 'f', "spread", -1.0, 1.0 },
  { 'f', "phase", -4.0, 4.0 },
  { 'f', "amplify", 0.0, 16.0 },
  { 'f', "gamma", 0.01, 16.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'y', "mode", 0.0, 1.0 },
  { 'f', "c 1", -2.0, 2.0 },
  { 'f', "c 2", -2.0, 2.0 },
  { 'f', "center 1", -4.0, 4.0 },
  { 'f', "center 2", -4.0, 4.0 },
  { 'f', "zoom", 0.001, 4096.0 },
  { 'i', "iterations", 1.0, 4096.0 },
  { 'f', "cycle", 1.0, 1024.0 },
  { 'c', "color in", 0.0, 4294967295.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "channel", 0.0, 4.0 },
  { 'y', "flags", 0.0, 1.0 },
  { 'y', "mode", 0.0, 3.0 },
  { 'i', "radius", 0.0, 64.0 },
  { 'y', "shape", 0.0, 1.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'y', "mode", 0.0, 1.0 },
  { 'y', "channel", 0.0, 4.0 },
  { 'f', "angle", -1.0, 1.0 },
  { 'f', "amplify", 0.0, 64.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'y', "channel", 0.0, 4.0 },
  { 'f', "threshold", 0.0, 1.0 },
  { 'f', "range", 0.1, 1024.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'i', "sectors", 1.0, 256.0 },
  { 'f', "center 1", -4.0, 4.0 },
  { 'f', "center 2", -4.0, 4.0 },
  { 'f', "angle", -4.0, 4.0 },
  { 'f', "zoom", 0.001, 64.0 },
  { 'y', "flags", 0.0, 1.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'i', "count", 0.0, 4096.0 },
  { 'i', "seed", 0.0, 65535.0 },
  { 'f', "scale 1", 0.001, 16.0 },
  { 'f', "scale 2", 0.001, 16.0 },
  { 'f', "angle 1", -4.0, 4.0 },
  { 'f', "angle 2", -4.0, 4.0 },
  { 'f', "alpha", 0.0, 1.0 },
  { 'f', "tint", 0.0, 1.0 },
  { 'y', "mode", 0.0, 2.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'i', "seed", 0.0, 65535.0 },
  { 'y', "mode", 0.0, 1.0 },
  { 'f', "gamma", 0.01, 16.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'i', "arms", 1.0, 64.0 },
  { 'f', "twist", -64.0, 64.0 },
  { 'f', "center 1", -4.0, 4.0 },
  { 'f', "center 2", -4.0, 4.0 },
  { 'f', "sharpness", 0.0, 1.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'i', "count", 1.0, 256.0 },
  { 'f', "center 1", -4.0, 4.0 },
  { 'f', "center 2", -4.0, 4.0 },
  { 'f', "angle", -4.0, 4.0 },
  { 'f', "sharpness", 0.0, 1.0 },
  { 'f', "falloff", 0.01, 16.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'i', "count 1", 1.0, 256.0 },
  { 'i', "count 2", 1.0, 256.0 },
  { 'f', "width", 0.0, 1.0 },
  { 'i', "seed", 0.0, 65535.0 },
  { 'f', "variation", 0.0, 1.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'i', "count", 1.0, 256.0 },
  { 'i', "seed", 0.0, 65535.0 },
  { 'f', "width", 0.001, 1.0 },
  { 'y', "mode", 0.0, 1.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'i', "count 1", 1.0, 256.0 },
  { 'i', "count 2", 1.0, 256.0 },
  { 'f', "width", 0.01, 1.0 },
  { 'f', "shadow", 0.0, 1.0 },
  { 'c', "warp", 0.0, 4294967295.0 },
  { 'c', "weft", 0.0, 4294967295.0 },
  { 'c', "gap", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'f', "rings", 0.0, 256.0 },
  { 'f', "turbulence", 0.0, 16.0 },
  { 'i', "octaves", 1.0, 10.0 },
  { 'i', "seed", 0.0, 65535.0 },
  { 'f', "center 1", -4.0, 4.0 },
  { 'f', "center 2", -4.0, 4.0 },
  { 'f', "aspect", 0.01, 16.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'f', "frequency", 0.0, 256.0 },
  { 'f', "turbulence", 0.0, 16.0 },
  { 'i', "octaves", 1.0, 10.0 },
  { 'i', "seed", 0.0, 65535.0 },
  { 'f', "angle", -4.0, 4.0 },
  { 'f', "gamma", 0.01, 16.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "width", 0.0, 13.0 },
  { 'y', "height", 0.0, 13.0 },
  { 'y', "mode", 0.0, 3.0 },
  { 'f', "center 1", -4.0, 4.0 },
  { 'f', "center 2", -4.0, 4.0 },
  { 'f', "radius", 0.001, 16.0 },
  { 'f', "angle", -4.0, 4.0 },
  { 'y', "flags", 0.0, 1.0 },
  { 'i', "points", 1.0, 8.0 },
  { 'f', "pos 1", 0.0, 1.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'f', "pos 2", 0.0, 1.0 },
  { 'c', "color 2", 0.0, 4294967295.0 },
  { 'f', "pos 3", 0.0, 1.0 },
  { 'c', "color 3", 0.0, 4294967295.0 },
  { 'f', "pos 4", 0.0, 1.0 },
  { 'c', "color 4", 0.0, 4294967295.0 },
  { 'f', "pos 5", 0.0, 1.0 },
  { 'c', "color 5", 0.0, 4294967295.0 },
  { 'f', "pos 6", 0.0, 1.0 },
  { 'c', "color 6", 0.0, 4294967295.0 },
  { 'f', "pos 7", 0.0, 1.0 },
  { 'c', "color 7", 0.0, 4294967295.0 },
  { 'f', "pos 8", 0.0, 1.0 },
  { 'c', "color 8", 0.0, 4294967295.0 },
  { 'y', "channel", 0.0, 4.0 },
  { 'f', "threshold", 0.0, 1.0 },
  { 'f', "softness", 0.0, 1.0 },
  { 'c', "color 0", 0.0, 4294967295.0 },
  { 'c', "color 1", 0.0, 4294967295.0 },
  { 'y', "red", 0.0, 1.0 },
  { 'y', "green", 0.0, 1.0 },
  { 'y', "blue", 0.0, 1.0 },
  { 'y', "alpha", 0.0, 1.0 },
  { 'i', "points", 1.0, 8.0 },
  { 'f', "pos 1", 0.0, 1.0 },
  { 'f', "value 1", 0.0, 1.0 },
  { 'f', "pos 2", 0.0, 1.0 },
  { 'f', "value 2", 0.0, 1.0 },
  { 'f', "pos 3", 0.0, 1.0 },
  { 'f', "value 3", 0.0, 1.0 },
  { 'f', "pos 4", 0.0, 1.0 },
  { 'f', "value 4", 0.0, 1.0 },
  { 'f', "pos 5", 0.0, 1.0 },
  { 'f', "value 5", 0.0, 1.0 },
  { 'f', "pos 6", 0.0, 1.0 },
  { 'f', "value 6", 0.0, 1.0 },
  { 'f', "pos 7", 0.0, 1.0 },
  { 'f', "value 7", 0.0, 1.0 },
  { 'f', "pos 8", 0.0, 1.0 },
  { 'f', "value 8", 0.0, 1.0 },
  { 'y', "red", 0.0, 4.0 },
  { 'y', "green", 0.0, 4.0 },
  { 'y', "blue", 0.0, 4.0 },
  { 'y', "alpha", 0.0, 4.0 },
  { 'f', "fill 1", 0.0, 1.0 },
  { 'f', "fill 2", 0.0, 1.0 },
  { 'f', "fill 3", 0.0, 1.0 },
  { 'f', "fill 4", 0.0, 1.0 },
  { 'i', "levels", 2.0, 256.0 },
  { 'y', "mode", 0.0, 1.0 },
  { 'f', "strength", 0.0, 1.0 },
  { 'y', "mode", 0.0, 1.0 },
  { 'f', "amount", 0.0, 1.0 },
  { 'f', "strength", 0.0, 16.0 },
  { 'f', "radius", 1.0, 64.0 },
  { 'i', "samples", 4.0, 64.0 },
  { 'f', "height", 0.01, 256.0 },
  { 'f', "strength", 0.0, 8.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'f', "angle", -4.0, 4.0 },
  { 'f', "length", 0.0, 4.0 },
  { 'i', "samples", 1.0, 256.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'f', "center 1", -4.0, 4.0 },
  { 'f', "center 2", -4.0, 4.0 },
  { 'f', "zoom", -4.0, 4.0 },
  { 'f', "spin", -4.0, 4.0 },
  { 'i', "samples", 1.0, 256.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'y', "mode", 0.0, 1.0 },
  { 'f', "center 1", -4.0, 4.0 },
  { 'f', "center 2", -4.0, 4.0 },
  { 'f', "amount", -4.0, 4.0 },
  { 'f', "angle", -4.0, 4.0 },
  { 'y', "border", 0.0, 1.0 },
  { 'f', "border", 0.001, 0.5 },
  { 'y', "mode", 0.0, 1.0 },
};
static const struct { const char *name; int first, count, min_in, max_in; GenBitmap *(*run)(const sU32 *, GenBitmap **, int); } extra_ops[] = {
  { "Checker", 0, 7, 0, 0, extra_Checker },
  { "Sine", 7, 11, 0, 0, extra_Sine },
  { "Julia", 18, 13, 0, 0, extra_Julia },
  { "Colorize", 31, 2, 2, 2, extra_Colorize },
  { "Morphology", 33, 4, 1, 1, extra_Morphology },
  { "Median", 37, 3, 1, 1, extra_Median },
  { "Sobel", 40, 5, 1, 1, extra_Sobel },
  { "DistanceField", 45, 6, 1, 1, extra_DistanceField },
  { "Kaleidoscope", 51, 7, 1, 1, extra_Kaleidoscope },
  { "ScatterSample", 58, 10, 2, 2, extra_Scatter },
  { "WhiteNoise", 68, 7, 0, 0, extra_Noise },
  { "Spiral", 75, 9, 0, 0, extra_Spiral },
  { "Rays", 84, 10, 0, 0, extra_Rays },
  { "Hexagon", 94, 9, 0, 0, extra_Hexagon },
  { "Truchet", 103, 8, 0, 0, extra_Truchet },
  { "Weave", 111, 9, 0, 0, extra_Weave },
  { "Wood", 120, 11, 0, 0, extra_Wood },
  { "Marble", 131, 10, 0, 0, extra_Marble },
  { "ShapeGradient", 141, 25, 0, 0, extra_ShapeGradient },
  { "Threshold", 166, 5, 1, 1, extra_Threshold },
  { "Curve", 171, 21, 1, 1, extra_Curve },
  { "Swizzle", 192, 8, 1, 4, extra_Swizzle },
  { "Dither", 200, 3, 1, 1, extra_Dither },
  { "Equalize", 203, 2, 1, 1, extra_Equalize },
  { "NormalCombine", 205, 1, 2, 2, extra_NormalCombine },
  { "AmbientOcclusion", 206, 5, 1, 1, extra_AmbientOcclusion },
  { "MotionBlur", 211, 4, 1, 1, extra_MotionBlur },
  { "RadialBlur", 215, 6, 1, 1, extra_RadialBlur },
  { "ChromaticAberration", 221, 6, 1, 1, extra_ChromaticAberration },
  { "Seamless", 227, 2, 1, 1, extra_Seamless },
};
#undef W
#undef F
