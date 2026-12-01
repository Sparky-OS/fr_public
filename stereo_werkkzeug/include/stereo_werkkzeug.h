/* Stereo Werkkzeug core: the C interface.
 *
 * The operators are Farbrausch's (werkkzeug3 and Werkkzeug4, fr_public, BSD 2-clause, Copyright (c)
 * 2002-2012 Dierk Ohlerich, Fabian Giesen, Thomas Mahlke, Christoph Muetze, Tammo Hinrichs, Bastian
 * Zuehlke). This core reads and writes werkkzeug3's project files, keeps a journal of every change with
 * its author, and draws textures with Farbrausch's own operator code.
 *
 * Rules of the interface:
 *   - A function that can refuse returns 0 when it did what it is for and 1 when it did not. After a 1,
 *     swz_message() is the reason as a sentence. Nothing is printed and nothing is replaced silently.
 *   - Memory handed out through a pointer-to-pointer is freed with swz_free().
 *   - Strings inside the info structures are not zero-terminated: use the length beside them. They are
 *     good until the next change to the document.
 *   - One document is used from one thread at a time.
 *
 * Licence: BSD 2-clause, see LICENSE.txt.
 */
#ifndef STEREO_WERKKZEUG_H
#define STEREO_WERKKZEUG_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct swz_doc swz_doc;

const char *swz_version(void);
const char *swz_message(void);
void swz_free(void *p);

/* The last refusal for a front end that says it in the person's language. The number names the sentence (it is
 * the same in every build: the FNV-1a checksum of the sentence's template), the values are what stands in its
 * places, in order. When swz_message_inner_number() is not 0, the last value is itself a sentence (an
 * operator's own refusal inside "operator 3 of 7 (Blur): ..."), with that number and its own values. A value's
 * text is good until the next call that asks for a value of the same kind. */
uint32_t swz_message_number(void);
const char *swz_message_template(void);  /* as the source writes it ("there is no page {d}"), for the record */
uint32_t swz_message_values(void);
const char *swz_message_value(uint32_t i);
uint32_t swz_message_inner_number(void);
uint32_t swz_message_inner_values(void);
const char *swz_message_inner_value(uint32_t i);
/* Every sentence this program can say, read out of the program itself: lines of "number<TAB>template", the
 * template with %1, %2 ... for its places, sorted by number. A translator's catalogue is made from it. The text
 * ends with a zero byte that *len does not count. */
int swz_catalogue(char **text, size_t *len);

/* ---- documents ---------------------------------------------------------------------------------------- */

/* A werkkzeug3 project file (.k), versions 1 to 14, in either outer form. NULL when it is refused. */
swz_doc *swz_open_k(const uint8_t *bytes, size_t len);
/* The text form that swz_write_text makes. NULL when it is refused. */
swz_doc *swz_open_text(const char *text, size_t len);
/* An empty document with one page, in the form werkkzeug3 itself saves. */
swz_doc *swz_new(void);
void swz_close(swz_doc *doc);

/* The document as the bytes of a .k file. A document that was only read gives the bytes it was read from. */
int swz_write_k(swz_doc *doc, uint8_t **bytes, size_t *len);
/* The document as text; labels != 0 writes each parameter as Label=value. Both forms read back the same. */
int swz_write_text(swz_doc *doc, int labels, char **text, size_t *len);
/* What differs from the way werkkzeug3 writes a file today, one remark per line; *count is 0 for nothing. */
int swz_remarks(swz_doc *doc, char **text, size_t *len, uint32_t *count);

typedef struct { uint32_t version, outer_nova, pages, ops, events, tail_bytes; } swz_doc_info_t;
void swz_doc_info(swz_doc *doc, swz_doc_info_t *out);

typedef struct { const char *name; uint32_t name_len, ops, shows_scratch, has_scratch; } swz_page_info_t;
int swz_page_info(swz_doc *doc, uint32_t page, swz_page_info_t *out);

