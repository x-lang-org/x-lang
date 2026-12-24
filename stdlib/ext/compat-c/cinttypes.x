// X standard library: inttypes.h format macro builders and imaxdiv (module cinttypes)
//
// C's <inttypes.h> PRI* and SCN* macros are compile-time string literals such
// as PRId64 ("lld" on LP64/LLP64 platforms) that splice into printf/scanf
// format strings.  X formatting lives in the cstdio format engine, where
// format conversions are written without a length modifier (X integers are
// always 64-bit).  This module exposes real functions that return the X
// format fragment equivalent to every C PRI*/SCN* macro, plus imaxdiv and
// the div_t-family records used by <stdlib.h>.

module cinttypes

import errors
import limits

alias ImaxdivT = ImaxDivResult

record ImaxDivResult {
    quot: integer,
    rem: integer,
}

// C's imaxdiv: signed integer quotient and remainder rounded toward zero.
function cinttypes_imaxdiv(numer: integer, denom: integer) -> ImaxDivResult {
    if denom == 0 then {
        _runtime_fail("cinttypes.imaxdiv: division by zero")
    }
    if numer == limits.INTEGER_MIN and denom == -1 then {
        return ImaxDivResult(quot: limits.INTEGER_MIN, rem: 0)
    }
    return ImaxDivResult(quot: numer / denom, rem: numer % denom)
}

// The X format fragment for a signed/unsigned/hex/octal conversion of a
// 64-bit integer.  C width families (8/16/32/64/LEAST/FAST/MAX/PTR) all
// collapse onto X's single 64-bit integer type.
function cinttypes_pri(conversion: string) -> string {
    if conversion == "d" or conversion == "i" then {
        return "d"
    }
    if conversion == "u" then {
        return "u"
    }
    if conversion == "o" then {
        return "o"
    }
    if conversion == "x" then {
        return "x"
    }
    if conversion == "X" then {
        return "X"
    }
    _runtime_fail("cinttypes.pri: unknown conversion")
    return ""
}

// The X scan fragment for a signed/unsigned/hex/octal integer conversion.
function cinttypes_scn(conversion: string) -> string {
    if conversion == "d" or conversion == "i" then {
        return "d"
    }
    if conversion == "u" then {
        return "u"
    }
    if conversion == "o" then {
        return "o"
    }
    if conversion == "x" then {
        return "x"
    }
    if conversion == "X" then {
        return "X"
    }
    _runtime_fail("cinttypes.scn: unknown conversion")
    return ""
}

// --- PRI* macro fragments, organized by conversion then width family ---
// Each function corresponds to the C macro of the same suffix.  Width does
// not change the X format fragment because X has one integer type.

function cinttypes_prid8() -> string { return "d" }
function cinttypes_prid16() -> string { return "d" }
function cinttypes_prid32() -> string { return "d" }
function cinttypes_prid64() -> string { return "d" }
function cinttypes_pridleast8() -> string { return "d" }
function cinttypes_pridleast16() -> string { return "d" }
function cinttypes_pridleast32() -> string { return "d" }
function cinttypes_pridleast64() -> string { return "d" }
function cinttypes_pridfast8() -> string { return "d" }
function cinttypes_pridfast16() -> string { return "d" }
function cinttypes_pridfast32() -> string { return "d" }
function cinttypes_pridfast64() -> string { return "d" }
function cinttypes_pridmax() -> string { return "d" }
function cinttypes_pridptr() -> string { return "d" }

function cinttypes_prii8() -> string { return "i" }
function cinttypes_prii16() -> string { return "i" }
function cinttypes_prii32() -> string { return "i" }
function cinttypes_prii64() -> string { return "i" }
function cinttypes_priileast8() -> string { return "i" }
function cinttypes_priileast16() -> string { return "i" }
function cinttypes_priileast32() -> string { return "i" }
function cinttypes_priileast64() -> string { return "i" }
function cinttypes_priifast8() -> string { return "i" }
function cinttypes_priifast16() -> string { return "i" }
function cinttypes_priifast32() -> string { return "i" }
function cinttypes_priifast64() -> string { return "i" }
function cinttypes_priimax() -> string { return "i" }
function cinttypes_priiptr() -> string { return "i" }

function cinttypes_prio8() -> string { return "o" }
function cinttypes_prio16() -> string { return "o" }
function cinttypes_prio32() -> string { return "o" }
function cinttypes_prio64() -> string { return "o" }
function cinttypes_prioleast8() -> string { return "o" }
function cinttypes_prioleast16() -> string { return "o" }
function cinttypes_prioleast32() -> string { return "o" }
function cinttypes_prioleast64() -> string { return "o" }
function cinttypes_priofast8() -> string { return "o" }
function cinttypes_priofast16() -> string { return "o" }
function cinttypes_priofast32() -> string { return "o" }
function cinttypes_priofast64() -> string { return "o" }
function cinttypes_priomax() -> string { return "o" }
function cinttypes_prioptr() -> string { return "o" }

function cinttypes_priu8() -> string { return "u" }
function cinttypes_priu16() -> string { return "u" }
function cinttypes_priu32() -> string { return "u" }
function cinttypes_priu64() -> string { return "u" }
function cinttypes_priuleast8() -> string { return "u" }
function cinttypes_priuleast16() -> string { return "u" }
function cinttypes_priuleast32() -> string { return "u" }
function cinttypes_priuleast64() -> string { return "u" }
function cinttypes_priufast8() -> string { return "u" }
function cinttypes_priufast16() -> string { return "u" }
function cinttypes_priufast32() -> string { return "u" }
function cinttypes_priufast64() -> string { return "u" }
function cinttypes_priumax() -> string { return "u" }
function cinttypes_priuptr() -> string { return "u" }

