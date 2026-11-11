// Stand-ins for the two Werkkzeug4 classes GenBitmap derives from (wz4lib/basic.hpp in Altona).
#ifndef SHIM_BASIC_HPP
#define SHIM_BASIC_HPP
#include "base/types.hpp"
#define GenBitmapType 0
struct wObject { int Type; wObject() : Type(0) {} virtual ~wObject() {} void AddRef() {} void Release() {} bool IsType(int t) const { return Type == t; } };
struct BitmapAtlasEntry { sRect Pixels; sFRect UVs; };
struct BitmapAtlas { sArray<BitmapAtlasEntry> Entries; };
struct BitmapBase : wObject { BitmapAtlas Atlas; };
#endif