typedef struct {
  uint32_t id;          /* stable while the document is open; ids start at 1, 0 never names an operator */
  uint32_t op_class;    /* werkkzeug3's class id, for example 0x22 for Perlin */
  uint32_t page;
  int32_t x, y, width;  /* place on the page's grid */
  uint32_t conv;        /* the calling convention word, as stored */
  uint32_t scratch, bypass, hide;
  const char *name;
  uint32_t name_len;
  uint32_t word_count;
  const uint32_t *words;
  uint32_t link_count, string_count;
  uint32_t why;         /* 0, or why the editor's rules do not draw it: swz_why_text() */
  uint32_t input_count;
} swz_op_info_t;
/* The operator at this place in the file, 0 .. ops-1. */
int swz_op_at(swz_doc *doc, uint32_t index, swz_op_info_t *out);
/* The place in the file of the operator with this id, or -1. */
int64_t swz_op_index(swz_doc *doc, uint32_t id);
/* The ids of the operators that feed the one at this place, left to right; returns how many there are. */
uint32_t swz_op_inputs(swz_doc *doc, uint32_t index, uint32_t *out, uint32_t max);
int swz_op_link(swz_doc *doc, uint32_t id, uint32_t k, const char **text, uint32_t *len);
int swz_op_string(swz_doc *doc, uint32_t id, uint32_t k, const char **text, uint32_t *len);
const char *swz_why_text(uint32_t why);
uint32_t swz_why_number(uint32_t why);  /* that reason's number in the catalogue */

/* ---- the operator table, made from Farbrausch's own sources ------------------------------------------------- */

typedef struct {
  const char *name;
  uint32_t id, output, min_inputs, max_inputs, conv, column, shortcut;
  const char *packing;
  uint32_t param_count;
  uint32_t draws;       /* 1 when this build draws it; 0 when drawing it is refused by name */
} swz_class_info_t;
uint32_t swz_class_count(void);
int swz_class_at(uint32_t i, swz_class_info_t *out);

enum {
  SWZ_PARAM_INT, SWZ_PARAM_FLOAT, SWZ_PARAM_ANGLES, SWZ_PARAM_POS2D, SWZ_PARAM_RGBA, SWZ_PARAM_CYCLE, SWZ_PARAM_BOOLEAN,
  SWZ_PARAM_MASK, SWZ_PARAM_FLAGS, SWZ_PARAM_LINK, SWZ_PARAM_STRING, SWZ_PARAM_FILE, SWZ_PARAM_TEXT, SWZ_PARAM_SPLINE,
  SWZ_PARAM_GROUP, SWZ_PARAM_BLOB, SWZ_PARAM_BUTTON, SWZ_PARAM_DEFAULTS
};
typedef struct {
  uint32_t kind;        /* SWZ_PARAM_* */
  const char *label;
  int32_t offset;       /* the first parameter word, or the index among the links, strings or splines */
  int32_t zones;        /* how many words the line covers */
  double def, min, max, step;   /* not-a-number where the source gives none */
  const char *choices;  /* for cycles, flags and masks: werkkzeug3's own choice string */
  const char *def_text; /* the default as the source writes it */
} swz_param_info_t;
/* Line k of the parameter panel of class number i. */
int swz_class_param(uint32_t i, uint32_t k, swz_param_info_t *out);

/* ---- the journal: who changed what, and the way back ------------------------------------------------------------ */

enum { SWZ_PERSON = 0, SWZ_PARTNER = 1 };

/* How an AI partner's steps are taken. The person is asked once, with all three offered, and the answer is
 * kept; nothing is preset. Until it is set, a partner's step is refused. */
enum {
  SWZ_MODE_NOT_CHOSEN = 0,
  SWZ_MODE_APPLY_AND_SHOW = 1,  /* applied and shown; undone like any other step */
  SWZ_MODE_SUGGEST_ONLY = 2,    /* kept as a suggestion until the person takes or drops it */
  SWZ_MODE_ASK_EACH_TIME = 3    /* as a suggestion; the front end asks about each one at once */
};
uint32_t swz_partner_mode(swz_doc *doc);
int swz_set_partner_mode(swz_doc *doc, uint32_t mode);

/* Every change is made inside a step. The author's name and the label must not be empty. */
int swz_begin(swz_doc *doc, uint32_t author_kind, const char *author, const char *label);
enum { SWZ_COMMIT_NOTHING = 0, SWZ_COMMIT_APPLIED = 1, SWZ_COMMIT_HELD = 2 };
int swz_commit(swz_doc *doc, uint32_t *result);
int swz_cancel(swz_doc *doc);
int swz_undo(swz_doc *doc);
int swz_redo(swz_doc *doc);
/* The person's answer to a held suggestion. */
int swz_take(swz_doc *doc);
int swz_drop(swz_doc *doc);

