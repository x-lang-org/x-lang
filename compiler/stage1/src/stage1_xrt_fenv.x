// X stage1 runtime-core pure-X floating-point environment model
// (module stage1_xrt_fenv)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone, deterministic pure-X model
// of the `_runtime_fenv_*` primitive family from
// `compiler/lib/runtime_source.ml`.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_fenv_smoke.x`.
//
// IMPORTANT: this is a deterministic software MODEL, not real hardware
// floating-point environment support.  It does not read or write the host
// CPU/libm fenv, does not change the rounding of real X float operations,
// does not trap or raise SIGFPE, and does not import or call any `_runtime_*`
// primitive.  A `Stage1XrtFenvState` value holds the modeled rounding mode,
// exception flags, and handle tables; callers pass the state explicitly, so
// there is no process-global mutable state and no dependency on the host
// platform's C fenv encoding (Windows, glibc x86, and glibc arm64 differ).
//
// Encoding: the model uses the documented platform-independent X-facing
// encoding from `stdlib/ext/compat-c/fenv.x` (not raw host C values):
//   exception flags: INVALID=1, DIVBYZERO=4, OVERFLOW=8, UNDERFLOW=16,
//                    INEXACT=32, ALL_EXCEPT=61
//   binary rounding: TONEAREST=0, DOWNWARD=768, UPWARD=1024, TOWARDZERO=3072
//   decimal rounding: DEC_TONEAREST=0, DEC_DOWNWARD=1, DEC_TOWARDZERO=2,
//                     DEC_UPWARD=3
//
// Public API (qualified as stage1_xrt_fenv.<name>; declarations carry the
// `stage1_xrt_fenv_` prefix and can also be called by their full names):
//
//   Constants:
//     ALL_EXCEPT = 61
//     INVALID = 1, DIVBYZERO = 4, OVERFLOW = 8, UNDERFLOW = 16, INEXACT = 32
//     TONEAREST = 0, DOWNWARD = 768, UPWARD = 1024, TOWARDZERO = 3072
//     DEC_TONEAREST = 0, DEC_DOWNWARD = 1, DEC_TOWARDZERO = 2, DEC_UPWARD = 3
//     MAX_HANDLES = 64
//
//   Types:
//     record Stage1XrtFenvEnvironment {
//       round_mode: integer,
//       exception_flags: integer,
//     }
//     record Stage1XrtFenvExceptFlag {
//       flags: integer,
//     }
//     record Stage1XrtFenvState {
//       round_mode: integer,               // current modeled binary mode
//       exception_flags: integer,          // current modeled flag mask
//       environments: [Stage1XrtFenvEnvironment],  // handle = index + 1
//       except_flags: [Stage1XrtFenvExceptFlag],   // handle = index + 1
//     }
//     choice Stage1XrtFenvErrorKind {
//       invalid_rounding_mode,
//       invalid_environment,
//       invalid_exception_flag,
//       environment_table_full,
//       flag_table_full,
//       invalid_state,
//     }
//     record Stage1XrtFenvError {
//       kind: Stage1XrtFenvErrorKind,
//       status: integer,   // runtime-style status: 4 invalid input, 10 generic
//       message: string,   // deterministic; runtime text for handle/table errors
//     }
//
//   State lifecycle and observers:
//     new() -> Stage1XrtFenvState
//       // default state: round mode TONEAREST, all exception flags clear,
//       // empty environment and flag handle tables
//     verify(state) -> Result<unit, Stage1XrtFenvError>
//     environment_count(state) -> integer      // 0..64
//     flag_count(state) -> integer             // 0..64
//
//   Modeled `_runtime_fenv_*` operations (state passed explicitly):
//     test(state, mask) -> integer
//     clear(mutable state, mask) -> Result<unit, Stage1XrtFenvError>
//     raise(mutable state, mask) -> Result<unit, Stage1XrtFenvError>
//     getround(state) -> integer
//     setround(mutable state, mode) -> Result<unit, Stage1XrtFenvError>
//     hold(mutable state) -> Result<unit, Stage1XrtFenvError>
//     getenv(mutable state) -> Result<integer, Stage1XrtFenvError>
//     setenv(mutable state, handle) -> Result<unit, Stage1XrtFenvError>
//     updateenv(mutable state, handle) -> Result<unit, Stage1XrtFenvError>
//     fesetexcept(mutable state, mask) -> Result<unit, Stage1XrtFenvError>
//     getexceptflag(mutable state, mask) -> Result<integer, Stage1XrtFenvError>
//     setexceptflag(mutable state, handle, mask)
//       -> Result<unit, Stage1XrtFenvError>
//     testexceptflag(state, handle, mask)
//       -> Result<integer, Stage1XrtFenvError>
//     getmode(mutable state) -> Result<integer, Stage1XrtFenvError>
//       // alias of getenv (runtime _runtime_fenv_getmode)
//     setmode(mutable state, handle) -> Result<unit, Stage1XrtFenvError>
//       // alias of setenv (runtime _runtime_fenv_setmode)
//     dec_getround(state) -> integer
//     dec_setround(mutable state, mode) -> Result<unit, Stage1XrtFenvError>
//
// Semantics (matching runtime_source.ml C wrappers):
//   - Exception masks are normalized with `& ALL_EXCEPT` when used to
//     set/clear/capture flags; unknown mask bits are ignored, matching the
//     stdlib translation `mask & FENV_ALL_EXCEPT`.  test returns
//     `exception_flags & mask & ALL_EXCEPT`.
//   - raise(mask) ORs the selected flags into the current set (sticky);
//     clear(mask) clears only selected flags; fesetexcept(mask) models the
//     runtime's `raised = fetestexcept(mask); if (mask & ~raised)
//     feraiseexcept(mask & ~raised)`, which for this flag-only model leaves
//     the same result as raise(mask) (flags |= mask & ALL_EXCEPT).
//   - test(state, mask) returns the selected currently-raised flags.
//   - setround(mode) accepts exactly TONEAREST, DOWNWARD, UPWARD, TOWARDZERO;
//     other integers return Result.error with kind invalid_rounding_mode and
//     status 10 (mirroring the runtime's fesetround failure status) and leave
//     the state unchanged.
//   - dec_getround maps DOWNWARD->1, TOWARDZERO->2, UPWARD->3, otherwise 0
//     (runtime `_runtime_fenv_dec_getround`).
//   - dec_setround maps 1->DOWNWARD, 2->TOWARDZERO, 3->UPWARD, and every
//     other integer (including 0, negative, and values above 3) to TONEAREST,
//     mirroring the runtime primitive's default `int r = FE_TONEAREST; ...`;
//     it therefore always succeeds (the stdlib wrapper validates decimal
//     modes before calling the primitive).
//   - getenv snapshots (round_mode, exception_flags) into the next handle
//     slot (1..64; slots are never released, matching the runtime's
//     allocate-first-unused-without-free tables) and returns the handle.  The
//     65th call returns environment_table_full (status 10, message
//     "fenv: too many environments").
//   - setenv(handle) validates 1..current count and restores both rounding
//     mode and exception flags exactly.  Invalid handles return
//     invalid_environment (status 4, message "fenv: invalid environment").
//   - updateenv(handle) implements feupdateenv: save the current exception
//     flags, restore the environment (rounding mode and flags), then raise
//     the saved flags.  Net effect: round_mode = env.round_mode,
//     exception_flags = env.exception_flags | saved_current_flags (masked to
//     ALL_EXCEPT).
//   - getexceptflag(mask) captures `exception_flags & mask & ALL_EXCEPT` into
//     the next flag handle (1..64) and returns it; the 65th returns
//     flag_table_full (status 10, message "fenv: too many exception flags").
//     (The runtime C primitive has an unused leading handle argument; the
//     model omits that ignored argument.)
//   - setexceptflag(handle, mask) and testexceptflag(handle, mask) mirror the
//     runtime wrappers' quirk: the `mask` argument is accepted but IGNORED,
//     and the full stored capture is applied/tested against ALL_EXCEPT
//     (`fesetexceptflag(&flags[h-1], FE_ALL_EXCEPT)` and
//     `cur & flags[h-1]`).  setexceptflag replaces all modeled exception
//     flags with the captured value; testexceptflag returns
//     `current_flags & captured_flags`.  Invalid handles return
//     invalid_exception_flag (status 4, message "fenv: invalid exception
//     flag").
//   - hold() models the observable flag effect of feholdexcept: it clears all
//     exception flags (the runtime primitive discards the saved environment;
//     traps are not modeled).
//   - getmode/setmode are aliases of getenv/setenv, matching the runtime.
//
// Error status convention: `status` mirrors the runtime primitive status
// codes where they exist (0 success is never represented in an error value;
// 4 = invalid-input status used by the runtime for invalid environments and
// exception flags; 10 = generic failure status used for allocation
// exhaustion and fesetround failure).  Messages for handle and table errors
// are the exact runtime strings; model-only validation errors are prefixed
// "stage1_xrt_fenv: ".
//
// Honest limitations:
//   - Deterministic model only; wired into the pure-X runtime assembly (Round 3), not real hardware fenv.  No
//     host rounding-mode changes, no FP exceptions/traps/SIGFPE, no signaling
//     NaN behavior, and no interaction with actual float arithmetic or libm.
//   - Trap enable bits, platform fenv representations, and the
//     `_runtime_fenv_update` symbol (present in the lower arity table but
//     absent from runtime_source.ml) are not modeled.
//   - Handle tables grow monotonically to 64 entries and have no release
//     primitive, matching the runtime's `x_fenv_env_used`/`x_fenv_flag_used`
//     arrays which never free slots.
//   - Single-threaded; state is explicit so there is no shared-state locking.
//   - Fields are public for inspection and tests; callers must mutate state
//     only through this API (`verify` checks the invariants).

