/* The C interface, used the way a front end uses it. Every check compares with a value worked out
 * beforehand; a failed check prints its line and the core's message, and the program ends with 1.
 *
 *   capi_test KKRIEGER.k [OUT.k]      OUT.k: the small project the test builds, kept for a look
 */
#define _POSIX_C_SOURCE 200809L
#include "stereo_werkkzeug.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

static int checks = 0, failed = 0;
#define CHECK(cond) do { checks++; if (!(cond)) { failed++; printf("FAILED line %d: %s   [message: %s]\n", __LINE__, #cond, swz_message()); } } while (0)
#define SAYS(word) (strstr(swz_message(), word) != NULL)

static uint8_t *slurp(const char *path, size_t *len)
{
  FILE *f = fopen(path, "rb");
  if (!f) return NULL;
  fseek(f, 0, SEEK_END);
  long n = ftell(f);
  fseek(f, 0, SEEK_SET);
  uint8_t *b = malloc((size_t) n + 1);
  if (fread(b, 1, (size_t) n, f) != (size_t) n) { fclose(f); free(b); return NULL; }
  fclose(f);
  *len = (size_t) n;
  return b;
}

static double now(void)
{
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return (double) ts.tv_sec + (double) ts.tv_nsec / 1e9;
}

static int same_file(swz_doc *d, const uint8_t *want, size_t want_len)
{
  uint8_t *b = NULL;
  size_t n = 0;
  if (swz_write_k(d, &b, &n) != 0) return 0;
  int same = n == want_len && memcmp(b, want, n) == 0;
  swz_free(b);
  return same;
}