typedef struct { uint32_t steps, applied, open, held; } swz_journal_info_t;
void swz_journal_info(swz_doc *doc, swz_journal_info_t *out);
typedef struct { uint32_t author_kind; const char *author; uint32_t author_len; const char *label; uint32_t label_len; uint32_t changes, applied; } swz_step_info_t;
int swz_step_at(swz_doc *doc, uint32_t i, swz_step_info_t *out);

/* ---- changes, inside a step ------------------------------------------------------------------------------------------ */

int swz_set_words(swz_doc *doc, uint32_t id, uint32_t first, const uint32_t *values, uint32_t count);
int swz_set_name(swz_doc *doc, uint32_t id, const char *name, uint32_t len);
int swz_set_link(swz_doc *doc, uint32_t id, uint32_t k, const char *name, uint32_t len);
int swz_set_string(swz_doc *doc, uint32_t id, uint32_t k, const char *text, uint32_t len);
int swz_place(swz_doc *doc, uint32_t id, int32_t x, int32_t y, int32_t width);
int swz_set_bypass(swz_doc *doc, uint32_t id, int on);
int swz_set_hide(swz_doc *doc, uint32_t id, int on);
/* A new operator with the parameters werkkzeug3's own panel gives a new operator of that class. */
int swz_add_op(swz_doc *doc, uint32_t op_class, uint32_t page, int32_t x, int32_t y, int32_t width, const char *name, uint32_t name_len, uint32_t *id);
int swz_remove_op(swz_doc *doc, uint32_t id);
int swz_add_page(swz_doc *doc, const char *name, uint32_t len, uint32_t *index);
int swz_rename_page(swz_doc *doc, uint32_t page, const char *name, uint32_t len);
int swz_remove_page(swz_doc *doc, uint32_t page);

/* ---- a procedure found by the fitter ---------------------------------------------------------------------------------- */

/* Inside a step: lay a procedure the fitter found on the page as operators, by werkkzeug3's own stacking rule.
 * `script` is the fitter's answer: one operator per line, NAME OPERATOR INPUTS WORDS (the words in hexadecimal,
 * INPUTS a comma list of earlier names or "-"), then "out NAME". The picture's operator is named `name`; an
 * operator that feeds several others is named NAME.ITSNAME and reached through Load operators. replace == 0 asks
 * for an empty page; replace != 0 removes the page's operators first (the fit's next answer takes the place of
 * its last). *root is the id of the picture's operator. A script may also say "relief NAME" after its out line: that
 * operator's picture is the procedure's relief (a grey picture, its brightness the height), laid beside the picture
 * as a stack of its own named NAME.relief, where NAME is `name`. */
int swz_place_procedure(swz_doc *doc, uint32_t page, const char *name, uint32_t name_len, const char *script, size_t len, int replace, uint32_t *root);

/* The relief a fit laid beside the procedure whose picture is the operator `picture`: the operator of the same page
 * named after the picture with ".relief" added. *relief is its id; levels[0..2] are the heights (0 to 255) of its
 * deepest point, its surface and its highest point (a fitted relief has its surface at half the height). Returns 1
 * when the picture has no such relief. */
int swz_fitted_relief(swz_doc *doc, uint32_t picture, uint32_t *relief, float levels[3]);

/* ---- a place, tried before it is taken ---------------------------------------------------------------------------- */

/* A page's grid, as werkkzeug3's editor has it. */
enum { SWZ_PAGE_COLUMNS = 192, SWZ_PAGE_ROWS = 96 };

typedef struct {
  uint32_t why;            /* what the rules would say of the operator there: 0, or why it would not be drawn */
  uint32_t inputs;         /* how many operators it would take (the row right above) */
  uint32_t takers;         /* how many operators would take it (the row right below) */
  uint32_t newly_marked;   /* other operators the rules would then mark that they do not mark now */
  uint32_t newly_cleared;  /* other operators the rules would no longer mark */
  uint32_t input_ids[8], taker_ids[8], marked_ids[8];  /* the first eight of each */
} swz_place_check_t;
/* Try a place without taking it: for the operator `id`, or with id 0 for a new operator of op_class on `page`.
 * 1 with the sentence when werkkzeug3's editor refuses the place itself: outside the page, or on a cell another
 * operator stands on. swz_place and swz_add_op refuse the same places. Otherwise 0, and *out says what the
 * connection rules would make of it there. Nothing is changed and nothing is journalled. */