function cinttypes_prix8() -> string { return "x" }
function cinttypes_prix16() -> string { return "x" }
function cinttypes_prix32() -> string { return "x" }
function cinttypes_prix64() -> string { return "x" }
function cinttypes_prixleast8() -> string { return "x" }
function cinttypes_prixleast16() -> string { return "x" }
function cinttypes_prixleast32() -> string { return "x" }
function cinttypes_prixleast64() -> string { return "x" }
function cinttypes_prixfast8() -> string { return "x" }
function cinttypes_prixfast16() -> string { return "x" }
function cinttypes_prixfast32() -> string { return "x" }
function cinttypes_prixfast64() -> string { return "x" }
function cinttypes_prixmax() -> string { return "x" }
function cinttypes_prixptr() -> string { return "x" }

function cinttypes_priX8() -> string { return "X" }
function cinttypes_priX16() -> string { return "X" }
function cinttypes_priX32() -> string { return "X" }
function cinttypes_priX64() -> string { return "X" }
function cinttypes_priXleast8() -> string { return "X" }
function cinttypes_priXleast16() -> string { return "X" }
function cinttypes_priXleast32() -> string { return "X" }
function cinttypes_priXleast64() -> string { return "X" }
function cinttypes_priXfast8() -> string { return "X" }
function cinttypes_priXfast16() -> string { return "X" }
function cinttypes_priXfast32() -> string { return "X" }
function cinttypes_priXfast64() -> string { return "X" }
function cinttypes_priXmax() -> string { return "X" }
function cinttypes_priXptr() -> string { return "X" }

function cinttypes_scnd8() -> string { return "d" }
function cinttypes_scnd16() -> string { return "d" }
function cinttypes_scnd32() -> string { return "d" }
function cinttypes_scnd64() -> string { return "d" }
function cinttypes_scndleast8() -> string { return "d" }
function cinttypes_scndleast16() -> string { return "d" }
function cinttypes_scndleast32() -> string { return "d" }
function cinttypes_scndleast64() -> string { return "d" }
function cinttypes_scndfast8() -> string { return "d" }
function cinttypes_scndfast16() -> string { return "d" }
function cinttypes_scndfast32() -> string { return "d" }
function cinttypes_scndfast64() -> string { return "d" }
function cinttypes_scndmax() -> string { return "d" }
function cinttypes_scndptr() -> string { return "d" }

function cinttypes_scni8() -> string { return "i" }
function cinttypes_scni16() -> string { return "i" }
function cinttypes_scni32() -> string { return "i" }
function cinttypes_scni64() -> string { return "i" }
function cinttypes_scnileast8() -> string { return "i" }
function cinttypes_scnileast16() -> string { return "i" }
function cinttypes_scnileast32() -> string { return "i" }
function cinttypes_scnileast64() -> string { return "i" }
function cinttypes_scnifast8() -> string { return "i" }
function cinttypes_scnifast16() -> string { return "i" }
function cinttypes_scnifast32() -> string { return "i" }
function cinttypes_scnifast64() -> string { return "i" }
function cinttypes_scnimax() -> string { return "i" }
function cinttypes_scniptr() -> string { return "i" }

function cinttypes_scno8() -> string { return "o" }
function cinttypes_scno16() -> string { return "o" }
function cinttypes_scno32() -> string { return "o" }
function cinttypes_scno64() -> string { return "o" }
function cinttypes_scnoleast8() -> string { return "o" }
function cinttypes_scnoleast16() -> string { return "o" }
function cinttypes_scnoleast32() -> string { return "o" }
function cinttypes_scnoleast64() -> string { return "o" }
function cinttypes_scnofast8() -> string { return "o" }
function cinttypes_scnofast16() -> string { return "o" }
function cinttypes_scnofast32() -> string { return "o" }
function cinttypes_scnofast64() -> string { return "o" }
function cinttypes_scnomax() -> string { return "o" }
function cinttypes_scnoptr() -> string { return "o" }

function cinttypes_scnu8() -> string { return "u" }
function cinttypes_scnu16() -> string { return "u" }
function cinttypes_scnu32() -> string { return "u" }
function cinttypes_scnu64() -> string { return "u" }
function cinttypes_scnuleast8() -> string { return "u" }
function cinttypes_scnuleast16() -> string { return "u" }
function cinttypes_scnuleast32() -> string { return "u" }
function cinttypes_scnuleast64() -> string { return "u" }
function cinttypes_scnufast8() -> string { return "u" }
function cinttypes_scnufast16() -> string { return "u" }
function cinttypes_scnufast32() -> string { return "u" }
function cinttypes_scnufast64() -> string { return "u" }
function cinttypes_scnumax() -> string { return "u" }
function cinttypes_scnuptr() -> string { return "u" }

function cinttypes_scnx8() -> string { return "x" }
function cinttypes_scnx16() -> string { return "x" }
function cinttypes_scnx32() -> string { return "x" }
function cinttypes_scnx64() -> string { return "x" }
function cinttypes_scnxleast8() -> string { return "x" }
function cinttypes_scnxleast16() -> string { return "x" }
function cinttypes_scnxleast32() -> string { return "x" }
function cinttypes_scnxleast64() -> string { return "x" }
function cinttypes_scnxfast8() -> string { return "x" }
function cinttypes_scnxfast16() -> string { return "x" }
function cinttypes_scnxfast32() -> string { return "x" }
function cinttypes_scnxfast64() -> string { return "x" }
function cinttypes_scnxmax() -> string { return "x" }
function cinttypes_scnxptr() -> string { return "x" }
