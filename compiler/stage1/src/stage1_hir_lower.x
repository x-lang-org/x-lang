// X stage1 self-hosting compiler: HIR -> MIR scalar lowering prototype
// (module stage1_hir_lower)
//
// Pipeline position (frozen architecture: HIR -> MIR -> LIR -> XIR -> backend):
// stage1_hir builds an explicit declaration/type layer and, for a narrow scalar
// subset, verified typed bodies (`Stage1HirBody.hb_typed`).  This module is the
// pure-X lowering step from typed HIR bodies into `Stage1MirProgram`
// (stage1_mir).  It is wired into `stage1_pipeline` as
// `stage1_pipeline.lower_hir_program` / `stage1_pipeline.hir_roundtrip` (HIR ->
// MIR -> [optimize] -> LIR -> XIR) and imported by `stage1_driver.x`, which
// exposes the `--pipeline hir` driver entry point
// (`stage1_driver_pipeline_compile`).  The CLI in `stage1_main.x` does not
// consume that entry point yet.
//
// Globals and string constants/operations are NOT lowered: MIR (stage1_mir)
// has no globals table, memory, or string instructions, so any global read or
// string value is rejected with a typed error below rather than miscompiled.
// Scalar kinds and operations that MIR does support are covered by the subset
// documented next.
//
// Supported subset (every function in the input program must fit):
//   - Top-level, non-naked, non-method functions without type parameters,
//     `where` constraints, captures, or `self` parameters.  Parameter defaults
//     are supported when they are typed HIR expressions (`hdf_typed`): a
//     default for parameter i may reference only earlier parameters 0..i-1.
//   - Parameters of kind int, float, bool, char.  Return kind int, float,
//     bool, char, or unit (a missing return annotation is unit).
//   - Typed HIR bodies (`hb_typed`) only.  Every function with an
//     `hb_raw_ast` body is rejected with a typed error naming the function and
//     the raw-body reason; no function is silently dropped.
//   - Statements: `let` (immutable or mutable) with int/float/bool/char kind,
//     assignment and all HIR compound assignments (`+=`, `-=`, `*=`, `/=`,
//     `%=`, `&=`, `|=`, `^=`, `<<=`, `>>=`) to scalar locals/parameters,
//     expression statements, `if`/`else`, `while`, `loop`, scalar integer
//     `for` loops (`hs_for`) over `start until stop` / `start through stop`
//     ranges with one or two immutable int bindings (`_` discards), labeled
//     `while`/`loop`/`for` (`hs_labeled`), `break`/`continue` with an optional
//     loop label, `return` (with or without a value; unit-returning functions
//     accept `return` and `return ()`), nested blocks, and fall-through in
//     unit-returning functions.
//   - Expressions: int, bool, float-bits, char literals; variable reads;
//     unary `not`, `-`, `+`, `~`; binary `+ - * /` on int/float, `%` on int,
//     `== != < <= > >=` on int/float/char, `& | ^ << >>` on int, and
//     short-circuit `and`/`or` on bool (lowered with explicit CFG branches,
//     matching X's short-circuit semantics, not MIR's eager bool ops);
//     `as` same-kind scalar casts (copy) and int<->float conversions
//     (`mi_convert`); `is` tests on basic scalar target kinds folded
//     statically (MIR values are statically typed, so `x is T` is true iff
//     the subject's static kind equals T; the subject is still evaluated for
//     side effects); calls to functions in the same HIR program with scalar
//     arguments (positional or named/mixed) and value or unit results.
//     Named/mixed calls evaluate supplied arguments in source order, then
//     omitted defaults in parameter order (default expressions are evaluated
//     in a temporary scope holding the callee's earlier parameter slots), and
//     pass all arguments to MIR in parameter order, matching stage1_lower.
//   - Unit-valued calls and unit literals are accepted where MIR needs no
//     value: expression statements, unit `return` (including `return ()` and
//     `return unit_call(...)`), and the subject of a folded scalar `is` test
//     (evaluated only for side effects).  Unit-typed locals/parameters are
//     rejected because MIR has no unit value slots.
//
// Unsupported constructs (all return a typed Stage1HirLowerError naming the
// function, position, and construct; never a silent miscompile):
//   - raw_ast fallback bodies (including non-range `for` iterables and
//     unconvertible parameter defaults, plus `when`/`try`/`throw`/concurrency
//     forms); `hs_for` with a non-range `hfi_expr` iterable or non-int range
//     bounds; naked/method/generic/capturing functions; string or unit
//     parameters, string returns, unit-typed locals; string literals/
//     operations; `%` on float; `==`/`!=` on bool (MIR has no bool equality
//     instruction); `as` casts other than same-kind scalar and int<->float
//     (for example char<->int or bool<->int); non-scalar `is` targets;
//     globals; records/choices/lists/maps/tuples; closures; channels;
//     exceptions/throw; inline assembly; and non-unit functions that may fall
//     through without a `return`.
//   - Program-level non-function declarations: globals, global asm, records,
//     choices, interfaces, aliases, and newtypes are rejected even when no
//     typed function references them (MIR has no globals or type tables).
//   - MIR itself has no phi nodes, aggregates, globals, memory, builtins, or
//     dynamic type tags; these limits are inherited.
//
// Lowering strategy (slot-style MIR, no SSA construction):
//   - Parameters become MIR parameter values 0..P-1.  Each HIR local gets a
//     dedicated MIR value slot; expression results use fresh temporaries.
//   - Structured control flow is lowered to explicit basic blocks with
//     deterministic labels: entry block label 0, fresh labels allocated in
//     source traversal order.  `if` branches with a join block only when a
//     path falls through; `while` uses a header/body/exit layout; `loop` uses
//     a start/exit layout and skips an unreachable exit block when no `break`
//     targets that loop; `for` uses condition/body/increment/exit blocks (the
//     condition compares the value slot with `<` or `<=`; the increment block
//     is emitted only when the body falls through or a `continue` targets the
//     loop, and an inclusive increment exits before incrementing when the
//     value equals the stop); `and`/`or` use a right-operand block and an end
//     block.  Loop labels are tracked on a lowering stack; `break`/`continue`
//     jump to the target loop's exit/header/increment blocks.
//   - Assignments and compound assignments write back to the local slot;
//     `and`/`or` results are defined by an initial constant on the short-
//     circuit path and a copy on the right-operand path.
//   - Named/mixed calls resolve each argument to its parameter slot while
//     lowering arguments in source order; omitted defaulted parameters are
//     lowered in ascending parameter order into a temporary scope of earlier
//     parameter slots; `mi_call` receives all arguments in parameter order.
//   - The input HIR program is verified with stage1_hir.verify_program first,
//     every function is preflight-checked for MIR support (including
//     unreachable statements), and the finished MIR program is verified with
//     stage1_mir.verify_program before it is returned.
//
// Public API (module-qualified calls use the `stage1_hir_lower.` prefix):
//   stage1_hir_lower_lower_program(program: Stage1HirProgram)
//       -> Result<Stage1MirProgram, Stage1HirLowerError>
//   stage1_hir_lower_lower_program_or_throw(program) -> Stage1MirProgram
//   stage1_hir_lower_error_text(err: Stage1HirLowerError) -> string
//
// Error records carry `message`, `function_name` (empty when not tied to a
// function), and 1-based `line`/`column` when available (0 otherwise).
// `mir_main` is `"main"` when the HIR program declares a top-level `main`
// function and `""` otherwise.

module stage1_hir_lower

import stage1_ast
import stage1_hir
import stage1_mir

// ---------------------------------------------------------------- error model

record Stage1HirLowerError {
    message: string,
    function_name: string,
    line: integer,
    column: integer,
}

record Stage1HirLowerBinding {
    hlb_name: string,
    hlb_value: integer,
    hlb_kind: Stage1MirKind,
    hlb_mutable: boolean,
}

record Stage1HirLowerScope {
    hls_bindings: [Stage1HirLowerBinding],
}

record Stage1HirLowerLoop {
    hll_label: Option<string>,
    hll_break_label: integer,
    hll_continue_label: integer,
    hll_id: integer,
}

record Stage1HirLowerCtx {
    hlc_func: Stage1MirFunc,
    hlc_fname: string,
    hlc_functions: [Stage1HirFunction],
    hlc_scopes: [Stage1HirLowerScope],
    hlc_loops: [Stage1HirLowerLoop],
    hlc_break_targets: [integer],
    hlc_continue_targets: [integer],
    hlc_cur: Option<integer>,
    hlc_next_label: integer,
    hlc_ret_kind: Stage1MirKind,
}

function stage1_hir_lower_error_text(err: Stage1HirLowerError) -> string {
    let mutable prefix = ""
    if err.function_name != "" then {
        prefix = "function `" + err.function_name + "`"
    }
    if err.line >= 1 then {
        if prefix != "" then {
            return prefix + " at " + string(err.line) + ":" + string(err.column) + ": " + err.message
        }
        return string(err.line) + ":" + string(err.column) + ": " + err.message
    }
    if prefix != "" then {
        return prefix + ": " + err.message
    }
    return err.message
}

function hl_fail_at(function_name: string, pos: Stage1AstPos, message: string) {
    throw Stage1HirLowerError(
        message: message,
        function_name: function_name,
        line: pos.line,
        column: pos.column)
}

function hl_fail_ctx(ctx: Stage1HirLowerCtx, pos: Stage1AstPos, message: string) {
    throw Stage1HirLowerError(
        message: message,
        function_name: ctx.hlc_fname,
        line: pos.line,
        column: pos.column)
}

function hl_internal_fail(ctx: Stage1HirLowerCtx, message: string) {
    throw Stage1HirLowerError(
        message: message,
        function_name: ctx.hlc_fname,
        line: 0,
        column: 0)
}

