// Stand-ins for the two Werkkzeug4 classes GenBitmap derives from (wz4lib/basic.hpp in Altona).
#ifndef SHIM_BASIC_HPP
#define SHIM_BASIC_HPP
#include "base/types.hpp"
#define GenBitmapType 0
// Release frees, as Altona's does when the last holder lets go: RotateMul (the TransformMul operator) makes two
// working pictures and releases them, and with a Release that did nothing every TransformMul kept both for
// good (the 854 textures of kkrieger.k drawn in one run held 2.7 GB at the end, and a WebAssembly run, whose
// memory ends at 4 GB and never shrinks, stopped at the 597th). The bridge frees its own pictures with delete.
struct wObject { int Type; int RefCount; wObject() : Type(0), RefCount(1) {} virtual ~wObject() {} void AddRef() { RefCount++; } void Release() { if (--RefCount <= 0) delete this; } bool IsType(int t) const { return Type == t; } };
struct BitmapAtlasEntry { sRect Pixels; sFRect UVs; };
struct BitmapAtlas { sArray<BitmapAtlasEntry> Entries; };
struct BitmapBase : wObject { BitmapAtlas Atlas; };
#endif
