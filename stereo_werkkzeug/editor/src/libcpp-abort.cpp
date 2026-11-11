// The core's operator bridge is compiled against LLVM's libc++, whose own checks call this function when one
// fails. This program links GNU's libstdc++, which has no function of that name, so it is given here: the
// message on standard error, then the end, as libc++ itself does.
// Licence: BSD 2-clause, see ../../LICENSE.txt.
#include <cstdarg>
#include <cstdio>
#include <cstdlib>

extern "C" [[noreturn]] void swz_libcpp_verbose_abort(const char *format, ...) __asm__("_ZNSt3__122__libcpp_verbose_abortEPKcz");

void swz_libcpp_verbose_abort(const char *format, ...)
{
    va_list list;
    va_start(list, format);
    std::vfprintf(stderr, format, list);
    va_end(list);
    std::abort();
}