module stage1_xrt_fenv

import errors

// ---------------------------------------------------------------- constants

constant STAGE1_XRT_FENV_ALL_EXCEPT = 61
constant STAGE1_XRT_FENV_INVALID = 1
constant STAGE1_XRT_FENV_DIVBYZERO = 4
constant STAGE1_XRT_FENV_OVERFLOW = 8
constant STAGE1_XRT_FENV_UNDERFLOW = 16
constant STAGE1_XRT_FENV_INEXACT = 32

constant STAGE1_XRT_FENV_TONEAREST = 0
constant STAGE1_XRT_FENV_DOWNWARD = 768
constant STAGE1_XRT_FENV_UPWARD = 1024
constant STAGE1_XRT_FENV_TOWARDZERO = 3072

constant STAGE1_XRT_FENV_DEC_TONEAREST = 0
constant STAGE1_XRT_FENV_DEC_DOWNWARD = 1
constant STAGE1_XRT_FENV_DEC_TOWARDZERO = 2
constant STAGE1_XRT_FENV_DEC_UPWARD = 3

constant STAGE1_XRT_FENV_MAX_HANDLES = 64

// ---------------------------------------------------------------- types

record Stage1XrtFenvEnvironment {
    round_mode: integer,
    exception_flags: integer,
}