// ---------------------------------------------------------------- kinds

function hl_body_kind_is_mir_value(kind: Stage1HirBodyKind) -> boolean {
    when kind is {
        Stage1HirBodyKind.hbk_int => { return true }
        Stage1HirBodyKind.hbk_float => { return true }
        Stage1HirBodyKind.hbk_bool => { return true }
        Stage1HirBodyKind.hbk_char => { return true }
        _ => { return false }
    }
    return false
}

function hl_body_kind_is_supported_return(kind: Stage1HirBodyKind) -> boolean {
    if hl_body_kind_is_mir_value(kind) then {
        return true
    }
    when kind is {
        Stage1HirBodyKind.hbk_unit => { return true }
        _ => { return false }
    }
    return false
}

function hl_mir_kind_of_body_kind(kind: Stage1HirBodyKind) -> Stage1MirKind {
    when kind is {
        Stage1HirBodyKind.hbk_int => { return Stage1MirKind.mk_int }
        Stage1HirBodyKind.hbk_float => { return Stage1MirKind.mk_float }
        Stage1HirBodyKind.hbk_bool => { return Stage1MirKind.mk_bool }
        Stage1HirBodyKind.hbk_char => { return Stage1MirKind.mk_char }
        Stage1HirBodyKind.hbk_unit => { return Stage1MirKind.mk_unit }
        _ => { return Stage1MirKind.mk_unknown }
    }
    return Stage1MirKind.mk_unknown
}

function hl_mir_value_kind(ctx: Stage1HirLowerCtx, pos: Stage1AstPos, kind: Stage1HirBodyKind) -> Stage1MirKind {
    if not hl_body_kind_is_mir_value(kind) then {
        hl_fail_ctx(ctx, pos,
            "kind `" + stage1_hir.body_kind_text(kind)
            + "` is not supported by MIR (supports int, float, bool, char)")
    }
    return hl_mir_kind_of_body_kind(kind)
}

// ---------------------------------------------------------------- operator maps

function hl_binop_of_assign(op: string) -> string {
    if op == "+=" then { return "+" }
    if op == "-=" then { return "-" }
    if op == "*=" then { return "*" }
    if op == "/=" then { return "/" }
    if op == "%=" then { return "%" }
    if op == "&=" then { return "&" }
    if op == "|=" then { return "|" }
    if op == "^=" then { return "^" }
    if op == "<<=" then { return "<<" }
    if op == ">>=" then { return ">>" }
    return ""
}

function hl_mir_unary_op(op: string) -> Option<Stage1MirUnaryOp> {
    if op == "not" then { return Option.some(value: Stage1MirUnaryOp.mu_not) }
    if op == "-" then { return Option.some(value: Stage1MirUnaryOp.mu_neg) }
    if op == "+" then { return Option.some(value: Stage1MirUnaryOp.mu_pos) }
    if op == "~" then { return Option.some(value: Stage1MirUnaryOp.mu_bitnot) }
    return Option.none
}

function hl_mir_binary_op(op: string) -> Option<Stage1MirBinaryOp> {
    if op == "+" then { return Option.some(value: Stage1MirBinaryOp.mb_add) }
    if op == "-" then { return Option.some(value: Stage1MirBinaryOp.mb_sub) }
    if op == "*" then { return Option.some(value: Stage1MirBinaryOp.mb_mul) }
    if op == "/" then { return Option.some(value: Stage1MirBinaryOp.mb_div) }
    if op == "%" then { return Option.some(value: Stage1MirBinaryOp.mb_rem) }
    if op == "==" then { return Option.some(value: Stage1MirBinaryOp.mb_eq) }
    if op == "!=" then { return Option.some(value: Stage1MirBinaryOp.mb_ne) }
    if op == "<" then { return Option.some(value: Stage1MirBinaryOp.mb_lt) }
    if op == "<=" then { return Option.some(value: Stage1MirBinaryOp.mb_le) }
    if op == ">" then { return Option.some(value: Stage1MirBinaryOp.mb_gt) }
    if op == ">=" then { return Option.some(value: Stage1MirBinaryOp.mb_ge) }
    if op == "&" then { return Option.some(value: Stage1MirBinaryOp.mb_bitand) }
    if op == "|" then { return Option.some(value: Stage1MirBinaryOp.mb_bitor) }
    if op == "^" then { return Option.some(value: Stage1MirBinaryOp.mb_bitxor) }
    if op == "<<" then { return Option.some(value: Stage1MirBinaryOp.mb_shl) }
    if op == ">>" then { return Option.some(value: Stage1MirBinaryOp.mb_shr) }
    if op == "and" then { return Option.some(value: Stage1MirBinaryOp.mb_bool_and) }
    if op == "or" then { return Option.some(value: Stage1MirBinaryOp.mb_bool_or) }
    return Option.none
}

function hl_find_function(functions: [Stage1HirFunction], name: string) -> Option<Stage1HirFunction> {
    let mutable i = 0
    while i < functions.length() {
        if functions[i].hf_name == name then {
            return Option.some(value: functions[i])
        }
        i += 1
    }
    return Option.none
}

function hl_function_typed_body(fn: Stage1HirFunction) -> Stage1HirTypedBody {
    when fn.hf_body_repr is {
        Stage1HirBody.hb_typed(body: body) => { return body }
        Stage1HirBody.hb_raw_ast(reason: reason, stmts: _stmts) => {
            hl_fail_at(fn.hf_name, fn.hf_pos,
                "cannot lower raw AST fallback body (`"
                + stage1_hir.raw_body_reason_text(reason) + "`)")
        }
    }
    return Stage1HirTypedBody(htb_params: [], htb_locals: [], htb_stmts: [])
}

// ---------------------------------------------------------------- preflight

function hl_check_binary_supported(
    fname: string,
    pos: Stage1AstPos,
    op: string,
    lk: Stage1HirBodyKind,
    rk: Stage1HirBodyKind) {
    if op == "and" or op == "or" then {
        return
    }
    if not hl_body_kind_is_mir_value(lk) or not hl_body_kind_is_mir_value(rk) then {
        hl_fail_at(fname, pos,
            "binary `" + op + "` operands must be MIR scalar values, got `"
            + stage1_hir.body_kind_text(lk) + "` and `"
            + stage1_hir.body_kind_text(rk) + "`")
    }
    if op == "+" or op == "-" or op == "*" or op == "/" then {
        return
    }
    if op == "%" then {
        if (stage1_hir.body_kind_equal(lk, Stage1HirBodyKind.hbk_float)
            or stage1_hir.body_kind_equal(rk, Stage1HirBodyKind.hbk_float)) then {
            hl_fail_at(fname, pos,
                "binary `%` on float is not supported by MIR (int remainder only)")
        }
        return
    }
    if op == "==" or op == "!=" then {
        if (stage1_hir.body_kind_equal(lk, Stage1HirBodyKind.hbk_bool)
            or stage1_hir.body_kind_equal(rk, Stage1HirBodyKind.hbk_bool)) then {
            hl_fail_at(fname, pos,
                "binary `" + op + "` on bool is not supported by MIR (MIR has no bool equality instruction)")
        }
        return
    }
    if op == "<" or op == "<=" or op == ">" or op == ">=" then {
        return
    }
    if op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>" then {
        return
    }
    hl_fail_at(fname, pos, "unsupported binary operator `" + op + "`")
}

function hl_check_cast_supported(
    fname: string,
    pos: Stage1AstPos,
    src_kind: Stage1HirBodyKind,
    target_kind: Stage1HirBodyKind) {
    if (stage1_hir.body_kind_equal(src_kind, target_kind)
        and hl_body_kind_is_mir_value(src_kind)) then {
        return
    }
    let src_int = stage1_hir.body_kind_equal(src_kind, Stage1HirBodyKind.hbk_int)
    let src_float = stage1_hir.body_kind_equal(src_kind, Stage1HirBodyKind.hbk_float)
    let tgt_int = stage1_hir.body_kind_equal(target_kind, Stage1HirBodyKind.hbk_int)
    let tgt_float = stage1_hir.body_kind_equal(target_kind, Stage1HirBodyKind.hbk_float)
    if (src_int and tgt_float) or (src_float and tgt_int) then {
        return
    }
    hl_fail_at(fname, pos,
        "unsupported `as` cast from `" + stage1_hir.body_kind_text(src_kind)
        + "` to `" + stage1_hir.body_kind_text(target_kind)
        + "` (MIR supports same-kind scalar casts and int/float conversions)")
}