int swz_place_check(swz_doc *doc, uint32_t id, uint32_t op_class, uint32_t page, int32_t x, int32_t y, int32_t width, swz_place_check_t *out);

/* ---- what a step did, and the other side of it -------------------------------------------------------------------- */

enum { SWZ_TOUCH_CHANGED = 1, SWZ_TOUCH_ADDED = 2, SWZ_TOUCH_REMOVED = 3 };
/* The operators step `step` touches, each once, with what the step does to each. Returns how many there are
 * (it may be more than max), or -1 with a message. */
int64_t swz_step_ops(swz_doc *doc, uint32_t step, uint32_t *ids, uint32_t *kinds, uint32_t max);
/* The step a comparison is about: a waiting suggestion, else the last applied step; -1 when there is none. */
int64_t swz_compared_step(swz_doc *doc);
/* The texture's operators as a packed graph on the other side of that step: with a waiting suggestion, as they
 * would be when it is taken; otherwise as they were before the last applied step. Nothing is changed. */
int swz_graph_pack_across(swz_doc *doc, uint32_t id, uint8_t **bytes, size_t *len);

/* ---- textures ---------------------------------------------------------------------------------------------------------- */

/* The ids of the named operators that stand for a texture the editor's rules allow to be drawn. */
int swz_textures(swz_doc *doc, uint32_t **ids, uint32_t *count);

typedef struct {
  uint32_t memory_mb;   /* the pictures of one drawing may hold this much at once */
  double seconds;       /* the drawing is stopped after this long, and says so */
  uint32_t text_rule;   /* 0: a Text operator is drawn with its font; a font that is not on this machine is
                           refused by name (see "fonts"). 1: Text hands its input on and the picture says how
                           many did. */
  uint32_t apart;       /* 0: draw in this process; the time is checked between operators. 1: draw in a process
                           of its own; the limit also ends a running operator, and a crash harms nobody. */
  uint32_t canvas;      /* the side, in pixels, of the picture that operators without a size of their own (the
                           modern operators) are drawn at, 16 to 8192; 0 is 512 */
  uint32_t bits;        /* the bits of each channel of the picture handed out: 8, or 16; 0 is 8 */
} swz_limits_t;

typedef struct {
  uint32_t width, height;
  uint8_t *rgba;        /* width * height * 4 samples: one byte each at 8 bits, two bytes each (the low byte
                           first) at 16; free with swz_free */
  uint32_t ops, text_handed_on;
  double seconds;
  uint64_t peak_bytes;
  uint32_t bits;        /* 8 or 16 */
} swz_picture_t;

/* The bits of each channel of the pictures the document gives: 8, as werkkzeug3's textures, or 16. The operators
 * hold fifteen bits a channel while a texture is made; a document of 16 bits hands them out without narrowing
 * (0x7fff becomes 0xffff), and its PNG files say in sBIT that fifteen bits are significant. In the file the value
 * is a part of its own after everything werkkzeug3 reads; a document of 8 bits writes none. */
uint32_t swz_bits(swz_doc *doc);
int swz_set_bits(swz_doc *doc, uint32_t bits);   /* inside a step */

/* Draw the texture that the operator `id` stands for. */
int swz_draw(swz_doc *doc, uint32_t id, const swz_limits_t *limits, swz_picture_t *out);
/* How many operators that texture has, or -1 with a message. */
int64_t swz_graph_size(swz_doc *doc, uint32_t id);
/* The texture's operators in the edition's portable forms: typed text, and the packed graph "STG2". */
int swz_graph_text(swz_doc *doc, uint32_t id, char **text, size_t *len);
int swz_graph_pack(swz_doc *doc, uint32_t id, uint8_t **bytes, size_t *len);
/* Draw a graph given as typed text or as a packed graph. */
int swz_draw_graph(const uint8_t *graph, size_t len, const swz_limits_t *limits, swz_picture_t *out);
/* Typed text to a packed graph (to_text == 0) or a packed graph to typed text (to_text != 0). */
int swz_graph_convert(const uint8_t *graph, size_t len, int to_text, uint8_t **out, size_t *out_len);
/* What the last drawing said beside its picture, one sentence per line: the font that drew each text (and the
 * font that stood in for one of werkkzeug3's names), the form each glyph was drawn in, every character a font
 * had no glyph for, another version of a font than the document was made with. Empty when there is nothing. */
