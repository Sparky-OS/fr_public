/* The fitter keeps the template and values beside the font and bitmap renderers' plain refusals. */
#ifndef WZREFUSAL_H
#define WZREFUSAL_H

#ifdef SWZ_FITTER_MESSAGES
#ifdef __cplusplus
extern "C" {
#endif
struct wz_refusal {
  const char *text;
  int count;
  char values[8][256];
};
extern struct wz_refusal wz_last_refusal;
extern struct wz_refusal wz_index_refusal;
void wz_refusal_print(struct wz_refusal *, char *, size_t, const char *, ...)
  __attribute__((format(printf, 4, 5)));
#ifdef __cplusplus
}
#endif
#define WZ_REFUSAL(dst, size, ...) wz_refusal_print(&wz_last_refusal, dst, size, __VA_ARGS__)
#define WZ_SAVED_REFUSAL(record, dst, size, ...) wz_refusal_print(&record, dst, size, __VA_ARGS__)
#define WZ_RESTORE_REFUSAL(record) (wz_last_refusal = record)
#else
#define WZ_REFUSAL(dst, size, ...) snprintf(dst, size, __VA_ARGS__)
#define WZ_SAVED_REFUSAL(record, dst, size, ...) snprintf(dst, size, __VA_ARGS__)
#define WZ_RESTORE_REFUSAL(record) ((void) 0)
#endif
#endif
