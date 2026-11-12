/* The maths the texture operators draw with, carried inside the core.
 *
 * Farbrausch's operator code calls four functions whose results the C standard leaves to the library:
 * sine, cosine, power and the two-argument arc tangent, all in single precision. Two C libraries round a few
 * of their values differently, and then the same procedure draws a different picture on another system.
 * So the core carries one implementation, musl's (release 1.2.6, MIT licence, see musl/COPYRIGHT; the files
 * in musl/ are musl's own, not one byte changed), compiles it into every build under names of its own, and
 * the operators call only these. Square root, absolute value and rounding up are exact by IEEE 754 and stay
 * the processor's.
 *
 * Licence of this file: BSD 2-clause, see ../LICENSE.txt.
 */
#ifndef SWZM_H
#define SWZM_H
#ifdef __cplusplus
extern "C" {
#endif
float swzm_sinf(float x);
float swzm_cosf(float x);
float swzm_powf(float x, float y);
float swzm_atan2f(float y, float x);
float swzm_logf(float x);
#ifdef __cplusplus
}
#endif
#endif