const char *swz_draw_notes(uint32_t *len);
/* The same notes without a language: line i is note i's number in the catalogue (swz_catalogue) and, each after
 * a tab, the values that stand in its places. A front end says note i in the person's language from it. */
const char *swz_draw_note_records(uint32_t *len);
/* The last note's sentence as the source writes its template (its places as {s} and {d}). */
const char *swz_draw_note_template(void);

/* ---- fonts ------------------------------------------------------------------------------------------------------------- */

/* The Text operator draws through FreeType and HarfBuzz, compiled into the core (the edition's renderer, ORDER
 * 508). It knows fonts through one font index: a table with a line for every face of every font file under the
 * folders it was made from (the `wz fontindex` command writes it), keyed "family/style". A Text of version 2 (its
 * tenth word says 2) names a font by that key; werkkzeug3's own Text names one as Windows did ("arial"), which
 * resolves to this machine's font of that family or to the free font that stands in for it, said in the notes.
 *
 * A document keeps, beside each font name, the font's PostScript name, the SHA-256 of its file, its licence class
 * and whose work it is (a part of the file werkkzeug3 never reads). So the same file under another name draws,
 * another version of the font draws and is said, and a font that is not there is refused by name: no other font
 * is ever drawn in its place unless the person chooses one. Nothing is fetched. */

typedef struct { const char *text; uint32_t len; } swz_text_t;

/* The font index every drawing reads from now on; an empty name is none. What was kept of an earlier index is
 * dropped, so a font installed since is found. Without this call the environment's SWZ_FONTINDEX is taken. */
void swz_fonts_use_index(const char *path, uint32_t len);
const char *swz_fonts_index(uint32_t *len);
/* How many faces the index holds; 0 when there is none, and swz_fonts_error says why. */
uint32_t swz_font_count(void);
const char *swz_fonts_error(uint32_t *len);

typedef struct {
  swz_text_t key, family, style, version, source, file, format, colour, axes;
  swz_text_t designer, copyright, licence, licence_url;   /* the font's own words: OpenType name IDs 9, 0, 13, 14 */
  swz_text_t licence_class;  /* read from those words: OFL, Apache-2.0, UFL, Bitstream-Vera, GPL-font-exception, MIT,
                                CC0, public-domain, "personal use only", "not stated in the font", or "other" */
  uint32_t face, glyphs, chars;
  uint32_t drawings;         /* how many of its characters stand in Unicode blocks of drawings */
  uint32_t is_drawing;       /* 1: a font of drawings (ornaments, dingbats, icons, patterns) */
  uint32_t same_as;          /* the place of an earlier line that is the same face of the same file (a folder
                                reached twice through a link), or 0xffffffff: a list for a person shows it once */
} swz_font_t;
int swz_font(uint32_t i, swz_font_t *out);
int64_t swz_font_find(const char *key, uint32_t len);   /* its place in the index, or -1 */
/* The characters font i maps, in rising order, from place `first` on; returns how many it maps in all, or -1. */
int64_t swz_font_chars(uint32_t i, uint32_t first, uint32_t *out, uint32_t max);
uint32_t swz_char_is_drawing(uint32_t character);
/* The name the font gives the character's glyph (an icon font's "snowflake"); returns its length. */
uint32_t swz_glyph_name(uint32_t i, uint32_t character, char *out, uint32_t max);
/* The glyph as a picture of side by side pixels (RGBA, side * side * 4 bytes), drawn by the Text operator itself,
 * centred on black: what a seed of it draws. form: 0 the richest form the font holds, 1 the outline in white. */
int swz_glyph_picture(uint32_t i, uint32_t character, uint32_t side, uint32_t form, uint8_t *rgba);
/* A glyph as a seed: the script of a black Flat and a Text of the one glyph, centred, its ink `fill` of the
 * picture's side, for swz_place_procedure. *bytes is what the Text costs (twelve words and its strings). */