function hl_find_param_index(fn: Stage1HirFunction, name: string) -> Option<integer> {
    let mutable i = 0
    while i < fn.hf_params.length() {
        if fn.hf_params[i].hp_name == name then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function hl_param_has_default(p: Stage1HirParam) -> boolean {
    when p.hp_default is {
        Option.some(value: _d) => { return true }
        Option.none => { return false }
    }
    return false
}

function hl_param_typed_default(p: Stage1HirParam) -> Option<Stage1HirExpr> {
    when p.hp_default is {
        Option.some(value: d) => {
            when d is {
                Stage1HirDefault.hdf_typed(expr: e) => { return Option.some(value: e) }
                Stage1HirDefault.hdf_raw(expr: _a) => { return Option.none }
            }
        }
        Option.none => { return Option.none }
    }
    return Option.none
}

function hl_preflight_callee(
    functions: [Stage1HirFunction],
    fname: string,
    pos: Stage1AstPos,
    callee_name: string) {
    when hl_find_function(functions, callee_name) is {
        Option.none => {
            hl_fail_at(fname, pos, "call to unknown function `" + callee_name + "`")
        }
        Option.some(value: callee) => {
            let mutable i = 0
            while i < callee.hf_params.length() {
                let p = callee.hf_params[i]
                let pk = stage1_hir.body_kind_of_typ(p.hp_type)
                if not hl_body_kind_is_mir_value(pk) then {
                    hl_fail_at(fname, pos,
                        "call to `" + callee_name + "`: parameter `" + p.hp_name
                        + "` has kind `" + stage1_hir.body_kind_text(pk)
                        + "` which MIR cannot pass")
                }
                i += 1
            }
            let rk = stage1_hir.body_kind_of_ret_option(callee.hf_ret)
            if not hl_body_kind_is_supported_return(rk) then {
                hl_fail_at(fname, pos,
                    "call to `" + callee_name + "`: return kind `"
                    + stage1_hir.body_kind_text(rk)
                    + "` is not supported by MIR")
            }
        }
    }
}

function hl_preflight_call(
    functions: [Stage1HirFunction],
    fname: string,
    pos: Stage1AstPos,
    callee_name: string,
    args: [Stage1HirExpr]) {
    hl_preflight_callee(functions, fname, pos, callee_name)
    let mutable ai = 0
    while ai < args.length() {
        hl_preflight_expr(functions, fname, args[ai])
        ai += 1
    }
    when hl_find_function(functions, callee_name) is {
        Option.some(value: callee) => {
            let n = callee.hf_params.length()
            if args.length() > n then {
                hl_fail_at(fname, pos,
                    "too many arguments for call to `" + callee_name + "`")
            }
            let mutable j = args.length()
            while j < n {
                let p = callee.hf_params[j]
                if not hl_param_has_default(p) then {
                    hl_fail_at(fname, pos,
                        "call to `" + callee_name + "` is missing argument `"
                        + p.hp_name + "`")
                }
                when hl_param_typed_default(p) is {
                    Option.none => {
                        hl_fail_at(fname, pos,
                            "call to `" + callee_name + "`: default value for parameter `"
                            + p.hp_name + "` was not converted to typed HIR")
                    }
                    Option.some(value: _e) => { }
                }
                j += 1
            }
        }
        Option.none => { }
    }
}

function hl_preflight_call_args(
    functions: [Stage1HirFunction],
    fname: string,
    pos: Stage1AstPos,
    callee_name: string,
    args: [Stage1HirCallArg]) {
    hl_preflight_callee(functions, fname, pos, callee_name)
    let mutable ai = 0
    while ai < args.length() {
        hl_preflight_expr(functions, fname, args[ai].hca_value)
        ai += 1
    }
}

function hl_preflight_expr(
    functions: [Stage1HirFunction],
    fname: string,
    e: Stage1HirExpr) {
    when e.he_desc is {
        Stage1HirExprDesc.he_int_lit(value: _n) => { }
        Stage1HirExprDesc.he_bool_lit(value: _b) => { }
        Stage1HirExprDesc.he_float_bits(bits: _bits) => { }
        Stage1HirExprDesc.he_char_lit(value: _c) => { }
        Stage1HirExprDesc.he_string_lit(value: _s) => {
            hl_fail_at(fname, e.he_pos,
                "string literal is outside the MIR scalar subset (no strings)")
        }
        Stage1HirExprDesc.he_unit_lit => { }
        Stage1HirExprDesc.he_var(name: _n) => { }
        Stage1HirExprDesc.he_unary(op: op, operand: operand) => {
            when hl_mir_unary_op(op) is {
                Option.none => {
                    hl_fail_at(fname, e.he_pos, "unsupported unary operator `" + op + "`")
                }
                Option.some(value: _uop) => { }
            }
            hl_preflight_expr(functions, fname, operand)
        }
        Stage1HirExprDesc.he_binary(op: op, left: left, right: right) => {
            hl_check_binary_supported(fname, e.he_pos, op, left.he_kind, right.he_kind)
            hl_preflight_expr(functions, fname, left)
            hl_preflight_expr(functions, fname, right)
        }
        Stage1HirExprDesc.he_as(value: value, target_type: _ty, target_kind: target_kind) => {
            hl_check_cast_supported(fname, e.he_pos, value.he_kind, target_kind)
            hl_preflight_expr(functions, fname, value)
        }
        Stage1HirExprDesc.he_is(value: value, target_type: _ty, target_kind: _tk) => {
            hl_preflight_expr(functions, fname, value)
        }
        Stage1HirExprDesc.he_call(name: callee_name, args: args) => {
            hl_preflight_call(functions, fname, e.he_pos, callee_name, args)
        }
        Stage1HirExprDesc.he_call_args(name: callee_name, args: args) => {
            hl_preflight_call_args(functions, fname, e.he_pos, callee_name, args)
        }
    }
}

function hl_preflight_block(
    functions: [Stage1HirFunction],
    fname: string,
    block: Stage1HirBlock) {
    let mutable i = 0
    while i < block.hblk_stmts.length() {
        hl_preflight_stmt(functions, fname, block.hblk_stmts[i])
        i += 1
    }
}

function hl_preflight_stmt(
    functions: [Stage1HirFunction],
    fname: string,
    stmt: Stage1HirStmt) {
    when stmt.hs_desc is {
        Stage1HirStmtDesc.hs_let(local: local, value: value) => {
            if not hl_body_kind_is_mir_value(local.hl_kind) then {
                hl_fail_at(fname, stmt.hs_pos,
                    "local `" + local.hl_name + "` has kind `"
                    + stage1_hir.body_kind_text(local.hl_kind)
                    + "` which MIR cannot store (supports int, float, bool, char)")
            }
            hl_preflight_expr(functions, fname, value)
        }
        Stage1HirStmtDesc.hs_assign(target: target, op: op, value: value) => {
            let mutable target_is_var = false
            when target.he_desc is {
                Stage1HirExprDesc.he_var(name: _n) => { target_is_var = true }
                _ => { }
            }
            if not target_is_var then {
                hl_fail_at(fname, stmt.hs_pos, "assignment target must be a variable")
            }
            if op != "=" then {
                let bop = hl_binop_of_assign(op)
                if bop == "" then {
                    hl_fail_at(fname, stmt.hs_pos,
                        "unsupported assignment operator `" + op + "`")
                }
                hl_check_binary_supported(fname, stmt.hs_pos, bop, target.he_kind, value.he_kind)
            }
            hl_preflight_expr(functions, fname, value)
        }
        Stage1HirStmtDesc.hs_expr(value: value) => {
            hl_preflight_expr(functions, fname, value)
        }
        Stage1HirStmtDesc.hs_if(cond: cond, then_block: then_block, else_block: else_block) => {
            hl_preflight_expr(functions, fname, cond)
            hl_preflight_block(functions, fname, then_block)
            when else_block is {
                Option.some(value: eb) => {
                    hl_preflight_block(functions, fname, eb)
                }
                Option.none => { }
            }
        }
        Stage1HirStmtDesc.hs_while(cond: cond, body: body) => {
            hl_preflight_expr(functions, fname, cond)
            hl_preflight_block(functions, fname, body)
        }
        Stage1HirStmtDesc.hs_loop(body: body) => {
            hl_preflight_block(functions, fname, body)
        }
        Stage1HirStmtDesc.hs_for(bindings: bindings, iterable: iterable, body: body) => {
            if bindings.length() < 1 or bindings.length() > 2 then {
                hl_fail_at(fname, stmt.hs_pos,
                    "a `for` loop has one or two binding names")
            }
            let mutable bi = 0
            while bi < bindings.length() {
                if not hl_body_kind_is_mir_value(bindings[bi].hl_kind) then {
                    hl_fail_at(fname, stmt.hs_pos,
                        "`for` loop binding `" + bindings[bi].hl_name + "` has kind `"
                        + stage1_hir.body_kind_text(bindings[bi].hl_kind)
                        + "` which MIR cannot store (supports int, float, bool, char)")
                }
                bi += 1
            }
            when iterable is {
                Stage1HirForIterable.hfi_range(start: start, stop: stop, inclusive: _inc) => {
                    hl_preflight_expr(functions, fname, start)
                    hl_preflight_expr(functions, fname, stop)
                    if not stage1_hir.body_kind_equal(start.he_kind, Stage1HirBodyKind.hbk_int) then {
                        hl_fail_at(fname, start.he_pos,
                            "`for` range start must have kind int, got `"
                            + stage1_hir.body_kind_text(start.he_kind) + "`")
                    }
                    if not stage1_hir.body_kind_equal(stop.he_kind, Stage1HirBodyKind.hbk_int) then {
                        hl_fail_at(fname, stop.he_pos,
                            "`for` range stop must have kind int, got `"
                            + stage1_hir.body_kind_text(stop.he_kind) + "`")
                    }
                }
                Stage1HirForIterable.hfi_expr(value: e) => {
                    hl_preflight_expr(functions, fname, e)
                    hl_fail_at(fname, stmt.hs_pos,
                        "`for` loop iterable is not a scalar integer range; only `start until stop` or `start through stop` ranges are supported by MIR lowering")
                }
            }
            hl_preflight_block(functions, fname, body)
        }
        Stage1HirStmtDesc.hs_labeled(label: _label, inner: inner) => {
            hl_preflight_stmt(functions, fname, inner)
        }
        Stage1HirStmtDesc.hs_break(label: _label) => { }
        Stage1HirStmtDesc.hs_continue(label: _label) => { }
        Stage1HirStmtDesc.hs_return(value: value) => {
            when value is {
                Option.some(value: e) => {
                    hl_preflight_expr(functions, fname, e)
                }
                Option.none => { }
            }
        }
        Stage1HirStmtDesc.hs_block(body: body) => {
            hl_preflight_block(functions, fname, body)
        }
    }
}

function hl_preflight_function(functions: [Stage1HirFunction], fn: Stage1HirFunction) {
    let body = hl_function_typed_body(fn)
    if fn.hf_naked then {
        hl_fail_at(fn.hf_name, fn.hf_pos, "naked functions are not supported by MIR")
    }
    if fn.hf_is_method then {
        hl_fail_at(fn.hf_name, fn.hf_pos, "methods are not supported by MIR")
    }
    when fn.hf_owner_record is {
        Option.some(value: _owner) => {
            hl_fail_at(fn.hf_name, fn.hf_pos, "methods are not supported by MIR")
        }
        Option.none => { }
    }
    if fn.hf_type_params.length() > 0 or fn.hf_where.length() > 0 then {
        hl_fail_at(fn.hf_name, fn.hf_pos,
            "generic functions (type parameters or `where` constraints) are not supported by MIR")
    }
    if fn.hf_capture_count != 0 then {
        hl_fail_at(fn.hf_name, fn.hf_pos, "closures/captures are not supported by MIR")
    }
    let mutable i = 0
    while i < fn.hf_params.length() {
        let p = fn.hf_params[i]
        if p.hp_self then {
            hl_fail_at(fn.hf_name, p.hp_pos, "`self` parameters are not supported by MIR")
        }
        when p.hp_default is {
            Option.some(value: d) => {
                when d is {
                    Stage1HirDefault.hdf_raw(expr: _a) => {
                        hl_fail_at(fn.hf_name, p.hp_pos,
                            "parameter `" + p.hp_name
                            + "` has a default value that was not converted to typed HIR")
                    }
                    Stage1HirDefault.hdf_typed(expr: e) => {
                        hl_preflight_expr(functions, fn.hf_name, e)
                    }
                }
            }
            Option.none => { }
        }
        let pk = stage1_hir.body_kind_of_typ(p.hp_type)
        if not hl_body_kind_is_mir_value(pk) then {
            hl_fail_at(fn.hf_name, p.hp_pos,
                "parameter `" + p.hp_name + "` has kind `"
                + stage1_hir.body_kind_text(pk)
                + "` which is not supported by MIR (supports int, float, bool, char)")
        }
        i += 1
    }
    let rk = stage1_hir.body_kind_of_ret_option(fn.hf_ret)
    if not hl_body_kind_is_supported_return(rk) then {
        hl_fail_at(fn.hf_name, fn.hf_pos,
            "return kind `" + stage1_hir.body_kind_text(rk)
            + "` is not supported by MIR (supports int, float, bool, char, unit)")
    }
    let mutable si = 0
    while si < body.htb_stmts.length() {
        hl_preflight_stmt(functions, fn.hf_name, body.htb_stmts[si])
        si += 1
    }
}

// ---------------------------------------------------------------- lowering context

function hl_preflight_program_declarations(program: Stage1HirProgram) {
    let mutable i = 0
    while i < program.hh_globals.length() {
        let g = program.hh_globals[i]
        hl_fail_at("", g.hg_pos,
            "global declaration `" + g.hg_name
            + "` is not supported by MIR (no globals)")
        i += 1
    }
    i = 0
    while i < program.hh_global_asm.length() {
        let ga = program.hh_global_asm[i]
        hl_fail_at("", ga.hga_pos, "global asm declaration is not supported by MIR")
        i += 1
    }
    i = 0
    while i < program.hh_records.length() {
        let r = program.hh_records[i]
        hl_fail_at("", r.hr_pos,
            "record declaration `" + r.hr_name
            + "` is not supported by MIR (no records)")
        i += 1
    }
    i = 0
    while i < program.hh_choices.length() {
        let c = program.hh_choices[i]
        hl_fail_at("", c.hc_pos,
            "choice declaration `" + c.hc_name
            + "` is not supported by MIR (no choices)")
        i += 1
    }
    i = 0
    while i < program.hh_interfaces.length() {
        let itf = program.hh_interfaces[i]
        hl_fail_at("", itf.hi_pos,
            "interface declaration `" + itf.hi_name + "` is not supported by MIR")
        i += 1
    }
    i = 0
    while i < program.hh_aliases.length() {
        let a = program.hh_aliases[i]
        hl_fail_at("", a.ha_pos,
            "alias declaration `" + a.ha_name + "` is not supported by MIR")
        i += 1
    }
    i = 0
    while i < program.hh_newtypes.length() {
        let nt = program.hh_newtypes[i]
        hl_fail_at("", nt.hn_pos,
            "newtype declaration `" + nt.hn_name + "` is not supported by MIR")
        i += 1
    }
}

function hl_push_scope(mutable ctx: Stage1HirLowerCtx) {
    ctx.hlc_scopes.push(Stage1HirLowerScope(hls_bindings: []))
}

function hl_pop_scope(mutable ctx: Stage1HirLowerCtx) {
    if ctx.hlc_scopes.length() > 1 then {
        ctx.hlc_scopes.pop()
    }
}

function hl_declare(
    mutable ctx: Stage1HirLowerCtx,
    name: string,
    value: integer,
    kind: Stage1MirKind,
    is_mutable: boolean) {
    let mutable scope = ctx.hlc_scopes[ctx.hlc_scopes.length() - 1]
    scope.hls_bindings.push(Stage1HirLowerBinding(
        hlb_name: name,
        hlb_value: value,
        hlb_kind: kind,
        hlb_mutable: is_mutable))
}

function hl_lookup(ctx: Stage1HirLowerCtx, name: string) -> Option<Stage1HirLowerBinding> {
    let mutable si = ctx.hlc_scopes.length() - 1
    while si >= 0 {
        let scope = ctx.hlc_scopes[si]
        let mutable ii = scope.hls_bindings.length() - 1
        while ii >= 0 {
            let b = scope.hls_bindings[ii]
            if b.hlb_name == name then {
                return Option.some(value: b)
            }
            ii -= 1
        }
        si -= 1
    }
    return Option.none
}

function hl_push_loop(
    mutable ctx: Stage1HirLowerCtx,
    label: Option<string>,
    break_label: integer,
    continue_label: integer,
    loop_id: integer) {
    ctx.hlc_loops.push(Stage1HirLowerLoop(
        hll_label: label,
        hll_break_label: break_label,
        hll_continue_label: continue_label,
        hll_id: loop_id))
}

function hl_pop_loop(mutable ctx: Stage1HirLowerCtx) {
    if ctx.hlc_loops.length() > 0 then {
        ctx.hlc_loops.pop()
    }
}

function hl_find_loop(
    ctx: Stage1HirLowerCtx,
    pos: Stage1AstPos,
    label: Option<string>) -> Stage1HirLowerLoop {
    when label is {
        Option.none => {
            if ctx.hlc_loops.length() == 0 then {
                hl_fail_ctx(ctx, pos, "`break`/`continue` can only be used inside a loop")
            }
            return ctx.hlc_loops[ctx.hlc_loops.length() - 1]
        }
        Option.some(value: target) => {
            let mutable i = ctx.hlc_loops.length() - 1
            while i >= 0 {
                let lc = ctx.hlc_loops[i]
                when lc.hll_label is {
                    Option.some(value: lname) => {
                        if lname == target then {
                            return lc
                        }
                    }
                    Option.none => { }
                }
                i -= 1
            }
            hl_fail_ctx(ctx, pos,
                "no enclosing loop is labeled `" + target + "`")
        }
    }
    return Stage1HirLowerLoop(
        hll_label: Option.none,
        hll_break_label: -1,
        hll_continue_label: -1,
        hll_id: -1)
}

function hl_is_live(ctx: Stage1HirLowerCtx) -> boolean {
    when ctx.hlc_cur is {
        Option.some(value: _b) => { return true }
        Option.none => { return false }
    }
    return false
}

function hl_current_block(ctx: Stage1HirLowerCtx) -> integer {
    when ctx.hlc_cur is {
        Option.some(value: b) => { return b }
        Option.none => { }
    }
    hl_internal_fail(ctx, "attempted to emit into unreachable code")
    return -1
}

function hl_new_label(mutable ctx: Stage1HirLowerCtx) -> integer {
    let label = ctx.hlc_next_label
    ctx.hlc_next_label = label + 1
    return label
}

function hl_switch_block(mutable ctx: Stage1HirLowerCtx, block_index: integer) {
    ctx.hlc_cur = Option.some(value: block_index)
}

function hl_new_value(ctx: Stage1HirLowerCtx, kind: Stage1MirKind) -> integer {
    let mutable func = ctx.hlc_func
    return stage1_mir.new_value(func, kind)
}

function hl_append_block_at(ctx: Stage1HirLowerCtx, label: integer) -> integer {
    let mutable func = ctx.hlc_func
    when stage1_mir.append_block(func, label) is {
        Result.ok(value: index) => { return index }
        Result.error(problem: e) => {
            hl_internal_fail(ctx, "MIR append_block failed: " + stage1_mir.error_text(e))
        }
    }
    return -1
}

function hl_emit_at(ctx: Stage1HirLowerCtx, instr: Stage1MirInstr) {
    let mutable func = ctx.hlc_func
    let block = hl_current_block(ctx)
    when stage1_mir.emit(func, block, instr) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            hl_internal_fail(ctx, "MIR emit failed: " + stage1_mir.error_text(e))
        }
    }
}

