// X standard library: floating-point environment (module fenv)
//
// Exposes the C23 <fenv.h> supported subset over the platform libm.

module fenv

import errors
import os

record Fenv {
    handle: integer,
}

record FexceptFlag {
    handle: integer,
}

constant FENV_ALL_EXCEPT = 61
constant FENV_INVALID = 1
constant FENV_DIVBYZERO = 4
constant FENV_OVERFLOW = 8
constant FENV_UNDERFLOW = 16
constant FENV_INEXACT = 32
constant FENV_TONEAREST = 0
constant FENV_DOWNWARD = 768
constant FENV_UPWARD = 1024
constant FENV_TOWARDZERO = 3072
constant FENV_DEC_TONEAREST = 0
constant FENV_DEC_DOWNWARD = 1
constant FENV_DEC_TOWARDZERO = 2
constant FENV_DEC_UPWARD = 3
constant FENV_DEC_TONEARESTFROMZERO = 0
constant FENV_SNANS_ALWAYS_SIGNAL = 1

// The public X fenv constants use a fixed documented encoding (see the
// design doc): exception masks INVALID=1, DIVBYZERO=4, OVERFLOW=8,
// UNDERFLOW=16, INEXACT=32 (ALL=61) and rounding mode codes TONEAREST=0,
// DOWNWARD=768, UPWARD=1024, TOWARDZERO=3072.  The platform C library used by
// the runtime may use different bit/mode values (e.g. Windows UCRT/mingw uses
// reversed exception bits 16/8/4/2/1 and rounding 0/256/512/768, glibc x86
// uses rounding 0/1024/2048/3072, glibc aarch64 uses 0x400000/0x800000/
// 0xc00000).  The wrappers below translate the X-facing values to and from
// the platform values before calling the _runtime_fenv_* primitives.
function fenv_platform_kind() -> string {
    let platform = os.platform()
    if platform.family == "windows" then {
        return "windows"
    }
    if platform.architecture == "arm64" or platform.architecture == "aarch64" then {
        return "unix_arm64"
    }
    return "unix_x86"
}

function fenv_to_platform_except(mask: integer) -> integer {
    if fenv_platform_kind() != "windows" then {
        return mask & FENV_ALL_EXCEPT
    }
    let mutable out = 0
    if (mask & FENV_INVALID) != 0 then { out = out | 16 }
    if (mask & FENV_DIVBYZERO) != 0 then { out = out | 8 }
    if (mask & FENV_OVERFLOW) != 0 then { out = out | 4 }
    if (mask & FENV_UNDERFLOW) != 0 then { out = out | 2 }
    if (mask & FENV_INEXACT) != 0 then { out = out | 1 }
    return out
}

function fenv_from_platform_except(pmask: integer) -> integer {
    if fenv_platform_kind() != "windows" then {
        return pmask & FENV_ALL_EXCEPT
    }
    let mutable out = 0
    if (pmask & 16) != 0 then { out = out | FENV_INVALID }
    if (pmask & 8) != 0 then { out = out | FENV_DIVBYZERO }
    if (pmask & 4) != 0 then { out = out | FENV_OVERFLOW }
    if (pmask & 2) != 0 then { out = out | FENV_UNDERFLOW }
    if (pmask & 1) != 0 then { out = out | FENV_INEXACT }
    return out
}

function fenv_to_platform_round(mode: integer) -> integer {
    let kind = fenv_platform_kind()
    if kind == "windows" then {
        if mode == FENV_TONEAREST then { return 0 }
        if mode == FENV_DOWNWARD then { return 256 }
        if mode == FENV_UPWARD then { return 512 }
        if mode == FENV_TOWARDZERO then { return 768 }
        return -1
    }
    if kind == "unix_arm64" then {
        if mode == FENV_TONEAREST then { return 0 }
        if mode == FENV_UPWARD then { return 4194304 }
        if mode == FENV_DOWNWARD then { return 8388608 }
        if mode == FENV_TOWARDZERO then { return 12582912 }
        return -1
    }
    if mode == FENV_TONEAREST then { return 0 }
    if mode == FENV_DOWNWARD then { return 1024 }
    if mode == FENV_UPWARD then { return 2048 }
    if mode == FENV_TOWARDZERO then { return 3072 }
    return -1
}

function fenv_from_platform_round(pmode: integer) -> integer {
    let kind = fenv_platform_kind()
    if kind == "windows" then {
        if pmode == 0 then { return FENV_TONEAREST }
        if pmode == 256 then { return FENV_DOWNWARD }
        if pmode == 512 then { return FENV_UPWARD }
        if pmode == 768 then { return FENV_TOWARDZERO }
        return pmode
    }
    if kind == "unix_arm64" then {
        if pmode == 0 then { return FENV_TONEAREST }
        if pmode == 4194304 then { return FENV_UPWARD }
        if pmode == 8388608 then { return FENV_DOWNWARD }
        if pmode == 12582912 then { return FENV_TOWARDZERO }
        return pmode
    }
    if pmode == 0 then { return FENV_TONEAREST }
    if pmode == 1024 then { return FENV_DOWNWARD }
    if pmode == 2048 then { return FENV_UPWARD }
    if pmode == 3072 then { return FENV_TOWARDZERO }
    return pmode
}