int main(int argc, char **argv)
{
  if (argc < 2) { fprintf(stderr, "usage: capi_test KKRIEGER.k [OUT.k]\n"); return 2; }
  size_t klen = 0;
  uint8_t *k = slurp(argv[1], &klen);
  if (!k) { fprintf(stderr, "cannot read %s\n", argv[1]); return 2; }
  const swz_limits_t lim = { 256, 30.0, 0, 0, 0, 0 };

  /* ---- read and write ---- */
  swz_doc *d = swz_open_k(k, klen);
  CHECK(d != NULL);
  if (!d) return 1;
  CHECK(same_file(d, k, klen));
  swz_doc_info_t di;
  swz_doc_info(d, &di);
  CHECK(di.version == 13 && di.outer_nova == 1 && di.pages == 217 && di.ops == 29347 && di.events == 53);
  uint32_t remarks = 99;
  char *rt = NULL;
  size_t rl = 0;
  CHECK(swz_remarks(d, &rt, &rl, &remarks) == 0 && remarks == 0);
  swz_free(rt);

  /* through the text form and back */
  {
    char *t = NULL;
    size_t tl = 0;
    CHECK(swz_write_text(d, 1, &t, &tl) == 0 && tl > klen / 2);
    swz_doc *d2 = swz_open_text(t, tl);
    CHECK(d2 != NULL);
    if (d2) { CHECK(same_file(d2, k, klen)); swz_close(d2); }
    /* text cut short is refused, never half read */
    CHECK(swz_open_text(t, tl / 2) == NULL && SAYS("line"));
    swz_free(t);
  }

  /* ---- refusals on files ---- */
  CHECK(swz_open_k((const uint8_t *) "this is not a project file at all", 33) == NULL && SAYS("not a werkkzeug3 project"));
  CHECK(swz_open_k(k, 0) == NULL && strlen(swz_message()) > 10);
  {
    /* cut at 300 places: every one is refused with a sentence, none crashes */
    int refused = 0, with_sentence = 0;
    for (int i = 0; i < 300; i++) {
      size_t cut = (size_t) ((double) klen * i / 300.0);
      swz_doc *x = swz_open_k(k, cut);
      if (!x) { refused++; if (strlen(swz_message()) > 10) with_sentence++; } else swz_close(x);
    }
    CHECK(refused == 300 && with_sentence == 300);
    /* a version from the future */
    uint8_t *v = malloc(klen);
    memcpy(v, k, klen);
    v[16] = 15;
    CHECK(swz_open_k(v, klen) == NULL && SAYS("version 15"));
    /* random damage: read or refused, never a crash; what is read writes back as the same bytes */
    unsigned seed = 12345u;
    int read_ok = 0, wrote_same = 0, refused2 = 0;
    for (int i = 0; i < 200; i++) {
      memcpy(v, k, klen);
      for (int j = 0; j < 3; j++) {
        seed = seed * 1103515245u + 12345u;
        size_t at = 24 + (size_t) (seed >> 4) % (klen - 24);
        seed = seed * 1103515245u + 12345u;
        v[at] = (uint8_t) (seed >> 16);
      }
      swz_doc *x = swz_open_k(v, klen);
      if (x) { read_ok++; if (same_file(x, v, klen)) wrote_same++; swz_close(x); } else refused2++;
    }
    CHECK(read_ok + refused2 == 200 && wrote_same == read_ok);
    printf("damaged copies: %d read (all written back identical), %d refused with a sentence\n", read_ok, refused2);
    free(v);
  }

  /* ---- the operator table ---- */
  CHECK(swz_class_count() == 267);   /* werkkzeug3's 218 classes, then the 19 modern operators and the 30 of pull request #108 */
  {
    swz_class_info_t ci;
    int perlin = -1, text = -1;
    for (uint32_t i = 0; i < swz_class_count(); i++) {
      CHECK(swz_class_at(i, &ci) == 0);
      if (strcmp(ci.name, "Perlin") == 0) perlin = (int) i;
      if (strcmp(ci.name, "Text") == 0) text = (int) i;
    }
    CHECK(perlin >= 0 && text >= 0);
    CHECK(swz_class_at((uint32_t) perlin, &ci) == 0 && ci.id == 0x22 && ci.conv == 0x0600000b && ci.param_count == 11 && ci.draws == 1 && strcmp(ci.packing, "bbbbebbggcc") == 0);
    swz_param_info_t pi;
    CHECK(swz_class_param((uint32_t) perlin, 2, &pi) == 0 && strcmp(pi.label, "Frequency") == 0 && pi.kind == SWZ_PARAM_INT && pi.offset == 2 && pi.def == 1.0 && pi.min == 0.0 && pi.max == 16.0);
    CHECK(swz_class_param((uint32_t) perlin, 11, &pi) == 1);
    /* Text is drawn; a Text added here has twelve words and three strings (version 2: any font, any character),
       werkkzeug3's own lines first in its panel, then the version, the glyph form, the palette and the axes */
    CHECK(swz_class_at((uint32_t) text, &ci) == 0 && ci.id == 0x31 && ci.draws == 1 && ci.conv == 0x4603010c && ci.param_count == 17 && strcmp(ci.packing, "eeggcbbggbbb") == 0);
    CHECK(swz_class_param((uint32_t) text, 13, &pi) == 0 && strcmp(pi.label, "Version") == 0 && pi.offset == 9 && pi.def == 2.0);
    CHECK(swz_class_param((uint32_t) text, 16, &pi) == 0 && strcmp(pi.label, "Variable axes") == 0 && pi.kind == SWZ_PARAM_STRING && pi.offset == 2);
    CHECK(swz_class_at(9999, &ci) == 1 && SAYS("no class"));
  }

  /* ---- the journal ---- */
  uint32_t *ids = NULL, ntex = 0;
  CHECK(swz_textures(d, &ids, &ntex) == 0 && ntex == 854);
  swz_op_info_t oi;
  uint32_t perlin_id = 0xffffffffu;
  for (uint32_t i = 0; i < di.ops; i++) {
    if (swz_op_at(d, i, &oi) != 0) break;
    if (oi.op_class == 0x22 && oi.word_count == 11) { perlin_id = oi.id; break; }
  }
  CHECK(perlin_id != 0xffffffffu);
  const uint32_t two = 2, three = 3;
  uint32_t res = 99;
  /* a change outside a step is refused */
  CHECK(swz_set_words(d, perlin_id, 3, &two, 1) == 1 && SAYS("step"));
  CHECK(swz_begin(d, SWZ_PERSON, "", "nameless") == 1 && SAYS("name"));
  CHECK(swz_begin(d, 7, "x", "y") == 1);
  /* a partner before the person chose a mode */
  CHECK(swz_partner_mode(d) == SWZ_MODE_NOT_CHOSEN);
  CHECK(swz_begin(d, SWZ_PARTNER, "Claude", "more octaves") == 1 && SAYS("apply and show") && SAYS("suggest only") && SAYS("ask each time"));
  CHECK(swz_set_partner_mode(d, 0) == 1 && swz_set_partner_mode(d, 4) == 1);
  /* suggest only: the partner's step is held, the document is as it was */
  CHECK(swz_set_partner_mode(d, SWZ_MODE_SUGGEST_ONLY) == 0 && swz_partner_mode(d) == SWZ_MODE_SUGGEST_ONLY);
  CHECK(swz_begin(d, SWZ_PARTNER, "Claude", "more octaves") == 0);
  CHECK(swz_set_words(d, perlin_id, 3, &three, 1) == 0);
  CHECK(swz_set_words(d, perlin_id, 9, &three, 5) == 1 && SAYS("do not exist"));
  CHECK(swz_write_k(d, (uint8_t **) &rt, &rl) == 1 && SAYS("open"));
  CHECK(swz_commit(d, &res) == 0 && res == SWZ_COMMIT_HELD);
  CHECK(same_file(d, k, klen));
  swz_journal_info_t ji;
  swz_journal_info(d, &ji);
  CHECK(ji.steps == 1 && ji.applied == 0 && ji.held == 1 && ji.open == 0);
  CHECK(swz_begin(d, SWZ_PERSON, "Daniel", "something else") == 1 && SAYS("suggestion"));
  CHECK(swz_undo(d) == 1 && swz_redo(d) == 1);
  /* the person takes it: applied, under the partner's name; undone like any other step */
  CHECK(swz_take(d) == 0);
  CHECK(!same_file(d, k, klen));
  swz_step_info_t si;
  CHECK(swz_step_at(d, 0, &si) == 0 && si.author_kind == SWZ_PARTNER && si.author_len == 6 && memcmp(si.author, "Claude", 6) == 0 && si.applied == 1 && si.changes == 1);
  CHECK(swz_undo(d) == 0 && same_file(d, k, klen));
  CHECK(swz_redo(d) == 0 && !same_file(d, k, klen));
  CHECK(swz_undo(d) == 0);
  /* the person drops the next one */
  CHECK(swz_begin(d, SWZ_PARTNER, "Claude", "again") == 0 && swz_set_words(d, perlin_id, 3, &two, 1) == 0 && swz_set_name(d, perlin_id, "noise", 5) == 0);
  CHECK(swz_commit(d, &res) == 0 && res == SWZ_COMMIT_HELD);
  CHECK(swz_drop(d) == 0 && swz_take(d) == 1 && same_file(d, k, klen));
  swz_journal_info(d, &ji);
  CHECK(ji.steps == 0 && ji.held == 0);
  /* apply and show: applied at once; a person's step after it; both undone gives the file back */
  CHECK(swz_set_partner_mode(d, SWZ_MODE_APPLY_AND_SHOW) == 0);
  CHECK(swz_begin(d, SWZ_PARTNER, "Claude", "three octaves") == 0 && swz_set_words(d, perlin_id, 3, &three, 1) == 0 && swz_commit(d, &res) == 0 && res == SWZ_COMMIT_APPLIED);
  CHECK(swz_begin(d, SWZ_PERSON, "Daniel", "a name that is far too long for werkkzeug3 to keep") == 0);
  CHECK(swz_set_name(d, perlin_id, "a name that is far too long for werkkzeug3", 42) == 1 && SAYS("at most 31"));
  CHECK(swz_set_name(d, perlin_id, "noise", 5) == 0 && swz_commit(d, &res) == 0 && res == SWZ_COMMIT_APPLIED);
  /* a step that changes nothing leaves no trace */
  CHECK(swz_begin(d, SWZ_PERSON, "Daniel", "nothing") == 0 && swz_set_name(d, perlin_id, "noise", 5) == 0 && swz_commit(d, &res) == 0 && res == SWZ_COMMIT_NOTHING);
  /* a cancelled step is taken back */
  CHECK(swz_begin(d, SWZ_PERSON, "Daniel", "regret") == 0 && swz_remove_op(d, perlin_id) == 0 && swz_op_index(d, perlin_id) == -1 && swz_cancel(d) == 0 && swz_op_index(d, perlin_id) >= 0);
  swz_journal_info(d, &ji);
  CHECK(ji.steps == 2 && ji.applied == 2);
  CHECK(swz_undo(d) == 0 && swz_undo(d) == 0 && swz_undo(d) == 1 && SAYS("nothing to undo"));
  CHECK(same_file(d, k, klen));

  /* ---- drawing ---- */
  {
    swz_picture_t a = { 0 }, b = { 0 };
    uint32_t first = ids[0], with_text = 0xffffffffu;
    CHECK(swz_draw(d, first, &lim, &a) == 0 && a.rgba != NULL && a.width > 0 && a.height > 0 && a.text_handed_on == 0);
    /* in a process of its own: the same pixels */
    swz_limits_t apart = lim;
    apart.apart = 1;
    CHECK(swz_draw(d, first, &apart, &b) == 0 && b.width == a.width && b.height == a.height && memcmp(a.rgba, b.rgba, (size_t) a.width * a.height * 4) == 0);
    swz_free(b.rgba);
    /* the portable forms: text and packed agree, and draw the same pixels */
    char *t = NULL;
    uint8_t *p = NULL, *p2 = NULL, *t2 = NULL;
    size_t tl = 0, pl = 0, p2l = 0, t2l = 0;
    CHECK(swz_graph_text(d, first, &t, &tl) == 0 && swz_graph_pack(d, first, &p, &pl) == 0 && pl >= 4 && memcmp(p, "STG2", 4) == 0);
    CHECK(swz_graph_convert((const uint8_t *) t, tl, 0, &p2, &p2l) == 0 && p2l == pl && memcmp(p, p2, pl) == 0);
    CHECK(swz_graph_convert(p, pl, 1, &t2, &t2l) == 0 && t2l == tl && memcmp(t, t2, tl) == 0);
    CHECK(swz_draw_graph(p, pl, &lim, &b) == 0 && b.width == a.width && memcmp(a.rgba, b.rgba, (size_t) a.width * a.height * 4) == 0);
    swz_free(b.rgba);
    CHECK(swz_draw_graph((const uint8_t *) "STG1....", 8, &lim, &b) == 1 && SAYS("another version"));
    CHECK(swz_draw_graph((const uint8_t *) "a Blur - 1 0.1 0.1 1\n", 21, &lim, &b) == 1 && SAYS("takes 1 input"));
    CHECK(swz_draw_graph((const uint8_t *) "a Frobnicate - 1\n", 17, &lim, &b) == 1 && SAYS("no operator Frobnicate"));
    swz_free(t); swz_free(p); swz_free(p2); swz_free(t2);
    swz_free(a.rgba);
    /* limits */
    swz_limits_t tight = lim;
    tight.memory_mb = 1;
    int64_t biggest = -1;
    uint32_t big_id = 0;
    for (uint32_t i = 0; i < ntex; i++) {
      int64_t n = swz_graph_size(d, ids[i]);
      if (n > biggest) { biggest = n; big_id = ids[i]; }
    }
    CHECK(biggest == 173);
    CHECK(swz_draw(d, big_id, &tight, &a) == 1 && SAYS("limit is 1 MB"));
    tight = lim;
    tight.seconds = 0.000001;
    CHECK(swz_draw(d, big_id, &tight, &a) == 1 && SAYS("stopped after") && SAYS("limit is"));
    tight.seconds = 0.0;
    CHECK(swz_draw(d, big_id, &tight, &a) == 1 && SAYS("time limit"));
    /* Text is drawn with a font of this machine, through the font index. Without an index it is refused, and
       that is said; handed on only when asked, and then said */
    char index_path[1024] = "";
    { uint32_t il = 0; const char *ip = swz_fonts_index(&il); snprintf(index_path, sizeof index_path, "%.*s", (int) il, ip); }
    swz_fonts_use_index("", 0);
    int text_refused = 0;
    for (uint32_t i = 0; i < ntex && with_text == 0xffffffffu; i++) {
      if (swz_draw(d, ids[i], &lim, &a) == 0) swz_free(a.rgba);
      else if (SAYS("no font index was named")) { with_text = ids[i]; text_refused = 1; }
    }
    CHECK(text_refused == 1);
    swz_limits_t hand = lim;
    /* the same refusal as a number with its values, for a front end that says it in another language: the
       frame ("operator N of M (Text): ...") and inside it the operator's own sentence, both in the catalogue */
    {
      char *cat = NULL;
      size_t cat_len = 0;
      CHECK(swz_catalogue(&cat, &cat_len) == 0 && cat_len > 1000);
      CHECK(swz_draw(d, with_text, &lim, &a) == 1 && SAYS("no font index was named"));
      char line[160];
      const uint32_t frame = swz_message_number(), inside = swz_message_inner_number();
      CHECK(frame != 0 && swz_message_values() == 4 && strcmp(swz_message_value(2), "Text") == 0);
      CHECK(strcmp(swz_message_template(), "operator {d} of {d} ({s}): {s}") == 0);
      snprintf(line, sizeof line, "\n%u\toperator %%1 of %%2 (%%3): %%4\n", frame);
      CHECK(cat && strstr(cat, line) != NULL);
      CHECK(inside != 0 && inside != frame && swz_message_inner_values() == 0);
      snprintf(line, sizeof line, "\n%u\ta Text is drawn with a font of this machine, and no font index was named", inside);
      CHECK(cat && strstr(cat, line) != NULL);
      /* drawn apart, the refusal comes back whole from the other process */
      swz_limits_t apart_text = lim;
      apart_text.apart = 1;
      CHECK(swz_draw(d, with_text, &apart_text, &a) == 1 && SAYS("no font index was named") && swz_message_number() == frame && swz_message_inner_number() == inside);
      /* a sentence with values, and the reasons of swz_why_text */
      swz_page_info_t pi;
      CHECK(swz_page_info(d, 100000, &pi) == 1 && SAYS("there is no page 100000") && swz_message_values() == 1 && strcmp(swz_message_value(0), "100000") == 0 && swz_message_inner_number() == 0);
      snprintf(line, sizeof line, "\n%u\tthere is no page %%1\n", swz_message_number());
      CHECK(cat && strstr(cat, line) != NULL);
      snprintf(line, sizeof line, "%u\t%s\n", swz_why_number(1), swz_why_text(1));
      CHECK(swz_why_number(1) != 0 && cat && strstr(cat, line) != NULL);
      /* every line of the catalogue is a number, a tab and a sentence, the numbers rising */
      unsigned long last = 0;
      int lines = 0, in_order = 1;
      for (char *p = cat; p && *p; ) {
        char *end = NULL;
        unsigned long n = strtoul(p, &end, 10);
        if (end == p || *end != '\t' || n <= last) in_order = 0;
        last = n;
        lines++;
        p = strchr(p, '\n');
        if (p) p++;
      }
      CHECK(in_order && lines > 300);
      printf("the catalogue holds %d sentences\n", lines);
      swz_free(cat);
    }
    hand.text_rule = 1;
    CHECK(swz_draw(d, with_text, &hand, &a) == 0 && a.text_handed_on >= 1);
    swz_free(a.rgba);
    /* with this machine's font index the same texture is drawn, in this process and in one of its own to the
       same bytes, and the drawing says which font drew the text (werkkzeug3's own names a font as Windows did) */
    if (index_path[0]) {
      swz_picture_t tb = { 0 };
      uint32_t nl = 0;
      swz_fonts_use_index(index_path, (uint32_t) strlen(index_path));
      CHECK(swz_font_count() > 0);
      CHECK(swz_draw(d, with_text, &lim, &a) == 0 && a.text_handed_on == 0);
      const char *notes = swz_draw_notes(&nl);
      CHECK(nl > 10 && notes != NULL);
      printf("a texture of kkrieger.k with a Text, drawn: %.*s", (int) nl, notes);
      swz_limits_t apart_text = lim;
      apart_text.apart = 1;
      CHECK(swz_draw(d, with_text, &apart_text, &tb) == 0 && tb.width == a.width && memcmp(a.rgba, tb.rgba, (size_t) a.width * a.height * 4) == 0);
      uint32_t nl2 = 0;
      const char *notes2 = swz_draw_notes(&nl2);
      CHECK(nl2 == nl && notes2 != NULL && nl2 > 10);   /* the notes come back from the other process */
      {
        /* each note once more without a language: as many records as sentences, each a number of the
           catalogue with its values, none a plain line (the template "{s}", FNV-1a 0x... of three bytes) */
        uint32_t rl = 0;
        const char *recs = swz_draw_note_records(&rl);
        char *cat2 = NULL;
        size_t cat2_len = 0;
        unsigned lines = 0, records = 0, known = 0, plain = 0;
        uint32_t plain_number = 2166136261u;
        for (const char *t = "{s}"; *t; t++) plain_number = (plain_number ^ (unsigned char) *t) * 16777619u;
        for (uint32_t i = 0; i < nl2; i++) lines += notes2[i] == '\n';
        CHECK(swz_catalogue(&cat2, &cat2_len) == 0 && cat2 != NULL);
        for (uint32_t i = 0; i < rl;) {
          char needle[32];
          unsigned long number = strtoul(recs + i, NULL, 10);
          int n = snprintf(needle, sizeof needle, "\n%lu\t", number);
          records++;
          if (cat2 && (strstr(cat2, needle) != NULL || strncmp(cat2, needle + 1, (size_t) n - 1) == 0)) known++;
          if (number == plain_number) plain++;
          while (i < rl && recs[i] != '\n') i++;
          i++;
        }
        CHECK(records == lines && records > 0 && known == records && plain == 0);
        printf("its notes as records: %u, all %u in the catalogue, %u plain lines\n", records, known, plain);
        CHECK(swz_draw_note_template()[0] != 0);
        swz_free(cat2);
      }
      swz_free(tb.rgba);
      /* and through the packed graph, which carries the Text's strings */
      uint8_t *pk = NULL; size_t pkl = 0;
      CHECK(swz_graph_pack(d, with_text, &pk, &pkl) == 0 && (pk[7] & 4) != 0);
      CHECK(swz_draw_graph(pk, pkl, &lim, &tb) == 0 && tb.width == a.width && memcmp(a.rgba, tb.rgba, (size_t) a.width * a.height * 4) == 0);
      swz_free(tb.rgba); swz_free(pk);
      swz_free(a.rgba);
    } else printf("no font index was named (SWZ_FONTINDEX): the Text checks that need this machine's fonts were left out\n");
    hand.text_rule = 2;
    CHECK(swz_draw(d, with_text, &hand, &a) == 1 && SAYS("text rule"));
  }
  swz_free(ids);
  swz_close(d);

  /* ---- a project built from nothing: two operators, a known colour ---- */
  {
    swz_doc *n = swz_new();
    CHECK(n != NULL);
    uint32_t flat = 0, color = 0, res2 = 0;
    CHECK(swz_begin(n, SWZ_PERSON, "the test", "a flat colour, then a colour added") == 0);
    CHECK(swz_add_op(n, 0x21, 0, 2, 0, 3, "", 0, &flat) == 0);
    CHECK(swz_add_op(n, 0x23, 0, 2, 1, 3, "plain", 5, &color) == 0);
    CHECK(swz_add_op(n, 0x9999, 0, 0, 5, 3, "", 0, &res2) == 1 && SAYS("not a class"));
    CHECK(swz_add_op(n, 0x21, 7, 0, 5, 3, "", 0, &res2) == 1 && SAYS("no page 7"));
    const uint32_t fw[3] = { 4, 4, 0xff336699u };   /* 16 by 16, colour #336699 */
    const uint32_t cw[2] = { 1, 0xff101010u };       /* add #101010 */
    CHECK(swz_set_words(n, flat, 0, fw, 3) == 0 && swz_set_words(n, color, 0, cw, 2) == 0);
    CHECK(swz_commit(n, &res2) == 0 && res2 == SWZ_COMMIT_APPLIED);
    uint32_t *tids = NULL, tn = 0;
    CHECK(swz_textures(n, &tids, &tn) == 0 && tn == 1 && tids[0] == color);
    CHECK(swz_graph_size(n, color) == 2);
    swz_picture_t pic = { 0 };
    CHECK(swz_draw(n, color, &lim, &pic) == 0 && pic.width == 16 && pic.height == 16 && pic.ops == 2);
    if (pic.rgba) {
      int all = 1;
      for (int i = 0; i < 256; i++) if (pic.rgba[4 * i] != 0x43 || pic.rgba[4 * i + 1] != 0x76 || pic.rgba[4 * i + 2] != 0xa9) all = 0;
      CHECK(all);   /* #336699 + #101010 = #4376a9, worked out by hand */
      swz_free(pic.rgba);
    }
    swz_free(tids);
    /* the editor's rules: a second operator of the same name marks both, and neither is drawn */
    uint32_t twin = 0;
    CHECK(swz_begin(n, SWZ_PERSON, "the test", "the same name twice") == 0 && swz_add_op(n, 0x21, 0, 9, 0, 3, "plain", 5, &twin) == 0 && swz_commit(n, &res2) == 0);
    CHECK(swz_draw(n, color, &lim, &pic) == 1 && SAYS("same name"));
    CHECK(swz_undo(n) == 0 && swz_draw(n, color, &lim, &pic) == 0);
    swz_free(pic.rgba);
    /* written, read again, drawn again */
    uint8_t *b = NULL;
    size_t bl = 0;
    CHECK(swz_write_k(n, &b, &bl) == 0);
    swz_doc *m = swz_open_k(b, bl);
    CHECK(m != NULL);
    if (m) {
      CHECK(same_file(m, b, bl));
      CHECK(swz_textures(m, &tids, &tn) == 0 && tn == 1);
      CHECK(swz_draw(m, tids[0], &lim, &pic) == 0 && pic.rgba[0] == 0x43 && pic.rgba[1] == 0x76 && pic.rgba[2] == 0xa9);
      swz_free(pic.rgba);
      swz_free(tids);
      swz_close(m);
    }
    if (argc > 2 && b) { FILE *f = fopen(argv[2], "wb"); if (f) { fwrite(b, 1, bl, f); fclose(f); } }
    swz_free(b);

    /* ---- fonts: a glyph as a seed, what the document keeps about its font, and a font that is not there ---- */
    {
      uint32_t il = 0;
      const char *ip = swz_fonts_index(&il);
      int64_t fi = il ? swz_font_find("DejaVu Sans/Book", 16) : -1;
      if (fi >= 0) {
        char index_path[1024];
        snprintf(index_path, sizeof index_path, "%.*s", (int) il, ip);
        swz_font_t fnt;
        CHECK(swz_font((uint32_t) fi, &fnt) == 0 && fnt.chars > 3000 && fnt.is_drawing == 0 && fnt.key.len == 16 && memcmp(fnt.family.text, "DejaVu Sans", 11) == 0);
        CHECK(fnt.licence_class.len > 0);
        CHECK(swz_font(4000000000u, &fnt) == 1 && SAYS("there is no font"));
        uint32_t cps[64];
        CHECK(swz_font_chars((uint32_t) fi, 0, cps, 64) > 3000 && cps[0] == 0x20);
        CHECK(swz_char_is_drawing(0x2744) == 1 && swz_char_is_drawing('a') == 0);
        char gname[64];
        CHECK(swz_glyph_name((uint32_t) fi, 0x2744, gname, sizeof gname) > 0);
        uint8_t *glyph = malloc(64 * 64 * 4);
        CHECK(swz_glyph_picture((uint32_t) fi, 0x2744, 64, 1, glyph) == 0);
        int ink = 0, black = 0;
        for (int i = 0; i < 64 * 64; i++) { if (glyph[4 * i] > 200) ink++; if (glyph[4 * i] < 20) black++; }
        CHECK(ink > 200 && black > 1000 && glyph[0] < 20);   /* a white snowflake centred on black */
        CHECK(swz_glyph_picture((uint32_t) fi, 0x10fffe, 64, 1, glyph) == 1 && SAYS("has no glyph"));
        free(glyph);
        /* the seed placed as a named procedure, drawn, written, read again */
        char *script = NULL;
        size_t sl = 0;
        uint32_t cost = 0, page = 0, root = 0, res3 = 0;
        CHECK(swz_seed_script((uint32_t) fi, 0x2744, 0.75f, 1, 512, &script, &sl, &cost) == 0 && cost == 12 * 4 + 3 + 16);
        CHECK(swz_seed_script((uint32_t) fi, 0x2744, 0.75f, 1, 500, &script, &sl, &cost) == 1 && SAYS("power of two"));
        swz_doc *sd = swz_new();
        CHECK(swz_begin(sd, SWZ_PERSON, "the test", "a glyph as a seed") == 0 && swz_add_page(sd, "seed", 4, &page) == 0);
        CHECK(swz_place_procedure(sd, page, "seed", 4, script, sl, 0, &root) == 0 && swz_commit(sd, &res3) == 0);
        swz_free(script);
        swz_picture_t sp = { 0 };
        CHECK(swz_draw(sd, root, &lim, &sp) == 0 && sp.width == 512 && sp.height == 512);
        int centre_ink = sp.rgba ? sp.rgba[4 * (256 * 512 + 256)] : 0;
        CHECK(centre_ink > 200 && sp.rgba[0] == 0);
        swz_doc_font_t df;
        CHECK(swz_doc_font_count(sd) == 1 && swz_doc_font(sd, 0, &df) == 0 && df.state == 0 && df.recorded == 0 && df.uses == 1 && df.key.len == 16);
        uint8_t *sb = NULL; size_t sbl = 0;
        CHECK(swz_write_k(sd, &sb, &sbl) == 0);
        CHECK(swz_doc_font(sd, 0, &df) == 0 && df.recorded == 1 && df.sha256.len == 64 && df.postscript.len == 10 && memcmp(df.postscript.text, "DejaVuSans", 10) == 0 && df.file.len == 14);
        printf("the document keeps about its font: %.*s, PostScript name %.*s, file %.*s, SHA-256 %.*s, licence class %.*s\n", (int) df.key.len, df.key.text, (int) df.postscript.len, df.postscript.text, (int) df.file.len, df.file.text, (int) df.sha256.len, df.sha256.text, (int) df.licence.len, df.licence.text);
        swz_doc *sm = swz_open_k(sb, sbl);
        CHECK(sm != NULL && same_file(sm, sb, sbl));
        CHECK(swz_doc_font_count(sm) == 1 && swz_doc_font(sm, 0, &df) == 0 && df.recorded == 1 && df.state == 0);
        /* through the text form and back: the same bytes, the record with them */
        char *txt = NULL; size_t txl = 0;
        CHECK(swz_write_text(sm, 0, &txt, &txl) == 0 && txt && strstr(txt, "\nfont \"DejaVu Sans/Book\"") != NULL);
        swz_doc *st2 = swz_open_text(txt, txl);
        CHECK(st2 != NULL && same_file(st2, sb, sbl));
        if (st2) swz_close(st2);
        swz_free(txt);
        /* the font taken away (an index without its line): the document says which font it was made with, the
           drawing is refused by that font's name, and nothing is drawn in its place */
        if (argc > 2) {
          char less[1100];
          snprintf(less, sizeof less, "%s.fonts-less.tsv", argv[2]);
          FILE *in = fopen(index_path, "rb"), *out = fopen(less, "wb");
          CHECK(in != NULL && out != NULL);
          if (in && out) {
            static char line[70000];
            while (fgets(line, sizeof line, in)) if (strncmp(line, "DejaVu Sans/", 12) != 0) fputs(line, out);
          }
          if (in) fclose(in);
          if (out) fclose(out);
          swz_fonts_use_index(less, (uint32_t) strlen(less));
          CHECK(swz_font_find("DejaVu Sans/Book", 16) == -1);
          CHECK(swz_doc_font(sm, 0, &df) == 0 && df.state == 3 && df.recorded == 1 && df.sha256.len == 64);
          swz_picture_t gone = { 0 };
          CHECK(swz_draw(sm, root, &lim, &gone) == 1 && gone.rgba == NULL && SAYS("the font DejaVu Sans Book is not on this machine") && SAYS("PostScript name DejaVuSans") && SAYS("DejaVuSans.ttf") && SAYS("no other font is drawn in its place"));
          CHECK(swz_message_inner_number() == swz_message_font_missing() && swz_message_inner_values() == 7 && strcmp(swz_message_inner_value(0), "DejaVu Sans") == 0);
          printf("a font that is not there: %s\n", swz_message());
          /* the person's choice: hand the text on, and that is said */
          swz_limits_t hand2 = lim;
          hand2.text_rule = 1;
          CHECK(swz_draw(sm, root, &hand2, &gone) == 0 && gone.text_handed_on == 1 && gone.rgba[4 * (256 * 512 + 256)] == 0);
          swz_free(gone.rgba);
          /* the person's other choice: another font of this machine, one step, undone like any other */
          uint32_t changed = 0;
          CHECK(swz_begin(sm, SWZ_PERSON, "the test", "another font") == 0);
          CHECK(swz_replace_font(sm, "DejaVu Sans/Book", 16, "No Such Font/Regular", 20, &changed) == 1 && SAYS("is not on this machine"));
          CHECK(swz_replace_font(sm, "DejaVu Sans/Book", 16, "Noto Sans Symbols2/Regular", 26, &changed) == 0 && changed == 1 && swz_commit(sm, &res3) == 0);
          CHECK(swz_draw(sm, root, &lim, &gone) == 0 && gone.rgba != NULL);
          int differs = gone.rgba && memcmp(gone.rgba, sp.rgba, 512 * 512 * 4) != 0;
          CHECK(differs);   /* another font's snowflake is another drawing */
          swz_free(gone.rgba);
          CHECK(swz_doc_font(sm, 0, &df) == 0 && df.state == 0 && df.key.len == 26);
          CHECK(swz_undo(sm) == 0 && swz_draw(sm, root, &lim, &gone) == 1 && SAYS("is not on this machine"));
          /* a graph that came as text keeps no record: only the name can be said */
          const char *typed = "a Flat - 9 9 #ff000000\nb Text a 0.1 0.1 0.5 0 #ffffffff 0 0 0 1 2 0 1 \"x\" \"DejaVu Sans/Book\" \"\"\n";
          CHECK(swz_draw_graph((const uint8_t *) typed, strlen(typed), &lim, &gone) == 1 && SAYS("keeps no record") && swz_message_inner_number() == swz_message_font_unrecorded());
          /* the same file under another name: an index whose line for the font has another key draws the same bytes */
          snprintf(less, sizeof less, "%s.fonts-renamed.tsv", argv[2]);
          in = fopen(index_path, "rb"); out = fopen(less, "wb");
          if (in && out) {
            static char line2[70000];
            while (fgets(line2, sizeof line2, in)) {
              if (strncmp(line2, "DejaVu Sans/Book\t", 17) == 0) { fputs("DejaVu Sans/Book #9", out); fputs(line2 + 16, out); }
              else fputs(line2, out);
            }
          }
          if (in) fclose(in);
          if (out) fclose(out);
          swz_fonts_use_index(less, (uint32_t) strlen(less));
          CHECK(swz_doc_font(sm, 0, &df) == 0 && df.state == 1);
          CHECK(swz_draw(sm, root, &lim, &gone) == 0 && memcmp(gone.rgba, sp.rgba, 512 * 512 * 4) == 0);
          swz_free(gone.rgba);
          /* another version: the record's checksum is not this machine's file's. It is drawn, and said; the
             person's word makes this machine's font the document's */
          swz_fonts_use_index(index_path, (uint32_t) strlen(index_path));
          uint8_t *other = malloc(sbl);
          memcpy(other, sb, sbl);
          int at = -1;
          for (size_t i = 0; i + 64 <= sbl && at < 0; i++) if (memcmp(other + i, df.sha256.text, 64) == 0) at = (int) i;
          CHECK(at > 0);
          if (at > 0) other[at] = other[at] == '0' ? '1' : '0';
          swz_doc *so = swz_open_k(other, sbl);
          CHECK(so != NULL);
          if (so) {
            uint32_t nl3 = 0;
            CHECK(swz_doc_font(so, 0, &df) == 0 && df.state == 2 && df.recorded == 1);
            CHECK(swz_draw(so, root, &lim, &gone) == 0 && memcmp(gone.rgba, sp.rgba, 512 * 512 * 4) == 0);
            const char *said3 = swz_draw_notes(&nl3);
            CHECK(nl3 > 0 && (strstr(said3, "another version") != NULL || strstr(said3, "is not the one the document was made with") != NULL));
            swz_free(gone.rgba);
            CHECK(swz_take_font(so, "DejaVu Sans/Book", 16) == 0 && swz_doc_font(so, 0, &df) == 0 && df.state == 0);
            CHECK(swz_draw(so, root, &lim, &gone) == 0);
            said3 = swz_draw_notes(&nl3);
            CHECK(strstr(said3, "another version") == NULL && strstr(said3, "is not the one the document was made with") == NULL);
            swz_free(gone.rgba);
            swz_close(so);
          }
          free(other);
        }
        swz_fonts_use_index(index_path, (uint32_t) strlen(index_path));
        swz_free(sp.rgba);
        swz_free(sb);
        if (sm) swz_close(sm);
        swz_close(sd);
        printf("fonts: a seed placed, drawn, recorded, refused when its font is gone, drawn again with another font\n");
      } else printf("no font index with DejaVu Sans was named (SWZ_FONTINDEX): the fonts' checks were left out\n");
    }

    /* Wavelet: no project file in fr_public uses it, so it is checked against itself: decoding what was
       encoded gives the picture back, to within one step of a channel (its halving rounds). */
    {
      uint32_t noise = 0, enc = 0, dec = 0;
      const uint32_t nsz[2] = { 6, 6 }, wenc[2] = { 0, 1 }, wdec[2] = { 1, 1 };
      CHECK(swz_begin(n, SWZ_PERSON, "the test", "a wavelet there and back") == 0);
      CHECK(swz_add_op(n, 0x22, 0, 30, 0, 3, "noise64", 7, &noise) == 0 && swz_set_words(n, noise, 0, nsz, 2) == 0);
      CHECK(swz_add_op(n, 0x33, 0, 30, 1, 3, "", 0, &enc) == 0 && swz_set_words(n, enc, 0, wenc, 2) == 0);
      CHECK(swz_add_op(n, 0x33, 0, 30, 2, 3, "back64", 6, &dec) == 0 && swz_set_words(n, dec, 0, wdec, 2) == 0);
      CHECK(swz_commit(n, &res2) == 0);
      swz_picture_t p0 = { 0 }, p1 = { 0 }, p2 = { 0 };
      CHECK(swz_draw(n, noise, &lim, &p0) == 0 && swz_draw(n, dec, &lim, &p1) == 0 && swz_draw(n, enc, &lim, &p2) == 0);
      if (p0.rgba && p1.rgba && p2.rgba) {
        int worst = 0, moved = 0;
        for (int i = 0; i < 64 * 64 * 4; i++) {
          int e = abs((int) p0.rgba[i] - (int) p1.rgba[i]);
          if (e > worst) worst = e;
          if (p0.rgba[i] != p2.rgba[i]) moved++;
        }
        CHECK(p1.width == 64 && p1.height == 64 && worst <= 1);
        CHECK(moved > 64 * 64);   /* the encoded picture is another picture: the operator did something */
        printf("wavelet there and back: largest difference %d of 255\n", worst);
      }
      swz_free(p0.rgba); swz_free(p1.rgba); swz_free(p2.rgba);
    }

    /* ---- a place, tried before it is taken: werkkzeug3's own rules (WinPage::CheckDest, Connect1) ---- */
    {
      swz_place_check_t pc;
      uint8_t *before = NULL, *after = NULL;
      size_t before_len = 0, after_len = 0;
      swz_journal_info_t j0, j1;
      CHECK(swz_write_k(n, &before, &before_len) == 0);
      swz_journal_info(n, &j0);
      /* the flat colour stands at column 2, row 0, 3 wide; "plain" (a Color, which takes one bitmap) right below it */
      CHECK(swz_place_check(n, 0, 0x21, 0, 3, 0, 3, &pc) == 1 && SAYS("is taken") && SAYS("column 2"));
      CHECK(swz_place_check(n, 0, 0x21, 0, -1, 4, 3, &pc) == 1 && SAYS("outside the page"));
      CHECK(swz_place_check(n, 0, 0x21, 0, 190, 4, 3, &pc) == 1 && SAYS("outside the page"));
      CHECK(swz_place_check(n, 0, 0x21, 0, 189, 4, 3, &pc) == 0);
      CHECK(swz_place_check(n, 0, 0x21, 0, 2, 96, 3, &pc) == 1 && SAYS("192 columns and 96 rows"));
      CHECK(swz_place_check(n, 0, 0x21, 0, 2, 4, 0, &pc) == 1 && SAYS("at least one cell wide"));
      CHECK(swz_place_check(n, 0, 0x9999, 0, 2, 4, 3, &pc) == 1 && SAYS("not a class"));
      CHECK(swz_place_check(n, 0, 0x21, 3, 2, 4, 3, &pc) == 1 && SAYS("no page 3"));
      CHECK(swz_place_check(n, 77777, 0, 0, 2, 4, 3, &pc) == 1 && SAYS("no operator 77777"));
      /* a Color (0x23) under "plain": it would take one operator, "plain", and be drawn */
      CHECK(swz_place_check(n, 0, 0x23, 0, 2, 2, 3, &pc) == 0 && pc.why == 0 && pc.inputs == 1 && pc.input_ids[0] == color && pc.takers == 0 && pc.newly_marked == 0);
      /* a Color on an empty row takes nothing: the rules would mark it (its class takes one), and say why */
      CHECK(swz_place_check(n, 0, 0x23, 0, 2, 5, 3, &pc) == 0 && pc.why != 0 && pc.inputs == 0 && strstr(swz_why_text(pc.why), "is not what its class takes") != NULL);
      /* "plain" widened still takes the one operator above it */
      CHECK(swz_place_check(n, color, 0, 0, 2, 1, 7, &pc) == 0 && pc.why == 0 && pc.inputs == 1);
      /* moving the flat colour away leaves "plain" without its input: one taker fewer, one operator newly marked */
      CHECK(swz_place_check(n, flat, 0, 0, 12, 0, 3, &pc) == 0 && pc.why == 0 && pc.takers == 0 && pc.newly_marked == 1 && pc.marked_ids[0] == color);
      /* moving it one cell keeps the connection */
      CHECK(swz_place_check(n, flat, 0, 0, 3, 0, 3, &pc) == 0 && pc.takers == 1 && pc.taker_ids[0] == color && pc.newly_marked == 0);
      /* an operator may stay where it is, and may not move onto another */
      CHECK(swz_place_check(n, flat, 0, 0, 2, 0, 3, &pc) == 0 && pc.takers == 1);
      CHECK(swz_place_check(n, flat, 0, 0, 2, 1, 3, &pc) == 1 && SAYS("is taken") && SAYS("plain"));
      /* nothing of all that changed the document or the journal */
      CHECK(swz_write_k(n, &after, &after_len) == 0 && after_len == before_len && memcmp(before, after, before_len) == 0);
      swz_journal_info(n, &j1);
      CHECK(j0.steps == j1.steps && j0.applied == j1.applied && j1.open == 0);
      swz_free(before); swz_free(after);
      /* the changes themselves refuse the same places, and the step can go on */
      uint32_t extra = 0, r3 = 0;
      CHECK(swz_begin(n, SWZ_PERSON, "the test", "places") == 0);
      CHECK(swz_place(n, flat, 2, 1, 3) == 1 && SAYS("is taken"));
      CHECK(swz_place(n, flat, 2, 200, 3) == 1 && SAYS("outside the page"));
      CHECK(swz_add_op(n, 0x21, 0, 4, 0, 3, "", 0, &extra) == 1 && SAYS("is taken"));
      CHECK(swz_place(n, flat, 2, 0, 3) == 0);   /* where it is */
      CHECK(swz_place(n, flat, 3, 0, 4) == 0 && swz_add_op(n, 0x23, 0, 3, 2, 2, "", 0, &extra) == 0);
      CHECK(swz_commit(n, &r3) == 0 && r3 == SWZ_COMMIT_APPLIED);
      /* a trial right after a change (the connections are worked out anew for it) leaves the document's own
         connections as they are: the same operators, the same inputs */
      swz_doc_info_t before_trial, after_trial;
      uint32_t in_before[4] = { 0 }, in_after[4] = { 0 };
      swz_doc_info(n, &before_trial);
      CHECK(swz_place_check(n, 0, 0x21, 0, 40, 40, 3, &pc) == 0);
      swz_doc_info(n, &after_trial);
      CHECK(before_trial.ops == after_trial.ops && swz_op_index(n, 0xffffffffu) == -1);
      CHECK(swz_op_inputs(n, (uint32_t) swz_op_index(n, extra), in_after, 4) == 1 && in_after[0] == color);
      (void) in_before;
      /* what that step touched: the flat colour changed, the new operator added */
      uint32_t ids[4] = { 0 }, kinds[4] = { 0 };
      swz_journal_info(n, &j1);
      CHECK(swz_compared_step(n) == (int64_t) j1.applied - 1);
      CHECK(swz_step_ops(n, j1.applied - 1, ids, kinds, 4) == 2 && ids[0] == flat && kinds[0] == SWZ_TOUCH_CHANGED && ids[1] == extra && kinds[1] == SWZ_TOUCH_ADDED);
      CHECK(swz_step_ops(n, 999, ids, kinds, 4) == -1 && SAYS("does not exist"));
      /* the other side of the step: "plain" as it was before (two operators, the same packed graph as after an undo) */
      uint8_t *across = NULL, *undone = NULL, *now_ = NULL;
      size_t across_len = 0, undone_len = 0, now_len = 0;
      CHECK(swz_graph_pack(n, color, &now_, &now_len) == 0);
      CHECK(swz_graph_pack_across(n, color, &across, &across_len) == 0);
      CHECK(swz_graph_pack_across(n, extra, &undone, &undone_len) == 1 && SAYS("no operator"));   /* it did not exist then */
      uint8_t *again = NULL; size_t again_len = 0;
      CHECK(swz_graph_pack(n, color, &again, &again_len) == 0 && again_len == now_len && memcmp(again, now_, now_len) == 0);   /* the look changed nothing */
      CHECK(swz_undo(n) == 0 && swz_graph_pack(n, color, &undone, &undone_len) == 0);
      CHECK(across != NULL && undone != NULL && across_len == undone_len && memcmp(across, undone, across_len) == 0);
      CHECK(swz_redo(n) == 0);
      swz_free(across); swz_free(undone); swz_free(now_); swz_free(again);
      CHECK(swz_undo(n) == 0);   /* the tests after this one find the page as before */
    }

    /* a heavy drawing against the clock: a 4096 by 4096 picture blurred eight times. In a process of its own
       the limit ends it inside an operator; the caller has its answer soon after the limit. */
    uint32_t prev = 0, big = 0;
    CHECK(swz_begin(n, SWZ_PERSON, "the test", "a heavy graph") == 0 && swz_add_op(n, 0x22, 0, 20, 0, 3, "", 0, &big) == 0);
    const uint32_t sz[2] = { 12, 12 };
    CHECK(swz_set_words(n, big, 0, sz, 2) == 0);
    prev = big;
    for (int i = 1; i <= 8; i++) CHECK(swz_add_op(n, 0x29, 0, 20, i, 3, i == 8 ? "heavy" : "", i == 8 ? 5 : 0, &prev) == 0);
    CHECK(swz_commit(n, &res2) == 0);
    swz_limits_t clock = { 2048, 0.4, 0, 1, 0, 0 };
    double t0 = now();
    CHECK(swz_draw(n, prev, &clock, &pic) == 1 && SAYS("stopped after") && SAYS("0.4 seconds"));
    double took = now() - t0;
    CHECK(took < 1.5);
    printf("the heavy drawing was stopped after %.2f s (limit 0.4 s): %s\n", took, swz_message());
    /* the same drawing does not fit a small memory limit, and says so before allocating */
    swz_limits_t small = { 64, 30.0, 0, 0, 0, 0 };
    CHECK(swz_draw(n, prev, &small, &pic) == 1 && SAYS("limit is 64 MB"));
    swz_close(n);
  }

  /* ---- stereo: the three ways, the file's stereo part, the mapping against its prediction ---- */
  {
    static const char text[] =
      "stereo-werkkzeug text 1\n"
      "file nova=1 version=14 oldanims=0 reserved=0,0,0,0\n"
      "page \"p\" owner=\"\" next=\"\" scroll=0,0 fake=0 owners=0 scratch=0 show=0 tree=0x0\n"
      "op Perlin id=0x22 page=0 at=0,0,3 conv=0x0600000b name=\"pic\"\n"
      "  = Width=8 Height=8 Frequency=4 Octaves=5 Fadeoff=0.8 Seed=11 Mode=0 Amplfy=1.0 Gamma=1.0 Color_0=#ff202020 Color_1=#ffffffff\n"
      "op Perlin id=0x22 page=0 at=4,0,3 conv=0x0600000b name=\"deep\"\n"
      "  = Width=8 Height=8 Frequency=4 Octaves=5 Fadeoff=0.8 Seed=11 Mode=0 Amplfy=1.0 Gamma=1.0 Color_0=#ff000000 Color_1=#ff000000\n"
      "op Perlin id=0x22 page=0 at=8,0,3 conv=0x0600000b name=\"other\"\n"
      "  = Width=8 Height=8 Frequency=4 Octaves=5 Fadeoff=0.8 Seed=5 Mode=0 Amplfy=1.0 Gamma=1.0 Color_0=#ff202020 Color_1=#ffffffff\n"
      "op Perlin id=0x22 page=0 at=12,0,3 conv=0x0600000b name=\"small\"\n"
      "  = Width=7 Height=7 Frequency=4 Octaves=5 Fadeoff=0.8 Seed=5 Mode=0 Amplfy=1.0 Gamma=1.0 Color_0=#ff202020 Color_1=#ffffffff\n"
      "demo words=0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0 name=\"\" song=\"\" sample=\"\"\n"
      "end\n";
    swz_doc *s = swz_open_text(text, sizeof text - 1);
    CHECK(s != NULL);
    if (!s) return 1;
    uint32_t pic_id = 0, deep_id = 0, other_id = 0, small_id = 0;
    for (uint32_t i = 0; i < 4; i++) {
      swz_op_info_t oi;
      CHECK(swz_op_at(s, i, &oi) == 0);
      if (oi.name_len == 3) pic_id = oi.id; else if (oi.name_len == 4) deep_id = oi.id; else if (oi.name[0] == 'o') other_id = oi.id; else small_id = oi.id;
    }
    uint8_t *plain = NULL; size_t plain_len = 0;
    CHECK(swz_write_k(s, &plain, &plain_len) == 0);
    swz_stereo_t st, got;
    swz_stereo(s, &st);
    CHECK(st.kind == SWZ_STEREO_NONE && st.behind == 10.0f && st.front == 0.0f && st.deepest == 0 && st.surface == 255 && st.highest == 255);
    swz_pair_t pr;
    CHECK(swz_draw_stereo(s, 0, &lim, &pr) == 1 && SAYS("is not stereo"));
    /* a change outside a step is refused, as every change is */
    st.kind = SWZ_STEREO_RELIEF; st.first = pic_id; st.second = deep_id;
    CHECK(swz_set_stereo(s, &st) == 1 && SAYS("open step"));
    uint32_t r = 0;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "stereo from a relief") == 0 && swz_set_stereo(s, &st) == 0 && swz_commit(s, &r) == 0 && r == SWZ_COMMIT_APPLIED);
    /* the file: what werkkzeug3 reads is byte for byte the plain file; the stereo part follows it */
    uint8_t *with = NULL; size_t with_len = 0;
    CHECK(swz_write_k(s, &with, &with_len) == 0);
    CHECK(with_len == plain_len + 64 && memcmp(with, plain, plain_len) == 0 && memcmp(with + plain_len, "SWZS", 4) == 0 && memcmp(with + with_len - 4, "SZWS", 4) == 0);
    swz_doc *again = swz_open_k(with, with_len);
    CHECK(again != NULL);
    if (again) {
      swz_stereo(again, &got);
      swz_op_info_t a0, a1;
      CHECK(swz_op_at(again, 0, &a0) == 0 && swz_op_at(again, 1, &a1) == 0);
      CHECK(got.kind == SWZ_STEREO_RELIEF && got.first == a0.id && got.second == a1.id && got.luma == 0 && got.edge_cut == 0 && got.behind == 10.0f && got.surface == 255);
      CHECK(same_file(again, with, with_len));
      /* through the text form and back: the same bytes */
      char *tx = NULL; size_t tl = 0;
      CHECK(swz_write_text(again, 1, &tx, &tl) == 0 && strstr(tx, "stereo kind=relief first=0 second=1") != NULL);
      swz_doc *third = swz_open_text(tx, tl);
      CHECK(third != NULL && same_file(third, with, with_len));
      swz_close(third); swz_free(tx);
      swz_close(again);
    }
    /* a damaged stereo part is said, never read as something else */
    with[plain_len + 20] ^= 1;
    CHECK(swz_open_k(with, with_len) == NULL && SAYS("stereo values are damaged"));
    with[plain_len + 20] ^= 1;
    /* undo gives the plain file, redo the stereo one */
    CHECK(swz_undo(s) == 0 && same_file(s, plain, plain_len));
    CHECK(swz_redo(s) == 0 && same_file(s, with, with_len));

    /* the mapping against its prediction. The relief is black all over: every point lies at the deepest
       level, `behind` pixels of parallax for an eye 1920 wide. Shown in an eye 1920 wide that is 10 pixels:
       the left eye sees the picture 5 columns to one side, the right eye 5 to the other, so the right eye is
       the left eye moved by 10 columns, the picture wrapping. In an eye 960 wide it is 5 columns. */
    swz_picture_t flat;
    CHECK(swz_draw(s, pic_id, &lim, &flat) == 0 && flat.width == 256 && flat.height == 256);
    for (int pass = 0; pass < 2; pass++) {
      uint32_t ew = pass ? 960 : 1920, shift = pass ? 5 : 10;
      CHECK(swz_draw_stereo(s, ew, &lim, &pr) == 0 && pr.eye_width == 256 && pr.pair.width == 512 && pr.pair.height == 256 && pr.cut == 0 && pr.behind_px == (float) shift && pr.front_px == 0.0f);
      long off = 0, off_wrong = 0, off_left = 0;
      for (uint32_t y = 0; y < 256; y++) for (uint32_t x = 0; x < 256; x++) {
        const uint8_t *right = pr.pair.rgba + (y * 512 + 256 + x) * 4;
        const uint8_t *left = pr.pair.rgba + (y * 512 + (x + 256 - shift) % 256) * 4;
        const uint8_t *left_wrong = pr.pair.rgba + (y * 512 + (x + 256 - shift + 1) % 256) * 4;
        if (memcmp(right, left, 4) != 0) off++;
        if (memcmp(right, left_wrong, 4) != 0) off_wrong++;
        if (!pass && memcmp(pr.pair.rgba + (y * 512 + x) * 4, flat.rgba + (y * 256 + (x + 5) % 256) * 4, 3) != 0) off_left++;
      }
      CHECK(off == 0);            /* the predicted shift, every pixel */
      CHECK(off_wrong > 30000);   /* the control: one column beside the prediction does not fit */
      CHECK(off_left == 0);       /* and the left eye is the picture seen 5 columns to the side */
      printf("stereo: a relief at the deepest level, eye %u wide: predicted shift %u px, %ld of 65536 pixels differ (one column beside it: %ld differ)\n", ew, shift, off, off_wrong);
      if (pass) swz_free(pr.pair.rgba);
    }
    /* the edge cut: the same columns cut from both sides of both eyes, half the parallax each, nothing filled */
    swz_pair_t whole = pr;   /* the 1920 drawing was freed above only for pass 1: draw it again */
    CHECK(swz_draw_stereo(s, 1920, &lim, &whole) == 0);
    st.edge_cut = 1;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "cut the edges") == 0 && swz_set_stereo(s, &st) == 0 && swz_commit(s, &r) == 0);
    CHECK(swz_draw_stereo(s, 1920, &lim, &pr) == 0 && pr.eye_width == 246 && pr.cut == 5 && pr.pair.width == 492);
    long cut_off = 0;
    for (uint32_t y = 0; y < 256; y++) for (uint32_t e = 0; e < 2; e++)
      if (memcmp(pr.pair.rgba + (y * 492 + e * 246) * 4, whole.pair.rgba + (y * 512 + e * 256 + 5) * 4, 246 * 4) != 0) cut_off++;
    CHECK(cut_off == 0);
    /* the stereo picture for viewing: sTER right after the header, the padding the specification asks for */
    uint8_t *pns = NULL; size_t pns_len = 0; uint32_t pe = 0, ph = 0, pm = 9;
    CHECK(swz_pns(pr.pair.rgba, pr.eye_width, pr.pair.height, &pns, &pns_len) == 0);
    CHECK(swz_pns_check(pns, pns_len, &pe, &ph, &pm) == 0 && pe == 246 && ph == 256 && pm == 1);
    CHECK(memcmp(pns + 8 + 25, "\0\0\0\1sTER\1", 9) == 0);            /* the chunk after IHDR */
    CHECK((pns[16] << 24 | pns[17] << 16 | pns[18] << 8 | pns[19]) == 2 * 246 + 2);   /* 246 = 8 * 30 + 6: two columns between the eyes */
    pns[60] ^= 1;
    CHECK(swz_pns_check(pns, pns_len, &pe, &ph, &pm) == 1 && SAYS("not a whole PNG"));
    pns[60] ^= 1;
    memcpy(pns + 8 + 25 + 4, "sTEx", 4);   /* a file without the mark is one picture, and said to be */
    CHECK(swz_pns_check(pns, pns_len, &pe, &ph, &pm) == 1);
    swz_free(pns); swz_free(pr.pair.rgba); swz_free(whole.pair.rgba);
    /* no depth: both eyes are the picture */
    st.edge_cut = 0; st.behind = 0;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "no depth") == 0 && swz_set_stereo(s, &st) == 0 && swz_commit(s, &r) == 0);
    CHECK(swz_draw_stereo(s, 0, &lim, &pr) == 0);
    long same_off = 0;
    for (uint32_t y = 0; y < 256; y++) for (uint32_t e = 0; e < 2; e++)
      if (memcmp(pr.pair.rgba + (y * 512 + e * 256) * 4, flat.rgba + y * 256 * 4, 256 * 4) != 0) same_off++;
    CHECK(same_off == 0);
    swz_free(pr.pair.rgba);
    /* values that the mapping refuses are refused when they are set */
    /* a tool: the depth is the person's value and has no upper limit; a number that is no depth is refused */
    st.behind = 650;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "very deep") == 0 && swz_set_stereo(s, &st) == 0 && swz_commit(s, &r) == 0);
    CHECK(swz_draw_stereo(s, 0, &lim, &pr) == 0 && pr.behind_px > 86.0f && pr.behind_px < 87.0f);   /* 650 * 256 / 1920 */
    swz_free(pr.pair.rgba);
    CHECK(swz_undo(s) == 0);
    st.behind = -1;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "no depth at all") == 0 && swz_set_stereo(s, &st) == 1 && SAYS("0 or more") && swz_cancel(s) == 0);
    st.behind = 10; st.surface = 0;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "levels") == 0 && swz_set_stereo(s, &st) == 1 && SAYS("must be below") && swz_cancel(s) == 0);
    st.surface = 255; st.first = 4000;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "nobody") == 0 && swz_set_stereo(s, &st) == 1 && SAYS("no operator 4000") && swz_cancel(s) == 0);

    /* two procedures: each eye is its own operator's picture, the left one first */
    swz_stereo_t pair = { SWZ_STEREO_PAIR, pic_id, other_id, 0, 0, 10, 0, 0, 255, 255, NULL, 0 };
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "two procedures") == 0 && swz_set_stereo(s, &pair) == 0 && swz_commit(s, &r) == 0);
    swz_picture_t other;
    CHECK(swz_draw(s, other_id, &lim, &other) == 0);
    CHECK(swz_draw_stereo(s, 0, &lim, &pr) == 0 && pr.eye_width == 256);
    long l_off = 0, r_off = 0, swapped_same = 0;
    for (uint32_t y = 0; y < 256; y++) {
      if (memcmp(pr.pair.rgba + y * 512 * 4, flat.rgba + y * 256 * 4, 256 * 4) != 0) l_off++;
      if (memcmp(pr.pair.rgba + (y * 512 + 256) * 4, other.rgba + y * 256 * 4, 256 * 4) != 0) r_off++;
      if (memcmp(pr.pair.rgba + y * 512 * 4, other.rgba + y * 256 * 4, 256 * 4) == 0) swapped_same++;
    }
    CHECK(l_off == 0 && r_off == 0);   /* left eye first */
    CHECK(swapped_same == 0);          /* the control: the eyes differ, and the other order does not fit */
    swz_free(pr.pair.rgba); swz_free(other.rgba);
    /* the same through a drawing process's two halves */
    uint8_t *job = NULL; size_t job_len = 0;
    CHECK(swz_stereo_job(s, 0, &job, &job_len) == 0 && swz_is_stereo_job(job, job_len) == 1 && swz_is_stereo_job(plain, plain_len) == 0);
    CHECK(swz_draw_stereo_job(job, job_len, &lim, &pr) == 0 && pr.pair.width == 512);
    swz_free(pr.pair.rgba);
    CHECK(swz_draw_stereo_job(job, job_len - 3, &lim, &pr) == 1);
    swz_free(job);
    /* eyes of two sizes are refused: nothing is resized */
    pair.second = small_id;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "a smaller right eye") == 0 && swz_set_stereo(s, &pair) == 0 && swz_commit(s, &r) == 0);
    CHECK(swz_draw_stereo(s, 0, &lim, &pr) == 1 && SAYS("256x256") && SAYS("128x128") && SAYS("nothing is resized"));
    /* an eye that is not named yet, and an eye whose operator was removed: said */
    pair.second = 0;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "no right eye yet") == 0 && swz_set_stereo(s, &pair) == 0 && swz_commit(s, &r) == 0);
    CHECK(swz_draw_stereo(s, 0, &lim, &pr) == 1 && SAYS("not complete") && SAYS("right eye"));
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "remove the left eye") == 0 && swz_remove_op(s, pic_id) == 0 && swz_commit(s, &r) == 0);
    CHECK(swz_draw_stereo(s, 0, &lim, &pr) == 1 && SAYS("not complete") && SAYS("left eye"));
    CHECK(swz_undo(s) == 0);
    /* a stereo photograph as the source: its file's name is the document's; the eyes' procedures come later */
    swz_stereo_t photo = { SWZ_STEREO_PHOTOGRAPH, 0, 0, 0, 0, 10, 0, 0, 255, 255, NULL, 0 };
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "a photograph without a file") == 0 && swz_set_stereo(s, &photo) == 1 && SAYS("file name") && swz_cancel(s) == 0);
    photo.source = "/pictures/bark wall.jps"; photo.source_len = 23;
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "a stereo photograph as the source") == 0 && swz_set_stereo(s, &photo) == 0 && swz_commit(s, &r) == 0);
    uint8_t *ph_k = NULL; size_t ph_len = 0;
    CHECK(swz_write_k(s, &ph_k, &ph_len) == 0 && ph_len == plain_len + 64 + 24 && memcmp(ph_k, plain, plain_len) == 0);
    swz_doc *ph_doc = swz_open_k(ph_k, ph_len);
    CHECK(ph_doc != NULL);
    if (ph_doc) {
      swz_stereo(ph_doc, &got);
      CHECK(got.kind == SWZ_STEREO_PHOTOGRAPH && got.first == 0 && got.second == 0 && got.source_len == 23 && memcmp(got.source, "/pictures/bark wall.jps", 23) == 0);
      char *tx = NULL; size_t tl = 0;
      CHECK(swz_write_text(ph_doc, 0, &tx, &tl) == 0 && strstr(tx, "source=\"/pictures/bark wall.jps\"") != NULL);
      swz_doc *third = swz_open_text(tx, tl);
      CHECK(third != NULL && same_file(third, ph_k, ph_len));
      swz_close(third); swz_free(tx); swz_close(ph_doc);
    }
    CHECK(swz_draw_stereo(s, 0, &lim, &pr) == 1 && SAYS("not complete"));
    /* not stereo any more: the plain file again, byte for byte; and every step undone gives it too */
    swz_stereo_t none = { 0 };
    CHECK(swz_begin(s, SWZ_PERSON, "the test", "not stereo") == 0 && swz_set_stereo(s, &none) == 0 && swz_commit(s, &r) == 0 && same_file(s, plain, plain_len));
    while (swz_undo(s) == 0) { }
    CHECK(same_file(s, plain, plain_len));
    swz_free(ph_k); swz_free(with); swz_free(plain); swz_free(flat.rgba);
    swz_close(s);
  }

  /* ---- the modern operators, and a procedure the fitter found, laid on a page --------------------------------- */
  {
    /* tests/reference/fit/brick.script and brick-step0.script: the fitter's answers for a photograph of a brick wall */
    static const char brick[] =
      "v0 Noise - 1 0 10 40 3 3f666666 3c23d70a 20 1 3f800000\n"
      "v1 Tiles - 2 1 5 e 3f000000 3ca3d70a 3e0f5c29 3d4ccccd 3ca3d70a 3f19999a 7 3ac49ba6 20 3e99999a 3f000000 3ed2d2d2 3e446230 3e19999a 54 3f800000 100 3 0 1c\n"
      "v2 Layer v1,v0,v1 1 3 0 3e99999a 3ecccccd 2 3e19999a\n"
      "v3 Ramp v2 1 8 0 ff786c65 3e9da13b ff342119 3ee4a1c9 ff5a3c34 3f05410b ff62443c 3f15172a ff684a42 3f24fd4a ff6e5148 3f37cf70 ff755950 3f5c19b8 ff847269\n"
      "v4 Noise - 1 0 60 60 4 3f333333 0 2 d 3f800000\n"
      "v5 Layer v3,v4,v1 2 3 3df5c28f 3cf5c28f 3f400000 0 0\n"
      "v6 Scatter v5 2 4e 4e 3f000000 3db99656 3f000000 3f000000 3f4ccccd ffbebfbc 3e19999a 11 3dcccccd 3ecccccd 3f800000 3f800000 0 0 8 0 3f000000 3 0\n"
      "v7 Layer v5,v6,v1 2 0 3df5c28f 3cf5c28f 3f800000 0 0\n"
      "v8 Scatter v7 2 4 4 3f000000 3c8a8ad2 3f000000 3f000000 3f4ccccd ff342119 3e4ccccd 35 bf000000 3eb33333 3f000000 3f800000 0 0 8 0 3eb33333 3 be99999a\n"
      "v9 Shade v8 1 be5c489b 3f0f635d 3f4ccccd 3a83126f 3f4ccccd\n"
      "out v9\n"
;
    static const char step0[] =
      "v0 Noise - 1 0 10 40 3 3f666666 3c23d70a 20 1 3f800000\n"
      "v1 Tiles - 1 1 5 e 3f000000 3ca3d70a 3e0f5c29 3d4ccccd 3ca3d70a 3f19999a 7 3ac49ba6 20 3e99999a 3f000000 3ed2d2d2 3e446230\n"
      "v2 Layer v1,v0,v1 1 3 0 3e99999a 3ecccccd 2 3e19999a\n"
      "v3 Ramp v2 1 8 0 ff7c726b 3ebd597b ff34231b 3ef2c5e5 ff5c3e36 3f082910 ff63463d 3f14c72a ff684b43 3f21af43 ff6d5048 3f302d60 ff73574e 3f493b93 ff806f66\n"
      "out v3\n"
;
    CHECK(swz_class_count() == 267);   /* werkkzeug3's 218, the 19 modern operators and the 30 of pull request #108 */
    int seen = 0;
    for (uint32_t i = 0; i < swz_class_count(); i++) {
      swz_class_info_t ci;
      CHECK(swz_class_at(i, &ci) == 0);
      if (!strcmp(ci.name, "Tiles")) { seen++; CHECK(ci.id == 0x5302 && ci.output == 1 && ci.min_inputs == 0 && ci.max_inputs == 0 && ci.draws == 1 && (ci.conv & 0xff) == 28); }
      if (!strcmp(ci.name, "Scatter")) { seen++; CHECK(ci.id == 0x5306 && ci.min_inputs == 1 && ci.max_inputs == 2 && ci.draws == 1); }
      if (!strcmp(ci.name, "Layer")) { seen++; CHECK(ci.min_inputs == 3 && ci.max_inputs == 3); }
    }
    CHECK(seen == 3);
    swz_doc *m = swz_new();
    CHECK(m != NULL);
    uint8_t *empty_k = NULL; size_t empty_len = 0;
    CHECK(swz_write_k(m, &empty_k, &empty_len) == 0);
    uint32_t r = 0, page = 0, root = 0, root2 = 0;
    CHECK(swz_begin(m, SWZ_PERSON, "the test", "fit brick, step 1") == 0 && swz_add_page(m, "brick", 5, &page) == 0 &&
          swz_place_procedure(m, page, "brick", 5, step0, strlen(step0), 0, &root) == 0 && swz_commit(m, &r) == 0 && root != 0);
    swz_doc_info_t di;
    swz_doc_info(m, &di);
    CHECK(di.ops == 4 + 2);   /* four operators; Tiles feeds the Layer twice, so it is named and taken through two Loads */
    CHECK(swz_begin(m, SWZ_PERSON, "the test", "fit brick, step 2") == 0 && swz_place_procedure(m, page, "brick", 5, brick, strlen(brick), 1, &root) == 0 && swz_commit(m, &r) == 0);
    swz_doc_info(m, &di);
    CHECK(di.ops == 10 + 4 + 2);   /* ten operators; v1 is taken four times and v5 twice */
    swz_op_info_t oi;
    CHECK(swz_op_at(m, (uint32_t) swz_op_index(m, root), &oi) == 0 && oi.name_len == 5 && memcmp(oi.name, "brick", 5) == 0 && oi.op_class == 0x5305 && oi.why == 0);
    for (uint32_t i = 0; i < di.ops; i++) { CHECK(swz_op_at(m, i, &oi) == 0 && oi.why == 0); }   /* the rules draw every one */
    uint32_t *tex = NULL, ntex = 0; int is_tex = 0;
    CHECK(swz_textures(m, &tex, &ntex) == 0);
    for (uint32_t i = 0; i < ntex; i++) if (tex[i] == root) is_tex = 1;
    CHECK(is_tex);
    swz_free(tex);
    /* drawn at the canvas: 512 when nothing is said, and at the size asked for */
    swz_picture_t at512, at256, again;
    CHECK(swz_draw(m, root, &lim, &at512) == 0 && at512.width == 512 && at512.height == 512);
    swz_limits_t small_canvas = lim;
    small_canvas.canvas = 256;
    CHECK(swz_draw(m, root, &small_canvas, &at256) == 0 && at256.width == 256 && at256.height == 256);
    swz_limits_t apart_canvas = lim;
    apart_canvas.apart = 1;
    CHECK(swz_draw(m, root, &apart_canvas, &again) == 0 && again.width == 512 && memcmp(again.rgba, at512.rgba, 512 * 512 * 4) == 0);
    swz_free(again.rgba); swz_free(at256.rgba);
    small_canvas.canvas = 8;
    CHECK(swz_draw(m, root, &small_canvas, &again) == 1 && SAYS("canvas") && SAYS("16 to 8192"));
    /* sixteen bits a channel. A picture of 16 bits is the same picture, not narrowed: each sample's high byte is
       the sample of the 8-bit picture, and the low bytes hold what 8 bits drop. */
    {
      swz_limits_t deep = lim;
      deep.bits = 16;
      swz_picture_t d16;
      CHECK(swz_draw(m, root, &deep, &d16) == 0 && d16.width == 512 && d16.height == 512 && d16.bits == 16 && at512.bits == 8);
      size_t same_high = 0, more = 0;
      for (size_t i = 0; i < 512 * 512 * 4; i++) {
        if (d16.rgba[2 * i + 1] == at512.rgba[i]) same_high++;
        if (d16.rgba[2 * i] != d16.rgba[2 * i + 1]) more++;
      }
      CHECK(same_high == 512 * 512 * 4);
      CHECK(more > 512 * 512);   /* most samples hold more than eight bits */
      swz_limits_t apart16 = deep;
      apart16.apart = 1;
      swz_picture_t d16b;
      CHECK(swz_draw(m, root, &apart16, &d16b) == 0 && d16b.bits == 16 && memcmp(d16b.rgba, d16.rgba, 512 * 512 * 8) == 0);
      swz_free(d16b.rgba);
      deep.bits = 12;
      CHECK(swz_draw(m, root, &deep, &d16b) == 1 && SAYS("8 or 16 bits"));
      /* as a PNG of 16 bits: read back, 16 bits a sample, 15 said to be significant, more than 256 values of red */
      uint8_t *pair16 = malloc(512 * 2 * 512 * 8);
      for (size_t y = 0; y < 512; y++) { memcpy(pair16 + y * 1024 * 8, d16.rgba + y * 512 * 8, 512 * 8); memcpy(pair16 + (y * 1024 + 512) * 8, d16.rgba + y * 512 * 8, 512 * 8); }
      uint8_t *png16 = NULL; size_t png16_len = 0;
      swz_pns_info_t pi;
      CHECK(swz_pns_bits(pair16, 512, 512, 16, &png16, &png16_len) == 0 && swz_pns_info(png16, png16_len, &pi) == 0 &&
            pi.bits == 16 && pi.significant == 15 && pi.eye_width == 512 && pi.mode == 1 && pi.red_levels > 256 && pi.beyond_eight > 512 * 512);
      swz_free(png16);
      CHECK(swz_pns_bits(pair16, 512, 512, 10, &png16, &png16_len) == 1 && SAYS("8 or 16 bits"));
      free(pair16);
      swz_free(d16.rgba);
      /* the document's own value: 8 unless said, journalled, in a part of the file of its own */
      uint8_t *k8 = NULL, *k16 = NULL; size_t k8_len = 0, k16_len = 0;
      CHECK(swz_bits(m) == 8 && swz_write_k(m, &k8, &k8_len) == 0);
      CHECK(swz_set_bits(m, 16) == 1 && SAYS("open step"));
      CHECK(swz_begin(m, SWZ_PERSON, "the test", "16 bits") == 0 && swz_set_bits(m, 12) == 1 && SAYS("8 or 16 bits") && swz_set_bits(m, 16) == 0 && swz_commit(m, &r) == 0);
      CHECK(swz_bits(m) == 16 && swz_write_k(m, &k16, &k16_len) == 0 && k16_len == k8_len + 20 && memcmp(k16, k8, k8_len) == 0 && memcmp(k16 + k16_len - 4, "DZWS", 4) == 0);
      swz_doc *deepdoc = swz_open_k(k16, k16_len);
      CHECK(deepdoc != NULL && swz_bits(deepdoc) == 16);
      swz_close(deepdoc);
      CHECK(swz_undo(m) == 0 && swz_bits(m) == 8 && same_file(m, k8, k8_len));
      CHECK(swz_redo(m) == 0 && swz_bits(m) == 16 && swz_undo(m) == 0);
      swz_free(k8); swz_free(k16);
    }
    /* written, read again, and through the text form: the same operators and the same picture */
    uint8_t *mk = NULL; size_t mk_len = 0;
    CHECK(swz_write_k(m, &mk, &mk_len) == 0);
    swz_doc *m2 = swz_open_k(mk, mk_len);
    CHECK(m2 != NULL);
    if (m2) {
      swz_doc_info_t d2;
      swz_doc_info(m2, &d2);
      CHECK(d2.ops == di.ops && d2.pages == di.pages);
      uint32_t *t2 = NULL, n2 = 0;
      CHECK(swz_textures(m2, &t2, &n2) == 0 && n2 == ntex);
      uint32_t brick2 = 0;
      for (uint32_t i = 0; i < n2; i++) {
        swz_op_info_t o2;
        if (swz_op_at(m2, (uint32_t) swz_op_index(m2, t2[i]), &o2) == 0 && o2.name_len == 5 && memcmp(o2.name, "brick", 5) == 0) brick2 = t2[i];
      }
      CHECK(brick2 != 0 && swz_draw(m2, brick2, &lim, &again) == 0 && again.width == 512 && memcmp(again.rgba, at512.rgba, 512 * 512 * 4) == 0);
      swz_free(again.rgba); swz_free(t2);
      char *tx = NULL; size_t tl = 0;
      CHECK(swz_write_text(m2, 1, &tx, &tl) == 0 && strstr(tx, "Tiles") != NULL && strstr(tx, "Scatter") != NULL);
      swz_doc *m3 = swz_open_text(tx, tl);
      CHECK(m3 != NULL && same_file(m3, mk, mk_len));
      swz_close(m3); swz_free(tx);
      swz_close(m2);
    }
    /* the portable forms carry the modern operators too */
    uint8_t *pk = NULL; size_t pk_len = 0;
    CHECK(swz_graph_pack(m, root, &pk, &pk_len) == 0 && pk_len > 4 && memcmp(pk, "STG2", 4) == 0);
    CHECK(swz_draw_graph(pk, pk_len, &lim, &again) == 0 && again.width == 512 && memcmp(again.rgba, at512.rgba, 512 * 512 * 4) == 0);
    swz_free(again.rgba); swz_free(pk);
    /* the person changes a fitted operator like any other: the picture changes, and undo gives it back */
    uint32_t shade_word = 0x3f800000;
    CHECK(swz_begin(m, SWZ_PERSON, "the test", "stronger light") == 0 && swz_set_words(m, root, 5, &shade_word, 1) == 0 && swz_commit(m, &r) == 0);
    CHECK(swz_draw(m, root, &lim, &again) == 0 && memcmp(again.rgba, at512.rgba, 512 * 512 * 4) != 0);
    swz_free(again.rgba);
    CHECK(swz_undo(m) == 0 && swz_draw(m, root, &lim, &again) == 0 && memcmp(again.rgba, at512.rgba, 512 * 512 * 4) == 0);
    swz_free(again.rgba); swz_free(at512.rgba);
    /* what is refused, each by its sentence, and nothing is left behind */
    uint32_t page2 = 0;
    CHECK(swz_begin(m, SWZ_PERSON, "the test", "on a page that holds operators") == 0 && swz_place_procedure(m, page, "other", 5, step0, strlen(step0), 0, &root2) == 1 && SAYS("already holds operators") && swz_cancel(m) == 0);
    CHECK(swz_begin(m, SWZ_PERSON, "the test", "a name that is taken") == 0 && swz_add_page(m, "again", 5, &page2) == 0 && swz_place_procedure(m, page2, "brick", 5, step0, strlen(step0), 0, &root2) == 1 && SAYS("already has an operator named brick") && swz_cancel(m) == 0);
    static const char nonsense[] = "v0 Nonsense - 1\nout v0\n";
    CHECK(swz_begin(m, SWZ_PERSON, "the test", "no such operator") == 0 && swz_add_page(m, "again", 5, &page2) == 0 && swz_place_procedure(m, page2, "x", 1, nonsense, strlen(nonsense), 0, &root2) == 1 && SAYS("there is no operator Nonsense") && swz_cancel(m) == 0);
    static const char no_out[] = "v0 Noise - 1 0 10 40 3 3f666666 3c23d70a 20 1 3f800000\n";
    CHECK(swz_begin(m, SWZ_PERSON, "the test", "no out line") == 0 && swz_add_page(m, "again", 5, &page2) == 0 && swz_place_procedure(m, page2, "x", 1, no_out, strlen(no_out), 0, &root2) == 1 && SAYS("no out line") && swz_cancel(m) == 0);
    static const char too_many[] = "v0 Noise - 1 0 10 40 3 3f666666 3c23d70a 20 1 3f800000 1 2 3\nout v0\n";
    CHECK(swz_begin(m, SWZ_PERSON, "the test", "too many words") == 0 && swz_add_page(m, "again", 5, &page2) == 0 && swz_place_procedure(m, page2, "x", 1, too_many, strlen(too_many), 0, &root2) == 1 && SAYS("gives more than") && swz_cancel(m) == 0);
    CHECK(same_file(m, mk, mk_len));
    /* every step undone: the empty project again, byte for byte */
    while (swz_undo(m) == 0) { }
    CHECK(same_file(m, empty_k, empty_len));
    swz_free(mk); swz_free(empty_k);
    swz_close(m);
  }

  free(k);
  printf("%d checks, %d failed\n", checks, failed);
  return failed ? 1 : 0;
}
