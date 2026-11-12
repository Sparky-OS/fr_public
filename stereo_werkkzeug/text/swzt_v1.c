/* werkkzeug3's own Text (version 1) in the core: the fitter's renderer, ../fitter/pixels/wzfont.c, unchanged.
 *
 * That file reads the font map's name from the environment once and keeps the fonts it opened. Here the core
 * says where the map is (none, unless a person names one) and can ask for a fresh start, so that a font
 * installed while the window is open is found by "Look for Fonts Again".
 * Licence: BSD 2-clause, see ../LICENSE.txt.
 */
#include <stdlib.h>
#include <string.h>
const char *swzt_env(const char *name);
#define getenv(name) swzt_env(name)
#include "../fitter/pixels/wzfont.c"
#undef getenv

void swzt_v1_reset(void)
{
  hf_end();
  for (int k = 0; k < g_nmap; k++) if (g_map[k].face) FT_Done_Face(g_map[k].face);
  memset(g_map, 0, sizeof g_map);
  g_nmap = 0; g_map_loaded = 0; g_map_given = 0; g_map_err[0] = 0; g_notes[0] = 0;
}