function hl_terminate_at(mutable ctx: Stage1HirLowerCtx, term: Stage1MirTerminator) {
    let mutable func = ctx.hlc_func
    let block = hl_current_block(ctx)
    when stage1_mir.terminate(func, block, term) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            hl_internal_fail(ctx, "MIR terminate failed: " + stage1_mir.error_text(e))
        }
    }
    ctx.hlc_cur = Option.none
}

function hl_expect_value(
    ctx: Stage1HirLowerCtx,
    pos: Stage1AstPos,
    opt: Option<integer>,
    what: string) -> integer {
    when opt is {
        Option.some(value: v) => { return v }
        Option.none => {
            hl_fail_ctx(ctx, pos,
                what + " does not produce a MIR value (unit is only allowed as an expression statement or unit return)")
        }
    }
    return -1
}

function hl_expect_option_expr(
    ctx: Stage1HirLowerCtx,
    pos: Stage1AstPos,
    opt: Option<Stage1HirExpr>,
    what: string) -> Stage1HirExpr {
    when opt is {
        Option.some(value: e) => { return e }
        Option.none => {
            hl_fail_ctx(ctx, pos, what + " is missing")
        }
    }
    return Stage1HirExpr(
        he_desc: Stage1HirExprDesc.he_unit_lit,
        he_kind: Stage1HirBodyKind.hbk_unit,
        he_pos: pos)
}

