/* Text version 2 (any font, any character) in the core: the fitter's renderer, ../fitter/pixels/wztext2.c,
 * unchanged.
 *
 * That file reads the font index's name from the environment once and keeps what it loaded. Here the core says
 * which index is used (swzt_set_index) and can ask for a fresh start (swzt_v2_reset), and the index's rows are
 * handed out whole for the core's own questions (which fonts are drawings, a font's licence, its file).
 * Licence: BSD 2-clause, see ../LICENSE.txt.
 */
#include <stdlib.h>
#include <string.h>
const char *swzt_env(const char *name);
#define getenv(name) swzt_env(name)
#include "../fitter/pixels/wztext2.c"
#undef getenv

static char g_swzt_index[1024], g_swzt_map[1024];

const char *swzt_env(const char *name)
{
  if (!strcmp(name, "WZ_FONTINDEX")) return g_swzt_index[0] ? g_swzt_index : 0;
  if (!strcmp(name, "WZ_FONTMAP")) return g_swzt_map[0] ? g_swzt_map : 0;
  return 0;
}

void swzt_v1_reset(void);

void swzt_v2_reset(void)
{
  for (int i = 0; i < NFACE; i++) face_close(&g_faces[i]);
  for (int i = 0; i < g_nix; i++) {
    free(g_ix[i].key); free(g_ix[i].file); free(g_ix[i].source); free(g_ix[i].family);
    free(g_ix[i].style); free(g_ix[i].version); free(g_ix[i].label);
  }
  free(g_ix);
  g_ix = 0; g_nix = 0; g_ix_loaded = 0; g_ix_err[0] = 0;
}

/* Which font index the Text operator reads (a file made by `wz fontindex`); an empty name is no index. */
void swzt_set_index(const char *path)
{
  snprintf(g_swzt_index, sizeof g_swzt_index, "%s", path ? path : "");
  swzt_v2_reset();
  swzt_v1_reset();
}
const char *swzt_index(void) { return g_swzt_index; }

/* A font map for werkkzeug3's own names (see ../fitter/pixels/fonts.map.example); an empty name is none. */
void swzt_set_map(const char *path)
{
  snprintf(g_swzt_map, sizeof g_swzt_map, "%s", path ? path : "");
  swzt_v1_reset();
}

/* Entry i of the loaded index: its key, file, face number, source, family, style and version. Returns 0 when
 * there is no such entry. */
int swzt_entry(int i, const char **key, const char **file, int *face, const char **source, const char **family, const char **style, const char **version)
{
  if (!g_ix_loaded) ix_load();
  if (i < 0 || i >= g_nix) return 0;
  *key = g_ix[i].key; *file = g_ix[i].file; *face = g_ix[i].face; *source = g_ix[i].source;
  *family = g_ix[i].family; *style = g_ix[i].style; *version = g_ix[i].version;
  return 1;
}

/* The place of the entry with this key, or -1. */
int swzt_find(const char *key)
{
  struct ixent *e = ix_find(key);
  return e ? (int) (e - g_ix) : -1;
}

/* ------------------------------------------------------------------ the core's own questions about a font */

#include "udrawblocks.h"   /* made by gen_headers.py: the Unicode blocks whose characters are drawings */

/* 1 when the Unicode block of this name (as the font index's coverage column writes it) holds drawings: at least
 * half of its assigned characters are symbols (general categories So and Sm) or private use, where icon fonts
 * put their pictures; the same rule as uc_drawing(). */
int swzt_block_is_drawing(const char *name, int len)
{
  for (int i = 0; udrawblocks[i]; i++) if ((int) strlen(udrawblocks[i]) == len && !memcmp(udrawblocks[i], name, (size_t) len)) return 1;
  return 0;
}

/* The font's PostScript name (OpenType "name", name ID 6; FreeType reads it for the other formats too), or an
 * empty string when the font states none. Returns 1 when the font cannot be opened (err says why). */
int swzt_psname(const char *key, char *out, int outlen, char *err, int errlen)
{
  struct face2 *f = face_open(key, err, errlen);
  if (!f) return 1;
  const char *ps = FT_Get_Postscript_Name(f->ft);
  snprintf(out, outlen, "%s", ps ? ps : "");
  return 0;
}

/* The characters the font's character map maps, in rising order: up to max of them from the one at place
 * `first` on are written to out. Returns how many the font maps in all, or -1 (err says why). A font with
 * Microsoft's symbol map and no Unicode map (Webdings, Wingdings) gives its characters as that map holds them,
 * U+F020 and on. The face's own choice of map is put back. */
int swzt_chars(const char *key, int first, unsigned *out, int max, char *err, int errlen)
{
  struct face2 *f = face_open(key, err, errlen);
  if (!f) return -1;
  FT_CharMap before = f->ft->charmap;
  if (FT_Select_Charmap(f->ft, FT_ENCODING_UNICODE) && FT_Select_Charmap(f->ft, FT_ENCODING_MS_SYMBOL)) {
    if (before) FT_Set_Charmap(f->ft, before);
    snprintf(err, errlen, "%s has no character map this program reads", f->ix->label);
    return -1;
  }
  FT_UInt gi;
  int n = 0, w = 0;
  FT_ULong c = FT_Get_First_Char(f->ft, &gi);
  while (gi) {
    if (n >= first && w < max) out[w++] = (unsigned) c;
    n++;
    c = FT_Get_Next_Char(f->ft, c, &gi);
  }
  if (before) FT_Set_Charmap(f->ft, before);
  return n;
}

/* The name the font gives the glyph of character cp (an icon font's "snowflake"), or an empty string. */
int swzt_glyph_name(const char *key, unsigned cp, char *out, int outlen)
{
  char err[300];
  out[0] = 0;
  struct face2 *f = face_open(key, err, sizeof err);
  if (!f) return 1;
  FT_CharMap before = f->ft->charmap;
  if (FT_Select_Charmap(f->ft, FT_ENCODING_UNICODE)) FT_Select_Charmap(f->ft, FT_ENCODING_MS_SYMBOL);
  unsigned gid = FT_Get_Char_Index(f->ft, cp);
  if (before) FT_Set_Charmap(f->ft, before);
  if (!gid || !FT_HAS_GLYPH_NAMES(f->ft)) return 0;
  if (FT_Get_Glyph_Name(f->ft, gid, out, (FT_UInt) outlen)) out[0] = 0;
  return 0;
}

/* The glyph's measures for laying it as a seed (ht2_glyph_mask's v[]): returns 0, 2 when the glyph has no ink, 1
 * when the font or the glyph is missing. */
int swzt_glyph_measures(const char *key, unsigned cp, float *v, int *form)
{
  unsigned char mask[24 * 24];
  return ht2_glyph_mask(key, cp, 24, mask, v, form, 0);
}
