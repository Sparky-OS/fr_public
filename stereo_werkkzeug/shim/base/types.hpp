// A small stand-in for Altona's base/types.hpp: only what wz4frlib/wz3_bitmap_code.cpp uses, so that
// Farbrausch's file compiles as it is, without the rest of Altona and Werkkzeug4.
// The random generators, sFindLowerPower, sMulShift, sDivShift, sMulDiv and sHermite are copied from
// Altona (fr_public/altona_wz4/altona/main/base/types.cpp and math.cpp, BSD 2-clause, Copyright (c)
// 2002-2012 Dierk Ohlerich, Fabian Giesen, Thomas Mahlke, Christoph Muetze, Tammo Hinrichs, Bastian
// Zuehlke, 49Games GmbH) so that the operators draw what they draw there. First written for the edition's
// earlier texture work (ORDER 473x); the classes after sHermite are new here.
//
// Two things reach back into our bridge (bridge.cpp):
//   sVERIFY  a failed check of the operator code ends the operator and becomes a refusal, never an abort
//   sFatal   is recorded and returns. The only sFatal in the file is CheckBitmap's first line; what follows
//            it there returns 0, "the bitmap is yours to change", which is true for the copies the bridge
//            hands in. The bridge refuses any operator after which an unexpected sFatal was recorded.
#ifndef SHIM_TYPES_HPP
#define SHIM_TYPES_HPP
#include <cmath>
#include <cstring>
#include <cstdlib>
#include <cstdio>
#include <vector>
#include "swzm.h"
typedef int sInt; typedef float sF32; typedef double sF64; typedef unsigned long long sU64; typedef long long sS64;
typedef unsigned short sU16; typedef short sS16; typedef unsigned int sU32; typedef unsigned char sU8; typedef signed char sS8;
typedef int sBool; typedef wchar_t sChar; typedef long sDInt;
#define sTRUE 1
#define sFALSE 0
#define sINLINE inline
extern "C" void swzb_check_failed(const char *what,int line);
extern "C" void swzb_fatal(const wchar_t *what);
#define sVERIFY(x) do { if(!(x)) swzb_check_failed(#x,__LINE__); } while(0)
#define sVERIFYFALSE sVERIFY(0)
#define sALIGNED(type,name,al) type name __attribute__((aligned(al)))
#define __stdcall
#define sPI2 6.28318530717958647692
#define sPI2F 6.28318530717958647692f
#define sPIF 3.14159265358979323846f
#define sTEX_ARGB8888 0
#define sTEX_2D 0
template<class T> inline T sMin(T a,T b) { return a<b?a:b; }
template<class T> inline T sMax(T a,T b) { return a>b?a:b; }
template<class T> inline T sClamp(T a,T mi,T ma) { return a<mi?mi:(a>ma?ma:a); }
template<class T> inline void sSwap(T &a,T &b) { T t=a; a=b; b=t; }
template<class T> inline T sAbs(T a) { return a<0?-a:a; }
// The maths. Four functions whose results the C standard leaves to the library are the core's own, carried
// inside it (maths/swzm.h: musl 1.2.6's sinf, cosf, powf and atan2f under names of their own), so that the
// same procedure draws the same bytes with every C library and in WebAssembly. Square root, absolute value
// and rounding up are exact by IEEE 754; the square root is the compiler's own instruction (__builtin_sqrtf,
// with -fno-math-errno), so that no C library is asked for it either.
// Before this, a program linked by Zig drew with Zig's sinf and cosf and the C library's powf and atan2f,
// and six of the 854 textures of kkrieger.k differed between a glibc build and a musl or WebAssembly one.
inline sF32 sFPow(sF32 a,sF32 b) { return swzm_powf(a,b); }
inline sF32 sPow(sF32 a,sF32 b) { return swzm_powf(a,b); }
inline sF32 sFSqrt(sF32 a) { return __builtin_sqrtf(a); }
inline sF32 sFSin(sF32 a) { return swzm_sinf(a); }
inline sF32 sFCos(sF32 a) { return swzm_cosf(a); }
inline sF32 sFAbs(sF32 a) { return __builtin_fabsf(a); }
inline sF32 sFCeil(sF32 a) { return __builtin_ceilf(a); }
inline sF32 sRoundDown(sF32 a) { return __builtin_floorf(a); }   // towards minus infinity (IEEE 754 defines it exactly)
inline sF32 sFLog(sF32 a) { return swzm_logf(a); }
inline sF32 sFATan2(sF32 a,sF32 b) { return swzm_atan2f(a,b); }
inline sF32 sFRSqrt(sF32 f) { return 1.0f/__builtin_sqrtf(f); }
inline sF32 sFInvSqrt(sF32 f) { return 1.0f/__builtin_sqrtf(f); }
inline void sFSinCos(sF32 f,sF32 &s,sF32 &c) { s=swzm_sinf(f); c=swzm_cosf(f); }
inline sInt sFtol(sF32 f) { return (sInt)f; }
inline void sCopyMem(void *d,const void *s,sDInt n) { memcpy(d,s,n); }
inline void sSetMem(void *d,sInt v,sDInt n) { memset(d,v,n); }
inline void sFatal(const wchar_t *what) { swzb_fatal(what); }
#define __assume(x)
inline sInt sMulShift(sInt a,sInt b) { return (sS64(a)*b)>>16; }
inline sInt sDivShift(sInt a,sInt b) { return (sS64(a)<<16)/b; }
inline sInt sMulDiv(sInt a,sInt b,sInt c) { return sS64(a)*b/c; }
inline sInt sFindLowerPower(sInt x) { sInt y=0; while((2<<y)<=x) y++; return y; }
inline sInt sFindHigherPower(sInt x) { sInt y=0; while((1<<y)<x) y++; return y; }
inline sU32 sMakeMask(sU32 max) { sU32 m=0; while(m<max) m=m*2+1; return m; }
struct sVector30 { sF32 x,y,z; sVector30() : x(0),y(0),z(0) {} sVector30(sF32 a,sF32 b,sF32 c) : x(a),y(b),z(c) {} void Init(sF32 a,sF32 b,sF32 c) { x=a; y=b; z=c; }
  sF32 operator[](sInt i) const { return (&x)[i]; }
  void Fade(sF32 f,const sVector30 &a,const sVector30 &b) { x=a.x+(b.x-a.x)*f; y=a.y+(b.y-a.y)*f; z=a.z+(b.z-a.z)*f; } };