record Stage1XrtFenvExceptFlag {
    flags: integer,
}

record Stage1XrtFenvState {
    round_mode: integer,
    exception_flags: integer,
    environments: [Stage1XrtFenvEnvironment],
    except_flags: [Stage1XrtFenvExceptFlag],
}

choice Stage1XrtFenvErrorKind {
    invalid_rounding_mode,
    invalid_environment,
    invalid_exception_flag,
    environment_table_full,
    flag_table_full,
    invalid_state,
}

record Stage1XrtFenvError {
    kind: Stage1XrtFenvErrorKind,
    status: integer,
    message: string,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_fenv_internal_invalid_rounding_mode(mode: integer) -> Stage1XrtFenvError {
    return Stage1XrtFenvError(
        kind: Stage1XrtFenvErrorKind.invalid_rounding_mode,
        status: 10,
        message: "stage1_xrt_fenv: fenv_setround: invalid rounding mode " + string(mode))
}

function stage1_xrt_fenv_internal_invalid_environment() -> Stage1XrtFenvError {
    return Stage1XrtFenvError(
        kind: Stage1XrtFenvErrorKind.invalid_environment,
        status: 4,
        message: "fenv: invalid environment")
}

function stage1_xrt_fenv_internal_invalid_exception_flag() -> Stage1XrtFenvError {
    return Stage1XrtFenvError(
        kind: Stage1XrtFenvErrorKind.invalid_exception_flag,
        status: 4,
        message: "fenv: invalid exception flag")
}

function stage1_xrt_fenv_internal_environment_table_full() -> Stage1XrtFenvError {
    return Stage1XrtFenvError(
        kind: Stage1XrtFenvErrorKind.environment_table_full,
        status: 10,
        message: "fenv: too many environments")
}

function stage1_xrt_fenv_internal_flag_table_full() -> Stage1XrtFenvError {
    return Stage1XrtFenvError(
        kind: Stage1XrtFenvErrorKind.flag_table_full,
        status: 10,
        message: "fenv: too many exception flags")
}

function stage1_xrt_fenv_internal_invalid_state(detail: string) -> Stage1XrtFenvError {
    return Stage1XrtFenvError(
        kind: Stage1XrtFenvErrorKind.invalid_state,
        status: 10,
        message: "stage1_xrt_fenv: invalid fenv state: " + detail)
}

function stage1_xrt_fenv_internal_is_valid_round_mode(mode: integer) -> boolean {
    if mode == STAGE1_XRT_FENV_TONEAREST then {
        return true
    }
    if mode == STAGE1_XRT_FENV_DOWNWARD then {
        return true
    }
    if mode == STAGE1_XRT_FENV_UPWARD then {
        return true
    }
    if mode == STAGE1_XRT_FENV_TOWARDZERO then {
        return true
    }
    return false
}

function stage1_xrt_fenv_internal_handle_valid(count: integer, handle: integer) -> boolean {
    return handle >= 1 and handle <= count
}

// ---------------------------------------------------------------- state lifecycle

// Fresh default environment: round-to-nearest, all exception flags clear,
// empty environment and exception-flag handle tables.
function stage1_xrt_fenv_fenv_new() -> Stage1XrtFenvState {
    return Stage1XrtFenvState(
        round_mode: STAGE1_XRT_FENV_TONEAREST,
        exception_flags: 0,
        environments: [],
        except_flags: [])
}

function stage1_xrt_fenv_fenv_environment_count(state: Stage1XrtFenvState) -> integer {
    return state.environments.length()
}

function stage1_xrt_fenv_fenv_flag_count(state: Stage1XrtFenvState) -> integer {
    return state.except_flags.length()
}

// Checks the modeled state invariants: valid rounding mode, flags inside
// ALL_EXCEPT, handle tables at most 64 entries, and valid stored snapshots.
function stage1_xrt_fenv_fenv_verify(state: Stage1XrtFenvState) -> Result<unit, Stage1XrtFenvError> {
    if not stage1_xrt_fenv_internal_is_valid_round_mode(state.round_mode) then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_state(
            "rounding mode " + string(state.round_mode) + " is not valid"))
    }
    if state.exception_flags < 0 or (state.exception_flags & STAGE1_XRT_FENV_ALL_EXCEPT) != state.exception_flags then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_state(
            "exception flags " + string(state.exception_flags) + " are outside ALL_EXCEPT"))
    }
    if state.environments.length() > STAGE1_XRT_FENV_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_state(
            "environment table has more than " + string(STAGE1_XRT_FENV_MAX_HANDLES) + " handles"))
    }
    if state.except_flags.length() > STAGE1_XRT_FENV_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_state(
            "exception flag table has more than " + string(STAGE1_XRT_FENV_MAX_HANDLES) + " handles"))
    }
    let mutable index = 0
    while index < state.environments.length() {
        let env = state.environments[index]
        if not stage1_xrt_fenv_internal_is_valid_round_mode(env.round_mode) then {
            return Result.error(problem: stage1_xrt_fenv_internal_invalid_state(
                "environment handle " + string(index + 1) + " has invalid rounding mode " + string(env.round_mode)))
        }
        if env.exception_flags < 0 or (env.exception_flags & STAGE1_XRT_FENV_ALL_EXCEPT) != env.exception_flags then {
            return Result.error(problem: stage1_xrt_fenv_internal_invalid_state(
                "environment handle " + string(index + 1) + " has invalid exception flags " + string(env.exception_flags)))
        }
        index += 1
    }
    index = 0
    while index < state.except_flags.length() {
        let captured = state.except_flags[index]
        if captured.flags < 0 or (captured.flags & STAGE1_XRT_FENV_ALL_EXCEPT) != captured.flags then {
            return Result.error(problem: stage1_xrt_fenv_internal_invalid_state(
                "exception flag handle " + string(index + 1) + " has invalid flags " + string(captured.flags)))
        }
        index += 1
    }
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- exception flags

