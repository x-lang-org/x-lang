// X standard library: additional floating-point rounding directions (module
// fenvx)
//
// C23 adds FE_TONEARESTFROMZERO (round to nearest, ties away from zero) as a
// rounding direction.  The platform fenv (fenv.x) covers the four classic
// directions; this module exposes the ties-away direction as a real
// round-mode constant and a software rounding function over math.round (which
// rounds half away from zero).  It is a software direction: the OS/libm
// fesetround cannot program ties-away, so fenvx offers the rounding operation
// directly rather than flipping the hardware mode.

module fenvx

import math
import errors

constant FENVX_TONEARESTFROMZERO = 256
constant FENVX_DOWNWARD = 768
constant FENVX_TONEAREST = 0
constant FENVX_UPWARD = 1024
constant FENVX_TOWARDZERO = 3072

// Rounds x to an integer using the direction: ties-away-from-zero (256) uses
// the C round() behavior (math.round); the four classic seeds delegate to
// math.round_mode.
function fenvx_round_mode(x: float, mode: integer) -> float {
    if mode == FENVX_TONEARESTFROMZERO then {
        return math.round(x)
    }
    if mode == FENVX_TONEAREST then {
        return math.round_ties_even(x)
    }
    if mode == FENVX_DOWNWARD then {
        return math.floor(x)
    }
    if mode == FENVX_UPWARD then {
        return math.ceil(x)
    }
    if mode == FENVX_TOWARDZERO then {
        return math.trunc(x)
    }
    errors.panic("fenvx.round_mode: unknown rounding direction")
    return x
}

// Reports whether the given round-mode code is the ties-away direction.
function fenvx_is_ties_away(mode: integer) -> boolean {
    return mode == FENVX_TONEARESTFROMZERO
}