struct sVector4 { sF32 x,y,z,w; sVector4() : x(0),y(0),z(0),w(0) {} sVector4(sF32 a,sF32 b,sF32 c,sF32 d) : x(a),y(b),z(c),w(d) {}
  void Init(sF32 a,sF32 b,sF32 c,sF32 d) { x=a; y=b; z=c; w=d; }
  sVector4 operator*(sF32 f) const { return sVector4(x*f,y*f,z*f,w*f); }
  sVector4 operator+(const sVector4 &o) const { return sVector4(x+o.x,y+o.y,z+o.z,w+o.w); }
  sVector4 operator-(const sVector4 &o) const { return sVector4(x-o.x,y-o.y,z-o.z,w-o.w); }
  void InitColor(sU32 c) { x=((c>>16)&255)/255.0f; y=((c>>8)&255)/255.0f; z=(c&255)/255.0f; w=((c>>24)&255)/255.0f; } };
inline sVector4 operator*(sF32 f,const sVector4 &v) { return v*f; }
struct sVector2 { sF32 x,y; sVector2() : x(0),y(0) {} sVector2(sF32 a,sF32 b) : x(a),y(b) {} };
struct sRect { sInt x0,y0,x1,y1; sRect() {} sRect(sInt a,sInt b,sInt c,sInt d) : x0(a),y0(b),x1(c),y1(d) {} sInt SizeX() const { return x1-x0; } sInt SizeY() const { return y1-y0; } };
template<class T> struct sArray { std::vector<T> v; void Copy(const sArray &o) { v=o.v; } void Resize(sInt n) { v.resize(n); } T &operator[](sInt i) { return v[i]; }
  sInt GetCount() const { return (sInt)v.size(); } void Clear() { v.clear(); } void AddTail(const T &x) { v.push_back(x); } T *AddMany(sInt n) { size_t o=v.size(); v.resize(o+n); return &v[o]; } };
