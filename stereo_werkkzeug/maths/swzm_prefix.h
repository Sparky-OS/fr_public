/* Put in front of every file of musl/ when it is compiled (-include): it gives musl's functions and tables
 * names of the core's own, so that they never meet the C library's functions of the same names, and it
 * stands in for the one word musl's own build defines for them ("hidden").
 * The system's headers are read first, so the names below change only musl's files.
 *
 * Licence of this file: BSD 2-clause, see ../LICENSE.txt.
 */
#ifndef SWZM_PREFIX_H
#define SWZM_PREFIX_H
#include <stdint.h>
#include <float.h>
#include <math.h>
#include <endian.h>
#include <features.h>
#include "swzm.h"
#ifndef hidden
#define hidden __attribute__((__visibility__("hidden")))
#endif
#define sinf swzm_sinf
#define cosf swzm_cosf
#define powf swzm_powf
#define atan2f swzm_atan2f
#define logf swzm_logf
#define atanf swzm_atanf
#define scalbn swzm_scalbn
#define floor swzm_floor
/* every name musl's libm.h declares for its own use, the ones compiled here and the ones that are not */
#define __cos swzm__cos
#define __cosdf swzm__cosdf
#define __cosl swzm__cosl
#define __expo2 swzm__expo2
#define __expo2f swzm__expo2f
#define __lgammaf_r swzm__lgammaf_r
#define __lgamma_r swzm__lgamma_r
#define __math_divzero swzm__math_divzero
#define __math_divzerof swzm__math_divzerof
#define __math_invalid swzm__math_invalid
#define __math_invalidf swzm__math_invalidf
#define __math_invalidl swzm__math_invalidl
#define __math_oflow swzm__math_oflow
#define __math_oflowf swzm__math_oflowf
#define __math_uflow swzm__math_uflow
#define __math_uflowf swzm__math_uflowf
#define __math_xflow swzm__math_xflow
#define __math_xflowf swzm__math_xflowf
#define __p1evll swzm__p1evll
#define __polevll swzm__polevll
#define __rem_pio2 swzm__rem_pio2
#define __rem_pio2f swzm__rem_pio2f
#define __rem_pio2l swzm__rem_pio2l
#define __rem_pio2_large swzm__rem_pio2_large
#define __sin swzm__sin
#define __sindf swzm__sindf
#define __sinl swzm__sinl
#define __tan swzm__tan
#define __tandf swzm__tandf
#define __tanl swzm__tanl
#define __powf_log2_data swzm__powf_log2_data
#define __exp2f_data swzm__exp2f_data
#define __logf_data swzm__logf_data
float swzm_atanf(float);
double swzm_scalbn(double, int);
double swzm_floor(double);
#endif