// Runtime `_runtime_fenv_test`: returns the currently-raised flags selected
// by mask (unknown mask bits never match).
function stage1_xrt_fenv_fenv_test(state: Stage1XrtFenvState, mask: integer) -> integer {
    return state.exception_flags & mask & STAGE1_XRT_FENV_ALL_EXCEPT
}

// Runtime `_runtime_fenv_clear`: clears the selected flags.
function stage1_xrt_fenv_fenv_clear(mutable state: Stage1XrtFenvState, mask: integer) -> Result<unit, Stage1XrtFenvError> {
    let selected = mask & STAGE1_XRT_FENV_ALL_EXCEPT
    state.exception_flags = state.exception_flags & (STAGE1_XRT_FENV_ALL_EXCEPT ^ selected)
    return Result.ok(value: ())
}

// Runtime `_runtime_fenv_raise`: raises (ORs in) the selected flags.
function stage1_xrt_fenv_fenv_raise(mutable state: Stage1XrtFenvState, mask: integer) -> Result<unit, Stage1XrtFenvError> {
    state.exception_flags = (state.exception_flags | (mask & STAGE1_XRT_FENV_ALL_EXCEPT)) & STAGE1_XRT_FENV_ALL_EXCEPT
    return Result.ok(value: ())
}

// Runtime `_runtime_fenv_fesetexcept`: raises every selected flag not already
// raised.  With no trap side effects the final flag set is
// current | (mask & ALL_EXCEPT), identical to raise().
function stage1_xrt_fenv_fenv_fesetexcept(mutable state: Stage1XrtFenvState, mask: integer) -> Result<unit, Stage1XrtFenvError> {
    state.exception_flags = (state.exception_flags | (mask & STAGE1_XRT_FENV_ALL_EXCEPT)) & STAGE1_XRT_FENV_ALL_EXCEPT
    return Result.ok(value: ())
}