class sRandom
{
  sU32 kern;
  sU32 Step() { const sU32 a = 1103515245; const sU32 c = 12345; kern = a*kern+c; return kern & 0x7fffffff; }
public:
  sRandom() { Seed(0); }
  sRandom(sU32 seed) { Seed(seed); }
  void Init() { Seed(0); }
  void Seed(sU32 seed)
  {
    kern = seed+seed*17+seed*121+(seed*121/17); Int32();
    kern ^= seed+seed*17+seed*121+(seed*121/17); Int32();
    kern ^= seed+seed*17+seed*121+(seed*121/17); Int32();
    kern ^= seed+seed*17+seed*121+(seed*121/17); Int32();
  }
  sU32 Int32() { sU32 r0,r1; r0 = Step(); r1 = Step(); return r0 ^ ((r1<<16) | (r1>>16)); }
  sInt Int(sInt max_) { sU32 max = sU32(max_-1); sU32 mask = sMakeMask(max); sU32 v; do { v = Int32()&mask; } while(v>max); return v; }
  sInt Int16() { return Step()&0xffff; }
  sF32 Float(sF32 max) { return (0x7fffffff & Int32())*max/(0x8000*65536.0f); }
  sF32 FloatSigned(sF32 max) { return Float(2.0f*max)-max; }
};
class sRandomMT
{
  enum Enums { Count = 624, Period = 397, };
  sU32 State[Count];
  sInt Index;
  static sU32 mtwist(sU32 m,sU32 s0,sU32 s1) { return m ^ ((s0&0x80000000)|(s1&0x7fffffff)) ^ (sU32(-sInt(s1&1))&0x9908b0dfUL); }
  void Reload()
  {
    sU32 *p = State;
    for(sInt i=0;i<Count-Period;i++) p[i] = mtwist(p[i+Period],p[i+0],p[i+1]);
    for(sInt i=Count-Period;i<Count-1;i++) p[i] = mtwist(p[i+Period-Count],p[i+0],p[i+1]);
    p[Count-1] = mtwist(p[Period-1],p[Count-1],State[0]);
  }
  sU32 Step()
  {
    if(Index==Count) { Reload(); Index = 0; }
    sU32 v = State[Index++];
    v ^= (v>>11); v ^= (v<< 7)&0x9d2c5680UL; v ^= (v<<15)&0xefc60000UL; v ^= (v>>18);
    return v;
  }
public:
  sRandomMT() { Seed(0); }
  sRandomMT(sU32 seed) { Seed(seed); }
  void Init() { Seed(0); }
  void Seed(sU32 seed) { for(sInt i=0;i<Count;i++) { State[i] = seed; seed = 1812433253UL*(seed^(seed>>30)+i); } Index = Count; }
  sInt Int(sInt max_) { sU32 max = sU32(max_-1); sU32 mask = sMakeMask(max); sU32 v; do { v = Step()&mask; } while(v>max); return v; }
  sInt Int16() { return Step()&0xffff; }
  sU32 Int32() { return Step(); }
  sF32 Float(sF32 max) { return Step()*max/(65536.0f*65536.0f); }
  sF32 FloatSigned(sF32 max) { return Float(2.0f*max)-max; }
};
inline void sHermite(const sF32 x1, sF32 &c0, sF32 &c1, sF32 &c2, sF32 &c3)
{
  sF32 x2=x1*x1;
  sF32 x3=x2*x1;
  c0 = -0.5f*x3 +      x2 - 0.5f*x1       ;
  c1 =  1.5f*x3 - 2.5f*x2           + 1.0f;
  c2 = -1.5f*x3 + 2.0f*x2 + 0.5f*x1       ;
  c3 =  0.5f*x3 - 0.5f*x2                 ;
}
// ---- what the functions the bridge never calls need in order to compile ------------------------------------
// GenBitmap::CopyTo, Init(const sImage *), Text and LoadAtlas use Altona's image, font and file classes. They
// are declared here and defined in bridge.cpp, where each of them refuses by name: nothing of them is drawn
// until the edition's own font renderer stands behind sFont2D.
struct sFRect { sF32 x0,y0,x1,y1; };
class sImage
{
public:
  sInt SizeX,SizeY; sU32 *Data;
  sImage(); sImage(sInt x,sInt y); ~sImage();
  void Init(sInt x,sInt y); void Fill(sU32 c); sBool Load(const sChar *name);
  void BlitFrom(const sImage *src,sInt sx,sInt sy,sInt dx,sInt dy,sInt w,sInt h);
};
class sImageI16 { public: sInt SizeX,SizeY; sU16 *Data; void Init(sInt x,sInt y); };
template<int N> struct sString
{
  sChar Buffer[N];
  sString(const sChar *s) { sInt i=0; for(;s[i] && i<N-1;i++) Buffer[i]=s[i]; Buffer[i]=0; }
  sInt Count() const { sInt i=0; while(Buffer[i]) i++; return i; }
  sChar &operator[](sInt i) { return Buffer[i]; }
  operator const sChar *() const { return Buffer; }
};
sBool sCheckFile(const sChar *name);
enum { sF2C_ITALICS=1, sF2C_BOLD=2, sF2C_SYMBOLS=8 };
enum { sGC_BLACK=1, sGC_MAX=16 };
class sFont2D
{
public:
  sFont2D(const sChar *name,sInt size,sInt flags,sInt width=0); ~sFont2D();
  sInt GetHeight(); sInt GetWidth(const sChar *text,sInt len=-1);
  void SetColor(sInt text,sInt back);
  void Print(sInt flags,sInt x,sInt y,const sChar *text,sInt len=-1);
};
void sRender2DBegin(sInt xs,sInt ys); void sRender2DEnd(); void sRender2DGet(sU32 *data);
void sRect2D(sInt x0,sInt y0,sInt x1,sInt y1,sInt color); void sSetColor2D(sInt index,sU32 color);
#endif
