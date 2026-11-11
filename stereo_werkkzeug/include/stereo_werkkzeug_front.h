/* Stereo Werkkzeug: what a front end with a window needs above the core's C interface (libswz_front).
 *
 * The logic a window shows lives here, once, for every front end: an operator's parameter panel as fields to
 * draw, and the partners' tools on the document the front end holds. A front end draws and asks; it does not
 * decide what a line means or what a partner may do.
 *
 * The operators and their panels are Farbrausch's (werkkzeug3, fr_public, BSD 2-clause).
 * Licence: BSD 2-clause, see LICENSE.txt.
 */
#ifndef STEREO_WERKKZEUG_FRONT_H
#define STEREO_WERKKZEUG_FRONT_H

#include "stereo_werkkzeug.h"

#ifdef __cplusplus
extern "C" {
#endif

/* ---- the panel ---------------------------------------------------------------------------------------------- */

enum {
  SWZ_FIELD_WHOLE = 0,   /* one parameter word, a whole number */
  SWZ_FIELD_DECIMAL = 1, /* one parameter word, a single-precision number */
  SWZ_FIELD_COLOUR = 2,  /* one parameter word, 0xaarrggbb */
  SWZ_FIELD_CHOICE = 3,  /* `bits` bits of the word, from bit `shift`: one of the field's choices */
  SWZ_FIELD_TOGGLE = 4,  /* one bit of the word at `shift`: on or off; named by its second choice when it has one */
  SWZ_FIELD_BITS = 5,    /* `bits` bits of the word, each on or off; one choice letter per row of eight */
  SWZ_FIELD_LINK = 6,    /* link number `word`: the name of another operator */
  SWZ_FIELD_STRING = 7,  /* string number `word` */
  SWZ_FIELD_NOTE = 8     /* a line the panel only names: a group's heading, a spline, a button */
};

typedef struct {
  uint32_t kind;         /* SWZ_FIELD_* */
  uint32_t line;         /* the line it belongs to */
  uint32_t word;         /* the parameter word, or the index among the links or the strings */
  uint32_t shift, bits;
  double min, max, step; /* werkkzeug3's own range and step; not-a-number where the panel gives none */
  uint32_t choices;      /* how many choices swz_panel_choice has for it */
} swz_field_t;

typedef struct {
  const char *label;     /* the panel's own label, without werkkzeug3's marks in front */
  uint32_t kind;         /* SWZ_PARAM_* */
  uint32_t first_field, field_count;
  uint32_t animated;     /* werkkzeug3 marks the value as one an animation can drive */
  uint32_t more;         /* further lines the panel has for the same words under the same label */
} swz_panel_line_t;

/* The class's number in the table (what the functions below take) from its werkkzeug3 id, or -1. */
int32_t swz_class_index(uint32_t class_id);
uint32_t swz_panel_lines(uint32_t class_index);
int swz_panel_line(uint32_t class_index, uint32_t k, swz_panel_line_t *out);
int swz_panel_field(uint32_t class_index, uint32_t f, swz_field_t *out);
/* Choice n of field f: its name (not zero-terminated) and the value the field's bits hold for it. */
int swz_panel_choice(uint32_t class_index, uint32_t f, uint32_t n, const char **text, uint32_t *len, uint32_t *value);

/* ---- the partners ------------------------------------------------------------------------------------------- */

enum { SWZ_ASKED_TOOK = 1, SWZ_ASKED_DROPPED = 2, SWZ_ASKED_NOBODY = 3, SWZ_ASKED_NO_ANSWER = 4 };

typedef struct {
  uint32_t mode;              /* the person's kept choice, SWZ_MODE_*; SWZ_MODE_NOT_CHOSEN refuses every change */
  const char *project_name;   /* the project's file name, as a partner is told it */
  const char *how_to_choose;  /* one sentence for a partner whose change is refused for want of a choice */
  swz_limits_t limits;        /* for the textures a partner draws */
  void *user;
  /* "Ask each time": ask the person about the suggestion that now waits, take or drop it (swz_take, swz_drop)
   * and return which, SWZ_ASKED_*. */
  uint32_t (*ask)(void *user);
  /* "Suggest only": a suggestion now waits. */
  void (*suggestion_waits)(void *user);
} swz_partner_host_t;

typedef struct {
  uint32_t refused;
  char *text;                 /* the answer as JSON text, or with `refused` the reason as a sentence; swz_free */
  size_t text_len;
  char *png_base64;           /* a picture the tool made, or NULL; swz_free */
  size_t png_base64_len;
} swz_partner_answer_t;

/* One call of a partner's tool on the document this front end holds: the same tools the partners' server
 * offers. Returns 0 with the answer in *out, 1 when no tool has that name, 2 when the arguments are not a JSON
 * object, 3 when memory ran out. One call at a time. */
int swz_partner_call(swz_doc *doc, const swz_partner_host_t *host, const char *partner, const char *tool,
                     const char *args_json, size_t args_len, swz_partner_answer_t *out);
/* 1 when that tool changes the project, 0 when it only reads, -1 when there is no such tool. */
int swz_partner_tool_changes(const char *tool);

#ifdef __cplusplus
}
#endif
#endif