// Lowers a callee's omitted parameter default at a call site.  The default
// expression may reference only the callee's earlier parameters, which are
// bound to the already-lowered argument slots in a temporary scope (matching
// stage1_lower's call-site default evaluation).  `earlier` holds the slot for
// each parameter 0..index-1 (None only when not yet computed, which the
// caller's ascending parameter-order loop avoids).
function hl_lower_param_default(
    mutable ctx: Stage1HirLowerCtx,
    callee: Stage1HirFunction,
    callee_name: string,
    call_pos: Stage1AstPos,
    index: integer,
    earlier: [Option<integer>]) -> integer {
    let p = callee.hf_params[index]
    when hl_param_typed_default(p) is {
        Option.some(value: e) => {
            let mutable env: [Stage1HirLowerBinding] = []
            let mutable k = 0
            while k < index {
                when earlier[k] is {
                    Option.some(value: s) => {
                        let pk = stage1_hir.body_kind_of_typ(callee.hf_params[k].hp_type)
                        env.push(Stage1HirLowerBinding(
                            hlb_name: callee.hf_params[k].hp_name,
                            hlb_value: s,
                            hlb_kind: hl_mir_kind_of_body_kind(pk),
                            hlb_mutable: false))
                    }
                    Option.none => { }
                }
                k += 1
            }
            let saved_scopes = ctx.hlc_scopes
            let mutable new_scopes: [Stage1HirLowerScope] = []
            new_scopes.push(Stage1HirLowerScope(hls_bindings: env))
            ctx.hlc_scopes = new_scopes
            let lowered = hl_lower_expr(ctx, e)
            ctx.hlc_scopes = saved_scopes
            return hl_expect_value(ctx, e.he_pos, lowered,
                "default for parameter `" + p.hp_name + "` of `" + callee_name + "`")
        }
        Option.none => {
            if not hl_param_has_default(p) then {
                hl_fail_ctx(ctx, call_pos,
                    "call to `" + callee_name + "` is missing argument `" + p.hp_name + "`")
            }
            hl_fail_ctx(ctx, call_pos,
                "call to `" + callee_name + "`: default value for parameter `"
                + p.hp_name + "` was not converted to typed HIR")
        }
    }
    return -1
}

// ---------------------------------------------------------------- expression lowering

function hl_lower_expr(mutable ctx: Stage1HirLowerCtx, e: Stage1HirExpr) -> Option<integer> {
    when e.he_desc is {
        Stage1HirExprDesc.he_int_lit(value: n) => {
            let dst = hl_new_value(ctx, Stage1MirKind.mk_int)
            hl_emit_at(ctx, Stage1MirInstr.mi_const_int(dst: dst, value: n))
            return Option.some(value: dst)
        }
        Stage1HirExprDesc.he_bool_lit(value: b) => {
            let dst = hl_new_value(ctx, Stage1MirKind.mk_bool)
            hl_emit_at(ctx, Stage1MirInstr.mi_const_bool(dst: dst, value: b))
            return Option.some(value: dst)
        }
        Stage1HirExprDesc.he_float_bits(bits: bits) => {
            let dst = hl_new_value(ctx, Stage1MirKind.mk_float)
            hl_emit_at(ctx, Stage1MirInstr.mi_const_float_bits(dst: dst, bits: bits))
            return Option.some(value: dst)
        }
        Stage1HirExprDesc.he_char_lit(value: c) => {
            let dst = hl_new_value(ctx, Stage1MirKind.mk_char)
            hl_emit_at(ctx, Stage1MirInstr.mi_const_int(dst: dst, value: c))
            return Option.some(value: dst)
        }
        Stage1HirExprDesc.he_string_lit(value: _s) => {
            hl_fail_ctx(ctx, e.he_pos,
                "string literal is outside the MIR scalar subset (no strings)")
        }
        Stage1HirExprDesc.he_unit_lit => {
            return Option.none
        }
        Stage1HirExprDesc.he_var(name: name) => {
            when hl_lookup(ctx, name) is {
                Option.some(value: b) => {
                    return Option.some(value: b.hlb_value)
                }
                Option.none => {
                    hl_fail_ctx(ctx, e.he_pos, "undefined variable `" + name + "`")
                }
            }
            return Option.none
        }
        Stage1HirExprDesc.he_unary(op: op, operand: operand) => {
            let src = hl_expect_value(ctx, e.he_pos,
                hl_lower_expr(ctx, operand), "unary `" + op + "` operand")
            when hl_mir_unary_op(op) is {
                Option.none => {
                    hl_fail_ctx(ctx, e.he_pos, "unsupported unary operator `" + op + "`")
                }
                Option.some(value: uop) => {
                    let dst_kind = hl_mir_value_kind(ctx, e.he_pos, e.he_kind)
                    let dst = hl_new_value(ctx, dst_kind)
                    hl_emit_at(ctx, Stage1MirInstr.mi_unary(dst: dst, op: uop, src: src))
                    return Option.some(value: dst)
                }
            }
            return Option.none
        }
        Stage1HirExprDesc.he_binary(op: op, left: left, right: right) => {
            if op == "and" or op == "or" then {
                let result = hl_new_value(ctx, Stage1MirKind.mk_bool)
                let end_label = hl_new_label(ctx)
                let right_label = hl_new_label(ctx)
                let mutable init_bool = false
                if op == "or" then {
                    init_bool = true
                }
                hl_emit_at(ctx, Stage1MirInstr.mi_const_bool(dst: result, value: init_bool))
                let left_val = hl_expect_value(ctx, left.he_pos,
                    hl_lower_expr(ctx, left), "left operand of `" + op + "`")
                if op == "and" then {
                    hl_terminate_at(ctx, Stage1MirTerminator.mt_jump_if_false(
                        cond: left_val, target: end_label, fallthrough: right_label))
                } else {
                    hl_terminate_at(ctx, Stage1MirTerminator.mt_jump_if_true(
                        cond: left_val, target: end_label, fallthrough: right_label))
                }
                let right_idx = hl_append_block_at(ctx, right_label)
                hl_switch_block(ctx, right_idx)
                let right_val = hl_expect_value(ctx, right.he_pos,
                    hl_lower_expr(ctx, right), "right operand of `" + op + "`")
                hl_emit_at(ctx, Stage1MirInstr.mi_copy(dst: result, src: right_val))
                hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: end_label))
                let end_idx = hl_append_block_at(ctx, end_label)
                hl_switch_block(ctx, end_idx)
                return Option.some(value: result)
            }
            let lv = hl_expect_value(ctx, left.he_pos,
                hl_lower_expr(ctx, left), "left operand of `" + op + "`")
            let rv = hl_expect_value(ctx, right.he_pos,
                hl_lower_expr(ctx, right), "right operand of `" + op + "`")
            when hl_mir_binary_op(op) is {
                Option.none => {
                    hl_fail_ctx(ctx, e.he_pos, "unsupported binary operator `" + op + "`")
                }
                Option.some(value: bop) => {
                    let dst_kind = hl_mir_value_kind(ctx, e.he_pos, e.he_kind)
                    let dst = hl_new_value(ctx, dst_kind)
                    hl_emit_at(ctx, Stage1MirInstr.mi_binary(
                        dst: dst, op: bop, left: lv, right: rv))
                    return Option.some(value: dst)
                }
            }
            return Option.none
        }
        Stage1HirExprDesc.he_as(value: value, target_type: _ty, target_kind: target_kind) => {
            let v = hl_expect_value(ctx, value.he_pos,
                hl_lower_expr(ctx, value), "`as` operand")
            let src_kind = value.he_kind
            if stage1_hir.body_kind_equal(src_kind, target_kind) then {
                let dst_kind = hl_mir_value_kind(ctx, e.he_pos, target_kind)
                let dst = hl_new_value(ctx, dst_kind)
                hl_emit_at(ctx, Stage1MirInstr.mi_copy(dst: dst, src: v))
                return Option.some(value: dst)
            }
            let src_int = stage1_hir.body_kind_equal(src_kind, Stage1HirBodyKind.hbk_int)
            let src_float = stage1_hir.body_kind_equal(src_kind, Stage1HirBodyKind.hbk_float)
            let tgt_int = stage1_hir.body_kind_equal(target_kind, Stage1HirBodyKind.hbk_int)
            let tgt_float = stage1_hir.body_kind_equal(target_kind, Stage1HirBodyKind.hbk_float)
            if src_int and tgt_float then {
                let dst = hl_new_value(ctx, Stage1MirKind.mk_float)
                hl_emit_at(ctx, Stage1MirInstr.mi_convert(
                    dst: dst, src: v, op: Stage1MirConvertOp.mc_int_to_float))
                return Option.some(value: dst)
            }
            if src_float and tgt_int then {
                let dst = hl_new_value(ctx, Stage1MirKind.mk_int)
                hl_emit_at(ctx, Stage1MirInstr.mi_convert(
                    dst: dst, src: v, op: Stage1MirConvertOp.mc_float_to_int))
                return Option.some(value: dst)
            }
            hl_fail_ctx(ctx, e.he_pos,
                "unsupported `as` cast from `" + stage1_hir.body_kind_text(src_kind)
                + "` to `" + stage1_hir.body_kind_text(target_kind)
                + "` (MIR supports same-kind scalar casts and int/float conversions)")
            return Option.none
        }
        Stage1HirExprDesc.he_is(value: value, target_type: _ty, target_kind: target_kind) => {
            // Evaluate the subject for side effects, then fold the scalar type
            // test statically: MIR values carry a fixed static kind.
            let _subject = hl_lower_expr(ctx, value)
            let mutable same = false
            if stage1_hir.body_kind_equal(value.he_kind, target_kind) then {
                same = true
            }
            let dst = hl_new_value(ctx, Stage1MirKind.mk_bool)
            hl_emit_at(ctx, Stage1MirInstr.mi_const_bool(dst: dst, value: same))
            return Option.some(value: dst)
        }
        Stage1HirExprDesc.he_call(name: name, args: args) => {
            when hl_find_function(ctx.hlc_functions, name) is {
                Option.none => {
                    hl_fail_ctx(ctx, e.he_pos, "call to unknown function `" + name + "`")
                }
                Option.some(value: callee) => {
                    let ret_body_kind = stage1_hir.body_kind_of_ret_option(callee.hf_ret)
                    let n = callee.hf_params.length()
                    let mutable arg_values: [integer] = []
                    let mutable i = 0
                    while i < args.length() {
                        let av = hl_expect_value(ctx, args[i].he_pos,
                            hl_lower_expr(ctx, args[i]),
                            "argument " + string(i) + " to `" + name + "`")
                        arg_values.push(av)
                        i += 1
                    }
                    while i < n {
                        let mutable earlier: [Option<integer>] = []
                        let mutable k = 0
                        while k < i {
                            earlier.push(Option.some(value: arg_values[k]))
                            k += 1
                        }
                        let dv = hl_lower_param_default(ctx, callee, name, e.he_pos, i, earlier)
                        arg_values.push(dv)
                        i += 1
                    }
                    if stage1_hir.body_kind_equal(ret_body_kind, Stage1HirBodyKind.hbk_unit) then {
                        hl_emit_at(ctx, Stage1MirInstr.mi_call(
                            dst: Option.none, callee: name, args: arg_values))
                        return Option.none
                    }
                    let ret_kind = hl_mir_value_kind(ctx, e.he_pos, ret_body_kind)
                    let dst = hl_new_value(ctx, ret_kind)
                    hl_emit_at(ctx, Stage1MirInstr.mi_call(
                        dst: Option.some(value: dst), callee: name, args: arg_values))
                    return Option.some(value: dst)
                }
            }
            return Option.none
        }
        Stage1HirExprDesc.he_call_args(name: name, args: args) => {
            when hl_find_function(ctx.hlc_functions, name) is {
                Option.none => {
                    hl_fail_ctx(ctx, e.he_pos, "call to unknown function `" + name + "`")
                }
                Option.some(value: callee) => {
                    let n = callee.hf_params.length()
                    let mutable arg_slots: [Option<integer>] = []
                    let mutable k = 0
                    while k < n {
                        arg_slots.push(Option.none)
                        k += 1
                    }
                    let mutable next_pos = 0
                    let mutable saw_named = false
                    let mutable ai = 0
                    while ai < args.length() {
                        let arg = args[ai]
                        let mutable idx = 0
                        when arg.hca_name is {
                            Option.none => {
                                if saw_named then {
                                    hl_fail_ctx(ctx, arg.hca_value.he_pos,
                                        "positional arguments must come before named arguments")
                                }
                                if next_pos >= n then {
                                    hl_fail_ctx(ctx, arg.hca_value.he_pos,
                                        "too many arguments for call to `" + name + "`")
                                }
                                idx = next_pos
                                next_pos = next_pos + 1
                            }
                            Option.some(value: pname) => {
                                saw_named = true
                                when hl_find_param_index(callee, pname) is {
                                    Option.some(value: found) => { idx = found }
                                    Option.none => {
                                        hl_fail_ctx(ctx, arg.hca_value.he_pos,
                                            "call to `" + name
                                            + "` has no parameter named `" + pname + "`")
                                    }
                                }
                            }
                        }
                        when arg_slots[idx] is {
                            Option.some(value: _prev) => {
                                hl_fail_ctx(ctx, arg.hca_value.he_pos,
                                    "the argument for `" + callee.hf_params[idx].hp_name
                                    + "` of `" + name + "` is given more than once")
                            }
                            Option.none => { }
                        }
                        let av = hl_expect_value(ctx, arg.hca_value.he_pos,
                            hl_lower_expr(ctx, arg.hca_value),
                            "argument `" + callee.hf_params[idx].hp_name
                            + "` to `" + name + "`")
                        arg_slots[idx] = Option.some(value: av)
                        ai += 1
                    }
                    let mutable arg_values: [integer] = []
                    let mutable pi = 0
                    while pi < n {
                        when arg_slots[pi] is {
                            Option.some(value: v) => { arg_values.push(v) }
                            Option.none => {
                                let dv = hl_lower_param_default(
                                    ctx, callee, name, e.he_pos, pi, arg_slots)
                                arg_slots[pi] = Option.some(value: dv)
                                arg_values.push(dv)
                            }
                        }
                        pi += 1
                    }
                    let ret_body_kind = stage1_hir.body_kind_of_ret_option(callee.hf_ret)
                    if stage1_hir.body_kind_equal(ret_body_kind, Stage1HirBodyKind.hbk_unit) then {
                        hl_emit_at(ctx, Stage1MirInstr.mi_call(
                            dst: Option.none, callee: name, args: arg_values))
                        return Option.none
                    }
                    let ret_kind = hl_mir_value_kind(ctx, e.he_pos, ret_body_kind)
                    let dst = hl_new_value(ctx, ret_kind)
                    hl_emit_at(ctx, Stage1MirInstr.mi_call(
                        dst: Option.some(value: dst), callee: name, args: arg_values))
                    return Option.some(value: dst)
                }
            }
            return Option.none
        }
    }
    return Option.none
}

