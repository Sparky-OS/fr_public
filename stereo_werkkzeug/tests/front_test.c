/* The front library, used the way a front end with a window uses it: the panel of an operator class as fields,
 * and a partner's tool call on a document this program holds. Every check compares with werkkzeug3's own
 * sources (the names, ranges and choices of winpara.cpp's lines, as werkops.cpp calls them) or with the core.
 *
 *   front_test KKRIEGER.k
 */
#include "stereo_werkkzeug_front.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

static int checks = 0, failed = 0;
#define CHECK(cond) do { checks++; if (!(cond)) { failed++; printf("FAILED line %d: %s\n", __LINE__, #cond); } } while (0)

static int class_named(const char *name, uint32_t makes)
{
  for (uint32_t i = 0; i < swz_class_count(); i++) {
    swz_class_info_t ci;
    if (swz_class_at(i, &ci) == 0 && strcmp(ci.name, name) == 0 && ci.output == makes) return (int) i;
  }
  return -1;
}

static int line_named(int c, const char *label, swz_panel_line_t *out)
{
  for (uint32_t k = 0; k < swz_panel_lines((uint32_t) c); k++) {
    if (swz_panel_line((uint32_t) c, k, out) == 0 && strcmp(out->label, label) == 0) return (int) k;
  }
  return -1;
}

static int asked = 0;
static swz_doc *asked_doc = NULL;
static uint32_t ask_take(void *user) { asked++; (void) user; return swz_take(asked_doc) == 0 ? SWZ_ASKED_TOOK : SWZ_ASKED_NO_ANSWER; }

