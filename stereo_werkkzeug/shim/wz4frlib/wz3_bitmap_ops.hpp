// Werkkzeug4 makes this header from wz3_bitmap_ops.ops. To draw, the operator code needs one structure of
// it: the array element of the Vector operator (x, y, col, restart, in the order of its array block).
#ifndef SHIM_WZ3_BITMAP_OPS_HPP
#define SHIM_WZ3_BITMAP_OPS_HPP
#include "base/types.hpp"
struct GenBitmapArrayVector { sF32 x, y; sU32 col; sInt restart; };
#endif