// ---------------------------------------------------------------- statement lowering

function hl_lower_block(mutable ctx: Stage1HirLowerCtx, block: Stage1HirBlock) {
    hl_push_scope(ctx)
    let mutable i = 0
    while i < block.hblk_stmts.length() {
        hl_lower_stmt(ctx, block.hblk_stmts[i])
        i += 1
    }
    hl_pop_scope(ctx)
}

function hl_lower_while_stmt(
    mutable ctx: Stage1HirLowerCtx,
    label: Option<string>,
    cond: Stage1HirExpr,
    body: Stage1HirBlock) {
    let header_label = hl_new_label(ctx)
    let body_label = hl_new_label(ctx)
    let exit_label = hl_new_label(ctx)
    hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: header_label))
    let header_idx = hl_append_block_at(ctx, header_label)
    hl_switch_block(ctx, header_idx)
    let cond_val = hl_expect_value(ctx, cond.he_pos,
        hl_lower_expr(ctx, cond), "`while` condition")
    hl_terminate_at(ctx, Stage1MirTerminator.mt_jump_if_true(
        cond: cond_val, target: body_label, fallthrough: exit_label))
    let body_idx = hl_append_block_at(ctx, body_label)
    hl_switch_block(ctx, body_idx)
    hl_push_loop(ctx, label, exit_label, header_label, exit_label)
    hl_lower_block(ctx, body)
    hl_pop_loop(ctx)
    if hl_is_live(ctx) then {
        hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: header_label))
    }
    let exit_idx = hl_append_block_at(ctx, exit_label)
    hl_switch_block(ctx, exit_idx)
}

function hl_lower_loop_stmt(
    mutable ctx: Stage1HirLowerCtx,
    label: Option<string>,
    body: Stage1HirBlock) {
    let start_label = hl_new_label(ctx)
    let exit_label = hl_new_label(ctx)
    hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: start_label))
    let start_idx = hl_append_block_at(ctx, start_label)
    hl_switch_block(ctx, start_idx)
    hl_push_loop(ctx, label, exit_label, start_label, exit_label)
    let before = ctx.hlc_break_targets.length()
    hl_lower_block(ctx, body)
    hl_pop_loop(ctx)
    if hl_is_live(ctx) then {
        hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: start_label))
    }
    let mutable has_break = false
    let mutable bi = before
    while bi < ctx.hlc_break_targets.length() {
        if ctx.hlc_break_targets[bi] == exit_label then {
            has_break = true
        }
        bi += 1
    }
    if has_break then {
        let exit_idx = hl_append_block_at(ctx, exit_label)
        hl_switch_block(ctx, exit_idx)
    } else {
        ctx.hlc_cur = Option.none
    }
}