// Runtime `_runtime_fenv_hold`: models the observable flag effect of
// feholdexcept (clears all exception flags).  The runtime primitive discards
// the saved environment and traps are not modeled.
function stage1_xrt_fenv_fenv_hold(mutable state: Stage1XrtFenvState) -> Result<unit, Stage1XrtFenvError> {
    state.exception_flags = 0
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- rounding modes

function stage1_xrt_fenv_fenv_getround(state: Stage1XrtFenvState) -> integer {
    return state.round_mode
}

// Runtime `_runtime_fenv_setround`: accepts the four modeled binary modes.
// Invalid modes return a typed error and leave the state unchanged.
function stage1_xrt_fenv_fenv_setround(mutable state: Stage1XrtFenvState, mode: integer) -> Result<unit, Stage1XrtFenvError> {
    if not stage1_xrt_fenv_internal_is_valid_round_mode(mode) then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_rounding_mode(mode))
    }
    state.round_mode = mode
    return Result.ok(value: ())
}

// Runtime `_runtime_fenv_dec_getround`: binary mode -> decimal mode code.
function stage1_xrt_fenv_fenv_dec_getround(state: Stage1XrtFenvState) -> integer {
    if state.round_mode == STAGE1_XRT_FENV_DOWNWARD then {
        return STAGE1_XRT_FENV_DEC_DOWNWARD
    }
    if state.round_mode == STAGE1_XRT_FENV_TOWARDZERO then {
        return STAGE1_XRT_FENV_DEC_TOWARDZERO
    }
    if state.round_mode == STAGE1_XRT_FENV_UPWARD then {
        return STAGE1_XRT_FENV_DEC_UPWARD
    }
    return STAGE1_XRT_FENV_DEC_TONEAREST
}

// Runtime `_runtime_fenv_dec_setround`: decimal code 1/2/3 map to
// DOWNWARD/TOWARDZERO/UPWARD; every other value defaults to TONEAREST,
// matching the runtime primitive's `int r = FE_TONEAREST; ...` default.
function stage1_xrt_fenv_fenv_dec_setround(mutable state: Stage1XrtFenvState, mode: integer) -> Result<unit, Stage1XrtFenvError> {
    let mutable binary = STAGE1_XRT_FENV_TONEAREST
    if mode == STAGE1_XRT_FENV_DEC_DOWNWARD then {
        binary = STAGE1_XRT_FENV_DOWNWARD
    } else if mode == STAGE1_XRT_FENV_DEC_TOWARDZERO then {
        binary = STAGE1_XRT_FENV_TOWARDZERO
    } else if mode == STAGE1_XRT_FENV_DEC_UPWARD then {
        binary = STAGE1_XRT_FENV_UPWARD
    }
    state.round_mode = binary
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- environments

// Runtime `_runtime_fenv_getenv`: snapshots rounding mode and exception
// flags into the next handle slot and returns the 1-based handle.  Slots are
// never released, matching the runtime's used-flag tables.
function stage1_xrt_fenv_fenv_getenv(mutable state: Stage1XrtFenvState) -> Result<integer, Stage1XrtFenvError> {
    if state.environments.length() >= STAGE1_XRT_FENV_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_fenv_internal_environment_table_full())
    }
    state.environments.push(Stage1XrtFenvEnvironment(
        round_mode: state.round_mode,
        exception_flags: state.exception_flags))
    return Result.ok(value: state.environments.length())
}

