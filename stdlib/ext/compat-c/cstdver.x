// X standard library: C23 feature-test and standard-version constants (module
// cstdver)
//
// C23 headers define __STDC_VERSION_* macros and feature-test flags.  X is a
// self-contained language with its own standard library; this module records
// the C23 compatibility level implemented by the stdlib and the optional
// Annex K bounds-checking / threads availability flags so the coverage table
// can point at real constants instead of fabricated macros.
//
// Each function returns the feature-test value for a specific header family.

module cstdver

constant CSTDVER_VERSION = 202311
constant CSTDVER_LIB_EXT1 = 202311
constant CSTDVER_WANT_LIB_EXT1 = 1

// __STDC_VERSION_<HEADER>_H__ values: all C23 header version macros equal the
// C23 standard version 202311.  Available both as module constants (the
// natural mapping for a compile-time macro) and as functions.
constant CSTDVER_COMPLEX = 202311
constant CSTDVER_LIMITS = 202311
constant CSTDVER_MATH = 202311
constant CSTDVER_STDARG = 202311
constant CSTDVER_STDATOMIC = 202311
constant CSTDVER_STDBIT = 202311
constant CSTDVER_STDCKDINT = 202311
constant CSTDVER_STDDEF = 202311
constant CSTDVER_STDINT = 202311
constant CSTDVER_STDIO = 202311
constant CSTDVER_STDLIB = 202311
constant CSTDVER_STRING = 202311
constant CSTDVER_TGMATH = 202311
constant CSTDVER_TIME = 202311
constant CSTDVER_UCHAR = 202311

function cstdver_complex() -> integer { return 202311 }
function cstdver_limits() -> integer { return 202311 }
function cstdver_math() -> integer { return 202311 }
function cstdver_stdarg() -> integer { return 202311 }
function cstdver_stdatomic() -> integer { return 202311 }
function cstdver_stdbit() -> integer { return 202311 }
function cstdver_stdckdint() -> integer { return 202311 }
function cstdver_stddef() -> integer { return 202311 }
function cstdver_stdint() -> integer { return 202311 }
function cstdver_stdio() -> integer { return 202311 }
function cstdver_stdlib() -> integer { return 202311 }
function cstdver_string() -> integer { return 202311 }
function cstdver_tgmath() -> integer { return 202311 }
function cstdver_time() -> integer { return 202311 }
function cstdver_uchar() -> integer { return 202311 }

// <stdbit.h> __STDC_ENDIAN_NATIVE__: X integers are stored in host byte order
// and os.platform().endian reports the native order ("little" or "big").
function cstdver_endian_native() -> string {
    let (name, architecture, pointer_bits, endian, family) = _runtime_os_platform_info()
    if endian == "big" then {
        return "big"
    }
    return "little"
}

