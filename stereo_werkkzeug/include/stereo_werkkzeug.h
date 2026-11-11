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
  uint32_t text_rule;   /* 0: a graph with a Text operator is refused by name. 1: Text hands its input on and
                           the picture says how many did. */
  uint32_t apart;       /* 0: draw in this process; the time is checked between operators. 1: draw in a process
                           of its own; the limit also ends a running operator, and a crash harms nobody. */
} swz_limits_t;

typedef struct {
  uint32_t width, height;
  uint8_t *rgba;        /* width * height * 4 bytes; free with swz_free */
  uint32_t ops, text_handed_on;
  double seconds;
  uint64_t peak_bytes;
} swz_picture_t;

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

#ifdef __cplusplus
}
#endif
#endif