int swz_seed_script(uint32_t i, uint32_t character, float fill, uint32_t form, uint32_t side, char **script, size_t *len, uint32_t *bytes);

typedef struct {
  swz_text_t key, family, style, version, postscript, sha256, licence, file, designer, copyright, licence_url;
  uint32_t state;      /* 0 on this machine as the document names it; 1 the same file under another name; 2 another
                          version of the font (drawn, and said); 3 not on this machine (refused by name) */
  uint32_t recorded;   /* 1: the values are the document's record; 0: this machine's font's, where there is one */
  uint32_t uses;       /* how many Text operators name it */
  swz_text_t here_version;
} swz_doc_font_t;
/* The fonts the document's Text operators name, each once. */
uint32_t swz_doc_font_count(swz_doc *doc);
int swz_doc_font(swz_doc *doc, uint32_t i, swz_doc_font_t *out);
/* Inside a step: every Text that names `from` names `to`, a font of this machine's index, from now on. */
int swz_replace_font(swz_doc *doc, const char *from, uint32_t from_len, const char *to, uint32_t to_len, uint32_t *changed);
/* This machine's font of that name becomes the one the document keeps its record of. */
int swz_take_font(swz_doc *doc, const char *key, uint32_t len);
/* The records brought in line with the Text operators; swz_write_k does it by itself. */
int swz_sync_fonts(swz_doc *doc);
/* The numbers of the two sentences that say a font is not on this machine (with the document's record, and
 * without one): what swz_message_number gives, or swz_message_inner_number inside "operator 3 of 7 (Text): ...". */
uint32_t swz_message_font_missing(void);
uint32_t swz_message_font_unrecorded(void);

/* ---- stereo ------------------------------------------------------------------------------------------------------------ */

/* Three ways make a document stereo, and nothing else. A document that is not stereo is a file as werkkzeug3
 * writes it; the stereo values stand after the last byte werkkzeug3 reads, which it never looks at. */
enum {
  SWZ_STEREO_NONE = 0,
  SWZ_STEREO_RELIEF = 1,      /* one operator is the picture; a relief gives each eye its picture */
  SWZ_STEREO_PAIR = 2,        /* two operators: the left eye's procedure and the right eye's */
  SWZ_STEREO_PHOTOGRAPH = 3   /* a stereo photograph is the source; its eyes are the targets of two procedures */
};
typedef struct {
  uint32_t kind;
  uint32_t first;        /* relief: the picture. pair, photograph: the left eye. 0: not named yet */
  uint32_t second;       /* relief: the operator whose picture is the relief. pair, photograph: the right eye */
  uint32_t luma;         /* relief: the relief is the picture's own brightness, and `second` is not used */
  uint32_t edge_cut;     /* relief: 0 the picture tiles and each eye keeps its size; 1 the same columns are cut
                            from both sides of both eyes */
  float behind, front;   /* relief: pixels of parallax behind and in front of the surface, for an eye 1920 wide */
  uint32_t deepest, surface, highest;  /* relief: the heights, 0 to 255, of those three levels */
  const char *source;    /* photograph: the photograph's file, as the person named it; not zero-terminated */
  uint32_t source_len;
} swz_stereo_t;
void swz_stereo(swz_doc *doc, swz_stereo_t *out);
/* Inside a step: the values as a whole. A new relief starts from behind 10, front 0, deepest 0, surface 255,
 * highest 255 (the stereo texture module's own start). */
int swz_set_stereo(swz_doc *doc, const swz_stereo_t *values);

typedef struct {
  swz_picture_t pair;    /* full side by side: 2 * eye_width by height, the left eye first; free pair.rgba */
  uint32_t eye_width;
  uint32_t cut;          /* relief with edge_cut: the columns cut from each side of each eye */
  float behind_px, front_px;  /* relief: the parallax of the deepest and the highest point, in the picture's pixels */
} swz_pair_t;
/* Draw the document's two eyes. eye_width is the width, in the picture's own pixels, of the eye the picture is
 * shown in (the relief's pixels are for an eye 1920 wide and scale with it); 0 is the picture's own width. */