function hl_lower_for_stmt(
    mutable ctx: Stage1HirLowerCtx,
    label: Option<string>,
    pos: Stage1AstPos,
    bindings: [Stage1HirLocal],
    iterable: Stage1HirForIterable,
    body: Stage1HirBlock) {
    let mutable start_opt: Option<Stage1HirExpr> = Option.none
    let mutable stop_opt: Option<Stage1HirExpr> = Option.none
    let mutable inclusive = false
    when iterable is {
        Stage1HirForIterable.hfi_range(start: start, stop: stop, inclusive: inc) => {
            start_opt = Option.some(value: start)
            stop_opt = Option.some(value: stop)
            inclusive = inc
        }
        Stage1HirForIterable.hfi_expr(value: _e) => { }
    }
    when start_opt is {
        Option.none => {
            hl_fail_ctx(ctx, pos,
                "`for` loop iterable is not a scalar integer range; only `start until stop` or `start through stop` ranges are supported by MIR lowering")
        }
        Option.some(value: _s) => { }
    }
    if bindings.length() < 1 or bindings.length() > 2 then {
        hl_fail_ctx(ctx, pos, "a `for` loop has one or two binding names")
    }
    let start_expr = hl_expect_option_expr(ctx, pos, start_opt, "`for` range start")
    let stop_expr = hl_expect_option_expr(ctx, pos, stop_opt, "`for` range stop")
    let start_val = hl_expect_value(ctx, start_expr.he_pos,
        hl_lower_expr(ctx, start_expr), "`for` range start")
    let stop_val = hl_expect_value(ctx, stop_expr.he_pos,
        hl_lower_expr(ctx, stop_expr), "`for` range stop")
    let value_slot = hl_new_value(ctx, Stage1MirKind.mk_int)
    hl_emit_at(ctx, Stage1MirInstr.mi_copy(dst: value_slot, src: start_val))
    let mutable count_slot = -1
    if bindings.length() == 2 then {
        count_slot = hl_new_value(ctx, Stage1MirKind.mk_int)
        hl_emit_at(ctx, Stage1MirInstr.mi_const_int(dst: count_slot, value: 0))
    }
    let cond_label = hl_new_label(ctx)
    let body_label = hl_new_label(ctx)
    let incr_label = hl_new_label(ctx)
    let end_label = hl_new_label(ctx)
    hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: cond_label))
    let cond_idx = hl_append_block_at(ctx, cond_label)
    hl_switch_block(ctx, cond_idx)
    let cmp = hl_new_value(ctx, Stage1MirKind.mk_bool)
    let mutable cmp_op = Stage1MirBinaryOp.mb_lt
    if inclusive then {
        cmp_op = Stage1MirBinaryOp.mb_le
    }
    hl_emit_at(ctx, Stage1MirInstr.mi_binary(
        dst: cmp, op: cmp_op, left: value_slot, right: stop_val))
    hl_terminate_at(ctx, Stage1MirTerminator.mt_jump_if_true(
        cond: cmp, target: body_label, fallthrough: end_label))
    let body_idx = hl_append_block_at(ctx, body_label)
    hl_switch_block(ctx, body_idx)
    hl_push_loop(ctx, label, end_label, incr_label, end_label)
    let before_continue = ctx.hlc_continue_targets.length()
    hl_push_scope(ctx)
    if bindings.length() == 1 then {
        if bindings[0].hl_name != "_" then {
            hl_declare(ctx, bindings[0].hl_name, value_slot, Stage1MirKind.mk_int, false)
        }
    } else {
        if bindings[0].hl_name != "_" then {
            hl_declare(ctx, bindings[0].hl_name, count_slot, Stage1MirKind.mk_int, false)
        }
        if bindings[1].hl_name != "_" then {
            hl_declare(ctx, bindings[1].hl_name, value_slot, Stage1MirKind.mk_int, false)
        }
    }
    hl_lower_block(ctx, body)
    hl_pop_scope(ctx)
    hl_pop_loop(ctx)
    let mutable incr_reachable = false
    if hl_is_live(ctx) then {
        incr_reachable = true
        hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: incr_label))
    }
    let mutable ci = before_continue
    while ci < ctx.hlc_continue_targets.length() {
        if ctx.hlc_continue_targets[ci] == incr_label then {
            incr_reachable = true
        }
        ci += 1
    }
    if incr_reachable then {
        let incr_idx = hl_append_block_at(ctx, incr_label)
        hl_switch_block(ctx, incr_idx)
        if inclusive then {
            let eq = hl_new_value(ctx, Stage1MirKind.mk_bool)
            hl_emit_at(ctx, Stage1MirInstr.mi_binary(
                dst: eq, op: Stage1MirBinaryOp.mb_eq, left: value_slot, right: stop_val))
            let incr_body_label = hl_new_label(ctx)
            hl_terminate_at(ctx, Stage1MirTerminator.mt_jump_if_true(
                cond: eq, target: end_label, fallthrough: incr_body_label))
            let incr_body_idx = hl_append_block_at(ctx, incr_body_label)
            hl_switch_block(ctx, incr_body_idx)
        }
        let one = hl_new_value(ctx, Stage1MirKind.mk_int)
        hl_emit_at(ctx, Stage1MirInstr.mi_const_int(dst: one, value: 1))
        let t = hl_new_value(ctx, Stage1MirKind.mk_int)
        hl_emit_at(ctx, Stage1MirInstr.mi_binary(
            dst: t, op: Stage1MirBinaryOp.mb_add, left: value_slot, right: one))
        hl_emit_at(ctx, Stage1MirInstr.mi_copy(dst: value_slot, src: t))
        if count_slot >= 0 then {
            let one2 = hl_new_value(ctx, Stage1MirKind.mk_int)
            hl_emit_at(ctx, Stage1MirInstr.mi_const_int(dst: one2, value: 1))
            let t2 = hl_new_value(ctx, Stage1MirKind.mk_int)
            hl_emit_at(ctx, Stage1MirInstr.mi_binary(
                dst: t2, op: Stage1MirBinaryOp.mb_add, left: count_slot, right: one2))
            hl_emit_at(ctx, Stage1MirInstr.mi_copy(dst: count_slot, src: t2))
        }
        hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: cond_label))
    }
    let end_idx = hl_append_block_at(ctx, end_label)
    hl_switch_block(ctx, end_idx)
}

function hl_lower_stmt(mutable ctx: Stage1HirLowerCtx, stmt: Stage1HirStmt) {
    if not hl_is_live(ctx) then {
        return
    }
    when stmt.hs_desc is {
        Stage1HirStmtDesc.hs_let(local: local, value: value) => {
            let dst_kind = hl_mir_value_kind(ctx, stmt.hs_pos, local.hl_kind)
            let v = hl_expect_value(ctx, value.he_pos,
                hl_lower_expr(ctx, value), "initializer for `" + local.hl_name + "`")
            let slot = hl_new_value(ctx, dst_kind)
            hl_emit_at(ctx, Stage1MirInstr.mi_copy(dst: slot, src: v))
            hl_declare(ctx, local.hl_name, slot, dst_kind, local.hl_mutable)
        }
        Stage1HirStmtDesc.hs_assign(target: target, op: op, value: value) => {
            let mutable target_name = ""
            let mutable target_is_var = false
            when target.he_desc is {
                Stage1HirExprDesc.he_var(name: n) => {
                    target_name = n
                    target_is_var = true
                }
                _ => { }
            }
            if not target_is_var then {
                hl_fail_ctx(ctx, stmt.hs_pos, "assignment target must be a variable")
            }
            let mutable target_slot = -1
            when hl_lookup(ctx, target_name) is {
                Option.some(value: b) => {
                    if not b.hlb_mutable then {
                        hl_fail_ctx(ctx, stmt.hs_pos,
                            "cannot assign to `" + target_name
                            + "` because it is not declared with `let mutable`")
                    }
                    target_slot = b.hlb_value
                }
                Option.none => {
                    hl_fail_ctx(ctx, stmt.hs_pos,
                        "undefined variable `" + target_name + "` in assignment")
                }
            }
            let v = hl_expect_value(ctx, value.he_pos,
                hl_lower_expr(ctx, value), "assignment value for `" + target_name + "`")
            if op == "=" then {
                hl_emit_at(ctx, Stage1MirInstr.mi_copy(dst: target_slot, src: v))
            } else {
                let bop_text = hl_binop_of_assign(op)
                if bop_text == "" then {
                    hl_fail_ctx(ctx, stmt.hs_pos,
                        "unsupported assignment operator `" + op + "`")
                }
                when hl_mir_binary_op(bop_text) is {
                    Option.none => {
                        hl_fail_ctx(ctx, stmt.hs_pos,
                            "unsupported assignment operator `" + op + "`")
                    }
                    Option.some(value: bop) => {
                        hl_emit_at(ctx, Stage1MirInstr.mi_binary(
                            dst: target_slot, op: bop, left: target_slot, right: v))
                    }
                }
            }
        }
        Stage1HirStmtDesc.hs_expr(value: value) => {
            let _ignored = hl_lower_expr(ctx, value)
        }
        Stage1HirStmtDesc.hs_if(cond: cond, then_block: then_block, else_block: else_block) => {
            let cond_val = hl_expect_value(ctx, cond.he_pos,
                hl_lower_expr(ctx, cond), "`if` condition")
            let then_label = hl_new_label(ctx)
            let else_label = hl_new_label(ctx)
            let join_label = hl_new_label(ctx)
            let mutable false_target = join_label
            let mutable has_else = false
            when else_block is {
                Option.some(value: _eb) => {
                    has_else = true
                    false_target = else_label
                }
                Option.none => { }
            }
            hl_terminate_at(ctx, Stage1MirTerminator.mt_jump_if_true(
                cond: cond_val, target: then_label, fallthrough: false_target))
            let then_idx = hl_append_block_at(ctx, then_label)
            hl_switch_block(ctx, then_idx)
            hl_lower_block(ctx, then_block)
            let mutable then_falls = false
            if hl_is_live(ctx) then {
                then_falls = true
                hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: join_label))
            }
            let mutable else_falls = false
            when else_block is {
                Option.some(value: eb) => {
                    let else_idx = hl_append_block_at(ctx, else_label)
                    hl_switch_block(ctx, else_idx)
                    hl_lower_block(ctx, eb)
                    if hl_is_live(ctx) then {
                        else_falls = true
                        hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: join_label))
                    }
                }
                Option.none => {
                    else_falls = true
                }
            }
            let mutable join_needed = then_falls or else_falls
            if not has_else then {
                join_needed = true
            }
            if join_needed then {
                let join_idx = hl_append_block_at(ctx, join_label)
                hl_switch_block(ctx, join_idx)
            }
        }
        Stage1HirStmtDesc.hs_while(cond: cond, body: body) => {
            hl_lower_while_stmt(ctx, Option.none, cond, body)
        }
        Stage1HirStmtDesc.hs_loop(body: body) => {
            hl_lower_loop_stmt(ctx, Option.none, body)
        }
        Stage1HirStmtDesc.hs_for(bindings: bindings, iterable: iterable, body: body) => {
            hl_lower_for_stmt(ctx, Option.none, stmt.hs_pos, bindings, iterable, body)
        }
        Stage1HirStmtDesc.hs_labeled(label: label, inner: inner) => {
            when inner.hs_desc is {
                Stage1HirStmtDesc.hs_while(cond: cond, body: body) => {
                    hl_lower_while_stmt(ctx, Option.some(value: label), cond, body)
                }
                Stage1HirStmtDesc.hs_loop(body: body) => {
                    hl_lower_loop_stmt(ctx, Option.some(value: label), body)
                }
                Stage1HirStmtDesc.hs_for(bindings: bindings, iterable: iterable, body: body) => {
                    hl_lower_for_stmt(ctx, Option.some(value: label), inner.hs_pos,
                        bindings, iterable, body)
                }
                _ => {
                    hl_fail_ctx(ctx, stmt.hs_pos,
                        "typed body label must be attached to a `while`, `loop`, or `for` statement")
                }
            }
        }
        Stage1HirStmtDesc.hs_break(label: label) => {
            let lc = hl_find_loop(ctx, stmt.hs_pos, label)
            ctx.hlc_break_targets.push(lc.hll_id)
            hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: lc.hll_break_label))
        }
        Stage1HirStmtDesc.hs_continue(label: label) => {
            let lc = hl_find_loop(ctx, stmt.hs_pos, label)
            ctx.hlc_continue_targets.push(lc.hll_continue_label)
            hl_terminate_at(ctx, Stage1MirTerminator.mt_jump(target: lc.hll_continue_label))
        }
        Stage1HirStmtDesc.hs_return(value: value) => {
            when value is {
                Option.none => {
                    if not stage1_mir.kind_is_unit(ctx.hlc_ret_kind) then {
                        hl_fail_ctx(ctx, stmt.hs_pos,
                            "return without a value in a function returning `"
                            + stage1_mir.kind_text(ctx.hlc_ret_kind) + "`")
                    }
                    hl_terminate_at(ctx, Stage1MirTerminator.mt_return(value: Option.none))
                }
                Option.some(value: e) => {
                    if stage1_mir.kind_is_unit(ctx.hlc_ret_kind) then {
                        let r = hl_lower_expr(ctx, e)
                        when r is {
                            Option.some(value: _v) => {
                                hl_fail_ctx(ctx, stmt.hs_pos,
                                    "return value in a unit function must have kind unit, got `"
                                    + stage1_hir.body_kind_text(e.he_kind) + "`")
                            }
                            Option.none => { }
                        }
                        hl_terminate_at(ctx, Stage1MirTerminator.mt_return(value: Option.none))
                    } else {
                        let rk = hl_mir_value_kind(ctx, e.he_pos, e.he_kind)
                        if stage1_mir.kind_code(rk) != stage1_mir.kind_code(ctx.hlc_ret_kind) then {
                            hl_fail_ctx(ctx, stmt.hs_pos,
                                "return kind `" + stage1_hir.body_kind_text(e.he_kind)
                                + "` does not match function return kind `"
                                + stage1_mir.kind_text(ctx.hlc_ret_kind) + "`")
                        }
                        let rv = hl_expect_value(ctx, e.he_pos,
                            hl_lower_expr(ctx, e), "return value")
                        hl_terminate_at(ctx, Stage1MirTerminator.mt_return(
                            value: Option.some(value: rv)))
                    }
                }
            }
        }
        Stage1HirStmtDesc.hs_block(body: body) => {
            hl_lower_block(ctx, body)
        }
    }
}

