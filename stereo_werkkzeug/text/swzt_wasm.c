/* WebAssembly only: the long jump FreeType's rasteriser and libpng ask for after an error
 * (../fitter/pixels/wasm/setjmp.h declares it). This build has none: the error is said and the module stops,
 * which the WebAssembly host reports; never a silent wrong picture.
 * Licence: BSD 2-clause, see ../LICENSE.txt.
 */
#include <stdio.h>
#include <stdlib.h>
_Noreturn void longjmp(int *b, int v)
{
  (void) b; (void) v;
  fprintf(stderr, "stereo-werkkzeug: stopped: a library (FreeType's rasteriser or libpng) asked for a long jump after an error; this WebAssembly build has none\n");
  abort();
}