int swz_draw_stereo(swz_doc *doc, uint32_t eye_width, const swz_limits_t *limits, swz_pair_t *out);
/* The same in two halves, for a drawing process: what it needs, and the drawing of that. */
int swz_stereo_job(swz_doc *doc, uint32_t eye_width, uint8_t **bytes, size_t *len);
int swz_draw_stereo_job(const uint8_t *job, size_t len, const swz_limits_t *limits, swz_pair_t *out);
int swz_is_stereo_job(const uint8_t *bytes, size_t len);
/* ---- the material view --------------------------------------------------------------------------------------------- */

/* The texture on a lit sphere, plane or cube with its relief: a real 3D scene, drawn with two cameras. The cameras
 * stand side by side with parallel axes and look through one window, which stands at the object's centre: what
 * lies in that plane has no parallax, what is nearer comes out in front of the screen, the wall behind lies
 * behind it. Each eye finds its own point of the relief along its own ray. The relief is the document's own
 * where the document is a picture with its relief and `id` is that picture; anywhere else it is the picture's
 * own height (see relief_from): the deepest level is the deepest point, the highest the surface. */
enum { SWZ_SHAPE_SPHERE = 0, SWZ_SHAPE_PLANE = 1, SWZ_SHAPE_CUBE = 2 };
typedef struct {
  uint32_t shape;
  uint32_t two_cameras;   /* 1: the pair is the two eyes. 0: one camera in the middle; the two halves are the same */
  uint32_t eye_width, height;
  float yaw, pitch;       /* how the object is turned, in turns (1 is a whole turn) */
  float relief;           /* the deepest point of the relief below the surface, in parts of the object's radius, 0 to 0.5 */
  uint32_t repeats;       /* how often the texture repeats across a face (the sphere: twice that around), 1 to 16 */
  uint32_t quality;       /* 1: one ray a pixel. 2: four rays a pixel */
  uint32_t relief_from;   /* where the document names no relief for the picture: 0 by the rule (a modern operator
                             holds its height in its alpha; any other picture's height is its brightness), 1 the
                             picture's brightness, 2 its alpha */
} swz_material_t;
/* The job a drawing process draws (swz_draw_stereo_job, swz-draw); the answer is a pair, the left eye first.
 * out->front_px and out->behind_px are the parallax of the object's nearest point and of the wall, in pixels. */
int swz_material_job(swz_doc *doc, uint32_t id, const swz_material_t *view, uint8_t **bytes, size_t *len);
/* The scene's numbers, in its own units: the cameras' distance to the window (the plane of no parallax), half the
 * window's height, how far apart the cameras are, the wall's distance, the sphere's radius, half the plane's side,
 * half the cube's side. A point at depth z has the parallax apart * (1 - distance / z), times eye_width / window
 * width in pixels (window width = 2 * half height * eye_width / height), positive behind the screen. */
void swz_material_scene(float out[7]);

/* A stereo picture for viewing: a PNG with the registered chunk sTER, mode 1, right after the header (Extensions
 * to the PNG 1.2 Specification 1.4.0, 3.6); the file's name ends in .pns. rgba is 2 * eye_width by height. */
int swz_pns(const uint8_t *rgba, uint32_t eye_width, uint32_t height, uint8_t **bytes, size_t *len);
/* The same for a pair of 8 or 16 bits a channel, and one picture (not a pair) as a PNG. */
int swz_pns_bits(const uint8_t *rgba, uint32_t eye_width, uint32_t height, uint32_t bits, uint8_t **bytes, size_t *len);
int swz_png_bits(const uint8_t *rgba, uint32_t width, uint32_t height, uint32_t bits, uint8_t **bytes, size_t *len);
typedef struct {
  uint32_t eye_width, height, mode;
  uint32_t bits;          /* the bits of a sample */
  uint32_t significant;   /* how many the file says are significant (sBIT); 0: not said */
  uint32_t red_levels;    /* how many values red takes in the left eye; 0 where the data is not stored plainly */
  uint64_t beyond_eight;  /* sixteen-bit samples that are not an eight-bit value repeated in both bytes */
} swz_pns_info_t;
int swz_pns_info(const uint8_t *bytes, size_t len, swz_pns_info_t *out);
/* Read such a file back as a reader must: every chunk's checksum, the mark in its place, each eye's size. */
int swz_pns_check(const uint8_t *bytes, size_t len, uint32_t *eye_width, uint32_t *height, uint32_t *mode);

#ifdef __cplusplus
}
#endif
#endif