function fenv_test_except(mask: integer = FENV_ALL_EXCEPT) -> integer {
    return fenv_from_platform_except(_runtime_fenv_test(fenv_to_platform_except(mask)))
}

function fenv_clear_except(mask: integer = FENV_ALL_EXCEPT) -> Result<unit, Error> {
    let (status, payload) = _runtime_fenv_clear(fenv_to_platform_except(mask))
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: ())
}

function fenv_raise_except(mask: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_fenv_raise(fenv_to_platform_except(mask))
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: ())
}

function fenv_set_except(mask: integer) -> Result<unit, Error> {
    let (status, payload) = _runtime_fenv_fesetexcept(fenv_to_platform_except(mask))
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: ())
}

function fenv_get_round() -> integer {
    return fenv_from_platform_round(_runtime_fenv_getround())
}

function fenv_set_round(mode: integer) -> Result<unit, Error> {
    let platform_mode = fenv_to_platform_round(mode)
    if platform_mode < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fenv.set_round: unknown rounding direction"))
    }
    let (status, payload) = _runtime_fenv_setround(platform_mode)
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: ())
}

// Decimal rounding mode accessors (fe_dec_getround/fe_dec_setround):
// decimal codes are 0 TONEAREST, 1 DOWNWARD, 2 TOWARDZERO, 3 UPWARD (and the
// runtime maps them onto the binary rounding hardware).  They are derived
// from the translated binary round mode so they work on every platform.
function fenv_get_round_decimal() -> integer {
    let mode = fenv_get_round()
    if mode == FENV_DOWNWARD then { return FENV_DEC_DOWNWARD }
    if mode == FENV_TOWARDZERO then { return FENV_DEC_TOWARDZERO }
    if mode == FENV_UPWARD then { return FENV_DEC_UPWARD }
    return FENV_DEC_TONEAREST
}

function fenv_decimal_to_round(mode: integer) -> integer {
    if mode == FENV_DEC_TONEAREST then { return FENV_TONEAREST }
    if mode == FENV_DEC_DOWNWARD then { return FENV_DOWNWARD }
    if mode == FENV_DEC_TOWARDZERO then { return FENV_TOWARDZERO }
    if mode == FENV_DEC_UPWARD then { return FENV_UPWARD }
    return -1
}

function fenv_set_round_decimal(mode: integer) -> Result<unit, Error> {
    let binary = fenv_decimal_to_round(mode)
    if binary < 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "fenv.set_round_decimal: unknown decimal rounding direction"))
    }
    return fenv_set_round(binary)
}

function fenv_hold() -> Result<unit, Error> {
    let (status, payload) = _runtime_fenv_hold()
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: ())
}

function fenv_get_environment() -> Result<Fenv, Error> {
    let (status, payload) = _runtime_fenv_getenv()
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: Fenv(handle: payload))
}

// Restores the floating-point environment: rounding direction, exception
// flags and (where the platform supports it) trapped exceptions.  Handle 0
// (FE_DFL_ENV/FE_DFL_MODE) restores the default environment: round-to-
// nearest, ties-to-even, all exception flags cleared.
function fenv_apply_default_round() -> Result<unit, Error> {
    return fenv_set_round(FENV_TONEAREST)
}

function fenv_set_environment(env: Fenv) -> Result<unit, Error> {
    if env.handle == 0 then {
        let cleared = fenv_clear_except(FENV_ALL_EXCEPT)
        when cleared is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        return fenv_apply_default_round()
    }
    let (status, payload) = _runtime_fenv_setenv(env.handle)
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: ())
}

function fenv_update_environment(env: Fenv) -> Result<unit, Error> {
    if env.handle == 0 then {
        let saved = fenv_test_except(FENV_ALL_EXCEPT)
        let restored = fenv_set_environment(env)
        when restored is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: _) => { }
        }
        return fenv_raise_except(saved)
    }
    let (status, payload) = _runtime_fenv_updateenv(env.handle)
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: ())
}

// fegetexceptflag: captures the flags selected by mask into a FexceptFlag.
// The X model stores the captured X-facing exception bit mask in `handle`.
function fenv_get_except_flag(mask: integer) -> Result<FexceptFlag, Error> {
    let captured = fenv_test_except(mask)
    return Result.ok(value: FexceptFlag(handle: captured))
}

function fenv_set_except_flag(flag: FexceptFlag, mask: integer) -> Result<unit, Error> {
    let wanted = flag.handle & mask & FENV_ALL_EXCEPT
    let cleared = fenv_clear_except(mask)
    when cleared is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: _) => { }
    }
    if wanted == 0 then {
        return Result.ok(value: ())
    }
    return fenv_raise_except(wanted)
}

function fenv_test_except_flag(flag: FexceptFlag, mask: integer) -> Result<integer, Error> {
    let current = fenv_test_except(mask)
    return Result.ok(value: current & flag.handle & mask)
}

function fenv_get_mode() -> Result<Fenv, Error> {
    let (status, payload) = _runtime_fenv_getenv()
    if status != 0 then { return Result.error(problem: errors.from_runtime(status, payload)) }
    return Result.ok(value: Fenv(handle: payload))
}

function fenv_set_mode(env: Fenv) -> Result<unit, Error> {
    return fenv_set_environment(env)
}

function fenv_default_environment() -> Fenv {
    return Fenv(handle: 0)
}