int main(int argc, char **argv)
{
  if (argc < 2) { fprintf(stderr, "usage: front_test KKRIEGER.k\n"); return 2; }

  /* HSCB: Edit_Bitmap_HSCB has four lines, each one decimal word; Brightness is 0 to 64 in steps of 0.001
     (werkops.cpp: EditFloat("Brightness",3,1,1.00f,0,64,0.001f)) */
  int hscb = class_named("HSCB", 1);
  CHECK(hscb >= 0 && swz_class_index(0x2b) == hscb && swz_class_index(0xffff) == -1);
  CHECK(swz_panel_lines((uint32_t) hscb) == 4);
  swz_panel_line_t line;
  swz_field_t f;
  CHECK(line_named(hscb, "Brightness", &line) == 3 && line.field_count == 1 && swz_panel_field((uint32_t) hscb, line.first_field, &f) == 0);
  CHECK(f.kind == SWZ_FIELD_DECIMAL && f.word == 3 && f.min == 0 && f.max == 64 && fabs(f.step - 0.001) < 1e-9);
  CHECK(line_named(hscb, "Hue", &line) == 0 && line_named(hscb, "Saturation", &line) == 1 && line_named(hscb, "Contrast", &line) == 2);

  /* Flat: two sizes as choices of twelve (1 .. 2048, werkkzeug3 stores the exponent) and a colour */
  int flat = class_named("Flat", 1);
  CHECK(flat >= 0 && swz_panel_lines((uint32_t) flat) == 3);
  CHECK(swz_panel_line((uint32_t) flat, 0, &line) == 0 && swz_panel_field((uint32_t) flat, line.first_field, &f) == 0 && f.kind == SWZ_FIELD_CHOICE && f.word == 0);
  const char *text = NULL;
  uint32_t len = 0, value = 99;
  CHECK(f.choices >= 12 && swz_panel_choice((uint32_t) flat, line.first_field, 9, &text, &len, &value) == 0 && len == 3 && memcmp(text, "512", 3) == 0 && value == 9);
  CHECK(swz_panel_choice((uint32_t) flat, line.first_field, f.choices, &text, &len, &value) == 1);
  CHECK(line_named(flat, "Color", &line) == 2 && swz_panel_field((uint32_t) flat, line.first_field, &f) == 0 && f.kind == SWZ_FIELD_COLOUR && f.word == 2);

  /* every class of the table: each line has fields, each field its line, each choice a name within the word */
  uint32_t lines = 0, fields = 0, toggles = 0, choices = 0, links = 0;
  int sound = 1;
  for (uint32_t c = 0; c < swz_class_count(); c++) {
    for (uint32_t k = 0; k < swz_panel_lines(c); k++) {
      if (swz_panel_line(c, k, &line) != 0 || line.label == NULL || line.label[0] == '*') { sound = 0; continue; }
      lines++;
      for (uint32_t i = 0; i < line.field_count; i++) {
        if (swz_panel_field(c, line.first_field + i, &f) != 0 || f.line != k) { sound = 0; continue; }
        fields++;
        if (f.kind == SWZ_FIELD_TOGGLE) toggles++;
        if (f.kind == SWZ_FIELD_LINK) links++;
        if ((f.kind == SWZ_FIELD_CHOICE || f.kind == SWZ_FIELD_TOGGLE) && (f.bits == 0 || f.shift + f.bits > 32)) sound = 0;
        for (uint32_t n = 0; n < f.choices; n++) {
          if (swz_panel_choice(c, line.first_field + i, n, &text, &len, &value) != 0) sound = 0;
          else if (f.kind == SWZ_FIELD_CHOICE && value >= (1ull << f.bits)) sound = 0;
          choices++;
        }
      }
    }
  }
  CHECK(sound);
  CHECK(lines > 900 && fields > lines && toggles > 20 && links > 20 && choices > 500);
  printf("the panels of %u classes: %u lines, %u fields, %u choices\n", swz_class_count(), lines, fields, choices);

  /* a partner's tool on a document this program holds */
  FILE *file = fopen(argv[1], "rb");
  if (!file) { printf("cannot read %s\n", argv[1]); return 2; }
  fseek(file, 0, SEEK_END);
  long size = ftell(file);
  fseek(file, 0, SEEK_SET);
  uint8_t *bytes = malloc((size_t) size);
  if (fread(bytes, 1, (size_t) size, file) != (size_t) size) return 2;
  fclose(file);
  swz_doc *d = swz_open_k(bytes, (size_t) size);
  CHECK(d != NULL);
  asked_doc = d;
  swz_partner_host_t host = { SWZ_MODE_NOT_CHOSEN, "kkrieger.k", "HOW-TO-CHOOSE.", { 256, 30.0, 0, 0, 0, 0 }, NULL, ask_take, NULL };
  swz_partner_answer_t a;
  CHECK(swz_partner_call(d, &host, "front-test", "project_info", "", 0, &a) == 0 && a.refused == 0 && strstr(a.text, "\"operators\":29347") && strstr(a.text, "\"file\":\"kkrieger.k\""));
  swz_free(a.text);
  CHECK(swz_partner_call(d, &host, "front-test", "no_such_tool", "{}", 2, &a) == 1);
  CHECK(swz_partner_call(d, &host, "front-test", "project_info", "[1]", 3, &a) == 2);
  CHECK(swz_partner_tool_changes("set_parameters") == 1 && swz_partner_tool_changes("project_info") == 0 && swz_partner_tool_changes("nothing") == -1);
  /* find an HSCB operator of the file */
  uint32_t id = 0;
  swz_doc_info_t di;
  swz_doc_info(d, &di);
  for (uint32_t i = 0; i < di.ops && id == 0; i++) {
    swz_op_info_t o;
    if (swz_op_at(d, i, &o) == 0 && o.op_class == 0x2b && o.word_count == 4) id = o.id;
  }
  char args[200];
  int n = snprintf(args, sizeof args, "{\"id\":%u,\"values\":{\"Brightness\":0.25}}", id);
  /* no way chosen: refused, with the host's own sentence about choosing, and nothing changed */
  CHECK(swz_partner_call(d, &host, "front-test", "set_parameters", args, (size_t) n, &a) == 0 && a.refused == 1 && strstr(a.text, "ask each time") && strstr(a.text, "HOW-TO-CHOOSE."));
  swz_free(a.text);
  swz_journal_info_t ji;
  swz_journal_info(d, &ji);
  CHECK(ji.steps == 0);
  /* apply and show */
  host.mode = SWZ_MODE_APPLY_AND_SHOW;
  CHECK(swz_partner_call(d, &host, "front-test", "set_parameters", args, (size_t) n, &a) == 0 && a.refused == 0 && strstr(a.text, "\"outcome\":\"applied\"") && strstr(a.text, "\"author\":\"front-test\""));
  swz_free(a.text);
  swz_step_info_t si;
  CHECK(swz_step_at(d, 0, &si) == 0 && si.author_kind == SWZ_PARTNER && si.author_len == 10 && memcmp(si.author, "front-test", 10) == 0 && si.applied == 1);
  CHECK(swz_undo(d) == 0);
  /* ask each time: the host's function is called inside the call and takes the step */
  host.mode = SWZ_MODE_ASK_EACH_TIME;
  CHECK(swz_partner_call(d, &host, "front-test", "set_parameters", args, (size_t) n, &a) == 0 && a.refused == 0 && strstr(a.text, "\"outcome\":\"taken\"") && asked == 1);
  swz_free(a.text);
  /* outside the panel's range: refused with the range, as a person could not type it either */
  n = snprintf(args, sizeof args, "{\"id\":%u,\"values\":{\"Brightness\":65}}", id);
  CHECK(swz_partner_call(d, &host, "front-test", "set_parameters", args, (size_t) n, &a) == 0 && a.refused == 1 && strstr(a.text, "0 to 64"));
  swz_free(a.text);
  /* a picture comes back as base64 */
  CHECK(swz_partner_call(d, &host, "front-test", "draw_texture", "{\"texture\":\"f.wall.bricks.01\"}", 30, &a) == 0 && a.refused == 0 && a.png_base64 != NULL && a.png_base64_len > 1000 && memcmp(a.png_base64, "iVBOR", 5) == 0);
  swz_free(a.text);
  swz_free(a.png_base64);
  /* the same picture in two halves: the graph out, drawn here as a front end's drawing process draws it, the
     picture handed back; the answer is the whole tool's, to the last byte of the PNG */
  {
    const char *dargs = "{\"texture\":\"f.wall.bricks.01\"}";
    swz_partner_answer_t whole, halves;
    CHECK(swz_partner_call(d, &host, "front-test", "draw_texture", dargs, strlen(dargs), &whole) == 0 && whole.refused == 0);
    swz_partner_draw_t begun;
    CHECK(swz_partner_draw_begin(d, &host, "front-test", dargs, strlen(dargs), &begun) == 0 && begun.refused == 0 && begun.graph != NULL && begun.graph_len > 8 && memcmp(begun.graph, "STG2", 4) == 0 && begun.id != 0);
    swz_picture_t pic = { 0 };
    const swz_limits_t lim = { 256, 30.0, 0, 0, 0, 0 };
    CHECK(swz_draw_graph(begun.graph, begun.graph_len, &lim, &pic) == 0);
    CHECK(swz_partner_draw_end(d, &host, "front-test", dargs, strlen(dargs), begun.id, &pic, &halves) == 0 && halves.refused == 0);
    CHECK(halves.png_base64 != NULL && halves.png_base64_len == whole.png_base64_len && memcmp(halves.png_base64, whole.png_base64, whole.png_base64_len) == 0);
    /* the texts agree up to the time the drawing took */
    const char *w = strstr(whole.text, "\"sha256\":\""), *h = strstr(halves.text, "\"sha256\":\"");
    CHECK(w != NULL && h != NULL && memcmp(w, h, 76) == 0 && (size_t)(w - whole.text) == (size_t)(h - halves.text) && memcmp(whole.text, halves.text, (size_t)(w - whole.text)) == 0);
    /* a first half that is refused says why and gives no graph */
    swz_partner_draw_t none;
    CHECK(swz_partner_draw_begin(d, &host, "front-test", "{\"texture\":\"no such texture\"}", 29, &none) == 0 && none.refused == 1 && none.graph == NULL && strstr(none.text, "no named texture"));
    swz_free(none.text);
    /* a second half for another operator than the first half found is refused, and says the project changed */
    swz_partner_answer_t other;
    CHECK(swz_partner_draw_end(d, &host, "front-test", dargs, strlen(dargs), begun.id + 1, &pic, &other) == 0 && other.refused == 1 && strstr(other.text, "changed while the picture was being drawn"));
    swz_free(other.text);
    swz_free(pic.rgba); swz_free(begun.graph);
    swz_free(whole.text); swz_free(whole.png_base64); swz_free(halves.text); swz_free(halves.png_base64);
  }
  /* werkkzeug3's own menus: Flat is a texture operator, Load is in the first menu, a mesh operator in its own */
  {
    int groups[SWZ_GROUP_COUNT] = { 0 }, total = 0;
    for (uint32_t i = 0; i < swz_class_count(); i++) {
      int g = swz_class_group(i);
      CHECK(g >= 0 && g < SWZ_GROUP_COUNT);
      if (g >= 0 && g < SWZ_GROUP_COUNT) { groups[g]++; total++; }
    }
    CHECK(total == 265 && swz_class_group(265) == -1);   /* werkkzeug3's 218 classes, the 17 modern operators and the 30 of pull request #108 */
    CHECK(swz_class_group((uint32_t) class_named("Flat", 1)) == SWZ_GROUP_TEXTURE);
    for (int g = 0; g < SWZ_GROUP_COUNT; g++) CHECK(groups[g] > 0);
    printf("classes by werkkzeug3's menus: misc %d, texture %d, mesh %d, scene %d, ipp %d, minmesh %d\n", groups[0], groups[1], groups[2], groups[3], groups[4], groups[5]);
  }
  /* stereo, through the same tools on the document the front end holds: asked each time, the person takes it */
  {
    swz_partner_answer_t sa;
    swz_stereo_t st;
    host.mode = SWZ_MODE_ASK_EACH_TIME;
    asked = 0;
    const char *sargs = "{\"kind\":\"relief\",\"picture\":\"f.wall.bricks.01\"}";
    /* a picture is an operator's id: a name is refused with a sentence, nothing guessed */
    CHECK(swz_partner_call(d, &host, "front-test", "set_stereo", sargs, strlen(sargs), &sa) == 0 && sa.refused == 1 && strstr(sa.text, "whole number") && asked == 0);
    swz_free(sa.text);
    uint32_t *ids = NULL, count = 0;
    CHECK(swz_textures(d, &ids, &count) == 0 && count > 0);
    char buf[200];
    int bn = snprintf(buf, sizeof buf, "{\"kind\":\"relief\",\"picture\":%u,\"relief_is_brightness\":true,\"why\":\"its own brightness\"}", ids[0]);
    CHECK(swz_partner_call(d, &host, "front-test", "set_stereo", buf, (size_t) bn, &sa) == 0 && sa.refused == 0 && strstr(sa.text, "\"outcome\":\"taken\"") && asked == 1);
    swz_free(sa.text);
    swz_stereo(d, &st);
    CHECK(st.kind == SWZ_STEREO_RELIEF && st.first == ids[0] && st.luma == 1 && st.behind == 10.0f);
    CHECK(swz_partner_call(d, &host, "front-test", "read_stereo", "{}", 2, &sa) == 0 && sa.refused == 0 && strstr(sa.text, "\"kind\":\"relief\"") && swz_partner_tool_changes("read_stereo") == 0
          && swz_partner_tool_changes("draw_stereo") == 0 && swz_partner_tool_changes("set_stereo") == 1);
    swz_free(sa.text);
    CHECK(swz_partner_call(d, &host, "front-test", "draw_stereo", "{}", 2, &sa) == 0 && sa.refused == 0 && sa.png_base64 != NULL && memcmp(sa.png_base64, "iVBOR", 5) == 0 && strstr(sa.text, "left eye first"));
    swz_free(sa.text); swz_free(sa.png_base64);
    CHECK(swz_undo(d) == 0);
    swz_stereo(d, &st);
    CHECK(st.kind == SWZ_STEREO_NONE);
    swz_free(ids);
  }
  swz_close(d);
  free(bytes);

  printf("%d checks, %d failed\n", checks, failed);
  return failed ? 1 : 0;
}