// ---------------------------------------------------------------- function/program lowering

function hl_new_mir_func(
    mutable prog: Stage1MirProgram,
    fn: Stage1HirFunction,
    param_names: [string],
    param_kinds: [Stage1MirKind],
    ret_kind: Stage1MirKind) -> Stage1MirFunc {
    when stage1_mir.new_func(prog, fn.hf_name, param_names, param_kinds, ret_kind) is {
        Result.ok(value: func) => { return func }
        Result.error(problem: e) => {
            hl_fail_at(fn.hf_name, fn.hf_pos,
                "MIR function creation failed: " + stage1_mir.error_text(e))
        }
    }
    return Stage1MirFunc(
        mf_name: "",
        mf_params: [],
        mf_values: [],
        mf_blocks: [],
        mf_ret_kind: Stage1MirKind.mk_unit)
}

function hl_append_func_block(
    fn: Stage1HirFunction,
    mutable func: Stage1MirFunc,
    label: integer) -> integer {
    when stage1_mir.append_block(func, label) is {
        Result.ok(value: index) => { return index }
        Result.error(problem: e) => {
            hl_fail_at(fn.hf_name, fn.hf_pos,
                "MIR block creation failed: " + stage1_mir.error_text(e))
        }
    }
    return -1
}

function hl_lower_function(
    mutable prog: Stage1MirProgram,
    program: Stage1HirProgram,
    fn: Stage1HirFunction) -> Stage1MirFunc {
    let body = hl_function_typed_body(fn)
    let mutable param_names: [string] = []
    let mutable param_kinds: [Stage1MirKind] = []
    let mutable i = 0
    while i < fn.hf_params.length() {
        let p = fn.hf_params[i]
        let pk = stage1_hir.body_kind_of_typ(p.hp_type)
        if not hl_body_kind_is_mir_value(pk) then {
            hl_fail_at(fn.hf_name, p.hp_pos,
                "parameter `" + p.hp_name + "` has kind `"
                + stage1_hir.body_kind_text(pk)
                + "` which is not supported by MIR")
        }
        param_names.push(p.hp_name)
        param_kinds.push(hl_mir_kind_of_body_kind(pk))
        i += 1
    }
    let ret_body_kind = stage1_hir.body_kind_of_ret_option(fn.hf_ret)
    if not hl_body_kind_is_supported_return(ret_body_kind) then {
        hl_fail_at(fn.hf_name, fn.hf_pos,
            "return kind `" + stage1_hir.body_kind_text(ret_body_kind)
            + "` is not supported by MIR")
    }
    let ret_kind = hl_mir_kind_of_body_kind(ret_body_kind)
    let mutable func = hl_new_mir_func(prog, fn, param_names, param_kinds, ret_kind)
    let entry_idx = hl_append_func_block(fn, func, 0)
    let mutable param_bindings: [Stage1HirLowerBinding] = []
    i = 0
    while i < fn.hf_params.length() {
        let p = fn.hf_params[i]
        let pk = stage1_hir.body_kind_of_typ(p.hp_type)
        param_bindings.push(Stage1HirLowerBinding(
            hlb_name: p.hp_name,
            hlb_value: i,
            hlb_kind: hl_mir_kind_of_body_kind(pk),
            hlb_mutable: p.hp_mutable))
        i += 1
    }
    let mutable scopes: [Stage1HirLowerScope] = []
    scopes.push(Stage1HirLowerScope(hls_bindings: param_bindings))
    let mutable ctx = Stage1HirLowerCtx(
        hlc_func: func,
        hlc_fname: fn.hf_name,
        hlc_functions: program.hh_functions,
        hlc_scopes: scopes,
        hlc_loops: [],
        hlc_break_targets: [],
        hlc_continue_targets: [],
        hlc_cur: Option.some(value: entry_idx),
        hlc_next_label: 1,
        hlc_ret_kind: ret_kind)
    hl_lower_block(ctx, Stage1HirBlock(hblk_stmts: body.htb_stmts))
    if hl_is_live(ctx) then {
        if stage1_mir.kind_is_unit(ret_kind) then {
            hl_terminate_at(ctx, Stage1MirTerminator.mt_return(value: Option.none))
        } else {
            hl_fail_ctx(ctx, fn.hf_pos,
                "function may fall through without returning a value of kind `"
                + stage1_mir.kind_text(ret_kind) + "`")
        }
    }
    return ctx.hlc_func
}

function hl_main_name(program: Stage1HirProgram) -> string {
    let mutable i = 0
    while i < program.hh_functions.length() {
        let fn = program.hh_functions[i]
        if fn.hf_name == "main" and not fn.hf_is_method then {
            return "main"
        }
        i += 1
    }
    return ""
}

function stage1_hir_lower_lower_program_or_throw(program: Stage1HirProgram) -> Stage1MirProgram {
    when stage1_hir.verify_program(program) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            throw Stage1HirLowerError(
                message: "invalid HIR input: " + stage1_hir.error_text(e),
                function_name: "",
                line: e.line,
                column: e.column)
        }
    }
    let mutable i = 0
    while i < program.hh_functions.length() {
        hl_preflight_function(program.hh_functions, program.hh_functions[i])
        i += 1
    }
    hl_preflight_program_declarations(program)
    let mutable prog = stage1_mir.new_program(hl_main_name(program))
    i = 0
    while i < program.hh_functions.length() {
        let _fn = hl_lower_function(prog, program, program.hh_functions[i])
        i += 1
    }
    when stage1_mir.verify_program(prog) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            throw Stage1HirLowerError(
                message: "lowered MIR failed verification: " + stage1_mir.error_text(e),
                function_name: "",
                line: 0,
                column: 0)
        }
    }
    return prog
}

function stage1_hir_lower_lower_program(program: Stage1HirProgram) -> Result<Stage1MirProgram, Stage1HirLowerError> {
    try {
        let prog = stage1_hir_lower_lower_program_or_throw(program)
        return Result.ok(value: prog)
    } catch err: Stage1HirLowerError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1HirLowerError(
        message: "unreachable",
        function_name: "",
        line: 0,
        column: 0))
}