// Runtime `_runtime_fenv_setenv`: restores rounding mode and exception flags
// from a saved environment handle.
function stage1_xrt_fenv_fenv_setenv(mutable state: Stage1XrtFenvState, handle: integer) -> Result<unit, Stage1XrtFenvError> {
    if not stage1_xrt_fenv_internal_handle_valid(state.environments.length(), handle) then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_environment())
    }
    let env = state.environments[handle - 1]
    state.round_mode = env.round_mode
    state.exception_flags = env.exception_flags
    return Result.ok(value: ())
}

// Runtime `_runtime_fenv_updateenv` / feupdateenv: save the current exception
// flags, restore the environment from handle, then raise the saved flags.
function stage1_xrt_fenv_fenv_updateenv(mutable state: Stage1XrtFenvState, handle: integer) -> Result<unit, Stage1XrtFenvError> {
    if not stage1_xrt_fenv_internal_handle_valid(state.environments.length(), handle) then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_environment())
    }
    let saved_flags = state.exception_flags
    let env = state.environments[handle - 1]
    state.round_mode = env.round_mode
    state.exception_flags = (env.exception_flags | saved_flags) & STAGE1_XRT_FENV_ALL_EXCEPT
    return Result.ok(value: ())
}

// Runtime `_runtime_fenv_getmode` is an alias of getenv.
function stage1_xrt_fenv_fenv_getmode(mutable state: Stage1XrtFenvState) -> Result<integer, Stage1XrtFenvError> {
    return stage1_xrt_fenv_fenv_getenv(state)
}

// Runtime `_runtime_fenv_setmode` is an alias of setenv.
function stage1_xrt_fenv_fenv_setmode(mutable state: Stage1XrtFenvState, handle: integer) -> Result<unit, Stage1XrtFenvError> {
    return stage1_xrt_fenv_fenv_setenv(state, handle)
}

// ---------------------------------------------------------------- except-flag handles

// Runtime `_runtime_fenv_getexceptflag`: captures the flags selected by mask
// into the next flag handle slot and returns the 1-based handle.
function stage1_xrt_fenv_fenv_getexceptflag(mutable state: Stage1XrtFenvState, mask: integer) -> Result<integer, Stage1XrtFenvError> {
    if state.except_flags.length() >= STAGE1_XRT_FENV_MAX_HANDLES then {
        return Result.error(problem: stage1_xrt_fenv_internal_flag_table_full())
    }
    state.except_flags.push(Stage1XrtFenvExceptFlag(
        flags: state.exception_flags & mask & STAGE1_XRT_FENV_ALL_EXCEPT))
    return Result.ok(value: state.except_flags.length())
}

// Runtime `_runtime_fenv_setexceptflag`: the runtime wrapper ignores `mask`
// and calls fesetexceptflag(..., FE_ALL_EXCEPT), replacing all modeled
// exception flags with the full captured value.
function stage1_xrt_fenv_fenv_setexceptflag(mutable state: Stage1XrtFenvState, handle: integer, mask: integer) -> Result<unit, Stage1XrtFenvError> {
    if not stage1_xrt_fenv_internal_handle_valid(state.except_flags.length(), handle) then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_exception_flag())
    }
    let captured = state.except_flags[handle - 1]
    state.exception_flags = captured.flags & STAGE1_XRT_FENV_ALL_EXCEPT
    return Result.ok(value: ())
}

// Runtime `_runtime_fenv_testexceptflag`: the runtime wrapper ignores `mask`
// and returns current_flags & stored_flags against FE_ALL_EXCEPT.
function stage1_xrt_fenv_fenv_testexceptflag(state: Stage1XrtFenvState, handle: integer, mask: integer) -> Result<integer, Stage1XrtFenvError> {
    if not stage1_xrt_fenv_internal_handle_valid(state.except_flags.length(), handle) then {
        return Result.error(problem: stage1_xrt_fenv_internal_invalid_exception_flag())
    }
    let captured = state.except_flags[handle - 1]
    return Result.ok(value: state.exception_flags & captured.flags & STAGE1_XRT_FENV_ALL_EXCEPT)
}
