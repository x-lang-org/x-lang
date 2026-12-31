// X stage1 self-hosting compiler: explicit HIR (checked declaration/type layer)
// (module stage1_hir)
//
// Pipeline position (frozen architecture: HIR -> MIR -> LIR -> XIR -> backend):
// stage1_interface_check validates the loaded AST and stage1_lower currently
// consumes Stage1AstProgram directly.  This module makes the intermediate HIR
// explicit at declaration/type level so lowering and later passes can consume
// a stable, verified table instead of re-collecting metadata from raw AST.
//
// What HIR captures (all converted deterministically from Stage1AstProgram):
//   - module name; explicit import declarations (path, explicit alias, resolved
//     alias using lower's path-suffix rule); loader-produced module import
//     tables, constant-module map, declaration exports, module exports/symbols;
//   - top-level function table in lowering order: top-level functions in
//     declaration order, then record methods with table key `Record#method`
//     (owner_record = Some(Record)); each entry carries declared name, type
//     parameters, `where` constraints, params (name, AST type annotation,
//     derived scalar kind, default AST expression, mutability, self flag,
//     position), return AST type annotation, derived return scalar kind, naked
//     flag, export flag, module tag, capture count, wrapped AST body and the
//     typed/fallback body representation (`hf_body_repr`);
//   - globals table for top-level `constant` declarations (name, optional AST
//     type annotation, derived scalar kind, AST initializer expression);
//   - record metadata: name, sequential type id, type params, where, fields
//     (name, AST type annotation, derived kind, position), method table keys,
//     export flag;
//   - choice metadata: name, sequential type id, type params, where, variants
//     (name, dense variant id = index, fields with annotations/kinds), export
//     flag; fieldless-variant choices are the language's enum form;
//   - interfaces (name, type params, where, method signatures with params,
//     annotations, kinds), aliases, newtypes, and top-level global asm;
//   - position metadata for every declaration/signature node.
//
// Typed HIR bodies (added on top of the declaration/type layer):
//   Every function carries `hf_body_repr : Stage1HirBody` alongside the legacy
//   `hf_body : Stage1HirAstBody` wrapper (which still holds the original AST
//   statements for compatibility and for fallback).  `hf_body_repr` is either
//     * `hb_typed(body)` - a verified, explicitly typed body for the scalar
//       subset described below; or
//     * `hb_raw_ast(reason, stmts)` - the original AST statements with an
//       explicit reason marker explaining why typed conversion did not apply.
//   Conversion never silently drops a function: unsupported constructs abort
//   typed conversion for that whole function and leave `hb_raw_ast`.
//
// Typed body subset (deliberately narrow; everything else is `hb_raw_ast`):
//   - Signature: every parameter and the return annotation (missing return
//     annotation means `unit`) must be a basic type whose body kind is known:
//     integer -> int, float -> float, boolean -> bool, character -> char,
//     string -> string, unit -> unit.  Methods / `self` parameters, naked
//     functions and non-basic annotations fall back.  Parameter defaults are
//     converted to typed expressions (`hdf_typed`) when their expression is in
//     the typed subset; a default for parameter i may reference only earlier
//     parameters 0..i-1.  Defaults that cannot be converted leave the whole
//     function in `hb_raw_ast` with the conversion failure reason, and
//     non-basic/method/naked signatures keep their defaults as `hdf_raw`.
//   - Statements: `let` with a name binding and either no/`any` (infer)
//     annotation or a basic annotation; assignment to a variable with `=`, `+=`, `-=`, `*=`,
//     `/=`, `%=`, `&=`, `|=`, `^=`, `<<=`, `>>=`; expression statements;
//     `if`/`else`; `while`; `loop`; scalar integer `for` loops over
//     `start until stop` / `start through stop` ranges with one or two
//     immutable int bindings (binding locals live in `htb_locals`; `_` is
//     allowed as a discard name); labeled `while`/`loop`/`for` (represented as
//     `hs_labeled(label, inner)` around the loop statement); `break` and
//     `continue` with an optional label; `return` (with or without a value);
//     nested blocks.
//   - Expressions: integer, boolean, float-bits (`math.to_bits`), character,
//     non-interpolated string and unit literals; variable reads; unary `-`,
//     `+`, `~`, `not`; binary arithmetic (`+ - * / %` on matching int/float),
//     comparisons (`== !=` on matching int/float/bool/char; `< <= > >=` on
//     matching int/float/char), bitwise (`& | ^ << >>` on int), `and`/`or`
//     (on bool); `is`/`as` whose target is a basic scalar int/float/bool/char;
//     calls to known module functions whose signature is basic and has no
//     self/naked flags, with positional arguments (`he_call`) or
//     named/mixed arguments (`he_call_args`).  Named calls keep source order
//     and labels in HIR; the verifier resolves them to parameters (positional
//     arguments must precede named ones, each parameter is given once, and
//     every parameter must be supplied unless it has a typed default).
//     Omitted trailing positional arguments and omitted named arguments use
//     the callee's typed defaults; lowerings evaluate supplied arguments in
//     source order and then omitted defaults in parameter order.
//   - String concatenation and string comparisons/ordering are valid X but
//     outside this scalar subset, so they fall back to `hb_raw_ast`.  Global
//     constant reads, bare function references, builtin/imported calls,
//     record/choice/list/map/tuple/closure/channel/asm constructs, `when`,
//     `try`, `throw`, and assignment to index/member targets all fall back.
//     A `for` loop whose iterable is not a range fails conversion with
//     `hbr_unsupported_iterable` (raw fallback) when the iterable expression is
//     itself outside the typed subset; a convertible non-range iterable is
//     represented as `hfi_expr` and rejected by the verifier.  Non-int range
//     bounds are rejected by the verifier.  `break`/`continue` convert to
//     typed statements instead of falling back; the verifier rejects them
//     outside a loop or with an unknown label, and rejects `hs_labeled` unless
//     it wraps `hs_while`, `hs_loop`, or `hs_for`.
//   - Valid typed bodies use only known kinds; the verifier rejects unknown
//     kinds (`hbk_unknown`).  An undefined variable in converted source is
//     deliberately kept as a typed `he_var` with unknown kind so the verifier
//     reports it at its position instead of silently falling back.
//   - `Stage1HirStmtDesc.hs_block` and the verifier/dump support for it exist
//     for completeness of the block representation; X has no standalone block
//     statement, so conversion only emits blocks for `if`/`while`/`loop`/`for`
//     bodies and the top-level statement sequence.
//   - Conversion mode: `stage1_hir_from_ast` / `stage1_hir_build_from_ast`
//     use fallback mode (unsupported functions become `hb_raw_ast`).
//     `stage1_hir_from_ast_with_mode(program, hbm_typed_strict)` instead
//     returns a `Stage1HirError` at the function position when typed
//     conversion is unsupported.  The mode is documented, not implicit.
//
// What HIR deliberately does NOT do (honest scope limits):
//   - Lowering lives in stage1_hir_lower (HIR -> MIR scalar subset).
//     `hf_body` always keeps the original AST statements; `hf_body_repr` is an
//     additional verified representation.
//   - The verifier does not re-run interface implementation checks.  Typed
//     body verification is local to the module function table: calls resolve
//     only to functions in `hh_functions` (no builtins/imports) and variable
//     reads resolve only to parameters and `let` locals (no globals).
//   - Return coverage is not checked: a typed body may fall through without a
//     `return`; only explicit `return` kind consistency is verified.
//   - Global initializers remain untyped AST expressions (globals are not part
//     of the typed body subset).  Defaults on raw-body functions stay raw AST
//     when the signature or default expression is outside the typed subset.
//   - Type annotations stay as Stage1AstTyp source annotations; aliases and
//     newtypes are listed in their own tables and are NOT expanded/normalized.
//   - Declaration-level scalar kinds are derived only from top-level basic
//     annotations: integer -> hk_int, float -> hk_float, boolean -> hk_bool,
//     character -> hk_char.  Everything else (string, unit, lists, maps,
//     tuples, functions, channels, records, choices, aliases, newtypes,
//     generic type parameters, `_`/infer, `Self`/`any`) is hk_unknown.  This
//     matches stage1_lower_scalar_kind_of_typ / XIR scalar kinds.
//     Stage1AstProgram has no semantic type table or inferred expression
//     types, so unannotated constants remain hk_unknown (lower infers their
//     types later).  Typed bodies use the richer Stage1HirBodyKind which also
//     tracks basic string and unit values; `string`/`unit` still map back to
//     hk_unknown at declaration scalar-kind level.
//   - Capture info is not present in Stage1AstFuncDecl; nested anonymous
//     functions and their captures stay inside the AST body.  Every HIR
//     function/method therefore records hf_capture_count = 0.
//   - Module-qualified named types (`mod.Type`) and `Self`/`any` are accepted
//     by the verifier without resolution; unqualified named types must be
//     declared in the program (record/choice/alias/newtype/interface), be a
//     type parameter in scope, or be one of the compiler's external runtime
//     types `StringBuilder` / `Bytes`.  The verifier does not resolve
//     imported module type symbols or expand aliases.
//   - Loader-produced module_imports / constant_modules / decl_exports /
//     module_exports / module_symbols tables are copied verbatim and dumped,
//     but the verifier does not re-check their contents.
//
// Public API:
//   stage1_hir_scalar_kind_of_typ(ty) -> Stage1HirScalarKind
//   stage1_hir_scalar_kind_of_option_typ(opt) -> Stage1HirScalarKind
//   stage1_hir_scalar_kind_text(kind) -> string
//   stage1_hir_body_kind_of_typ(ty) -> Stage1HirBodyKind
//   stage1_hir_body_kind_of_option_typ(opt) -> Stage1HirBodyKind
//   stage1_hir_body_kind_text(kind) -> string
//   stage1_hir_raw_body_reason_text(reason) -> string
//   stage1_hir_function_has_typed_body(fn) -> boolean
//   stage1_hir_import_alias(path) -> string
//   stage1_hir_choice_is_enum(choice) -> boolean
//   stage1_hir_function_return_type(fn) -> Stage1AstTyp   (missing -> unit)
//   stage1_hir_from_ast(program) -> Result<Stage1HirProgram, Stage1HirError>
//   stage1_hir_from_ast_with_mode(program, mode)
//       -> Result<Stage1HirProgram, Stage1HirError>
//   stage1_hir_from_ast_or_throw(program) -> Stage1HirProgram
//   stage1_hir_build_from_ast(program) -> Stage1HirProgram  (build only)
//   stage1_hir_verify_program(program) -> Result<unit, Stage1HirError>
//   stage1_hir_verify_program_or_throw(program)
//   stage1_hir_find_function(program, name) -> Option<Stage1HirFunction>
//   stage1_hir_find_method_function(program, record_name, method_name)
//       -> Option<Stage1HirFunction>
//   stage1_hir_find_global(program, name) -> Option<Stage1HirGlobal>
//   stage1_hir_find_record(program, name) -> Option<Stage1HirRecord>
//   stage1_hir_find_choice(program, name) -> Option<Stage1HirChoice>
//   stage1_hir_find_alias(program, name) -> Option<Stage1HirAlias>
//   stage1_hir_find_newtype(program, name) -> Option<Stage1HirNewtype>
//   stage1_hir_find_interface(program, name) -> Option<Stage1HirInterface>
//   stage1_hir_find_import(program, alias) -> Option<Stage1HirImport>
//   stage1_hir_dump_expr(expr) -> string
//   stage1_hir_dump_typed_body(body) -> string
//   stage1_hir_dump_function(fn) -> string
//   stage1_hir_dump_program(program) -> string
//   stage1_hir_error_text(err) -> string
//
// Verifier checks (returns Result.error or throws Stage1HirError with 1-based
// line/column; positionless errors use line 0):
//   - module/import metadata: non-empty paths/aliases, explicit/derived alias
//     consistency, unique resolved import aliases;
//   - unique declaration names in one module namespace across top-level
//     functions, globals, records, choices, interfaces, aliases and newtypes
//     (mirrors lower's decl_names), plus unique function table keys;
//   - record/choice type ids non-negative, unique and dense 0..N-1 across the
//     combined record/choice table (mirrors lower's sequential type_ids);
//     choice variant ids equal their index;
//   - duplicate field/variant/method/parameter names and type parameters;
//   - malformed `where` clauses (unknown parameter, duplicate constraint,
//     `infer` bound) and interface `self` placement;
//   - dangling references: record method lists vs function table, method
//     owner records vs record table, function method flags vs owners,
//     unqualified named type annotations vs declared type names/type
//     parameters (plus external `StringBuilder`/`Bytes`), arity of declared
//     named types, unknown `basic` type names, bad channel directions,
//     negative array lengths;
//   - kind/type consistency for every param, return, field and global:
//     stored kind must equal the scalar kind derived from its annotation;
//   - non-negative capture counts;
//   - body representation: `hb_raw_ast` statement count matches the legacy
//     wrapped AST body; typed bodies require known basic param/return kinds,
//     match `hf_params` names/mutability/kinds/annotations, reject `self`,
//     methods and naked functions, enforce unique local ids in traversal order
//     and check the `htb_locals` summary matches the `let` statements and
//     `for` loop bindings;
//   - parameter defaults: `hdf_typed` defaults are verified in the scope of
//     the earlier parameters 0..i-1 and must match the parameter kind; typed
//     bodies reject `hdf_raw` defaults; raw-body functions may keep `hdf_raw`
//     defaults;
//   - typed expressions/statements: variables resolve in lexical scope
//     (parameters + preceding `let`s + enclosing `for` bindings, shadowing
//     allowed only in inner blocks, duplicate same-block `let` rejected),
//     literal/operator/`is`/`as` kinds match their rules (scalar-only
//     binary/unary ops, bool conditions, scalar cast targets), assignments
//     target mutable variables with compatible kinds, `return` matches the
//     function return kind, and calls resolve to known functions with matching
//     argument and result kinds.  Positional calls may omit trailing
//     parameters only when they have typed defaults; named calls
//     (`he_call_args`) additionally require positional arguments before named
//     ones, a known parameter name, no duplicate argument for a parameter,
//     every non-defaulted parameter supplied, and matching kinds per resolved
//     parameter;
//   - loops: `hs_labeled` must wrap `hs_while`, `hs_loop`, or `hs_for` with a
//     non-empty label; `hs_while` conditions must be bool; `hs_for` requires
//     one or two immutable int bindings and an `hfi_range` with int start/stop
//     (`hfi_expr` iterables are rejected); `break`/`continue` require an
//     enclosing loop (innermost for unlabeled; innermost matching label for
//     labeled) and unknown labels are rejected at the statement position.

module stage1_hir

import errors
import math
import stage1_ast

// ---------------------------------------------------------------- scalar kinds

// Scalar slot classification for lowering: matches stage1_xir's
// Stage1XirScalarKind (integer/float/boolean/character; everything else is
// unknown).  Derived only from AST `basic` type annotations.
choice Stage1HirScalarKind {
    hk_unknown,
    hk_int,
    hk_float,
    hk_bool,
    hk_char,
}

// Value kinds used by typed HIR bodies.  They extend the declaration-level
// scalar kinds with the two other basic X types (`string`, `unit`) so typed
// literals/locals/returns can be checked precisely.  Every kind used inside a
// typed body must be known (not hbk_unknown).
choice Stage1HirBodyKind {
    hbk_unknown,
    hbk_int,
    hbk_float,
    hbk_bool,
    hbk_char,
    hbk_string,
    hbk_unit,
}

// Why a function body stayed in wrapped AST form instead of typed HIR.
choice Stage1HirRawBodyReason {
    hbr_not_converted,
    hbr_non_basic_signature,
    hbr_self_or_method,
    hbr_default_param,
    hbr_naked_function,
    hbr_unsupported_stmt,
    hbr_unsupported_expr,
    hbr_unsupported_binding,
    hbr_unsupported_annotation,
    hbr_unsupported_call,
    hbr_unsupported_assign,
    hbr_global_reference,
    hbr_function_reference,
    hbr_string_concat,
    hbr_string_op,
    hbr_unsupported_cast,
    hbr_unsupported_literal,
    hbr_unsupported_iterable,
}

// Typed-body conversion mode.  Fallback keeps unsupported functions as
// `hb_raw_ast`; strict returns a conversion error instead.
choice Stage1HirBodyMode {
    hbm_typed_fallback,
    hbm_typed_strict,
}

// ---------------------------------------------------------------- HIR model

record Stage1HirImport {
    hi_path: string,
    hi_alias: Option<string>,
    hi_resolved_alias: string,
    hi_pos: Stage1AstPos,
}

record Stage1HirImportBinding {
    hib_alias: string,
    hib_path: string,
}

record Stage1HirModuleImport {
    hmi_module: string,
    hmi_bindings: [Stage1HirImportBinding],
}

record Stage1HirConstantModule {
    hcm_constant: string,
    hcm_module: string,
}

record Stage1HirModuleExports {
    hme_module: string,
    hme_exports: [string],
}

record Stage1HirModuleSymbols {
    hms_module: string,
    hms_symbols: [string],
}

// Top-level `constant` declaration (the AST's only global declaration form;
// lowered to XIR globals with global_kinds).  hg_value is an untyped AST
// initializer expression; HIR does not type or normalize it.
record Stage1HirGlobal {
    hg_name: string,
    hg_type: Option<Stage1AstTyp>,
    hg_kind: Stage1HirScalarKind,
    hg_value: Stage1AstExpr,
    hg_pos: Stage1AstPos,
}

// Wrapper for a function/method body that HIR deliberately keeps in AST form.
// Invariant: produced only from a program that passed interface checking;
// the body has NOT been type-checked or normalized into typed HIR expressions.
// Lowering must still perform its normal expression analysis and type
// inference over these statements.
record Stage1HirAstBody {
    hab_stmts: [Stage1AstStmt],
}

// A parameter or `let` binding in a typed body.  Parameters have ids
// 0..P-1 in signature order; `let` locals have consecutive ids P..P+L-1 in
// statement traversal order.  `hl_type` is the effective annotation: a basic
// type for annotated params/locals, or None for inferred `let`s.
record Stage1HirLocal {
    hl_id: integer,
    hl_name: string,
    hl_kind: Stage1HirBodyKind,
    hl_type: Option<Stage1AstTyp>,
    hl_mutable: boolean,
    hl_is_param: boolean,
    hl_pos: Stage1AstPos,
}

record Stage1HirExpr {
    he_desc: Stage1HirExprDesc,
    he_kind: Stage1HirBodyKind,
    he_pos: Stage1AstPos,
}

// One argument of a named/mixed call (`he_call_args`).  `hca_name` is None
// for positional arguments and Some(parameter name) for named arguments.
record Stage1HirCallArg {
    hca_name: Option<string>,
    hca_value: Stage1HirExpr,
}

choice Stage1HirExprDesc {
    he_int_lit(value: integer),
    he_bool_lit(value: boolean),
    he_float_bits(bits: integer),
    he_char_lit(value: integer),
    he_string_lit(value: string),
    he_unit_lit,
    he_var(name: string),
    he_unary(op: string, operand: Stage1HirExpr),
    he_binary(op: string, left: Stage1HirExpr, right: Stage1HirExpr),
    he_as(value: Stage1HirExpr, target_type: Stage1AstTyp, target_kind: Stage1HirBodyKind),
    he_is(value: Stage1HirExpr, target_type: Stage1AstTyp, target_kind: Stage1HirBodyKind),
    he_call(name: string, args: [Stage1HirExpr]),
    he_call_args(name: string, args: [Stage1HirCallArg]),
}

// Iterable of a typed `for` loop.  Only integer scalar ranges
// (`start until stop` / `start through stop`) fit the typed scalar subset;
// any other iterable is represented as `hfi_expr` and rejected by the
// verifier (or fails conversion with `hbr_unsupported_iterable`).
choice Stage1HirForIterable {
    hfi_range(start: Stage1HirExpr, stop: Stage1HirExpr, inclusive: boolean),
    hfi_expr(value: Stage1HirExpr),
}

// Parameter default value.  `hdf_raw` keeps the original AST expression for
// functions whose bodies stay raw (methods/naked/non-basic signatures) or
// whose defaults were not converted; `hdf_typed` holds a typed expression
// that may reference only earlier parameters.
choice Stage1HirDefault {
    hdf_raw(expr: Stage1AstExpr),
    hdf_typed(expr: Stage1HirExpr),
}

record Stage1HirStmt {
    hs_desc: Stage1HirStmtDesc,
    hs_pos: Stage1AstPos,
}

choice Stage1HirStmtDesc {
    hs_let(local: Stage1HirLocal, value: Stage1HirExpr),
    hs_assign(target: Stage1HirExpr, op: string, value: Stage1HirExpr),
    hs_expr(value: Stage1HirExpr),
    hs_if(cond: Stage1HirExpr, then_block: Stage1HirBlock, else_block: Option<Stage1HirBlock>),
    hs_while(cond: Stage1HirExpr, body: Stage1HirBlock),
    hs_loop(body: Stage1HirBlock),
    hs_for(bindings: [Stage1HirLocal], iterable: Stage1HirForIterable, body: Stage1HirBlock),
    hs_labeled(label: string, inner: Stage1HirStmt),
    hs_break(label: Option<string>),
    hs_continue(label: Option<string>),
    hs_return(value: Option<Stage1HirExpr>),
    hs_block(body: Stage1HirBlock),
}

record Stage1HirBlock {
    hblk_stmts: [Stage1HirStmt],
}

record Stage1HirTypedBody {
    htb_params: [Stage1HirLocal],
    htb_locals: [Stage1HirLocal],
    htb_stmts: [Stage1HirStmt],
}

// Representation of a function body: either typed HIR or the original wrapped
// AST statements with an explicit reason marker.  `hf_body` always keeps the
// original AST statements as well, so lowering/tests can still inspect them.
choice Stage1HirBody {
    hb_typed(body: Stage1HirTypedBody),
    hb_raw_ast(reason: Stage1HirRawBodyReason, stmts: Stage1HirAstBody),
}

record Stage1HirParam {
    hp_name: string,
    hp_type: Stage1AstTyp,
    hp_kind: Stage1HirScalarKind,
    hp_default: Option<Stage1HirDefault>,
    hp_mutable: boolean,
    hp_self: boolean,
    hp_pos: Stage1AstPos,
}

record Stage1HirFunction {
    hf_name: string,
    hf_declared_name: string,
    hf_owner_record: Option<string>,
    hf_is_method: boolean,
    hf_type_params: [string],
    hf_where: [Stage1AstWhereConstraint],
    hf_params: [Stage1HirParam],
    hf_ret: Option<Stage1AstTyp>,
    hf_ret_kind: Stage1HirScalarKind,
    hf_naked: boolean,
    hf_export: boolean,
    hf_module: Option<string>,
    hf_capture_count: integer,
    hf_body: Stage1HirAstBody,
    hf_body_repr: Stage1HirBody,
    hf_pos: Stage1AstPos,
}

record Stage1HirField {
    hfld_name: string,
    hfld_type: Stage1AstTyp,
    hfld_kind: Stage1HirScalarKind,
    hfld_pos: Stage1AstPos,
}

record Stage1HirRecord {
    hr_name: string,
    hr_id: integer,
    hr_type_params: [string],
    hr_where: [Stage1AstWhereConstraint],
    hr_fields: [Stage1HirField],
    hr_method_names: [string],
    hr_export: boolean,
    hr_pos: Stage1AstPos,
}

record Stage1HirVariant {
    hv_name: string,
    hv_id: integer,
    hv_fields: [Stage1HirField],
    hv_pos: Stage1AstPos,
}

record Stage1HirChoice {
    hc_name: string,
    hc_id: integer,
    hc_type_params: [string],
    hc_where: [Stage1AstWhereConstraint],
    hc_variants: [Stage1HirVariant],
    hc_export: boolean,
    hc_pos: Stage1AstPos,
}

record Stage1HirInterfaceMethod {
    him_name: string,
    him_type_params: [string],
    him_where: [Stage1AstWhereConstraint],
    him_params: [Stage1HirParam],
    him_ret: Option<Stage1AstTyp>,
    him_ret_kind: Stage1HirScalarKind,
    him_pos: Stage1AstPos,
}

record Stage1HirInterface {
    hi_name: string,
    hi_type_params: [string],
    hi_where: [Stage1AstWhereConstraint],
    hi_methods: [Stage1HirInterfaceMethod],
    hi_export: boolean,
    hi_pos: Stage1AstPos,
}

record Stage1HirAlias {
    ha_name: string,
    ha_type_params: [string],
    ha_target: Stage1AstTyp,
    ha_pos: Stage1AstPos,
}

record Stage1HirNewtype {
    hn_name: string,
    hn_type_params: [string],
    hn_target: Stage1AstTyp,
    hn_pos: Stage1AstPos,
}

record Stage1HirGlobalAsm {
    hga_template: string,
    hga_pos: Stage1AstPos,
}

record Stage1HirProgram {
    hh_module_name: Option<string>,
    hh_imports: [Stage1HirImport],
    hh_module_imports: [Stage1HirModuleImport],
    hh_constant_modules: [Stage1HirConstantModule],
    hh_decl_exports: [string],
    hh_module_exports: [Stage1HirModuleExports],
    hh_module_symbols: [Stage1HirModuleSymbols],
    hh_globals: [Stage1HirGlobal],
    hh_functions: [Stage1HirFunction],
    hh_records: [Stage1HirRecord],
    hh_choices: [Stage1HirChoice],
    hh_interfaces: [Stage1HirInterface],
    hh_aliases: [Stage1HirAlias],
    hh_newtypes: [Stage1HirNewtype],
    hh_global_asm: [Stage1HirGlobalAsm],
}

// ---------------------------------------------------------------- error helpers

record Stage1HirError {
    message: string,
    line: integer,
    column: integer,
}

function stage1_hir_fail(pos: Stage1AstPos, message: string) {
    throw Stage1HirError(message: message, line: pos.line, column: pos.column)
}

function stage1_hir_fail_at(line: integer, column: integer, message: string) {
    throw Stage1HirError(message: message, line: line, column: column)
}

function stage1_hir_error_text(err: Stage1HirError) -> string {
    if err.line >= 1 then {
        return string(err.line) + ":" + string(err.column) + ": " + err.message
    }
    return err.message
}

// ---------------------------------------------------------------- small helpers

function stage1_hir_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_hir_list_contains_string(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_hir_string_contains_char(text: string, ch: character) -> boolean {
    let mutable i = 0
    while i < text.length() {
        if text[i] == ch then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_hir_concat_strings(a: [string], b: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < a.length() {
        out.push(a[i])
        i += 1
    }
    i = 0
    while i < b.length() {
        out.push(b[i])
        i += 1
    }
    return out
}

function stage1_hir_bool_list(count: integer, initial: boolean) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < count {
        out.push(initial)
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- scalar kinds

function stage1_hir_is_basic_type_name(name: string) -> boolean {
    return (name == "integer" or name == "float" or name == "boolean"
        or name == "character" or name == "string" or name == "unit")
}

// Runtime/prelude type names accepted without a declaration in the program:
// `StringBuilder` is lower's string-builder builtin type and `Bytes` is the
// runtime byte-sequence type used by stdlib bytes/filesystem modules.  They
// are non-generic and resolved dynamically by lowering/codegen.
function stage1_hir_is_external_type_name(name: string) -> boolean {
    return name == "StringBuilder" or name == "Bytes"
}

function stage1_hir_scalar_kind_of_type_name(name: string) -> Stage1HirScalarKind {
    if name == "integer" then {
        return Stage1HirScalarKind.hk_int
    }
    if name == "float" then {
        return Stage1HirScalarKind.hk_float
    }
    if name == "boolean" then {
        return Stage1HirScalarKind.hk_bool
    }
    if name == "character" then {
        return Stage1HirScalarKind.hk_char
    }
    return Stage1HirScalarKind.hk_unknown
}

function stage1_hir_scalar_kind_of_typ(ty: Stage1AstTyp) -> Stage1HirScalarKind {
    when ty is {
        Stage1AstTyp.basic(name: n) => {
            return stage1_hir_scalar_kind_of_type_name(n)
        }
        _ => {
            return Stage1HirScalarKind.hk_unknown
        }
    }
    return Stage1HirScalarKind.hk_unknown
}

function stage1_hir_scalar_kind_of_option_typ(ty: Option<Stage1AstTyp>) -> Stage1HirScalarKind {
    when ty is {
        Option.some(value: t) => {
            return stage1_hir_scalar_kind_of_typ(t)
        }
        Option.none => {
            return Stage1HirScalarKind.hk_unknown
        }
    }
    return Stage1HirScalarKind.hk_unknown
}

function stage1_hir_scalar_kind_text(kind: Stage1HirScalarKind) -> string {
    when kind is {
        Stage1HirScalarKind.hk_unknown => { return "unknown" }
        Stage1HirScalarKind.hk_int => { return "int" }
        Stage1HirScalarKind.hk_float => { return "float" }
        Stage1HirScalarKind.hk_bool => { return "bool" }
        Stage1HirScalarKind.hk_char => { return "char" }
    }
    return "unknown"
}

function stage1_hir_scalar_kind_equal(a: Stage1HirScalarKind, b: Stage1HirScalarKind) -> boolean {
    return stage1_hir_scalar_kind_text(a) == stage1_hir_scalar_kind_text(b)
}

// ---------------------------------------------------------------- body kinds

function stage1_hir_body_kind_of_type_name(name: string) -> Stage1HirBodyKind {
    if name == "integer" then {
        return Stage1HirBodyKind.hbk_int
    }
    if name == "float" then {
        return Stage1HirBodyKind.hbk_float
    }
    if name == "boolean" then {
        return Stage1HirBodyKind.hbk_bool
    }
    if name == "character" then {
        return Stage1HirBodyKind.hbk_char
    }
    if name == "string" then {
        return Stage1HirBodyKind.hbk_string
    }
    if name == "unit" then {
        return Stage1HirBodyKind.hbk_unit
    }
    return Stage1HirBodyKind.hbk_unknown
}

function stage1_hir_body_kind_of_typ(ty: Stage1AstTyp) -> Stage1HirBodyKind {
    when ty is {
        Stage1AstTyp.basic(name: n) => {
            return stage1_hir_body_kind_of_type_name(n)
        }
        _ => {
            return Stage1HirBodyKind.hbk_unknown
        }
    }
    return Stage1HirBodyKind.hbk_unknown
}

function stage1_hir_body_kind_of_option_typ(ty: Option<Stage1AstTyp>) -> Stage1HirBodyKind {
    when ty is {
        Option.some(value: t) => {
            return stage1_hir_body_kind_of_typ(t)
        }
        Option.none => {
            return Stage1HirBodyKind.hbk_unknown
        }
    }
    return Stage1HirBodyKind.hbk_unknown
}

// Missing return annotation means `unit` in X; basic annotations map directly.
function stage1_hir_body_kind_of_ret_option(ty: Option<Stage1AstTyp>) -> Stage1HirBodyKind {
    when ty is {
        Option.some(value: t) => {
            return stage1_hir_body_kind_of_typ(t)
        }
        Option.none => {
            return Stage1HirBodyKind.hbk_unit
        }
    }
    return Stage1HirBodyKind.hbk_unit
}

function stage1_hir_body_kind_text(kind: Stage1HirBodyKind) -> string {
    when kind is {
        Stage1HirBodyKind.hbk_unknown => { return "unknown" }
        Stage1HirBodyKind.hbk_int => { return "int" }
        Stage1HirBodyKind.hbk_float => { return "float" }
        Stage1HirBodyKind.hbk_bool => { return "bool" }
        Stage1HirBodyKind.hbk_char => { return "char" }
        Stage1HirBodyKind.hbk_string => { return "string" }
        Stage1HirBodyKind.hbk_unit => { return "unit" }
    }
    return "unknown"
}

function stage1_hir_body_kind_equal(a: Stage1HirBodyKind, b: Stage1HirBodyKind) -> boolean {
    return stage1_hir_body_kind_text(a) == stage1_hir_body_kind_text(b)
}

function stage1_hir_body_kind_is_known(kind: Stage1HirBodyKind) -> boolean {
    when kind is {
        Stage1HirBodyKind.hbk_unknown => { return false }
        _ => { return true }
    }
    return false
}

function stage1_hir_body_kind_is_scalar(kind: Stage1HirBodyKind) -> boolean {
    when kind is {
        Stage1HirBodyKind.hbk_int => { return true }
        Stage1HirBodyKind.hbk_float => { return true }
        Stage1HirBodyKind.hbk_bool => { return true }
        Stage1HirBodyKind.hbk_char => { return true }
        _ => { return false }
    }
    return false
}

function stage1_hir_body_kind_is_numeric(kind: Stage1HirBodyKind) -> boolean {
    when kind is {
        Stage1HirBodyKind.hbk_int => { return true }
        Stage1HirBodyKind.hbk_float => { return true }
        _ => { return false }
    }
    return false
}

function stage1_hir_body_kind_is_ordered_scalar(kind: Stage1HirBodyKind) -> boolean {
    when kind is {
        Stage1HirBodyKind.hbk_int => { return true }
        Stage1HirBodyKind.hbk_float => { return true }
        Stage1HirBodyKind.hbk_char => { return true }
        _ => { return false }
    }
    return false
}

function stage1_hir_body_kind_is_string_or_unit(kind: Stage1HirBodyKind) -> boolean {
    when kind is {
        Stage1HirBodyKind.hbk_string => { return true }
        Stage1HirBodyKind.hbk_unit => { return true }
        _ => { return false }
    }
    return false
}

function stage1_hir_raw_body_reason_text(reason: Stage1HirRawBodyReason) -> string {
    when reason is {
        Stage1HirRawBodyReason.hbr_not_converted => { return "not_converted" }
        Stage1HirRawBodyReason.hbr_non_basic_signature => { return "non_basic_signature" }
        Stage1HirRawBodyReason.hbr_self_or_method => { return "self_or_method" }
        Stage1HirRawBodyReason.hbr_default_param => { return "default_param" }
        Stage1HirRawBodyReason.hbr_naked_function => { return "naked_function" }
        Stage1HirRawBodyReason.hbr_unsupported_stmt => { return "unsupported_stmt" }
        Stage1HirRawBodyReason.hbr_unsupported_expr => { return "unsupported_expr" }
        Stage1HirRawBodyReason.hbr_unsupported_binding => { return "unsupported_binding" }
        Stage1HirRawBodyReason.hbr_unsupported_annotation => { return "unsupported_annotation" }
        Stage1HirRawBodyReason.hbr_unsupported_call => { return "unsupported_call" }
        Stage1HirRawBodyReason.hbr_unsupported_assign => { return "unsupported_assign" }
        Stage1HirRawBodyReason.hbr_global_reference => { return "global_reference" }
        Stage1HirRawBodyReason.hbr_function_reference => { return "function_reference" }
        Stage1HirRawBodyReason.hbr_string_concat => { return "string_concat" }
        Stage1HirRawBodyReason.hbr_string_op => { return "string_op" }
        Stage1HirRawBodyReason.hbr_unsupported_cast => { return "unsupported_cast" }
        Stage1HirRawBodyReason.hbr_unsupported_literal => { return "unsupported_literal" }
        Stage1HirRawBodyReason.hbr_unsupported_iterable => { return "unsupported_iterable" }
    }
    return "unknown"
}

function stage1_hir_option_type_text(ty: Option<Stage1AstTyp>) -> string {
    when ty is {
        Option.some(value: t) => { return stage1_ast.type_text(t) }
        Option.none => { return "<none>" }
    }
    return "<none>"
}

function stage1_hir_function_has_typed_body(fn: Stage1HirFunction) -> boolean {
    when fn.hf_body_repr is {
        Stage1HirBody.hb_typed(body: _body) => { return true }
        Stage1HirBody.hb_raw_ast(reason: _reason, stmts: _stmts) => { return false }
    }
    return false
}

function stage1_hir_supported_assign_op(op: string) -> boolean {
    return (op == "=" or op == "+=" or op == "-=" or op == "*=" or op == "/=" or op == "%="
        or op == "&=" or op == "|=" or op == "^=" or op == "<<=" or op == ">>=")
}

function stage1_hir_is_equality_op(op: string) -> boolean {
    return op == "==" or op == "!="
}

function stage1_hir_is_ordered_op(op: string) -> boolean {
    return op == "<" or op == "<=" or op == ">" or op == ">="
}

function stage1_hir_is_comparison_op(op: string) -> boolean {
    return stage1_hir_is_equality_op(op) or stage1_hir_is_ordered_op(op)
}

function stage1_hir_is_arith_op(op: string) -> boolean {
    return op == "+" or op == "-" or op == "*" or op == "/" or op == "%"
}

function stage1_hir_is_bitwise_op(op: string) -> boolean {
    return op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>"
}

// Mirrors stage1_lower_import_alias: the implicit import alias is the final
// path segment after `/` (the whole path when there is no `/`, and `module`
// for an empty path).
function stage1_hir_import_alias(path: string) -> string {
    let len = path.length()
    let mutable idx = -1
    let mutable i = len - 1
    let mutable running = true
    while running and i >= 0 {
        if path[i] == '/' then {
            idx = i
            running = false
        }
        i -= 1
    }
    if idx + 1 < len then {
        return path[from idx + 1 until len]
    }
    if len == 0 then {
        return "module"
    }
    return path
}

// X has no separate `enum` declaration: choices whose variants carry no fields
// are the enum form.  True when every variant is fieldless (also true for an
// empty choice).
function stage1_hir_choice_is_enum(ch: Stage1HirChoice) -> boolean {
    let mutable i = 0
    while i < ch.hc_variants.length() {
        if ch.hc_variants[i].hv_fields.length() > 0 then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_hir_function_return_type(fn: Stage1HirFunction) -> Stage1AstTyp {
    when fn.hf_ret is {
        Option.some(value: t) => { return t }
        Option.none => { return Stage1AstTyp.basic(name: "unit") }
    }
    return Stage1AstTyp.basic(name: "unit")
}

// ---------------------------------------------------------------- AST conversion

function stage1_hir_param_of_ast(p: Stage1AstParam) -> Stage1HirParam {
    let mutable default_opt: Option<Stage1HirDefault> = Option.none
    when p.pdefault is {
        Option.some(value: d) => {
            default_opt = Option.some(value: Stage1HirDefault.hdf_raw(expr: d))
        }
        Option.none => { }
    }
    return Stage1HirParam(
        hp_name: p.pname,
        hp_type: p.ptype,
        hp_kind: stage1_hir_scalar_kind_of_typ(p.ptype),
        hp_default: default_opt,
        hp_mutable: p.pmutable,
        hp_self: p.pself,
        hp_pos: p.ppos)
}

function stage1_hir_params_of_ast(params: [Stage1AstParam]) -> [Stage1HirParam] {
    let mutable out: [Stage1HirParam] = []
    let mutable i = 0
    while i < params.length() {
        out.push(stage1_hir_param_of_ast(params[i]))
        i += 1
    }
    return out
}

function stage1_hir_field_of_ast(f: Stage1AstFieldDecl) -> Stage1HirField {
    return Stage1HirField(
        hfld_name: f.fld_name,
        hfld_type: f.fld_type,
        hfld_kind: stage1_hir_scalar_kind_of_typ(f.fld_type),
        hfld_pos: f.fld_pos)
}

function stage1_hir_fields_of_ast(fields: [Stage1AstFieldDecl]) -> [Stage1HirField] {
    let mutable out: [Stage1HirField] = []
    let mutable i = 0
    while i < fields.length() {
        out.push(stage1_hir_field_of_ast(fields[i]))
        i += 1
    }
    return out
}

function stage1_hir_body_of_ast(stmts: [Stage1AstStmt]) -> Stage1HirAstBody {
    return Stage1HirAstBody(hab_stmts: stmts)
}

function stage1_hir_find_function_in(
    functions: [Stage1HirFunction],
    name: string) -> Option<Stage1HirFunction> {
    let mutable i = 0
    while i < functions.length() {
        if functions[i].hf_name == name then {
            return Option.some(value: functions[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_function_of_ast(
    fd: Stage1AstFuncDecl,
    table_name: string,
    declared_name: string,
    owner_record: Option<string>) -> Stage1HirFunction {
    let body = stage1_hir_body_of_ast(fd.fbody)
    return Stage1HirFunction(
        hf_name: table_name,
        hf_declared_name: declared_name,
        hf_owner_record: owner_record,
        hf_is_method: fd.fmethod,
        hf_type_params: fd.ftype_params,
        hf_where: fd.fwhere,
        hf_params: stage1_hir_params_of_ast(fd.fparams),
        hf_ret: fd.fret,
        hf_ret_kind: stage1_hir_scalar_kind_of_option_typ(fd.fret),
        hf_naked: fd.fnaked,
        hf_export: fd.fexport,
        hf_module: fd.fmodule,
        hf_capture_count: 0,
        hf_body: body,
        hf_body_repr: Stage1HirBody.hb_raw_ast(
            reason: Stage1HirRawBodyReason.hbr_not_converted,
            stmts: body),
        hf_pos: fd.fpos)
}

function stage1_hir_function_with_body(fn: Stage1HirFunction, repr: Stage1HirBody) -> Stage1HirFunction {
    return Stage1HirFunction(
        hf_name: fn.hf_name,
        hf_declared_name: fn.hf_declared_name,
        hf_owner_record: fn.hf_owner_record,
        hf_is_method: fn.hf_is_method,
        hf_type_params: fn.hf_type_params,
        hf_where: fn.hf_where,
        hf_params: fn.hf_params,
        hf_ret: fn.hf_ret,
        hf_ret_kind: fn.hf_ret_kind,
        hf_naked: fn.hf_naked,
        hf_export: fn.hf_export,
        hf_module: fn.hf_module,
        hf_capture_count: fn.hf_capture_count,
        hf_body: fn.hf_body,
        hf_body_repr: repr,
        hf_pos: fn.hf_pos)
}

function stage1_hir_function_with_params(fn: Stage1HirFunction, params: [Stage1HirParam]) -> Stage1HirFunction {
    return Stage1HirFunction(
        hf_name: fn.hf_name,
        hf_declared_name: fn.hf_declared_name,
        hf_owner_record: fn.hf_owner_record,
        hf_is_method: fn.hf_is_method,
        hf_type_params: fn.hf_type_params,
        hf_where: fn.hf_where,
        hf_params: params,
        hf_ret: fn.hf_ret,
        hf_ret_kind: fn.hf_ret_kind,
        hf_naked: fn.hf_naked,
        hf_export: fn.hf_export,
        hf_module: fn.hf_module,
        hf_capture_count: fn.hf_capture_count,
        hf_body: fn.hf_body,
        hf_body_repr: fn.hf_body_repr,
        hf_pos: fn.hf_pos)
}

function stage1_hir_interface_method_of_ast(m: Stage1AstFuncDecl) -> Stage1HirInterfaceMethod {
    return Stage1HirInterfaceMethod(
        him_name: m.fname,
        him_type_params: m.ftype_params,
        him_where: m.fwhere,
        him_params: stage1_hir_params_of_ast(m.fparams),
        him_ret: m.fret,
        him_ret_kind: stage1_hir_scalar_kind_of_option_typ(m.fret),
        him_pos: m.fpos)
}

// ---------------------------------------------------------------- typed body conversion

record Stage1HirConvScope {
    hcs_items: [Stage1HirLocal],
}

record Stage1HirConvCtx {
    hcc_functions: [Stage1HirFunction],
    hcc_globals: {string: boolean},
    hcc_scopes: [Stage1HirConvScope],
    hcc_locals: [Stage1HirLocal],
    hcc_next_id: integer,
    hcc_unsupported: Option<Stage1HirRawBodyReason>,
}

function stage1_hir_conv_fail(mutable ctx: Stage1HirConvCtx, reason: Stage1HirRawBodyReason) {
    when ctx.hcc_unsupported is {
        Option.none => { ctx.hcc_unsupported = Option.some(value: reason) }
        Option.some(value: _existing) => { }
    }
}

function stage1_hir_conv_push_scope(mutable ctx: Stage1HirConvCtx) {
    let mutable items: [Stage1HirLocal] = []
    ctx.hcc_scopes.push(Stage1HirConvScope(hcs_items: items))
}

function stage1_hir_conv_pop_scope(mutable ctx: Stage1HirConvCtx) {
    if ctx.hcc_scopes.length() > 1 then {
        ctx.hcc_scopes.pop()
    }
}

function stage1_hir_conv_lookup(ctx: Stage1HirConvCtx, name: string) -> Option<Stage1HirLocal> {
    let mutable si = ctx.hcc_scopes.length() - 1
    while si >= 0 {
        let scope = ctx.hcc_scopes[si]
        let mutable ii = scope.hcs_items.length() - 1
        while ii >= 0 {
            let loc = scope.hcs_items[ii]
            if loc.hl_name == name then {
                return Option.some(value: loc)
            }
            ii -= 1
        }
        si -= 1
    }
    return Option.none
}

function stage1_hir_conv_declare(mutable ctx: Stage1HirConvCtx, local: Stage1HirLocal) {
    let mutable scope = ctx.hcc_scopes[ctx.hcc_scopes.length() - 1]
    scope.hcs_items.push(local)
}

function stage1_hir_conv_fresh_local(
    mutable ctx: Stage1HirConvCtx,
    name: string,
    kind: Stage1HirBodyKind,
    ty: Option<Stage1AstTyp>,
    is_mutable: boolean,
    pos: Stage1AstPos) -> Stage1HirLocal {
    let id = ctx.hcc_next_id
    ctx.hcc_next_id = id + 1
    return Stage1HirLocal(
        hl_id: id,
        hl_name: name,
        hl_kind: kind,
        hl_type: ty,
        hl_mutable: is_mutable,
        hl_is_param: false,
        hl_pos: pos)
}

function stage1_hir_signature_body_reason(fn: Stage1HirFunction) -> Option<Stage1HirRawBodyReason> {
    if fn.hf_naked then {
        return Option.some(value: Stage1HirRawBodyReason.hbr_naked_function)
    }
    if fn.hf_is_method then {
        return Option.some(value: Stage1HirRawBodyReason.hbr_self_or_method)
    }
    when fn.hf_owner_record is {
        Option.some(value: _owner) => {
            return Option.some(value: Stage1HirRawBodyReason.hbr_self_or_method)
        }
        Option.none => { }
    }
    let mutable i = 0
    while i < fn.hf_params.length() {
        let p = fn.hf_params[i]
        if p.hp_self then {
            return Option.some(value: Stage1HirRawBodyReason.hbr_self_or_method)
        }
        let k = stage1_hir_body_kind_of_typ(p.hp_type)
        if not stage1_hir_body_kind_is_known(k) then {
            return Option.some(value: Stage1HirRawBodyReason.hbr_non_basic_signature)
        }
        i += 1
    }
    let rk = stage1_hir_body_kind_of_ret_option(fn.hf_ret)
    if not stage1_hir_body_kind_is_known(rk) then {
        return Option.some(value: Stage1HirRawBodyReason.hbr_non_basic_signature)
    }
    return Option.none
}

function stage1_hir_conv_literal(
    mutable ctx: Stage1HirConvCtx,
    pos: Stage1AstPos,
    lit: Stage1AstLiteral) -> Option<Stage1HirExpr> {
    when lit is {
        Stage1AstLiteral.int_lit(value: n) => {
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_int_lit(value: n),
                he_kind: Stage1HirBodyKind.hbk_int,
                he_pos: pos))
        }
        Stage1AstLiteral.float_lit(value: f) => {
            let bits = math.to_bits(f)
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_float_bits(bits: bits),
                he_kind: Stage1HirBodyKind.hbk_float,
                he_pos: pos))
        }
        Stage1AstLiteral.bool_lit(value: b) => {
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_bool_lit(value: b),
                he_kind: Stage1HirBodyKind.hbk_bool,
                he_pos: pos))
        }
        Stage1AstLiteral.char_lit(value: c) => {
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_char_lit(value: c),
                he_kind: Stage1HirBodyKind.hbk_char,
                he_pos: pos))
        }
        Stage1AstLiteral.string_lit(fragments: fragments) => {
            let mutable out = new_string_builder()
            let mutable i = 0
            while i < fragments.length() {
                when fragments[i] is {
                    Stage1AstStrFrag.str_lit(text: text) => {
                        out.append(text)
                    }
                    Stage1AstStrFrag.str_interp(expr: _inner) => {
                        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_literal)
                        return Option.none
                    }
                }
                i += 1
            }
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_string_lit(value: out.to_string()),
                he_kind: Stage1HirBodyKind.hbk_string,
                he_pos: pos))
        }
        Stage1AstLiteral.raw_string_lit(value: s) => {
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_string_lit(value: s),
                he_kind: Stage1HirBodyKind.hbk_string,
                he_pos: pos))
        }
        Stage1AstLiteral.none_lit => {
            stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_literal)
            return Option.none
        }
    }
    return Option.none
}

function stage1_hir_conv_var(
    mutable ctx: Stage1HirConvCtx,
    pos: Stage1AstPos,
    name: string) -> Option<Stage1HirExpr> {
    when stage1_hir_conv_lookup(ctx, name) is {
        Option.some(value: loc) => {
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_var(name: name),
                he_kind: loc.hl_kind,
                he_pos: pos))
        }
        Option.none => { }
    }
    if name in ctx.hcc_globals then {
        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_global_reference)
        return Option.none
    }
    when stage1_hir_find_function_in(ctx.hcc_functions, name) is {
        Option.some(value: _fn) => {
            stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_function_reference)
            return Option.none
        }
        Option.none => { }
    }
    // Unknown name: keep a typed read with unknown kind so the verifier
    // reports the undefined variable at this source position.
    return Option.some(value: Stage1HirExpr(
        he_desc: Stage1HirExprDesc.he_var(name: name),
        he_kind: Stage1HirBodyKind.hbk_unknown,
        he_pos: pos))
}

function stage1_hir_conv_binary(
    mutable ctx: Stage1HirConvCtx,
    pos: Stage1AstPos,
    op: string,
    left_ast: Stage1AstExpr,
    right_ast: Stage1AstExpr) -> Option<Stage1HirExpr> {
    if op == "in" then {
        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_expr)
        return Option.none
    }
    when stage1_hir_conv_expr(ctx, left_ast) is {
        Option.none => { return Option.none }
        Option.some(value: left) => {
            when stage1_hir_conv_expr(ctx, right_ast) is {
                Option.none => { return Option.none }
                Option.some(value: right) => {
                    let lk = left.he_kind
                    let rk = right.he_kind
                    if (op == "+" and stage1_hir_body_kind_equal(lk, Stage1HirBodyKind.hbk_string)
                        and stage1_hir_body_kind_equal(rk, Stage1HirBodyKind.hbk_string)) then {
                        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_string_concat)
                        return Option.none
                    }
                    if (stage1_hir_is_comparison_op(op)
                        and (stage1_hir_body_kind_is_string_or_unit(lk)
                            or stage1_hir_body_kind_is_string_or_unit(rk))) then {
                        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_string_op)
                        return Option.none
                    }
                    let mutable kind = Stage1HirBodyKind.hbk_unknown
                    if op == "and" or op == "or" then {
                        kind = Stage1HirBodyKind.hbk_bool
                    } else if stage1_hir_is_comparison_op(op) then {
                        kind = Stage1HirBodyKind.hbk_bool
                    } else if stage1_hir_is_arith_op(op) then {
                        if (stage1_hir_body_kind_equal(lk, rk)
                            and stage1_hir_body_kind_is_numeric(lk)) then {
                            kind = lk
                        }
                    } else if stage1_hir_is_bitwise_op(op) then {
                        kind = Stage1HirBodyKind.hbk_int
                    } else {
                        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_expr)
                        return Option.none
                    }
                    return Option.some(value: Stage1HirExpr(
                        he_desc: Stage1HirExprDesc.he_binary(op: op, left: left, right: right),
                        he_kind: kind,
                        he_pos: pos))
                }
            }
        }
    }
    return Option.none
}

function stage1_hir_conv_type_test(
    mutable ctx: Stage1HirConvCtx,
    pos: Stage1AstPos,
    value_ast: Stage1AstExpr,
    ty: Stage1AstTyp,
    is_cast: boolean) -> Option<Stage1HirExpr> {
    let mutable target_kind = Stage1HirBodyKind.hbk_unknown
    let mutable target_ok = false
    when ty is {
        Stage1AstTyp.basic(name: n) => {
            let k = stage1_hir_body_kind_of_type_name(n)
            if stage1_hir_body_kind_is_scalar(k) then {
                target_kind = k
                target_ok = true
            }
        }
        _ => { }
    }
    if not target_ok then {
        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_cast)
        return Option.none
    }
    when stage1_hir_conv_expr(ctx, value_ast) is {
        Option.none => { return Option.none }
        Option.some(value: v) => {
            if is_cast then {
                return Option.some(value: Stage1HirExpr(
                    he_desc: Stage1HirExprDesc.he_as(
                        value: v, target_type: ty, target_kind: target_kind),
                    he_kind: target_kind,
                    he_pos: pos))
            }
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_is(
                    value: v, target_type: ty, target_kind: target_kind),
                he_kind: Stage1HirBodyKind.hbk_bool,
                he_pos: pos))
        }
    }
    return Option.none
}

function stage1_hir_conv_call(
    mutable ctx: Stage1HirConvCtx,
    pos: Stage1AstPos,
    callee: Stage1AstExpr,
    args: [Stage1AstCallArg]) -> Option<Stage1HirExpr> {
    let mutable callee_name = ""
    let mutable named_callee = false
    when callee.desc is {
        Stage1AstExprDesc.e_var(name: n) => {
            callee_name = n
            named_callee = true
        }
        _ => { }
    }
    if not named_callee then {
        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_call)
        return Option.none
    }
    when stage1_hir_find_function_in(ctx.hcc_functions, callee_name) is {
        Option.none => {
            stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_call)
            return Option.none
        }
        Option.some(value: callee_fn) => {
            when stage1_hir_signature_body_reason(callee_fn) is {
                Option.some(value: _reason) => {
                    stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_call)
                    return Option.none
                }
                Option.none => { }
            }
            let mutable converted: [Stage1HirCallArg] = []
            let mutable has_named = false
            let mutable i = 0
            while i < args.length() {
                let a = args[i]
                when a.arg_name is {
                    Option.some(value: _arg_name) => { has_named = true }
                    Option.none => { }
                }
                when stage1_hir_conv_expr(ctx, a.arg_value) is {
                    Option.none => { return Option.none }
                    Option.some(value: e) => {
                        converted.push(Stage1HirCallArg(
                            hca_name: a.arg_name,
                            hca_value: e))
                    }
                }
                i += 1
            }
            let rk = stage1_hir_body_kind_of_ret_option(callee_fn.hf_ret)
            if has_named then {
                return Option.some(value: Stage1HirExpr(
                    he_desc: Stage1HirExprDesc.he_call_args(
                        name: callee_name, args: converted),
                    he_kind: rk,
                    he_pos: pos))
            }
            let mutable positional: [Stage1HirExpr] = []
            i = 0
            while i < converted.length() {
                positional.push(converted[i].hca_value)
                i += 1
            }
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_call(name: callee_name, args: positional),
                he_kind: rk,
                he_pos: pos))
        }
    }
    return Option.none
}

function stage1_hir_conv_expr(mutable ctx: Stage1HirConvCtx, e: Stage1AstExpr) -> Option<Stage1HirExpr> {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => {
            return stage1_hir_conv_literal(ctx, e.pos, lit)
        }
        Stage1AstExprDesc.e_unit => {
            return Option.some(value: Stage1HirExpr(
                he_desc: Stage1HirExprDesc.he_unit_lit,
                he_kind: Stage1HirBodyKind.hbk_unit,
                he_pos: e.pos))
        }
        Stage1AstExprDesc.e_var(name: name) => {
            return stage1_hir_conv_var(ctx, e.pos, name)
        }
        Stage1AstExprDesc.e_unary(op: op, operand: operand_ast) => {
            when stage1_hir_conv_expr(ctx, operand_ast) is {
                Option.none => { return Option.none }
                Option.some(value: operand) => {
                    let mutable kind = Stage1HirBodyKind.hbk_unknown
                    if op == "not" then {
                        kind = Stage1HirBodyKind.hbk_bool
                    } else if op == "~" then {
                        kind = Stage1HirBodyKind.hbk_int
                    } else if op == "-" or op == "+" then {
                        kind = operand.he_kind
                    } else {
                        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_expr)
                        return Option.none
                    }
                    return Option.some(value: Stage1HirExpr(
                        he_desc: Stage1HirExprDesc.he_unary(op: op, operand: operand),
                        he_kind: kind,
                        he_pos: e.pos))
                }
            }
        }
        Stage1AstExprDesc.e_binary(op: op, left: left_ast, right: right_ast) => {
            return stage1_hir_conv_binary(ctx, e.pos, op, left_ast, right_ast)
        }
        Stage1AstExprDesc.e_is(value: v, ty: ty) => {
            return stage1_hir_conv_type_test(ctx, e.pos, v, ty, false)
        }
        Stage1AstExprDesc.e_as(value: v, ty: ty) => {
            return stage1_hir_conv_type_test(ctx, e.pos, v, ty, true)
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            return stage1_hir_conv_call(ctx, e.pos, callee, args)
        }
        _ => {
            stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_expr)
            return Option.none
        }
    }
    return Option.none
}

function stage1_hir_conv_stmts(
    mutable ctx: Stage1HirConvCtx,
    stmts: [Stage1AstStmt]) -> Option<[Stage1HirStmt]> {
    let mutable out: [Stage1HirStmt] = []
    let mutable i = 0
    while i < stmts.length() {
        when stage1_hir_conv_stmt(ctx, stmts[i]) is {
            Option.none => { return Option.none }
            Option.some(value: s) => { out.push(s) }
        }
        i += 1
    }
    return Option.some(value: out)
}

function stage1_hir_conv_while_stmt(
    mutable ctx: Stage1HirConvCtx,
    pos: Stage1AstPos,
    cond: Stage1AstExpr,
    body: [Stage1AstStmt]) -> Option<Stage1HirStmt> {
    when stage1_hir_conv_expr(ctx, cond) is {
        Option.none => { return Option.none }
        Option.some(value: cond_expr) => {
            stage1_hir_conv_push_scope(ctx)
            let body_opt = stage1_hir_conv_stmts(ctx, body)
            stage1_hir_conv_pop_scope(ctx)
            when body_opt is {
                Option.none => { return Option.none }
                Option.some(value: body_stmts) => {
                    return Option.some(value: Stage1HirStmt(
                        hs_desc: Stage1HirStmtDesc.hs_while(
                            cond: cond_expr,
                            body: Stage1HirBlock(hblk_stmts: body_stmts)),
                        hs_pos: pos))
                }
            }
        }
    }
    return Option.none
}

function stage1_hir_conv_loop_stmt(
    mutable ctx: Stage1HirConvCtx,
    pos: Stage1AstPos,
    body: [Stage1AstStmt]) -> Option<Stage1HirStmt> {
    stage1_hir_conv_push_scope(ctx)
    let body_opt = stage1_hir_conv_stmts(ctx, body)
    stage1_hir_conv_pop_scope(ctx)
    when body_opt is {
        Option.none => { return Option.none }
        Option.some(value: body_stmts) => {
            return Option.some(value: Stage1HirStmt(
                hs_desc: Stage1HirStmtDesc.hs_loop(
                    body: Stage1HirBlock(hblk_stmts: body_stmts)),
                hs_pos: pos))
        }
    }
    return Option.none
}

function stage1_hir_conv_for_stmt(
    mutable ctx: Stage1HirConvCtx,
    pos: Stage1AstPos,
    bindings: [string],
    iterable_ast: Stage1AstExpr,
    body: [Stage1AstStmt]) -> Option<Stage1HirStmt> {
    if bindings.length() < 1 or bindings.length() > 2 then {
        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_stmt)
        return Option.none
    }
    let mutable iterable_hir: Option<Stage1HirForIterable> = Option.none
    let mutable iterable_failed = false
    when iterable_ast.desc is {
        Stage1AstExprDesc.e_range(start: start_ast, stop: stop_ast, inclusive: inclusive) => {
            when stage1_hir_conv_expr(ctx, start_ast) is {
                Option.none => { iterable_failed = true }
                Option.some(value: start_expr) => {
                    when stage1_hir_conv_expr(ctx, stop_ast) is {
                        Option.none => { iterable_failed = true }
                        Option.some(value: stop_expr) => {
                            iterable_hir = Option.some(value: Stage1HirForIterable.hfi_range(
                                start: start_expr, stop: stop_expr, inclusive: inclusive))
                        }
                    }
                }
            }
        }
        _ => {
            // Try to convert a non-range iterable as a scalar expression so
            // the verifier can reject it precisely; if the iterable itself is
            // outside the typed expression subset, fall back with a dedicated
            // iterable reason.
            let saved_unsupported = ctx.hcc_unsupported
            ctx.hcc_unsupported = Option.none
            let expr_opt = stage1_hir_conv_expr(ctx, iterable_ast)
            ctx.hcc_unsupported = saved_unsupported
            when expr_opt is {
                Option.none => {
                    stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_iterable)
                    iterable_failed = true
                }
                Option.some(value: iterable_expr) => {
                    iterable_hir = Option.some(value: Stage1HirForIterable.hfi_expr(value: iterable_expr))
                }
            }
        }
    }
    if iterable_failed then {
        return Option.none
    }
    let int_ty = Stage1AstTyp.basic(name: "integer")
    let mutable binding_locals: [Stage1HirLocal] = []
    let mutable bi = 0
    while bi < bindings.length() {
        let loc = stage1_hir_conv_fresh_local(
            ctx, bindings[bi], Stage1HirBodyKind.hbk_int,
            Option.some(value: int_ty), false, pos)
        ctx.hcc_locals.push(loc)
        binding_locals.push(loc)
        bi += 1
    }
    stage1_hir_conv_push_scope(ctx)
    bi = 0
    while bi < binding_locals.length() {
        stage1_hir_conv_declare(ctx, binding_locals[bi])
        bi += 1
    }
    let body_opt = stage1_hir_conv_stmts(ctx, body)
    stage1_hir_conv_pop_scope(ctx)
    when body_opt is {
        Option.none => { return Option.none }
        Option.some(value: body_stmts) => {
            when iterable_hir is {
                Option.some(value: it) => {
                    return Option.some(value: Stage1HirStmt(
                        hs_desc: Stage1HirStmtDesc.hs_for(
                            bindings: binding_locals,
                            iterable: it,
                            body: Stage1HirBlock(hblk_stmts: body_stmts)),
                        hs_pos: pos))
                }
                Option.none => { return Option.none }
            }
        }
    }
    return Option.none
}

function stage1_hir_conv_stmt(mutable ctx: Stage1HirConvCtx, s: Stage1AstStmt) -> Option<Stage1HirStmt> {
    when s.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: is_mut, binding: binding, ty: ann, value: value) => {
            let mutable name = ""
            let mutable name_ok = false
            when binding is {
                Stage1AstBinding.b_name(name: n) => {
                    name = n
                    name_ok = true
                }
                _ => { }
            }
            if not name_ok then {
                stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_binding)
                return Option.none
            }
            let mutable declared: Option<Stage1HirBodyKind> = Option.none
            let mutable local_ty: Option<Stage1AstTyp> = Option.none
            let mutable ann_ok = true
            when ann is {
                Option.some(value: t) => {
                    when t is {
                        Stage1AstTyp.infer => { }
                        Stage1AstTyp.basic(name: n) => {
                            let k = stage1_hir_body_kind_of_type_name(n)
                            if stage1_hir_body_kind_is_known(k) then {
                                declared = Option.some(value: k)
                                local_ty = Option.some(value: t)
                            } else {
                                ann_ok = false
                            }
                        }
                        _ => { ann_ok = false }
                    }
                }
                Option.none => { }
            }
            if not ann_ok then {
                stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_annotation)
                return Option.none
            }
            when stage1_hir_conv_expr(ctx, value) is {
                Option.none => { return Option.none }
                Option.some(value: v) => {
                    let mutable kind = v.he_kind
                    when declared is {
                        Option.some(value: k) => { kind = k }
                        Option.none => { }
                    }
                    let local = stage1_hir_conv_fresh_local(
                        ctx, name, kind, local_ty, is_mut, s.pos)
                    ctx.hcc_locals.push(local)
                    stage1_hir_conv_declare(ctx, local)
                    return Option.some(value: Stage1HirStmt(
                        hs_desc: Stage1HirStmtDesc.hs_let(local: local, value: v),
                        hs_pos: s.pos))
                }
            }
        }
        Stage1AstStmtDesc.s_assign(target: target, op: op, value: value) => {
            let mutable target_is_var = false
            when target.desc is {
                Stage1AstExprDesc.e_var(name: _n) => { target_is_var = true }
                _ => { }
            }
            if not target_is_var then {
                stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_assign)
                return Option.none
            }
            if not stage1_hir_supported_assign_op(op) then {
                stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_assign)
                return Option.none
            }
            when stage1_hir_conv_expr(ctx, target) is {
                Option.none => { return Option.none }
                Option.some(value: target_expr) => {
                    if op == "+=" and stage1_hir_body_kind_equal(
                        target_expr.he_kind, Stage1HirBodyKind.hbk_string) then {
                        stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_string_concat)
                        return Option.none
                    }
                    when stage1_hir_conv_expr(ctx, value) is {
                        Option.none => { return Option.none }
                        Option.some(value: value_expr) => {
                            return Option.some(value: Stage1HirStmt(
                                hs_desc: Stage1HirStmtDesc.hs_assign(
                                    target: target_expr, op: op, value: value_expr),
                                hs_pos: s.pos))
                        }
                    }
                }
            }
        }
        Stage1AstStmtDesc.s_expr(value: value) => {
            when stage1_hir_conv_expr(ctx, value) is {
                Option.none => { return Option.none }
                Option.some(value: e) => {
                    return Option.some(value: Stage1HirStmt(
                        hs_desc: Stage1HirStmtDesc.hs_expr(value: e),
                        hs_pos: s.pos))
                }
            }
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            when stage1_hir_conv_expr(ctx, cond) is {
                Option.none => { return Option.none }
                Option.some(value: cond_expr) => {
                    stage1_hir_conv_push_scope(ctx)
                    let then_opt = stage1_hir_conv_stmts(ctx, then_block)
                    stage1_hir_conv_pop_scope(ctx)
                    when then_opt is {
                        Option.none => { return Option.none }
                        Option.some(value: then_stmts) => {
                            let mutable else_opt: Option<Stage1HirBlock> = Option.none
                            when else_block is {
                                Option.some(value: eb) => {
                                    stage1_hir_conv_push_scope(ctx)
                                    let eb_opt = stage1_hir_conv_stmts(ctx, eb)
                                    stage1_hir_conv_pop_scope(ctx)
                                    when eb_opt is {
                                        Option.none => { return Option.none }
                                        Option.some(value: eb_stmts) => {
                                            else_opt = Option.some(value: Stage1HirBlock(hblk_stmts: eb_stmts))
                                        }
                                    }
                                }
                                Option.none => { }
                            }
                            return Option.some(value: Stage1HirStmt(
                                hs_desc: Stage1HirStmtDesc.hs_if(
                                    cond: cond_expr,
                                    then_block: Stage1HirBlock(hblk_stmts: then_stmts),
                                    else_block: else_opt),
                                hs_pos: s.pos))
                        }
                    }
                }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            return stage1_hir_conv_while_stmt(ctx, s.pos, cond, body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            return stage1_hir_conv_loop_stmt(ctx, s.pos, body)
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            return stage1_hir_conv_for_stmt(ctx, s.pos, bindings, iterable, body)
        }
        Stage1AstStmtDesc.s_labeled(label: label, inner: inner) => {
            let mutable handled = false
            let mutable inner_opt: Option<Stage1HirStmt> = Option.none
            when inner.desc is {
                Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
                    handled = true
                    inner_opt = stage1_hir_conv_while_stmt(ctx, inner.pos, cond, body)
                }
                Stage1AstStmtDesc.s_loop(body: body) => {
                    handled = true
                    inner_opt = stage1_hir_conv_loop_stmt(ctx, inner.pos, body)
                }
                Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
                    handled = true
                    inner_opt = stage1_hir_conv_for_stmt(ctx, inner.pos, bindings, iterable, body)
                }
                _ => { }
            }
            if not handled then {
                stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_stmt)
                return Option.none
            }
            when inner_opt is {
                Option.none => { return Option.none }
                Option.some(value: inner_hir) => {
                    return Option.some(value: Stage1HirStmt(
                        hs_desc: Stage1HirStmtDesc.hs_labeled(
                            label: label, inner: inner_hir),
                        hs_pos: s.pos))
                }
            }
        }
        Stage1AstStmtDesc.s_break(label: label) => {
            return Option.some(value: Stage1HirStmt(
                hs_desc: Stage1HirStmtDesc.hs_break(label: label),
                hs_pos: s.pos))
        }
        Stage1AstStmtDesc.s_continue(label: label) => {
            return Option.some(value: Stage1HirStmt(
                hs_desc: Stage1HirStmtDesc.hs_continue(label: label),
                hs_pos: s.pos))
        }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.none => {
                    return Option.some(value: Stage1HirStmt(
                        hs_desc: Stage1HirStmtDesc.hs_return(value: Option.none),
                        hs_pos: s.pos))
                }
                Option.some(value: v) => {
                    when stage1_hir_conv_expr(ctx, v) is {
                        Option.none => { return Option.none }
                        Option.some(value: e) => {
                            return Option.some(value: Stage1HirStmt(
                                hs_desc: Stage1HirStmtDesc.hs_return(value: Option.some(value: e)),
                                hs_pos: s.pos))
                        }
                    }
                }
            }
        }
        _ => {
            stage1_hir_conv_fail(ctx, Stage1HirRawBodyReason.hbr_unsupported_stmt)
            return Option.none
        }
    }
    return Option.none
}

function stage1_hir_convert_function_body(
    fn: Stage1HirFunction,
    all_functions: [Stage1HirFunction],
    globals: {string: boolean}) -> Stage1HirBody {
    when stage1_hir_signature_body_reason(fn) is {
        Option.some(value: reason) => {
            return Stage1HirBody.hb_raw_ast(reason: reason, stmts: fn.hf_body)
        }
        Option.none => { }
    }
    let mutable params: [Stage1HirLocal] = []
    let mutable param_items: [Stage1HirLocal] = []
    let mutable i = 0
    while i < fn.hf_params.length() {
        let p = fn.hf_params[i]
        let kind = stage1_hir_body_kind_of_typ(p.hp_type)
        let loc = Stage1HirLocal(
            hl_id: i,
            hl_name: p.hp_name,
            hl_kind: kind,
            hl_type: Option.some(value: p.hp_type),
            hl_mutable: p.hp_mutable,
            hl_is_param: true,
            hl_pos: p.hp_pos)
        params.push(loc)
        param_items.push(loc)
        i += 1
    }
    let mutable scopes: [Stage1HirConvScope] = []
    scopes.push(Stage1HirConvScope(hcs_items: param_items))
    let mutable ctx = Stage1HirConvCtx(
        hcc_functions: all_functions,
        hcc_globals: globals,
        hcc_scopes: scopes,
        hcc_locals: [],
        hcc_next_id: fn.hf_params.length(),
        hcc_unsupported: Option.none)
    stage1_hir_conv_push_scope(ctx)
    let stmts_opt = stage1_hir_conv_stmts(ctx, fn.hf_body.hab_stmts)
    when stmts_opt is {
        Option.none => {
            let mutable reason = Stage1HirRawBodyReason.hbr_unsupported_stmt
            when ctx.hcc_unsupported is {
                Option.some(value: r) => { reason = r }
                Option.none => { }
            }
            return Stage1HirBody.hb_raw_ast(reason: reason, stmts: fn.hf_body)
        }
        Option.some(value: stmts) => {
            return Stage1HirBody.hb_typed(body: Stage1HirTypedBody(
                htb_params: params,
                htb_locals: ctx.hcc_locals,
                htb_stmts: stmts))
        }
    }
    return Stage1HirBody.hb_raw_ast(
        reason: Stage1HirRawBodyReason.hbr_unsupported_stmt,
        stmts: fn.hf_body)
}

record Stage1HirDefaultConv {
    hdc_ok: boolean,
    hdc_reason: Stage1HirRawBodyReason,
    hdc_params: [Stage1HirParam],
}

// Converts parameter default expressions of a signature-supported function
// into typed HIR.  A default for parameter i may reference only parameters
// 0..i-1 (matching stage1_lower's call-site default evaluation scope).  On
// failure the original AST defaults are kept and the raw-body reason is
// returned so the whole function falls back to `hb_raw_ast`.
function stage1_hir_convert_function_defaults(
    fn: Stage1HirFunction,
    all_functions: [Stage1HirFunction],
    globals: {string: boolean}) -> Stage1HirDefaultConv {
    when stage1_hir_signature_body_reason(fn) is {
        Option.some(value: reason) => {
            return Stage1HirDefaultConv(
                hdc_ok: false, hdc_reason: reason, hdc_params: fn.hf_params)
        }
        Option.none => { }
    }
    let mutable param_locals: [Stage1HirLocal] = []
    let mutable out_params: [Stage1HirParam] = []
    let mutable i = 0
    while i < fn.hf_params.length() {
        let p = fn.hf_params[i]
        let mutable new_default: Option<Stage1HirDefault> = p.hp_default
        when p.hp_default is {
            Option.some(value: d) => {
                when d is {
                    Stage1HirDefault.hdf_raw(expr: ast_expr) => {
                        let mutable items: [Stage1HirLocal] = []
                        let mutable k = 0
                        while k < param_locals.length() {
                            items.push(param_locals[k])
                            k += 1
                        }
                        let mutable scopes: [Stage1HirConvScope] = []
                        scopes.push(Stage1HirConvScope(hcs_items: items))
                        let mutable dctx = Stage1HirConvCtx(
                            hcc_functions: all_functions,
                            hcc_globals: globals,
                            hcc_scopes: scopes,
                            hcc_locals: [],
                            hcc_next_id: 0,
                            hcc_unsupported: Option.none)
                        let converted = stage1_hir_conv_expr(dctx, ast_expr)
                        when converted is {
                            Option.none => {
                                let mutable reason = Stage1HirRawBodyReason.hbr_unsupported_expr
                                when dctx.hcc_unsupported is {
                                    Option.some(value: r) => { reason = r }
                                    Option.none => { }
                                }
                                return Stage1HirDefaultConv(
                                    hdc_ok: false, hdc_reason: reason, hdc_params: fn.hf_params)
                            }
                            Option.some(value: e) => {
                                new_default = Option.some(value: Stage1HirDefault.hdf_typed(expr: e))
                            }
                        }
                    }
                    Stage1HirDefault.hdf_typed(expr: _e) => { }
                }
            }
            Option.none => { }
        }
        out_params.push(Stage1HirParam(
            hp_name: p.hp_name,
            hp_type: p.hp_type,
            hp_kind: p.hp_kind,
            hp_default: new_default,
            hp_mutable: p.hp_mutable,
            hp_self: p.hp_self,
            hp_pos: p.hp_pos))
        let kind = stage1_hir_body_kind_of_typ(p.hp_type)
        param_locals.push(Stage1HirLocal(
            hl_id: i,
            hl_name: p.hp_name,
            hl_kind: kind,
            hl_type: Option.some(value: p.hp_type),
            hl_mutable: p.hp_mutable,
            hl_is_param: true,
            hl_pos: p.hp_pos))
        i += 1
    }
    return Stage1HirDefaultConv(
        hdc_ok: true,
        hdc_reason: Stage1HirRawBodyReason.hbr_not_converted,
        hdc_params: out_params)
}

// Deterministically builds HIR tables from an AST program.  This does not
// validate; callers should use stage1_hir_from_ast (which also verifies) or
// call stage1_hir_verify_program separately.
function stage1_hir_build_from_ast_mode(program: Stage1AstProgram, mode: Stage1HirBodyMode) -> Stage1HirProgram {
    let mutable imports: [Stage1HirImport] = []
    let mutable globals: [Stage1HirGlobal] = []
    let mutable top_functions: [Stage1HirFunction] = []
    let mutable method_functions: [Stage1HirFunction] = []
    let mutable records: [Stage1HirRecord] = []
    let mutable choices: [Stage1HirChoice] = []
    let mutable interfaces: [Stage1HirInterface] = []
    let mutable aliases: [Stage1HirAlias] = []
    let mutable newtypes: [Stage1HirNewtype] = []
    let mutable global_asm: [Stage1HirGlobalAsm] = []
    let mutable next_type_id = 0
    let mutable i = 0
    while i < program.declarations.length() {
        let decl = program.declarations[i]
        when decl is {
            Stage1AstDecl.d_module(name: _n, pos: _p) => { }
            Stage1AstDecl.d_import(path: path, alias_name: alias_opt, pos: pos) => {
                let mutable resolved = stage1_hir_import_alias(path)
                when alias_opt is {
                    Option.some(value: explicit) => { resolved = explicit }
                    Option.none => { }
                }
                imports.push(Stage1HirImport(
                    hi_path: path,
                    hi_alias: alias_opt,
                    hi_resolved_alias: resolved,
                    hi_pos: pos))
            }
            Stage1AstDecl.d_function(value: fd) => {
                top_functions.push(stage1_hir_function_of_ast(
                    fd, fd.fname, fd.fname, Option.none))
            }
            Stage1AstDecl.d_record(value: rd) => {
                let id = next_type_id
                next_type_id += 1
                let mutable method_names: [string] = []
                let mutable mi = 0
                while mi < rd.rec_methods.length() {
                    let m = rd.rec_methods[mi]
                    let table_name = rd.rec_name + "#" + m.fname
                    method_names.push(table_name)
                    method_functions.push(stage1_hir_function_of_ast(
                        m, table_name, m.fname, Option.some(value: rd.rec_name)))
                    mi += 1
                }
                records.push(Stage1HirRecord(
                    hr_name: rd.rec_name,
                    hr_id: id,
                    hr_type_params: rd.rec_type_params,
                    hr_where: rd.rec_where,
                    hr_fields: stage1_hir_fields_of_ast(rd.rec_fields),
                    hr_method_names: method_names,
                    hr_export: rd.rec_export,
                    hr_pos: rd.rec_pos))
            }
            Stage1AstDecl.d_choice(value: cd) => {
                let id = next_type_id
                next_type_id += 1
                let mutable variants: [Stage1HirVariant] = []
                let mutable vi = 0
                while vi < cd.choice_variants.length() {
                    let vd = cd.choice_variants[vi]
                    variants.push(Stage1HirVariant(
                        hv_name: vd.var_name,
                        hv_id: vi,
                        hv_fields: stage1_hir_fields_of_ast(vd.var_fields),
                        hv_pos: vd.var_pos))
                    vi += 1
                }
                choices.push(Stage1HirChoice(
                    hc_name: cd.choice_name,
                    hc_id: id,
                    hc_type_params: cd.choice_type_params,
                    hc_where: cd.choice_where,
                    hc_variants: variants,
                    hc_export: cd.choice_export,
                    hc_pos: cd.choice_pos))
            }
            Stage1AstDecl.d_interface(value: idf) => {
                let mutable methods: [Stage1HirInterfaceMethod] = []
                let mutable mi = 0
                while mi < idf.iface_methods.length() {
                    let (m, _mpos) = idf.iface_methods[mi]
                    methods.push(stage1_hir_interface_method_of_ast(m))
                    mi += 1
                }
                interfaces.push(Stage1HirInterface(
                    hi_name: idf.iface_name,
                    hi_type_params: idf.iface_type_params,
                    hi_where: idf.iface_where,
                    hi_methods: methods,
                    hi_export: idf.iface_export,
                    hi_pos: idf.iface_pos))
            }
            Stage1AstDecl.d_newtype(name: n, type_params: tps, ty: ty, pos: pos) => {
                newtypes.push(Stage1HirNewtype(
                    hn_name: n,
                    hn_type_params: tps,
                    hn_target: ty,
                    hn_pos: pos))
            }
            Stage1AstDecl.d_alias(name: n, type_params: tps, ty: ty, pos: pos) => {
                aliases.push(Stage1HirAlias(
                    ha_name: n,
                    ha_type_params: tps,
                    ha_target: ty,
                    ha_pos: pos))
            }
            Stage1AstDecl.d_constant(name: n, ty: ty_opt, value: value, pos: pos) => {
                globals.push(Stage1HirGlobal(
                    hg_name: n,
                    hg_type: ty_opt,
                    hg_kind: stage1_hir_scalar_kind_of_option_typ(ty_opt),
                    hg_value: value,
                    hg_pos: pos))
            }
            Stage1AstDecl.d_global_asm(template: template, pos: pos) => {
                global_asm.push(Stage1HirGlobalAsm(
                    hga_template: template,
                    hga_pos: pos))
            }
        }
        i += 1
    }
    let mutable functions: [Stage1HirFunction] = []
    i = 0
    while i < top_functions.length() {
        functions.push(top_functions[i])
        i += 1
    }
    i = 0
    while i < method_functions.length() {
        functions.push(method_functions[i])
        i += 1
    }
    let mutable module_imports: [Stage1HirModuleImport] = []
    i = 0
    while i < program.module_imports.length() {
        let (mname, pairs) = program.module_imports[i]
        let mutable bindings: [Stage1HirImportBinding] = []
        let mutable j = 0
        while j < pairs.length() {
            let (a, p) = pairs[j]
            bindings.push(Stage1HirImportBinding(hib_alias: a, hib_path: p))
            j += 1
        }
        module_imports.push(Stage1HirModuleImport(hmi_module: mname, hmi_bindings: bindings))
        i += 1
    }
    let mutable constant_modules: [Stage1HirConstantModule] = []
    i = 0
    while i < program.constant_modules.length() {
        let (cname, mname) = program.constant_modules[i]
        constant_modules.push(Stage1HirConstantModule(hcm_constant: cname, hcm_module: mname))
        i += 1
    }
    let mutable module_exports: [Stage1HirModuleExports] = []
    i = 0
    while i < program.module_exports.length() {
        let (mname, syms) = program.module_exports[i]
        module_exports.push(Stage1HirModuleExports(hme_module: mname, hme_exports: syms))
        i += 1
    }
    let mutable module_symbols: [Stage1HirModuleSymbols] = []
    i = 0
    while i < program.module_symbols.length() {
        let (mname, syms) = program.module_symbols[i]
        module_symbols.push(Stage1HirModuleSymbols(hms_module: mname, hms_symbols: syms))
        i += 1
    }
    let mutable global_names: {string: boolean} = {}
    i = 0
    while i < globals.length() {
        global_names[globals[i].hg_name] = true
        i += 1
    }
    let mutable converted_functions: [Stage1HirFunction] = []
    i = 0
    while i < functions.length() {
        let fn = functions[i]
        let dconv = stage1_hir_convert_function_defaults(fn, functions, global_names)
        let mutable fn_eff = fn
        let mutable repr = Stage1HirBody.hb_raw_ast(
            reason: dconv.hdc_reason, stmts: fn.hf_body)
        when dconv.hdc_ok is {
            true => {
                fn_eff = stage1_hir_function_with_params(fn, dconv.hdc_params)
                repr = stage1_hir_convert_function_body(fn_eff, functions, global_names)
            }
            false => { }
        }
        when repr is {
            Stage1HirBody.hb_raw_ast(reason: reason, stmts: _stmts) => {
                when mode is {
                    Stage1HirBodyMode.hbm_typed_strict => {
                        stage1_hir_fail(fn.hf_pos,
                            "function `" + fn.hf_name + "`: typed HIR body unsupported: "
                            + stage1_hir_raw_body_reason_text(reason))
                    }
                    Stage1HirBodyMode.hbm_typed_fallback => { }
                }
            }
            Stage1HirBody.hb_typed(body: _body) => { }
        }
        converted_functions.push(stage1_hir_function_with_body(fn_eff, repr))
        i += 1
    }
    return Stage1HirProgram(
        hh_module_name: program.module_name,
        hh_imports: imports,
        hh_module_imports: module_imports,
        hh_constant_modules: constant_modules,
        hh_decl_exports: program.decl_exports,
        hh_module_exports: module_exports,
        hh_module_symbols: module_symbols,
        hh_globals: globals,
        hh_functions: converted_functions,
        hh_records: records,
        hh_choices: choices,
        hh_interfaces: interfaces,
        hh_aliases: aliases,
        hh_newtypes: newtypes,
        hh_global_asm: global_asm)
}

function stage1_hir_build_from_ast(program: Stage1AstProgram) -> Stage1HirProgram {
    return stage1_hir_build_from_ast_mode(program, Stage1HirBodyMode.hbm_typed_fallback)
}

function stage1_hir_from_ast_or_throw(program: Stage1AstProgram) -> Stage1HirProgram {
    let hir = stage1_hir_build_from_ast(program)
    stage1_hir_verify_program_or_throw(hir)
    return hir
}

function stage1_hir_from_ast(program: Stage1AstProgram) -> Result<Stage1HirProgram, Stage1HirError> {
    try {
        let hir = stage1_hir_from_ast_or_throw(program)
        return Result.ok(value: hir)
    } catch err: Stage1HirError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1HirError(message: "unreachable", line: 0, column: 0))
}

function stage1_hir_from_ast_with_mode(
    program: Stage1AstProgram,
    mode: Stage1HirBodyMode) -> Result<Stage1HirProgram, Stage1HirError> {
    try {
        let hir = stage1_hir_build_from_ast_mode(program, mode)
        stage1_hir_verify_program_or_throw(hir)
        return Result.ok(value: hir)
    } catch err: Stage1HirError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1HirError(message: "unreachable", line: 0, column: 0))
}

// ---------------------------------------------------------------- lookup helpers

function stage1_hir_find_function(program: Stage1HirProgram, name: string) -> Option<Stage1HirFunction> {
    let mutable i = 0
    while i < program.hh_functions.length() {
        if program.hh_functions[i].hf_name == name then {
            return Option.some(value: program.hh_functions[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_find_method_function(
    program: Stage1HirProgram,
    record_name: string,
    method_name: string) -> Option<Stage1HirFunction> {
    return stage1_hir_find_function(program, record_name + "#" + method_name)
}

function stage1_hir_find_global(program: Stage1HirProgram, name: string) -> Option<Stage1HirGlobal> {
    let mutable i = 0
    while i < program.hh_globals.length() {
        if program.hh_globals[i].hg_name == name then {
            return Option.some(value: program.hh_globals[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_find_record(program: Stage1HirProgram, name: string) -> Option<Stage1HirRecord> {
    let mutable i = 0
    while i < program.hh_records.length() {
        if program.hh_records[i].hr_name == name then {
            return Option.some(value: program.hh_records[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_find_choice(program: Stage1HirProgram, name: string) -> Option<Stage1HirChoice> {
    let mutable i = 0
    while i < program.hh_choices.length() {
        if program.hh_choices[i].hc_name == name then {
            return Option.some(value: program.hh_choices[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_find_alias(program: Stage1HirProgram, name: string) -> Option<Stage1HirAlias> {
    let mutable i = 0
    while i < program.hh_aliases.length() {
        if program.hh_aliases[i].ha_name == name then {
            return Option.some(value: program.hh_aliases[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_find_newtype(program: Stage1HirProgram, name: string) -> Option<Stage1HirNewtype> {
    let mutable i = 0
    while i < program.hh_newtypes.length() {
        if program.hh_newtypes[i].hn_name == name then {
            return Option.some(value: program.hh_newtypes[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_find_interface(program: Stage1HirProgram, name: string) -> Option<Stage1HirInterface> {
    let mutable i = 0
    while i < program.hh_interfaces.length() {
        if program.hh_interfaces[i].hi_name == name then {
            return Option.some(value: program.hh_interfaces[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_find_import(program: Stage1HirProgram, alias_name: string) -> Option<Stage1HirImport> {
    let mutable i = 0
    while i < program.hh_imports.length() {
        if program.hh_imports[i].hi_resolved_alias == alias_name then {
            return Option.some(value: program.hh_imports[i])
        }
        i += 1
    }
    return Option.none
}

// ---------------------------------------------------------------- type validation

function stage1_hir_validate_type_list(
    items: [Stage1AstTyp],
    scope: [string],
    arities: {string: integer},
    context: string,
    pos: Stage1AstPos) {
    let mutable i = 0
    while i < items.length() {
        stage1_hir_validate_type(items[i], scope, arities, context, pos)
        i += 1
    }
}

function stage1_hir_validate_named_type(
    name: string,
    args: [Stage1AstTyp],
    scope: [string],
    arities: {string: integer},
    context: string,
    pos: Stage1AstPos) {
    if name == "" then {
        stage1_hir_fail(pos, context + ": type name must not be empty")
    }
    if stage1_hir_list_contains_string(scope, name) then {
        if args.length() > 0 then {
            stage1_hir_fail(pos,
                context + ": type parameter `" + name
                + "` cannot take type arguments; write `" + name + "` without `<...>`")
        }
    } else if stage1_hir_is_basic_type_name(name) then {
        if args.length() > 0 then {
            stage1_hir_fail(pos,
                context + ": type `" + name + "` takes no type arguments but got "
                + string(args.length()))
        }
    } else if name == "Self" or name == "any" then {
        // Dynamic/self types are accepted without resolution.
    } else if stage1_hir_is_external_type_name(name) then {
        if args.length() > 0 then {
            stage1_hir_fail(pos,
                context + ": type `" + name + "` takes no type arguments but got "
                + string(args.length()))
        }
    } else if stage1_hir_string_contains_char(name, '.') then {
        // Module-qualified type names are not resolved by HIR.
    } else if name in arities then {
        let expected = arities[name]
        if args.length() != expected then {
            let mutable noun = "type arguments"
            if expected == 1 then {
                noun = "type argument"
            }
            stage1_hir_fail(pos,
                context + ": type `" + name + "` expects " + string(expected) + " "
                + noun + " but got " + string(args.length()))
        }
    } else {
        stage1_hir_fail(pos,
            context + ": type `" + name + "` is not declared in this program")
    }
    stage1_hir_validate_type_list(args, scope, arities, context, pos)
}

function stage1_hir_validate_type(
    ty: Stage1AstTyp,
    scope: [string],
    arities: {string: integer},
    context: string,
    pos: Stage1AstPos) {
    when ty is {
        Stage1AstTyp.basic(name: n) => {
            if not stage1_hir_is_basic_type_name(n) then {
                stage1_hir_fail(pos, context + ": unknown basic type `" + n + "`")
            }
        }
        Stage1AstTyp.named(name: n, args: args) => {
            stage1_hir_validate_named_type(n, args, scope, arities, context, pos)
        }
        Stage1AstTyp.list_of(elem: elem) => {
            stage1_hir_validate_type(elem, scope, arities, context, pos)
        }
        Stage1AstTyp.array_of(elem: elem, length: length) => {
            if length < 0 then {
                stage1_hir_fail(pos, context + ": array length must not be negative")
            }
            stage1_hir_validate_type(elem, scope, arities, context, pos)
        }
        Stage1AstTyp.map_of(key: key, value: value) => {
            stage1_hir_validate_type(key, scope, arities, context, pos)
            stage1_hir_validate_type(value, scope, arities, context, pos)
        }
        Stage1AstTyp.tuple_of(items: items) => {
            stage1_hir_validate_type_list(items, scope, arities, context, pos)
        }
        Stage1AstTyp.union_of(items: items) => {
            stage1_hir_validate_type_list(items, scope, arities, context, pos)
        }
        Stage1AstTyp.func_of(args: args, ret: ret) => {
            stage1_hir_validate_type_list(args, scope, arities, context, pos)
            stage1_hir_validate_type(ret, scope, arities, context, pos)
        }
        Stage1AstTyp.channel_of(elem: elem, direction: dir) => {
            when dir is {
                Option.some(value: d) => {
                    if d != "send" and d != "receive" then {
                        stage1_hir_fail(pos,
                            context + ": channel direction `" + d
                            + "` must be `send` or `receive`")
                    }
                }
                Option.none => { }
            }
            stage1_hir_validate_type(elem, scope, arities, context, pos)
        }
        Stage1AstTyp.infer => { }
    }
}

function stage1_hir_check_unique_type_params(context: string, names: [string], pos: Stage1AstPos) {
    let mutable seen: {string: boolean} = {}
    let mutable i = 0
    while i < names.length() {
        let name = names[i]
        if name == "" then {
            stage1_hir_fail(pos, context + " has an empty type parameter name")
        }
        if name in seen then {
            stage1_hir_fail(pos,
                context + " declares type parameter `" + name + "` more than once")
        }
        seen[name] = true
        i += 1
    }
}

// A `where` bound must name a type, an interface, or a declared type
// parameter: list/map/tuple/union/function/channel forms are rejected.
function stage1_hir_valid_where_bound(ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.basic(name: _n) => { return true }
        Stage1AstTyp.named(name: _n, args: _a) => { return true }
        _ => { return false }
    }
    return false
}

// Conservative structural compatibility for repeated `where` bounds on an
// outer type parameter (mirrors compiler/lib/interface_check.ml
// `types_compatible`): type variables, `any`/`Self` and `_` are compatible
// with anything; otherwise the bounds must have the same shape.
function stage1_hir_where_bound_compatible(vars: [string], a: Stage1AstTyp, b: Stage1AstTyp) -> boolean {
    when a is {
        Stage1AstTyp.infer => { return true }
        Stage1AstTyp.named(name: an, args: aargs) => {
            if stage1_hir_list_contains_string(vars, an) or an == "any" or an == "Self" then {
                return true
            }
            when b is {
                Stage1AstTyp.named(name: bn, args: bargs) => {
                    if stage1_hir_list_contains_string(vars, bn) or bn == "any" or bn == "Self" then {
                        return true
                    }
                    if an != bn or aargs.length() != bargs.length() then {
                        return false
                    }
                    let mutable i = 0
                    while i < aargs.length() {
                        if not stage1_hir_where_bound_compatible(vars, aargs[i], bargs[i]) then {
                            return false
                        }
                        i += 1
                    }
                    return true
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.basic(name: an) => {
            when b is {
                Stage1AstTyp.basic(name: bn) => { return an == bn }
                _ => { return false }
            }
        }
        Stage1AstTyp.list_of(elem: ae) => {
            when b is {
                Stage1AstTyp.list_of(elem: be) => {
                    return stage1_hir_where_bound_compatible(vars, ae, be)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.array_of(elem: ae, length: an) => {
            when b is {
                Stage1AstTyp.array_of(elem: be, length: bn) => {
                    return an == bn and stage1_hir_where_bound_compatible(vars, ae, be)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.map_of(key: ak, value: av) => {
            when b is {
                Stage1AstTyp.map_of(key: bk, value: bv) => {
                    let mutable ok = stage1_hir_where_bound_compatible(vars, ak, bk)
                    if ok then {
                        ok = stage1_hir_where_bound_compatible(vars, av, bv)
                    }
                    return ok
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.tuple_of(items: ai) => {
            when b is {
                Stage1AstTyp.tuple_of(items: bi) => {
                    if ai.length() != bi.length() then { return false }
                    let mutable i = 0
                    while i < ai.length() {
                        if not stage1_hir_where_bound_compatible(vars, ai[i], bi[i]) then {
                            return false
                        }
                        i += 1
                    }
                    return true
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.union_of(items: ai) => {
            when b is {
                Stage1AstTyp.union_of(items: bi) => {
                    if ai.length() != bi.length() then { return false }
                    let mutable i = 0
                    while i < ai.length() {
                        if not stage1_hir_where_bound_compatible(vars, ai[i], bi[i]) then {
                            return false
                        }
                        i += 1
                    }
                    return true
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.func_of(args: aa, ret: ar) => {
            when b is {
                Stage1AstTyp.func_of(args: ba, ret: br) => {
                    if aa.length() != ba.length() then { return false }
                    let mutable i = 0
                    while i < aa.length() {
                        if not stage1_hir_where_bound_compatible(vars, aa[i], ba[i]) then {
                            return false
                        }
                        i += 1
                    }
                    return stage1_hir_where_bound_compatible(vars, ar, br)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.channel_of(elem: ae, direction: ad) => {
            when b is {
                Stage1AstTyp.channel_of(elem: be, direction: bd) => {
                    let mutable same_dir = false
                    when ad is {
                        Option.some(value: a1) => {
                            when bd is {
                                Option.some(value: b1) => { same_dir = a1 == b1 }
                                Option.none => { }
                            }
                        }
                        Option.none => {
                            when bd is {
                                Option.none => { same_dir = true }
                                Option.some(value: _b1) => { }
                            }
                        }
                    }
                    let mutable ok = same_dir
                    if ok then {
                        ok = stage1_hir_where_bound_compatible(vars, ae, be)
                    }
                    return ok
                }
                _ => { return false }
            }
        }
        _ => { return true }
    }
    return true
}

function stage1_hir_find_outer_where(
    constraints: [Stage1AstWhereConstraint],
    param: string) -> Option<Stage1AstWhereConstraint> {
    let mutable i = 0
    while i < constraints.length() {
        if constraints[i].wc_param == param then {
            return Option.some(value: constraints[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_validate_where(
    scope: [string],
    constraints: [Stage1AstWhereConstraint],
    arities: {string: integer},
    context: string) {
    let mutable no_outer: [Stage1AstWhereConstraint] = []
    stage1_hir_validate_where_with_outer(scope, constraints, no_outer, "", arities, context)
}

// Validate `where` constraints.  `outer_where`/`outer_context` describe the
// enclosing record/interface when validating a method: a constraint on an
// outer type parameter may repeat the outer bound but may not narrow it to an
// incompatible bound (mirrors compiler/lib/interface_check.ml).
function stage1_hir_validate_where_with_outer(
    scope: [string],
    constraints: [Stage1AstWhereConstraint],
    outer_where: [Stage1AstWhereConstraint],
    outer_context: string,
    arities: {string: integer},
    context: string) {
    let mutable seen: {string: boolean} = {}
    let mutable i = 0
    while i < constraints.length() {
        let wc = constraints[i]
        if not stage1_hir_list_contains_string(scope, wc.wc_param) then {
            stage1_hir_fail(wc.wc_pos,
                context + " has a `where` constraint for `" + wc.wc_param
                + "`, but `" + wc.wc_param + "` is not one of its type parameters")
        }
        when wc.wc_bound is {
            Stage1AstTyp.infer => {
                stage1_hir_fail(wc.wc_pos,
                    context + " has a `where " + wc.wc_param
                    + ":` constraint with no bound type; name a type, an interface, or a declared type parameter")
            }
            _ => { }
        }
        if not stage1_hir_valid_where_bound(wc.wc_bound) then {
            stage1_hir_fail(wc.wc_pos,
                context + " has a `where " + wc.wc_param + ":` constraint with bound `"
                + stage1_ast.type_text(wc.wc_bound)
                + "`; a constraint bound must be a basic type, an interface, a declared type, or a type parameter")
        }
        if wc.wc_param in seen then {
            stage1_hir_fail(wc.wc_pos,
                context + " has more than one `where` constraint for `" + wc.wc_param + "`")
        }
        seen[wc.wc_param] = true
        if outer_context != "" then {
            when stage1_hir_find_outer_where(outer_where, wc.wc_param) is {
                Option.some(value: outer_wc) => {
                    if not stage1_hir_where_bound_compatible(scope, outer_wc.wc_bound, wc.wc_bound) then {
                        stage1_hir_fail(wc.wc_pos,
                            context + " has a `where` constraint for `" + wc.wc_param
                            + "` with bound `" + stage1_ast.type_text(wc.wc_bound)
                            + "`, conflicting with the `where " + wc.wc_param + ": "
                            + stage1_ast.type_text(outer_wc.wc_bound)
                            + "` constraint on " + outer_context)
                    }
                }
                Option.none => { }
            }
        }
        stage1_hir_validate_type(wc.wc_bound, scope, arities,
            context + " `where " + wc.wc_param + "`", wc.wc_pos)
        i += 1
    }
}

function stage1_hir_validate_param_list(
    context: string,
    params: [Stage1HirParam],
    scope: [string],
    arities: {string: integer},
    require_self_first: boolean) {
    let mutable self_count = 0
    let mutable first_self = -1
    let mutable i = 0
    while i < params.length() {
        if params[i].hp_self then {
            self_count += 1
            if first_self < 0 then {
                first_self = i
            }
        }
        i += 1
    }
    if require_self_first and self_count >= 2 then {
        stage1_hir_fail(params[first_self].hp_pos,
            context + " declares `self` more than once")
    }
    if require_self_first and self_count == 1 and first_self != 0 then {
        stage1_hir_fail(params[first_self].hp_pos,
            context + " must declare `self` as its first parameter")
    }
    let mutable seen: {string: boolean} = {}
    i = 0
    while i < params.length() {
        let p = params[i]
        if p.hp_name == "" then {
            stage1_hir_fail(p.hp_pos, context + " has a parameter with an empty name")
        }
        if p.hp_self and p.hp_name != "self" then {
            stage1_hir_fail(p.hp_pos,
                context + ": a `self` parameter must be named `self`")
        }
        if not p.hp_self and p.hp_name == "self" then {
            stage1_hir_fail(p.hp_pos,
                context + ": parameter `self` must set the self flag")
        }
        if p.hp_name in seen then {
            stage1_hir_fail(p.hp_pos,
                context + " has duplicate parameter `" + p.hp_name + "`")
        }
        seen[p.hp_name] = true
        let expected_kind = stage1_hir_scalar_kind_of_typ(p.hp_type)
        if not stage1_hir_scalar_kind_equal(p.hp_kind, expected_kind) then {
            stage1_hir_fail(p.hp_pos,
                context + ": parameter `" + p.hp_name + "` kind "
                + stage1_hir_scalar_kind_text(p.hp_kind)
                + " does not match type `" + stage1_ast.type_text(p.hp_type)
                + "` (expected " + stage1_hir_scalar_kind_text(expected_kind) + ")")
        }
        stage1_hir_validate_type(p.hp_type, scope, arities,
            context + ": parameter `" + p.hp_name + "`", p.hp_pos)
        i += 1
    }
}

function stage1_hir_validate_ret_kind(
    context: string,
    pos: Stage1AstPos,
    ret: Option<Stage1AstTyp>,
    ret_kind: Stage1HirScalarKind) {
    let expected = stage1_hir_scalar_kind_of_option_typ(ret)
    if not stage1_hir_scalar_kind_equal(ret_kind, expected) then {
        let mutable type_desc = "<none>"
        when ret is {
            Option.some(value: t) => {
                type_desc = "`" + stage1_ast.type_text(t) + "`"
            }
            Option.none => { }
        }
        stage1_hir_fail(pos,
            context + ": return kind " + stage1_hir_scalar_kind_text(ret_kind)
            + " does not match return type " + type_desc
            + " (expected " + stage1_hir_scalar_kind_text(expected) + ")")
    }
}

function stage1_hir_validate_field(
    field: Stage1HirField,
    scope: [string],
    arities: {string: integer},
    context: string) {
    let expected_kind = stage1_hir_scalar_kind_of_typ(field.hfld_type)
    if not stage1_hir_scalar_kind_equal(field.hfld_kind, expected_kind) then {
        stage1_hir_fail(field.hfld_pos,
            context + ": field `" + field.hfld_name + "` kind "
            + stage1_hir_scalar_kind_text(field.hfld_kind)
            + " does not match type `" + stage1_ast.type_text(field.hfld_type)
            + "` (expected " + stage1_hir_scalar_kind_text(expected_kind) + ")")
    }
    stage1_hir_validate_type(field.hfld_type, scope, arities,
        context + ": field `" + field.hfld_name + "`", field.hfld_pos)
}

function stage1_hir_validate_alias(alias_val: Stage1HirAlias, arities: {string: integer}) {
    if alias_val.ha_name == "" then {
        stage1_hir_fail(alias_val.ha_pos, "alias name must not be empty")
    }
    let context = "alias `" + alias_val.ha_name + "`"
    stage1_hir_check_unique_type_params(context, alias_val.ha_type_params, alias_val.ha_pos)
    stage1_hir_validate_type(alias_val.ha_target, alias_val.ha_type_params, arities,
        context + " target", alias_val.ha_pos)
}

function stage1_hir_validate_newtype(newtype_val: Stage1HirNewtype, arities: {string: integer}) {
    if newtype_val.hn_name == "" then {
        stage1_hir_fail(newtype_val.hn_pos, "newtype name must not be empty")
    }
    let context = "newtype `" + newtype_val.hn_name + "`"
    stage1_hir_check_unique_type_params(context, newtype_val.hn_type_params, newtype_val.hn_pos)
    stage1_hir_validate_type(newtype_val.hn_target, newtype_val.hn_type_params, arities,
        context + " target", newtype_val.hn_pos)
}

function stage1_hir_validate_global(global_val: Stage1HirGlobal, arities: {string: integer}) {
    if global_val.hg_name == "" then {
        stage1_hir_fail(global_val.hg_pos, "global name must not be empty")
    }
    let context = "global `" + global_val.hg_name + "`"
    when global_val.hg_type is {
        Option.some(value: t) => {
            stage1_hir_validate_type(t, [], arities, context + " type", global_val.hg_pos)
        }
        Option.none => { }
    }
    let expected = stage1_hir_scalar_kind_of_option_typ(global_val.hg_type)
    if not stage1_hir_scalar_kind_equal(global_val.hg_kind, expected) then {
        let mutable type_desc = "<none>"
        when global_val.hg_type is {
            Option.some(value: t) => {
                type_desc = "`" + stage1_ast.type_text(t) + "`"
            }
            Option.none => { }
        }
        stage1_hir_fail(global_val.hg_pos,
            context + ": kind " + stage1_hir_scalar_kind_text(global_val.hg_kind)
            + " does not match type " + type_desc
            + " (expected " + stage1_hir_scalar_kind_text(expected) + ")")
    }
}

function stage1_hir_validate_interface(iface: Stage1HirInterface, arities: {string: integer}) {
    if iface.hi_name == "" then {
        stage1_hir_fail(iface.hi_pos, "interface name must not be empty")
    }
    let context = "interface `" + iface.hi_name + "`"
    stage1_hir_check_unique_type_params(context, iface.hi_type_params, iface.hi_pos)
    stage1_hir_validate_where(iface.hi_type_params, iface.hi_where, arities, context)
    let mutable seen_methods: {string: boolean} = {}
    let mutable i = 0
    while i < iface.hi_methods.length() {
        let method = iface.hi_methods[i]
        if method.him_name == "" then {
            stage1_hir_fail(method.him_pos, context + ": method name must not be empty")
        }
        if method.him_name in seen_methods then {
            stage1_hir_fail(method.him_pos,
                context + " declares method `" + method.him_name + "` more than once")
        }
        seen_methods[method.him_name] = true
        let mcontext = context + " method `" + method.him_name + "`"
        stage1_hir_check_unique_type_params(mcontext, method.him_type_params, method.him_pos)
        let scope = stage1_hir_concat_strings(method.him_type_params, iface.hi_type_params)
        stage1_hir_validate_where_with_outer(scope, method.him_where,
            iface.hi_where, context, arities, mcontext)
        stage1_hir_validate_param_list(mcontext, method.him_params, scope, arities, true)
        when method.him_ret is {
            Option.some(value: t) => {
                stage1_hir_validate_type(t, scope, arities,
                    mcontext + " return type", method.him_pos)
            }
            Option.none => { }
        }
        stage1_hir_validate_ret_kind(mcontext, method.him_pos, method.him_ret, method.him_ret_kind)
        i += 1
    }
}

function stage1_hir_validate_record(
    program: Stage1HirProgram,
    rd: Stage1HirRecord,
    arities: {string: integer}) {
    if rd.hr_name == "" then {
        stage1_hir_fail(rd.hr_pos, "record name must not be empty")
    }
    let context = "record `" + rd.hr_name + "`"
    stage1_hir_check_unique_type_params(context, rd.hr_type_params, rd.hr_pos)
    stage1_hir_validate_where(rd.hr_type_params, rd.hr_where, arities, context)
    let mutable seen_fields: {string: boolean} = {}
    let mutable i = 0
    while i < rd.hr_fields.length() {
        let field = rd.hr_fields[i]
        if field.hfld_name == "" then {
            stage1_hir_fail(field.hfld_pos, context + ": field name must not be empty")
        }
        if field.hfld_name in seen_fields then {
            stage1_hir_fail(field.hfld_pos,
                "field `" + field.hfld_name + "` appears twice in record `" + rd.hr_name + "`")
        }
        seen_fields[field.hfld_name] = true
        stage1_hir_validate_field(field, rd.hr_type_params, arities, context)
        i += 1
    }
    let mutable seen_methods: {string: boolean} = {}
    i = 0
    while i < rd.hr_method_names.length() {
        let mname = rd.hr_method_names[i]
        if mname in seen_methods then {
            stage1_hir_fail(rd.hr_pos,
                context + " lists method `" + mname + "` more than once")
        }
        seen_methods[mname] = true
        when stage1_hir_find_function(program, mname) is {
            Option.some(value: fn) => {
                if not fn.hf_is_method then {
                    stage1_hir_fail(rd.hr_pos,
                        context + " lists `" + mname + "`, which is not marked as a method")
                }
                when fn.hf_owner_record is {
                    Option.some(value: owner) => {
                        if owner != rd.hr_name then {
                            stage1_hir_fail(rd.hr_pos,
                                context + " lists method `" + mname
                                + "`, which belongs to record `" + owner + "`")
                        }
                    }
                    Option.none => {
                        stage1_hir_fail(rd.hr_pos,
                            context + " lists method `" + mname
                            + "`, which has no owner record")
                    }
                }
            }
            Option.none => {
                stage1_hir_fail(rd.hr_pos,
                    context + " references unknown method `" + mname + "`")
            }
        }
        i += 1
    }
    let mutable expected: [string] = []
    let mutable fi = 0
    while fi < program.hh_functions.length() {
        let fn = program.hh_functions[fi]
        when fn.hf_owner_record is {
            Option.some(value: owner) => {
                if owner == rd.hr_name then {
                    expected.push(fn.hf_name)
                }
            }
            Option.none => { }
        }
        fi += 1
    }
    if expected.length() != rd.hr_method_names.length() then {
        stage1_hir_fail(rd.hr_pos,
            context + " method list does not match the function table ("
            + string(rd.hr_method_names.length()) + " listed, "
            + string(expected.length()) + " owned)")
    }
    i = 0
    while i < expected.length() {
        if rd.hr_method_names[i] != expected[i] then {
            stage1_hir_fail(rd.hr_pos,
                context + " method list order does not match the function table at index "
                + string(i) + ": listed `" + rd.hr_method_names[i]
                + "`, expected `" + expected[i] + "`")
        }
        i += 1
    }
}

function stage1_hir_validate_choice(ch: Stage1HirChoice, arities: {string: integer}) {
    if ch.hc_name == "" then {
        stage1_hir_fail(ch.hc_pos, "choice name must not be empty")
    }
    let context = "choice `" + ch.hc_name + "`"
    stage1_hir_check_unique_type_params(context, ch.hc_type_params, ch.hc_pos)
    stage1_hir_validate_where(ch.hc_type_params, ch.hc_where, arities, context)
    let mutable seen_variants: {string: boolean} = {}
    let mutable i = 0
    while i < ch.hc_variants.length() {
        let variant = ch.hc_variants[i]
        if variant.hv_name == "" then {
            stage1_hir_fail(variant.hv_pos, context + ": variant name must not be empty")
        }
        if variant.hv_name in seen_variants then {
            stage1_hir_fail(variant.hv_pos,
                "variant `" + variant.hv_name + "` appears twice in choice `"
                + ch.hc_name + "`")
        }
        seen_variants[variant.hv_name] = true
        if variant.hv_id != i then {
            stage1_hir_fail(variant.hv_pos,
                context + ": variant `" + variant.hv_name + "` has id "
                + string(variant.hv_id) + ", expected " + string(i))
        }
        let mutable seen_fields: {string: boolean} = {}
        let mutable fi = 0
        while fi < variant.hv_fields.length() {
            let field = variant.hv_fields[fi]
            if field.hfld_name == "" then {
                stage1_hir_fail(field.hfld_pos,
                    context + " variant `" + variant.hv_name
                    + "`: field name must not be empty")
            }
            if field.hfld_name in seen_fields then {
                stage1_hir_fail(field.hfld_pos,
                    "field `" + field.hfld_name + "` appears twice in variant `"
                    + ch.hc_name + "." + variant.hv_name + "`")
            }
            seen_fields[field.hfld_name] = true
            stage1_hir_validate_field(field, ch.hc_type_params, arities,
                context + " variant `" + variant.hv_name + "`")
            fi += 1
        }
        i += 1
    }
}

function stage1_hir_validate_function(
    program: Stage1HirProgram,
    fn: Stage1HirFunction,
    arities: {string: integer}) {
    if fn.hf_declared_name == "" then {
        stage1_hir_fail(fn.hf_pos, "function name must not be empty")
    }
    if fn.hf_name == "" then {
        stage1_hir_fail(fn.hf_pos, "function table key must not be empty")
    }
    if fn.hf_capture_count < 0 then {
        stage1_hir_fail(fn.hf_pos,
            "function `" + fn.hf_name + "` has a negative capture count "
            + string(fn.hf_capture_count))
    }
    let mutable outer_params: [string] = []
    when fn.hf_owner_record is {
        Option.some(value: rec_name) => {
            if not fn.hf_is_method then {
                stage1_hir_fail(fn.hf_pos,
                    "function `" + fn.hf_name
                    + "` has an owner record but is not marked as a method")
            }
            let expected_name = rec_name + "#" + fn.hf_declared_name
            if fn.hf_name != expected_name then {
                stage1_hir_fail(fn.hf_pos,
                    "method `" + fn.hf_name + "` must use table key `"
                    + expected_name + "`")
            }
            when stage1_hir_find_record(program, rec_name) is {
                Option.some(value: rec) => {
                    outer_params = rec.hr_type_params
                }
                Option.none => {
                    stage1_hir_fail(fn.hf_pos,
                        "method `" + fn.hf_name + "` belongs to unknown record `"
                        + rec_name + "`")
                }
            }
        }
        Option.none => {
            if fn.hf_is_method then {
                stage1_hir_fail(fn.hf_pos,
                    "function `" + fn.hf_name
                    + "` is marked as a method but has no owner record")
            }
            if fn.hf_name != fn.hf_declared_name then {
                stage1_hir_fail(fn.hf_pos,
                    "top-level function table key `" + fn.hf_name
                    + "` does not match declared name `" + fn.hf_declared_name + "`")
            }
        }
    }
    let context = "function `" + fn.hf_name + "`"
    stage1_hir_check_unique_type_params(context, fn.hf_type_params, fn.hf_pos)
    let scope = stage1_hir_concat_strings(fn.hf_type_params, outer_params)
    let mutable outer_where: [Stage1AstWhereConstraint] = []
    let mutable outer_context = ""
    when fn.hf_owner_record is {
        Option.some(value: rec_name) => {
            when stage1_hir_find_record(program, rec_name) is {
                Option.some(value: rec) => {
                    outer_where = rec.hr_where
                    outer_context = "record `" + rec_name + "`"
                }
                Option.none => { }
            }
        }
        Option.none => { }
    }
    stage1_hir_validate_where_with_outer(scope, fn.hf_where, outer_where,
        outer_context, arities, context)
    stage1_hir_validate_param_list(context, fn.hf_params, scope, arities, false)
    when fn.hf_ret is {
        Option.some(value: t) => {
            stage1_hir_validate_type(t, scope, arities,
                context + " return type", fn.hf_pos)
        }
        Option.none => { }
    }
    stage1_hir_validate_ret_kind(context, fn.hf_pos, fn.hf_ret, fn.hf_ret_kind)
}

// ---------------------------------------------------------------- typed body verifier

record Stage1HirVerifyScope {
    hvs_items: [Stage1HirLocal],
}

record Stage1HirVerifyCtx {
    hvc_functions: [Stage1HirFunction],
    hvc_scopes: [Stage1HirVerifyScope],
    hvc_expected_ret: Stage1HirBodyKind,
    hvc_collected_locals: [Stage1HirLocal],
    hvc_next_local_id: integer,
    hvc_loops: [Option<string>],
}

function stage1_hir_verify_push_scope(mutable ctx: Stage1HirVerifyCtx) {
    let mutable items: [Stage1HirLocal] = []
    ctx.hvc_scopes.push(Stage1HirVerifyScope(hvs_items: items))
}

function stage1_hir_verify_pop_scope(mutable ctx: Stage1HirVerifyCtx) {
    if ctx.hvc_scopes.length() > 1 then {
        ctx.hvc_scopes.pop()
    }
}

function stage1_hir_verify_lookup(ctx: Stage1HirVerifyCtx, name: string) -> Option<Stage1HirLocal> {
    let mutable si = ctx.hvc_scopes.length() - 1
    while si >= 0 {
        let scope = ctx.hvc_scopes[si]
        let mutable ii = scope.hvs_items.length() - 1
        while ii >= 0 {
            let loc = scope.hvs_items[ii]
            if loc.hl_name == name then {
                return Option.some(value: loc)
            }
            ii -= 1
        }
        si -= 1
    }
    return Option.none
}

function stage1_hir_verify_declare(mutable ctx: Stage1HirVerifyCtx, local: Stage1HirLocal) {
    let mutable scope = ctx.hvc_scopes[ctx.hvc_scopes.length() - 1]
    scope.hvs_items.push(local)
}

function stage1_hir_verify_push_loop(mutable ctx: Stage1HirVerifyCtx, label: Option<string>) {
    ctx.hvc_loops.push(label)
}

function stage1_hir_verify_pop_loop(mutable ctx: Stage1HirVerifyCtx) {
    if ctx.hvc_loops.length() > 0 then {
        ctx.hvc_loops.pop()
    }
}

function stage1_hir_verify_check_loop_target(
    ctx: Stage1HirVerifyCtx,
    pos: Stage1AstPos,
    label: Option<string>,
    what: string) {
    when label is {
        Option.none => {
            if ctx.hvc_loops.length() == 0 then {
                stage1_hir_fail(pos, what + " can only be used inside a loop")
            }
        }
        Option.some(value: target) => {
            let mutable found = false
            let mutable i = ctx.hvc_loops.length() - 1
            while i >= 0 and not found {
                when ctx.hvc_loops[i] is {
                    Option.some(value: lname) => {
                        if lname == target then {
                            found = true
                        }
                    }
                    Option.none => { }
                }
                i -= 1
            }
            if not found then {
                stage1_hir_fail(pos,
                    "no enclosing loop is labeled `" + target + "`")
            }
        }
    }
}

function stage1_hir_verify_while_parts(
    mutable ctx: Stage1HirVerifyCtx,
    pos: Stage1AstPos,
    cond: Stage1HirExpr,
    body: Stage1HirBlock,
    label: Option<string>) {
    stage1_hir_verify_typed_expr(ctx, cond)
    if not stage1_hir_body_kind_equal(cond.he_kind, Stage1HirBodyKind.hbk_bool) then {
        stage1_hir_fail(pos,
            "`while` condition must have kind bool, got "
            + stage1_hir_body_kind_text(cond.he_kind))
    }
    stage1_hir_verify_push_loop(ctx, label)
    stage1_hir_verify_typed_block(ctx, body)
    stage1_hir_verify_pop_loop(ctx)
}

function stage1_hir_verify_loop_parts(
    mutable ctx: Stage1HirVerifyCtx,
    body: Stage1HirBlock,
    label: Option<string>) {
    stage1_hir_verify_push_loop(ctx, label)
    stage1_hir_verify_typed_block(ctx, body)
    stage1_hir_verify_pop_loop(ctx)
}

function stage1_hir_verify_for_iterable(
    mutable ctx: Stage1HirVerifyCtx,
    pos: Stage1AstPos,
    iterable: Stage1HirForIterable) {
    when iterable is {
        Stage1HirForIterable.hfi_range(start: start, stop: stop, inclusive: _inc) => {
            stage1_hir_verify_typed_expr(ctx, start)
            stage1_hir_verify_typed_expr(ctx, stop)
            if not stage1_hir_body_kind_equal(start.he_kind, Stage1HirBodyKind.hbk_int) then {
                stage1_hir_fail(start.he_pos,
                    "`for` range start must have kind int, got "
                    + stage1_hir_body_kind_text(start.he_kind))
            }
            if not stage1_hir_body_kind_equal(stop.he_kind, Stage1HirBodyKind.hbk_int) then {
                stage1_hir_fail(stop.he_pos,
                    "`for` range stop must have kind int, got "
                    + stage1_hir_body_kind_text(stop.he_kind))
            }
        }
        Stage1HirForIterable.hfi_expr(value: e) => {
            stage1_hir_verify_typed_expr(ctx, e)
            stage1_hir_fail(pos,
                "`for` loop iterable is not a scalar integer range; only `start until stop` or `start through stop` ranges are supported in typed HIR")
        }
    }
}

function stage1_hir_verify_for_parts(
    mutable ctx: Stage1HirVerifyCtx,
    pos: Stage1AstPos,
    bindings: [Stage1HirLocal],
    iterable: Stage1HirForIterable,
    body: Stage1HirBlock,
    label: Option<string>) {
    if bindings.length() < 1 or bindings.length() > 2 then {
        stage1_hir_fail(pos, "a `for` loop must bind one or two names")
    }
    stage1_hir_verify_for_iterable(ctx, pos, iterable)
    let mutable seen: {string: boolean} = {}
    let mutable bi = 0
    while bi < bindings.length() {
        let b = bindings[bi]
        if b.hl_is_param then {
            stage1_hir_fail(b.hl_pos,
                "`for` loop binding `" + b.hl_name + "` must not be marked as a parameter")
        }
        if b.hl_name == "" then {
            stage1_hir_fail(b.hl_pos, "`for` loop binding name must not be empty")
        }
        if b.hl_mutable then {
            stage1_hir_fail(b.hl_pos,
                "`for` loop binding `" + b.hl_name + "` must be immutable")
        }
        if not stage1_hir_body_kind_equal(b.hl_kind, Stage1HirBodyKind.hbk_int) then {
            stage1_hir_fail(b.hl_pos,
                "`for` loop binding `" + b.hl_name + "` must have kind int, got "
                + stage1_hir_body_kind_text(b.hl_kind))
        }
        when b.hl_type is {
            Option.some(value: t) => {
                let expected = stage1_hir_body_kind_of_typ(t)
                if not stage1_hir_body_kind_is_known(expected) then {
                    stage1_hir_fail(b.hl_pos,
                        "`for` loop binding `" + b.hl_name + "` annotation `"
                        + stage1_ast.type_text(t) + "` is outside basic kinds")
                }
                if not stage1_hir_body_kind_equal(b.hl_kind, expected) then {
                    stage1_hir_fail(b.hl_pos,
                        "`for` loop binding `" + b.hl_name + "` kind "
                        + stage1_hir_body_kind_text(b.hl_kind)
                        + " does not match annotation `" + stage1_ast.type_text(t) + "`")
                }
            }
            Option.none => { }
        }
        if b.hl_name != "_" then {
            if b.hl_name in seen then {
                stage1_hir_fail(b.hl_pos,
                    "`for` loop binds `" + b.hl_name + "` more than once")
            }
            seen[b.hl_name] = true
        }
        if b.hl_id != ctx.hvc_next_local_id then {
            stage1_hir_fail(b.hl_pos,
                "`for` loop binding `" + b.hl_name + "` has id " + string(b.hl_id)
                + ", expected " + string(ctx.hvc_next_local_id))
        }
        ctx.hvc_next_local_id = ctx.hvc_next_local_id + 1
        ctx.hvc_collected_locals.push(b)
        bi += 1
    }
    stage1_hir_verify_push_loop(ctx, label)
    stage1_hir_verify_push_scope(ctx)
    bi = 0
    while bi < bindings.length() {
        stage1_hir_verify_declare(ctx, bindings[bi])
        bi += 1
    }
    stage1_hir_verify_typed_block(ctx, body)
    stage1_hir_verify_pop_scope(ctx)
    stage1_hir_verify_pop_loop(ctx)
}

// Verifies every parameter default expression on a function (typed or raw
// body).  Raw defaults are allowed only on raw-body functions; typed defaults
// must be well-typed in the scope of the earlier parameters and match the
// parameter kind.
function stage1_hir_verify_function_defaults(program: Stage1HirProgram, fn: Stage1HirFunction) {
    let mutable param_items: [Stage1HirLocal] = []
    let mutable i = 0
    while i < fn.hf_params.length() {
        let p = fn.hf_params[i]
        let expected_kind = stage1_hir_body_kind_of_typ(p.hp_type)
        when p.hp_default is {
            Option.some(value: d) => {
                when d is {
                    Stage1HirDefault.hdf_raw(expr: _ast_expr) => {
                        when fn.hf_body_repr is {
                            Stage1HirBody.hb_typed(body: _b) => {
                                stage1_hir_fail(p.hp_pos,
                                    "function `" + fn.hf_name + "` parameter `" + p.hp_name
                                    + "`: typed body cannot represent an unconverted default expression")
                            }
                            Stage1HirBody.hb_raw_ast(reason: _r, stmts: _s) => { }
                        }
                    }
                    Stage1HirDefault.hdf_typed(expr: e) => {
                        if not stage1_hir_body_kind_is_known(expected_kind) then {
                            stage1_hir_fail(p.hp_pos,
                                "function `" + fn.hf_name + "` parameter `" + p.hp_name
                                + "`: default value requires a basic parameter type")
                        }
                        let mutable scopes: [Stage1HirVerifyScope] = []
                        scopes.push(Stage1HirVerifyScope(hvs_items: param_items))
                        let mutable dctx = Stage1HirVerifyCtx(
                            hvc_functions: program.hh_functions,
                            hvc_scopes: scopes,
                            hvc_expected_ret: expected_kind,
                            hvc_collected_locals: [],
                            hvc_next_local_id: 0,
                            hvc_loops: [])
                        stage1_hir_verify_typed_expr(dctx, e)
                        if not stage1_hir_body_kind_equal(e.he_kind, expected_kind) then {
                            stage1_hir_fail(p.hp_pos,
                                "function `" + fn.hf_name + "` parameter `" + p.hp_name
                                + "` default has kind "
                                + stage1_hir_body_kind_text(e.he_kind)
                                + " but parameter expects "
                                + stage1_hir_body_kind_text(expected_kind))
                        }
                    }
                }
            }
            Option.none => { }
        }
        param_items.push(Stage1HirLocal(
            hl_id: i,
            hl_name: p.hp_name,
            hl_kind: expected_kind,
            hl_type: Option.some(value: p.hp_type),
            hl_mutable: p.hp_mutable,
            hl_is_param: true,
            hl_pos: p.hp_pos))
        i += 1
    }
}

function stage1_hir_find_param_index(fn: Stage1HirFunction, name: string) -> Option<integer> {
    let mutable i = 0
    while i < fn.hf_params.length() {
        if fn.hf_params[i].hp_name == name then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function stage1_hir_param_has_default(p: Stage1HirParam) -> boolean {
    when p.hp_default is {
        Option.some(value: _d) => { return true }
        Option.none => { return false }
    }
    return false
}

function stage1_hir_param_default_is_typed(p: Stage1HirParam) -> boolean {
    when p.hp_default is {
        Option.some(value: d) => {
            when d is {
                Stage1HirDefault.hdf_typed(expr: _e) => { return true }
                Stage1HirDefault.hdf_raw(expr: _a) => { return false }
            }
        }
        Option.none => { return false }
    }
    return false
}

function stage1_hir_local_summary_equal(a: Stage1HirLocal, b: Stage1HirLocal) -> boolean {
    if a.hl_id != b.hl_id then { return false }
    if a.hl_name != b.hl_name then { return false }
    if a.hl_mutable != b.hl_mutable then { return false }
    if a.hl_is_param != b.hl_is_param then { return false }
    if a.hl_pos.line != b.hl_pos.line then { return false }
    if a.hl_pos.column != b.hl_pos.column then { return false }
    if not stage1_hir_body_kind_equal(a.hl_kind, b.hl_kind) then { return false }
    if stage1_hir_option_type_text(a.hl_type) != stage1_hir_option_type_text(b.hl_type) then {
        return false
    }
    return true
}

function stage1_hir_verify_expr_kind(e: Stage1HirExpr, expected: Stage1HirBodyKind, what: string) {
    if not stage1_hir_body_kind_equal(e.he_kind, expected) then {
        stage1_hir_fail(e.he_pos,
            what + " has kind " + stage1_hir_body_kind_text(e.he_kind)
            + " but expected " + stage1_hir_body_kind_text(expected))
    }
}

function stage1_hir_verify_cast_target(
    pos: Stage1AstPos,
    ty: Stage1AstTyp,
    target_kind: Stage1HirBodyKind,
    what: string) {
    when ty is {
        Stage1AstTyp.basic(name: n) => {
            let expected = stage1_hir_body_kind_of_type_name(n)
            if not stage1_hir_body_kind_is_scalar(expected) then {
                stage1_hir_fail(pos,
                    what + " target type `" + n + "` is outside the scalar subset")
            }
            if not stage1_hir_body_kind_equal(target_kind, expected) then {
                stage1_hir_fail(pos,
                    what + " target kind " + stage1_hir_body_kind_text(target_kind)
                    + " does not match type `" + n + "` (expected "
                    + stage1_hir_body_kind_text(expected) + ")")
            }
        }
        _ => {
            stage1_hir_fail(pos, what + " target must be a basic scalar type")
        }
    }
}

function stage1_hir_binary_result_kind(
    pos: Stage1AstPos,
    op: string,
    lk: Stage1HirBodyKind,
    rk: Stage1HirBodyKind) -> Stage1HirBodyKind {
    if op == "and" or op == "or" then {
        if (not stage1_hir_body_kind_equal(lk, Stage1HirBodyKind.hbk_bool)
            or not stage1_hir_body_kind_equal(rk, Stage1HirBodyKind.hbk_bool)) then {
            stage1_hir_fail(pos,
                "binary `" + op + "` requires bool operands, got "
                + stage1_hir_body_kind_text(lk) + " and "
                + stage1_hir_body_kind_text(rk))
        }
        return Stage1HirBodyKind.hbk_bool
    }
    if stage1_hir_is_equality_op(op) then {
        if (not stage1_hir_body_kind_is_scalar(lk)
            or not stage1_hir_body_kind_is_scalar(rk)) then {
            stage1_hir_fail(pos,
                "binary `" + op + "` requires scalar operands (int/float/bool/char), got "
                + stage1_hir_body_kind_text(lk) + " and "
                + stage1_hir_body_kind_text(rk))
        }
        if not stage1_hir_body_kind_equal(lk, rk) then {
            stage1_hir_fail(pos,
                "binary `" + op + "` requires matching operand kinds, got "
                + stage1_hir_body_kind_text(lk) + " and "
                + stage1_hir_body_kind_text(rk))
        }
        return Stage1HirBodyKind.hbk_bool
    }
    if stage1_hir_is_ordered_op(op) then {
        if (not stage1_hir_body_kind_is_ordered_scalar(lk)
            or not stage1_hir_body_kind_is_ordered_scalar(rk)) then {
            stage1_hir_fail(pos,
                "binary `" + op + "` requires ordered scalar operands (int/float/char), got "
                + stage1_hir_body_kind_text(lk) + " and "
                + stage1_hir_body_kind_text(rk))
        }
        if not stage1_hir_body_kind_equal(lk, rk) then {
            stage1_hir_fail(pos,
                "binary `" + op + "` requires matching operand kinds, got "
                + stage1_hir_body_kind_text(lk) + " and "
                + stage1_hir_body_kind_text(rk))
        }
        return Stage1HirBodyKind.hbk_bool
    }
    if stage1_hir_is_arith_op(op) then {
        if (not stage1_hir_body_kind_is_numeric(lk)
            or not stage1_hir_body_kind_is_numeric(rk)) then {
            stage1_hir_fail(pos,
                "binary `" + op + "` requires numeric operands (int/float), got "
                + stage1_hir_body_kind_text(lk) + " and "
                + stage1_hir_body_kind_text(rk))
        }
        if not stage1_hir_body_kind_equal(lk, rk) then {
            stage1_hir_fail(pos,
                "binary `" + op + "` requires matching operand kinds, got "
                + stage1_hir_body_kind_text(lk) + " and "
                + stage1_hir_body_kind_text(rk))
        }
        return lk
    }
    if stage1_hir_is_bitwise_op(op) then {
        if (not stage1_hir_body_kind_equal(lk, Stage1HirBodyKind.hbk_int)
            or not stage1_hir_body_kind_equal(rk, Stage1HirBodyKind.hbk_int)) then {
            stage1_hir_fail(pos,
                "binary `" + op + "` requires int operands, got "
                + stage1_hir_body_kind_text(lk) + " and "
                + stage1_hir_body_kind_text(rk))
        }
        return Stage1HirBodyKind.hbk_int
    }
    stage1_hir_fail(pos, "unsupported binary operator `" + op + "`")
    return Stage1HirBodyKind.hbk_unknown
}

function stage1_hir_verify_typed_expr(mutable ctx: Stage1HirVerifyCtx, e: Stage1HirExpr) {
    when e.he_desc is {
        Stage1HirExprDesc.he_int_lit(value: _n) => {
            stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_int, "integer literal")
        }
        Stage1HirExprDesc.he_bool_lit(value: _b) => {
            stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_bool, "boolean literal")
        }
        Stage1HirExprDesc.he_float_bits(bits: _bits) => {
            stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_float, "float literal")
        }
        Stage1HirExprDesc.he_char_lit(value: _c) => {
            stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_char, "character literal")
        }
        Stage1HirExprDesc.he_string_lit(value: _s) => {
            stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_string, "string literal")
        }
        Stage1HirExprDesc.he_unit_lit => {
            stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_unit, "unit literal")
        }
        Stage1HirExprDesc.he_var(name: name) => {
            when stage1_hir_verify_lookup(ctx, name) is {
                Option.none => {
                    stage1_hir_fail(e.he_pos, "undefined variable `" + name + "`")
                }
                Option.some(value: loc) => {
                    if not stage1_hir_body_kind_equal(e.he_kind, loc.hl_kind) then {
                        stage1_hir_fail(e.he_pos,
                            "variable `" + name + "` has kind "
                            + stage1_hir_body_kind_text(loc.hl_kind)
                            + " but expression records "
                            + stage1_hir_body_kind_text(e.he_kind))
                    }
                }
            }
        }
        Stage1HirExprDesc.he_unary(op: op, operand: operand) => {
            stage1_hir_verify_typed_expr(ctx, operand)
            if op == "not" then {
                if not stage1_hir_body_kind_equal(operand.he_kind, Stage1HirBodyKind.hbk_bool) then {
                    stage1_hir_fail(e.he_pos,
                        "unary `not` requires bool operand, got "
                        + stage1_hir_body_kind_text(operand.he_kind))
                }
                stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_bool, "unary `not`")
            } else if op == "-" or op == "+" then {
                if not stage1_hir_body_kind_is_numeric(operand.he_kind) then {
                    stage1_hir_fail(e.he_pos,
                        "unary `" + op + "` requires int or float operand, got "
                        + stage1_hir_body_kind_text(operand.he_kind))
                }
                stage1_hir_verify_expr_kind(e, operand.he_kind, "unary `" + op + "`")
            } else if op == "~" then {
                if not stage1_hir_body_kind_equal(operand.he_kind, Stage1HirBodyKind.hbk_int) then {
                    stage1_hir_fail(e.he_pos,
                        "unary `~` requires int operand, got "
                        + stage1_hir_body_kind_text(operand.he_kind))
                }
                stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_int, "unary `~`")
            } else {
                stage1_hir_fail(e.he_pos, "unsupported unary operator `" + op + "`")
            }
        }
        Stage1HirExprDesc.he_binary(op: op, left: left, right: right) => {
            stage1_hir_verify_typed_expr(ctx, left)
            stage1_hir_verify_typed_expr(ctx, right)
            let expected = stage1_hir_binary_result_kind(e.he_pos, op, left.he_kind, right.he_kind)
            if not stage1_hir_body_kind_equal(e.he_kind, expected) then {
                stage1_hir_fail(e.he_pos,
                    "binary `" + op + "` records kind "
                    + stage1_hir_body_kind_text(e.he_kind) + " but expected "
                    + stage1_hir_body_kind_text(expected))
            }
        }
        Stage1HirExprDesc.he_as(value: v, target_type: ty, target_kind: tk) => {
            stage1_hir_verify_typed_expr(ctx, v)
            stage1_hir_verify_cast_target(e.he_pos, ty, tk, "`as`")
            if not stage1_hir_body_kind_equal(e.he_kind, tk) then {
                stage1_hir_fail(e.he_pos,
                    "`as` expression records kind " + stage1_hir_body_kind_text(e.he_kind)
                    + " but target kind is " + stage1_hir_body_kind_text(tk))
            }
        }
        Stage1HirExprDesc.he_is(value: v, target_type: ty, target_kind: tk) => {
            stage1_hir_verify_typed_expr(ctx, v)
            stage1_hir_verify_cast_target(e.he_pos, ty, tk, "`is`")
            stage1_hir_verify_expr_kind(e, Stage1HirBodyKind.hbk_bool, "`is` expression")
        }
        Stage1HirExprDesc.he_call(name: name, args: args) => {
            let mutable i = 0
            while i < args.length() {
                stage1_hir_verify_typed_expr(ctx, args[i])
                i += 1
            }
            when stage1_hir_find_function_in(ctx.hvc_functions, name) is {
                Option.none => {
                    stage1_hir_fail(e.he_pos, "call to unknown function `" + name + "`")
                }
                Option.some(value: callee) => {
                    when stage1_hir_signature_body_reason(callee) is {
                        Option.some(value: reason) => {
                            stage1_hir_fail(e.he_pos,
                                "call to `" + name + "`: callee signature is not supported in typed bodies ("
                                + stage1_hir_raw_body_reason_text(reason) + ")")
                        }
                        Option.none => { }
                    }
                    let n = callee.hf_params.length()
                    if args.length() > n then {
                        stage1_hir_fail(e.he_pos,
                            "call to `" + name + "` expects "
                            + string(n) + " arguments but got "
                            + string(args.length()))
                    }
                    let mutable j = 0
                    while j < args.length() {
                        let p = callee.hf_params[j]
                        let pk = stage1_hir_body_kind_of_typ(p.hp_type)
                        if not stage1_hir_body_kind_equal(args[j].he_kind, pk) then {
                            stage1_hir_fail(e.he_pos,
                                "call to `" + name + "`: argument " + string(j)
                                + " has kind " + stage1_hir_body_kind_text(args[j].he_kind)
                                + " but parameter `" + p.hp_name + "` expects "
                                + stage1_hir_body_kind_text(pk))
                        }
                        j += 1
                    }
                    j = args.length()
                    while j < n {
                        let p = callee.hf_params[j]
                        if not stage1_hir_param_has_default(p) then {
                            stage1_hir_fail(e.he_pos,
                                "call to `" + name + "` expects "
                                + string(n) + " arguments but got "
                                + string(args.length()))
                        }
                        if not stage1_hir_param_default_is_typed(p) then {
                            stage1_hir_fail(e.he_pos,
                                "call to `" + name + "`: parameter `" + p.hp_name
                                + "` has a default value that was not converted to typed HIR")
                        }
                        j += 1
                    }
                    let rk = stage1_hir_body_kind_of_ret_option(callee.hf_ret)
                    if not stage1_hir_body_kind_equal(e.he_kind, rk) then {
                        stage1_hir_fail(e.he_pos,
                            "call to `" + name + "` records kind "
                            + stage1_hir_body_kind_text(e.he_kind)
                            + " but callee returns " + stage1_hir_body_kind_text(rk))
                    }
                }
            }
        }
        Stage1HirExprDesc.he_call_args(name: name, args: args) => {
            let mutable i = 0
            while i < args.length() {
                stage1_hir_verify_typed_expr(ctx, args[i].hca_value)
                i += 1
            }
            when stage1_hir_find_function_in(ctx.hvc_functions, name) is {
                Option.none => {
                    stage1_hir_fail(e.he_pos, "call to unknown function `" + name + "`")
                }
                Option.some(value: callee) => {
                    when stage1_hir_signature_body_reason(callee) is {
                        Option.some(value: reason) => {
                            stage1_hir_fail(e.he_pos,
                                "call to `" + name + "`: callee signature is not supported in typed bodies ("
                                + stage1_hir_raw_body_reason_text(reason) + ")")
                        }
                        Option.none => { }
                    }
                    let n = callee.hf_params.length()
                    let mutable arg_for_param: [integer] = []
                    let mutable k = 0
                    while k < n {
                        arg_for_param.push(-1)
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
                                    stage1_hir_fail(arg.hca_value.he_pos,
                                        "positional arguments must come before named arguments")
                                }
                                if next_pos >= n then {
                                    stage1_hir_fail(arg.hca_value.he_pos,
                                        "too many arguments for call to `" + name + "`")
                                }
                                idx = next_pos
                                next_pos = next_pos + 1
                            }
                            Option.some(value: pname) => {
                                saw_named = true
                                when stage1_hir_find_param_index(callee, pname) is {
                                    Option.some(value: found) => { idx = found }
                                    Option.none => {
                                        stage1_hir_fail(arg.hca_value.he_pos,
                                            "call to `" + name + "` has no parameter named `"
                                            + pname + "`")
                                    }
                                }
                            }
                        }
                        if arg_for_param[idx] >= 0 then {
                            stage1_hir_fail(arg.hca_value.he_pos,
                                "the argument for `" + callee.hf_params[idx].hp_name
                                + "` of `" + name + "` is given more than once")
                        }
                        arg_for_param[idx] = ai
                        ai += 1
                    }
                    let mutable pi = 0
                    while pi < n {
                        let p = callee.hf_params[pi]
                        if arg_for_param[pi] < 0 then {
                            if not stage1_hir_param_has_default(p) then {
                                stage1_hir_fail(e.he_pos,
                                    "call to `" + name + "` is missing argument `"
                                    + p.hp_name + "`")
                            }
                            if not stage1_hir_param_default_is_typed(p) then {
                                stage1_hir_fail(e.he_pos,
                                    "call to `" + name + "`: parameter `" + p.hp_name
                                    + "` has a default value that was not converted to typed HIR")
                            }
                        } else {
                            let arg_expr = args[arg_for_param[pi]].hca_value
                            let pk = stage1_hir_body_kind_of_typ(p.hp_type)
                            if not stage1_hir_body_kind_equal(arg_expr.he_kind, pk) then {
                                stage1_hir_fail(e.he_pos,
                                    "call to `" + name + "`: argument `" + p.hp_name
                                    + "` has kind " + stage1_hir_body_kind_text(arg_expr.he_kind)
                                    + " but parameter expects " + stage1_hir_body_kind_text(pk))
                            }
                        }
                        pi += 1
                    }
                    let rk = stage1_hir_body_kind_of_ret_option(callee.hf_ret)
                    if not stage1_hir_body_kind_equal(e.he_kind, rk) then {
                        stage1_hir_fail(e.he_pos,
                            "call to `" + name + "` records kind "
                            + stage1_hir_body_kind_text(e.he_kind)
                            + " but callee returns " + stage1_hir_body_kind_text(rk))
                    }
                }
            }
        }
    }
}

function stage1_hir_verify_typed_block(mutable ctx: Stage1HirVerifyCtx, block: Stage1HirBlock) {
    stage1_hir_verify_push_scope(ctx)
    let mutable i = 0
    while i < block.hblk_stmts.length() {
        stage1_hir_verify_typed_stmt(ctx, block.hblk_stmts[i])
        i += 1
    }
    stage1_hir_verify_pop_scope(ctx)
}

function stage1_hir_verify_typed_stmt(mutable ctx: Stage1HirVerifyCtx, stmt: Stage1HirStmt) {
    when stmt.hs_desc is {
        Stage1HirStmtDesc.hs_let(local: local, value: value) => {
            stage1_hir_verify_typed_expr(ctx, value)
            if local.hl_is_param then {
                stage1_hir_fail(stmt.hs_pos,
                    "`let` local `" + local.hl_name + "` must not be marked as a parameter")
            }
            if local.hl_name == "" then {
                stage1_hir_fail(stmt.hs_pos, "`let` local name must not be empty")
            }
            if not stage1_hir_body_kind_is_known(local.hl_kind) then {
                stage1_hir_fail(stmt.hs_pos,
                    "local `" + local.hl_name + "` has unknown kind")
            }
            when local.hl_type is {
                Option.some(value: t) => {
                    let expected = stage1_hir_body_kind_of_typ(t)
                    if not stage1_hir_body_kind_is_known(expected) then {
                        stage1_hir_fail(stmt.hs_pos,
                            "local `" + local.hl_name + "` annotation `"
                            + stage1_ast.type_text(t) + "` is outside basic kinds")
                    }
                    if not stage1_hir_body_kind_equal(local.hl_kind, expected) then {
                        stage1_hir_fail(stmt.hs_pos,
                            "local `" + local.hl_name + "` kind "
                            + stage1_hir_body_kind_text(local.hl_kind)
                            + " does not match annotation `" + stage1_ast.type_text(t)
                            + "` (expected " + stage1_hir_body_kind_text(expected) + ")")
                    }
                }
                Option.none => { }
            }
            if not stage1_hir_body_kind_equal(local.hl_kind, value.he_kind) then {
                stage1_hir_fail(stmt.hs_pos,
                    "initializer for `" + local.hl_name + "` has kind "
                    + stage1_hir_body_kind_text(value.he_kind) + " but local kind is "
                    + stage1_hir_body_kind_text(local.hl_kind))
            }
            let scope = ctx.hvc_scopes[ctx.hvc_scopes.length() - 1]
            let mutable di = 0
            while di < scope.hvs_items.length() {
                if scope.hvs_items[di].hl_name == local.hl_name then {
                    stage1_hir_fail(stmt.hs_pos,
                        "`" + local.hl_name + "` is already declared in this block")
                }
                di += 1
            }
            if local.hl_id != ctx.hvc_next_local_id then {
                stage1_hir_fail(stmt.hs_pos,
                    "local `" + local.hl_name + "` has id " + string(local.hl_id)
                    + ", expected " + string(ctx.hvc_next_local_id))
            }
            ctx.hvc_next_local_id = ctx.hvc_next_local_id + 1
            ctx.hvc_collected_locals.push(local)
            stage1_hir_verify_declare(ctx, local)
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
                stage1_hir_fail(stmt.hs_pos, "typed body assignment target must be a variable")
            }
            when stage1_hir_verify_lookup(ctx, target_name) is {
                Option.none => {
                    stage1_hir_fail(stmt.hs_pos,
                        "undefined variable `" + target_name + "` in assignment")
                }
                Option.some(value: local) => {
                    if not local.hl_mutable then {
                        stage1_hir_fail(stmt.hs_pos,
                            "cannot assign to `" + target_name
                            + "` because it is not declared with `let mutable`")
                    }
                }
            }
            stage1_hir_verify_typed_expr(ctx, target)
            if not stage1_hir_supported_assign_op(op) then {
                stage1_hir_fail(stmt.hs_pos, "unsupported assignment operator `" + op + "`")
            }
            stage1_hir_verify_typed_expr(ctx, value)
            let target_kind = target.he_kind
            if op == "=" then {
                if not stage1_hir_body_kind_equal(target_kind, value.he_kind) then {
                    stage1_hir_fail(stmt.hs_pos,
                        "assignment to `" + target_name + "` expects kind "
                        + stage1_hir_body_kind_text(target_kind) + " but got "
                        + stage1_hir_body_kind_text(value.he_kind))
                }
            } else {
                let bop = op[from 0 until op.length() - 1]
                let result_kind = stage1_hir_binary_result_kind(
                    stmt.hs_pos, bop, target_kind, value.he_kind)
                if not stage1_hir_body_kind_equal(target_kind, result_kind) then {
                    stage1_hir_fail(stmt.hs_pos,
                        "compound assignment `" + op + "` on `" + target_name
                        + "` expects result kind " + stage1_hir_body_kind_text(target_kind)
                        + " but operation yields " + stage1_hir_body_kind_text(result_kind))
                }
            }
        }
        Stage1HirStmtDesc.hs_expr(value: value) => {
            stage1_hir_verify_typed_expr(ctx, value)
        }
        Stage1HirStmtDesc.hs_if(cond: cond, then_block: then_block, else_block: else_block) => {
            stage1_hir_verify_typed_expr(ctx, cond)
            if not stage1_hir_body_kind_equal(cond.he_kind, Stage1HirBodyKind.hbk_bool) then {
                stage1_hir_fail(stmt.hs_pos,
                    "`if` condition must have kind bool, got "
                    + stage1_hir_body_kind_text(cond.he_kind))
            }
            stage1_hir_verify_typed_block(ctx, then_block)
            when else_block is {
                Option.some(value: eb) => { stage1_hir_verify_typed_block(ctx, eb) }
                Option.none => { }
            }
        }
        Stage1HirStmtDesc.hs_while(cond: cond, body: body) => {
            stage1_hir_verify_while_parts(
                ctx, stmt.hs_pos, cond, body, Option.none)
        }
        Stage1HirStmtDesc.hs_loop(body: body) => {
            stage1_hir_verify_loop_parts(ctx, body, Option.none)
        }
        Stage1HirStmtDesc.hs_for(bindings: bindings, iterable: iterable, body: body) => {
            stage1_hir_verify_for_parts(
                ctx, stmt.hs_pos, bindings, iterable, body, Option.none)
        }
        Stage1HirStmtDesc.hs_labeled(label: label, inner: inner) => {
            if label == "" then {
                stage1_hir_fail(stmt.hs_pos, "loop label must not be empty")
            }
            when inner.hs_desc is {
                Stage1HirStmtDesc.hs_while(cond: cond, body: body) => {
                    stage1_hir_verify_while_parts(
                        ctx, inner.hs_pos, cond, body, Option.some(value: label))
                }
                Stage1HirStmtDesc.hs_loop(body: body) => {
                    stage1_hir_verify_loop_parts(
                        ctx, body, Option.some(value: label))
                }
                Stage1HirStmtDesc.hs_for(bindings: bindings, iterable: iterable, body: body) => {
                    stage1_hir_verify_for_parts(
                        ctx, inner.hs_pos, bindings, iterable, body,
                        Option.some(value: label))
                }
                _ => {
                    stage1_hir_fail(stmt.hs_pos,
                        "typed body label must be attached to a `while`, `loop`, or `for` statement")
                }
            }
        }
        Stage1HirStmtDesc.hs_break(label: label) => {
            stage1_hir_verify_check_loop_target(ctx, stmt.hs_pos, label, "`break`")
        }
        Stage1HirStmtDesc.hs_continue(label: label) => {
            stage1_hir_verify_check_loop_target(ctx, stmt.hs_pos, label, "`continue`")
        }
        Stage1HirStmtDesc.hs_return(value: value) => {
            when value is {
                Option.none => {
                    if not stage1_hir_body_kind_equal(
                        ctx.hvc_expected_ret, Stage1HirBodyKind.hbk_unit) then {
                        stage1_hir_fail(stmt.hs_pos,
                            "return without a value in function returning "
                            + stage1_hir_body_kind_text(ctx.hvc_expected_ret))
                    }
                }
                Option.some(value: e) => {
                    stage1_hir_verify_typed_expr(ctx, e)
                    if not stage1_hir_body_kind_equal(e.he_kind, ctx.hvc_expected_ret) then {
                        stage1_hir_fail(stmt.hs_pos,
                            "return kind " + stage1_hir_body_kind_text(e.he_kind)
                            + " does not match function return kind "
                            + stage1_hir_body_kind_text(ctx.hvc_expected_ret))
                    }
                }
            }
        }
        Stage1HirStmtDesc.hs_block(body: body) => {
            stage1_hir_verify_typed_block(ctx, body)
        }
    }
}

function stage1_hir_verify_typed_body(
    program: Stage1HirProgram,
    fn: Stage1HirFunction,
    body: Stage1HirTypedBody) {
    if fn.hf_naked then {
        stage1_hir_fail(fn.hf_pos,
            "function `" + fn.hf_name + "`: typed body cannot represent naked functions")
    }
    if fn.hf_is_method then {
        stage1_hir_fail(fn.hf_pos,
            "function `" + fn.hf_name + "`: typed body cannot represent methods")
    }
    when fn.hf_owner_record is {
        Option.some(value: _owner) => {
            stage1_hir_fail(fn.hf_pos,
                "function `" + fn.hf_name + "`: typed body cannot represent methods")
        }
        Option.none => { }
    }
    let ret_kind = stage1_hir_body_kind_of_ret_option(fn.hf_ret)
    if not stage1_hir_body_kind_is_known(ret_kind) then {
        stage1_hir_fail(fn.hf_pos,
            "function `" + fn.hf_name + "`: typed body requires a basic return type")
    }
    if body.htb_params.length() != fn.hf_params.length() then {
        stage1_hir_fail(fn.hf_pos,
            "function `" + fn.hf_name + "`: typed body has "
            + string(body.htb_params.length())
            + " parameters but the signature has "
            + string(fn.hf_params.length()))
    }
    let mutable param_items: [Stage1HirLocal] = []
    let mutable i = 0
    while i < fn.hf_params.length() {
        let p = fn.hf_params[i]
        let loc = body.htb_params[i]
        let context = "function `" + fn.hf_name + "` parameter `" + p.hp_name + "`"
        if not loc.hl_is_param then {
            stage1_hir_fail(loc.hl_pos,
                context + ": typed body parameter entry is not marked as a parameter")
        }
        if loc.hl_id != i then {
            stage1_hir_fail(loc.hl_pos,
                context + ": parameter id " + string(loc.hl_id)
                + " does not match position " + string(i))
        }
        if loc.hl_name != p.hp_name then {
            stage1_hir_fail(loc.hl_pos,
                context + ": typed body parameter name `" + loc.hl_name
                + "` does not match signature name `" + p.hp_name + "`")
        }
        if loc.hl_mutable != p.hp_mutable then {
            stage1_hir_fail(loc.hl_pos, context + ": mutability does not match the signature")
        }
        if p.hp_self then {
            stage1_hir_fail(loc.hl_pos, context + ": typed body cannot represent `self` parameters")
        }
        let expected_kind = stage1_hir_body_kind_of_typ(p.hp_type)
        if not stage1_hir_body_kind_is_known(expected_kind) then {
            stage1_hir_fail(loc.hl_pos,
                context + ": parameter type `" + stage1_ast.type_text(p.hp_type)
                + "` is outside basic kinds")
        }
        if not stage1_hir_body_kind_equal(loc.hl_kind, expected_kind) then {
            stage1_hir_fail(loc.hl_pos,
                context + ": kind " + stage1_hir_body_kind_text(loc.hl_kind)
                + " does not match type `" + stage1_ast.type_text(p.hp_type)
                + "` (expected " + stage1_hir_body_kind_text(expected_kind) + ")")
        }
        when loc.hl_type is {
            Option.some(value: t) => {
                if stage1_ast.type_text(t) != stage1_ast.type_text(p.hp_type) then {
                    stage1_hir_fail(loc.hl_pos,
                        context + ": recorded type `" + stage1_ast.type_text(t)
                        + "` does not match signature type `"
                        + stage1_ast.type_text(p.hp_type) + "`")
                }
            }
            Option.none => {
                stage1_hir_fail(loc.hl_pos, context + ": parameter type annotation missing")
            }
        }
        param_items.push(loc)
        i += 1
    }
    let mutable scopes: [Stage1HirVerifyScope] = []
    scopes.push(Stage1HirVerifyScope(hvs_items: param_items))
    let mutable ctx = Stage1HirVerifyCtx(
        hvc_functions: program.hh_functions,
        hvc_scopes: scopes,
        hvc_expected_ret: ret_kind,
        hvc_collected_locals: [],
        hvc_next_local_id: fn.hf_params.length(),
        hvc_loops: [])
    stage1_hir_verify_push_scope(ctx)
    let mutable si = 0
    while si < body.htb_stmts.length() {
        stage1_hir_verify_typed_stmt(ctx, body.htb_stmts[si])
        si += 1
    }
    stage1_hir_verify_pop_scope(ctx)
    if ctx.hvc_collected_locals.length() != body.htb_locals.length() then {
        stage1_hir_fail(fn.hf_pos,
            "function `" + fn.hf_name + "`: typed body local table has "
            + string(body.htb_locals.length()) + " entries but statements declare "
            + string(ctx.hvc_collected_locals.length()))
    }
    i = 0
    while i < body.htb_locals.length() {
        let expected = ctx.hvc_collected_locals[i]
        let actual = body.htb_locals[i]
        if not stage1_hir_local_summary_equal(actual, expected) then {
            stage1_hir_fail(fn.hf_pos,
                "function `" + fn.hf_name + "`: typed body local table entry "
                + string(i) + " does not match the let statement it summarizes")
        }
        i += 1
    }
}

function stage1_hir_verify_function_body(program: Stage1HirProgram, fn: Stage1HirFunction) {
    when fn.hf_body_repr is {
        Stage1HirBody.hb_raw_ast(reason: _reason, stmts: raw) => {
            if raw.hab_stmts.length() != fn.hf_body.hab_stmts.length() then {
                stage1_hir_fail(fn.hf_pos,
                    "function `" + fn.hf_name
                    + "`: raw AST body representation does not match wrapped body statement count")
            }
        }
        Stage1HirBody.hb_typed(body: body) => {
            stage1_hir_verify_typed_body(program, fn, body)
        }
    }
}

// ---------------------------------------------------------------- verifier

function stage1_hir_verify_program_or_throw(program: Stage1HirProgram) {
    when program.hh_module_name is {
        Option.some(value: m) => {
            if m == "" then {
                stage1_hir_fail_at(0, 0, "module name must not be empty")
            }
        }
        Option.none => { }
    }

    // Import metadata: alias consistency and uniqueness.
    let mutable seen_imports: {string: Stage1AstPos} = {}
    let mutable i = 0
    while i < program.hh_imports.length() {
        let imp = program.hh_imports[i]
        if imp.hi_path == "" then {
            stage1_hir_fail(imp.hi_pos, "import path must not be empty")
        }
        if imp.hi_resolved_alias == "" then {
            stage1_hir_fail(imp.hi_pos, "import alias must not be empty")
        }
        when imp.hi_alias is {
            Option.some(value: explicit) => {
                if imp.hi_resolved_alias != explicit then {
                    stage1_hir_fail(imp.hi_pos,
                        "import resolved alias `" + imp.hi_resolved_alias
                        + "` does not match explicit alias `" + explicit + "`")
                }
            }
            Option.none => {
                let derived = stage1_hir_import_alias(imp.hi_path)
                if imp.hi_resolved_alias != derived then {
                    stage1_hir_fail(imp.hi_pos,
                        "import resolved alias `" + imp.hi_resolved_alias
                        + "` does not match derived alias `" + derived + "`")
                }
            }
        }
        if imp.hi_resolved_alias in seen_imports then {
            stage1_hir_fail(imp.hi_pos,
                "the import name `" + imp.hi_resolved_alias
                + "` is already used by another import")
        }
        seen_imports[imp.hi_resolved_alias] = imp.hi_pos
        i += 1
    }

    // Declaration namespace shared across tables (mirrors lower's decl_names).
    let mutable decl_entries: [(string, Stage1AstPos)] = []
    i = 0
    while i < program.hh_functions.length() {
        let fn = program.hh_functions[i]
        when fn.hf_owner_record is {
            Option.none => {
                decl_entries.push((fn.hf_declared_name, fn.hf_pos))
            }
            Option.some(value: _owner) => { }
        }
        i += 1
    }
    i = 0
    while i < program.hh_globals.length() {
        decl_entries.push((program.hh_globals[i].hg_name, program.hh_globals[i].hg_pos))
        i += 1
    }
    i = 0
    while i < program.hh_records.length() {
        decl_entries.push((program.hh_records[i].hr_name, program.hh_records[i].hr_pos))
        i += 1
    }
    i = 0
    while i < program.hh_choices.length() {
        decl_entries.push((program.hh_choices[i].hc_name, program.hh_choices[i].hc_pos))
        i += 1
    }
    i = 0
    while i < program.hh_interfaces.length() {
        decl_entries.push((program.hh_interfaces[i].hi_name, program.hh_interfaces[i].hi_pos))
        i += 1
    }
    i = 0
    while i < program.hh_aliases.length() {
        decl_entries.push((program.hh_aliases[i].ha_name, program.hh_aliases[i].ha_pos))
        i += 1
    }
    i = 0
    while i < program.hh_newtypes.length() {
        decl_entries.push((program.hh_newtypes[i].hn_name, program.hh_newtypes[i].hn_pos))
        i += 1
    }
    let mutable decl_names: {string: Stage1AstPos} = {}
    i = 0
    while i < decl_entries.length() {
        let (name, pos) = decl_entries[i]
        if name == "" then {
            stage1_hir_fail(pos, "declaration name must not be empty")
        }
        if name in decl_names then {
            stage1_hir_fail(pos,
                "`" + name + "` is declared more than once in this module")
        }
        decl_names[name] = pos
        i += 1
    }

    // Function table keys are unique across top-level functions and methods.
    let mutable fn_keys: {string: Stage1AstPos} = {}
    i = 0
    while i < program.hh_functions.length() {
        let fn = program.hh_functions[i]
        if fn.hf_name == "" then {
            stage1_hir_fail(fn.hf_pos, "function table key must not be empty")
        }
        if fn.hf_name in fn_keys then {
            stage1_hir_fail(fn.hf_pos,
                "function `" + fn.hf_name
                + "` appears more than once in the function table")
        }
        fn_keys[fn.hf_name] = fn.hf_pos
        i += 1
    }

    // Type name arities for declared record/choice/alias/newtype/interface.
    let mutable arities: {string: integer} = {}
    i = 0
    while i < program.hh_records.length() {
        let rd = program.hh_records[i]
        if rd.hr_name != "" then {
            arities[rd.hr_name] = rd.hr_type_params.length()
        }
        i += 1
    }
    i = 0
    while i < program.hh_choices.length() {
        let ch = program.hh_choices[i]
        if ch.hc_name != "" then {
            arities[ch.hc_name] = ch.hc_type_params.length()
        }
        i += 1
    }
    i = 0
    while i < program.hh_aliases.length() {
        let alias_val = program.hh_aliases[i]
        if alias_val.ha_name != "" then {
            arities[alias_val.ha_name] = alias_val.ha_type_params.length()
        }
        i += 1
    }
    i = 0
    while i < program.hh_newtypes.length() {
        let newtype_val = program.hh_newtypes[i]
        if newtype_val.hn_name != "" then {
            arities[newtype_val.hn_name] = newtype_val.hn_type_params.length()
        }
        i += 1
    }
    i = 0
    while i < program.hh_interfaces.length() {
        let iface = program.hh_interfaces[i]
        if iface.hi_name != "" then {
            arities[iface.hi_name] = iface.hi_type_params.length()
        }
        i += 1
    }

    // Record/choice type ids are dense 0..N-1 and unique across both tables.
    let total_types = program.hh_records.length() + program.hh_choices.length()
    let mutable seen_type_ids = stage1_hir_bool_list(total_types, false)
    i = 0
    while i < program.hh_records.length() {
        let rd = program.hh_records[i]
        if rd.hr_id < 0 then {
            stage1_hir_fail(rd.hr_pos,
                "record `" + rd.hr_name + "` has negative type id " + string(rd.hr_id))
        }
        if rd.hr_id >= total_types then {
            stage1_hir_fail(rd.hr_pos,
                "record `" + rd.hr_name + "` has type id " + string(rd.hr_id)
                + " outside 0.." + string(total_types - 1))
        }
        if seen_type_ids[rd.hr_id] then {
            stage1_hir_fail(rd.hr_pos,
                "duplicate type id " + string(rd.hr_id) + " on record `" + rd.hr_name + "`")
        }
        seen_type_ids[rd.hr_id] = true
        i += 1
    }
    i = 0
    while i < program.hh_choices.length() {
        let ch = program.hh_choices[i]
        if ch.hc_id < 0 then {
            stage1_hir_fail(ch.hc_pos,
                "choice `" + ch.hc_name + "` has negative type id " + string(ch.hc_id))
        }
        if ch.hc_id >= total_types then {
            stage1_hir_fail(ch.hc_pos,
                "choice `" + ch.hc_name + "` has type id " + string(ch.hc_id)
                + " outside 0.." + string(total_types - 1))
        }
        if seen_type_ids[ch.hc_id] then {
            stage1_hir_fail(ch.hc_pos,
                "duplicate type id " + string(ch.hc_id) + " on choice `" + ch.hc_name + "`")
        }
        seen_type_ids[ch.hc_id] = true
        i += 1
    }

    i = 0
    while i < program.hh_aliases.length() {
        stage1_hir_validate_alias(program.hh_aliases[i], arities)
        i += 1
    }
    i = 0
    while i < program.hh_newtypes.length() {
        stage1_hir_validate_newtype(program.hh_newtypes[i], arities)
        i += 1
    }
    i = 0
    while i < program.hh_globals.length() {
        stage1_hir_validate_global(program.hh_globals[i], arities)
        i += 1
    }
    i = 0
    while i < program.hh_interfaces.length() {
        stage1_hir_validate_interface(program.hh_interfaces[i], arities)
        i += 1
    }
    i = 0
    while i < program.hh_records.length() {
        stage1_hir_validate_record(program, program.hh_records[i], arities)
        i += 1
    }
    i = 0
    while i < program.hh_choices.length() {
        stage1_hir_validate_choice(program.hh_choices[i], arities)
        i += 1
    }
    i = 0
    while i < program.hh_functions.length() {
        stage1_hir_validate_function(program, program.hh_functions[i], arities)
        stage1_hir_verify_function_defaults(program, program.hh_functions[i])
        stage1_hir_verify_function_body(program, program.hh_functions[i])
        i += 1
    }
}

function stage1_hir_verify_program(program: Stage1HirProgram) -> Result<unit, Stage1HirError> {
    try {
        stage1_hir_verify_program_or_throw(program)
        return Result.ok(value: ())
    } catch err: Stage1HirError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1HirError(message: "unreachable", line: 0, column: 0))
}

// ---------------------------------------------------------------- deterministic dump

function stage1_hir_dump_option_string(opt: Option<string>) -> string {
    when opt is {
        Option.some(value: s) => { return stage1_ast.escape(s) }
        Option.none => { return "<none>" }
    }
    return "<none>"
}

function stage1_hir_dump_option_type(opt: Option<Stage1AstTyp>) -> string {
    when opt is {
        Option.some(value: t) => { return stage1_ast.type_text(t) }
        Option.none => { return "<none>" }
    }
    return "<none>"
}

function stage1_hir_dump_string_list(items: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(stage1_ast.escape(items[i]))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_hir_dump_where_list(constraints: [Stage1AstWhereConstraint]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < constraints.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(stage1_ast.escape(constraints[i].wc_param))
        out.append(": ")
        out.append(stage1_ast.type_text(constraints[i].wc_bound))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_hir_dump_param_list(params: [Stage1HirParam]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < params.length() {
        if i > 0 then {
            out.append(", ")
        }
        let p = params[i]
        if p.hp_mutable then {
            out.append("mutable ")
        }
        out.append(stage1_ast.escape(p.hp_name))
        out.append(": ")
        out.append(stage1_ast.type_text(p.hp_type))
        out.append(" kind=")
        out.append(stage1_hir_scalar_kind_text(p.hp_kind))
        when p.hp_default is {
            Option.some(value: d) => {
                out.append(" = ")
                when d is {
                    Stage1HirDefault.hdf_raw(expr: raw_expr) => {
                        out.append(stage1_ast.expr_text(raw_expr))
                    }
                    Stage1HirDefault.hdf_typed(expr: typed_expr) => {
                        out.append(stage1_hir_dump_expr(typed_expr))
                    }
                }
            }
            Option.none => { }
        }
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_hir_dump_field(field: Stage1HirField) -> string {
    let mutable out = new_string_builder()
    out.append(stage1_ast.escape(field.hfld_name))
    out.append(": ")
    out.append(stage1_ast.type_text(field.hfld_type))
    out.append(" kind=")
    out.append(stage1_hir_scalar_kind_text(field.hfld_kind))
    return out.to_string()
}

function stage1_hir_dump_local(local: Stage1HirLocal) -> string {
    let mutable out = new_string_builder()
    out.append("id=")
    out.append(string(local.hl_id))
    out.append(" name=")
    out.append(stage1_ast.escape(local.hl_name))
    out.append(" kind=")
    out.append(stage1_hir_body_kind_text(local.hl_kind))
    out.append(" mutable=")
    out.append(stage1_hir_bool_text(local.hl_mutable))
    out.append(" param=")
    out.append(stage1_hir_bool_text(local.hl_is_param))
    out.append(" type=")
    out.append(stage1_hir_option_type_text(local.hl_type))
    return out.to_string()
}

function stage1_hir_dump_local_list(items: [Stage1HirLocal]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(stage1_hir_dump_local(items[i]))
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_hir_dump_expr_node(e: Stage1HirExpr) -> string {
    when e.he_desc is {
        Stage1HirExprDesc.he_int_lit(value: n) => {
            return "int(" + string(n) + ")"
        }
        Stage1HirExprDesc.he_bool_lit(value: b) => {
            return "bool(" + stage1_hir_bool_text(b) + ")"
        }
        Stage1HirExprDesc.he_float_bits(bits: bits) => {
            return "float_bits(" + string(bits) + ")"
        }
        Stage1HirExprDesc.he_char_lit(value: c) => {
            return "char(" + string(c) + ")"
        }
        Stage1HirExprDesc.he_string_lit(value: s) => {
            return "string(\"" + stage1_ast.escape(s) + "\")"
        }
        Stage1HirExprDesc.he_unit_lit => { return "unit" }
        Stage1HirExprDesc.he_var(name: n) => {
            return "var(" + stage1_ast.escape(n) + ")"
        }
        Stage1HirExprDesc.he_unary(op: op, operand: a) => {
            return "unary(" + op + ", " + stage1_hir_dump_expr(a) + ")"
        }
        Stage1HirExprDesc.he_binary(op: op, left: l, right: r) => {
            return "binary(" + op + ", " + stage1_hir_dump_expr(l) + ", " + stage1_hir_dump_expr(r) + ")"
        }
        Stage1HirExprDesc.he_as(value: v, target_type: ty, target_kind: _tk) => {
            return "as(" + stage1_ast.type_text(ty) + ", " + stage1_hir_dump_expr(v) + ")"
        }
        Stage1HirExprDesc.he_is(value: v, target_type: ty, target_kind: _tk) => {
            return "is(" + stage1_ast.type_text(ty) + ", " + stage1_hir_dump_expr(v) + ")"
        }
        Stage1HirExprDesc.he_call(name: n, args: args) => {
            let mutable out = new_string_builder()
            out.append("call(")
            out.append(stage1_ast.escape(n))
            out.append(", [")
            let mutable i = 0
            while i < args.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_hir_dump_expr(args[i]))
                i += 1
            }
            out.append("])")
            return out.to_string()
        }
        Stage1HirExprDesc.he_call_args(name: n, args: args) => {
            let mutable out = new_string_builder()
            out.append("call_args(")
            out.append(stage1_ast.escape(n))
            out.append(", [")
            let mutable i = 0
            while i < args.length() {
                if i > 0 then {
                    out.append(", ")
                }
                when args[i].hca_name is {
                    Option.some(value: arg_name) => {
                        out.append(stage1_ast.escape(arg_name))
                        out.append(": ")
                    }
                    Option.none => {
                        out.append("#")
                        out.append(string(i))
                        out.append(": ")
                    }
                }
                out.append(stage1_hir_dump_expr(args[i].hca_value))
                i += 1
            }
            out.append("])")
            return out.to_string()
        }
    }
    return "?"
}

function stage1_hir_dump_expr(e: Stage1HirExpr) -> string {
    return stage1_hir_body_kind_text(e.he_kind) + ":" + stage1_hir_dump_expr_node(e)
}

function stage1_hir_dump_append_indent(mutable out: StringBuilder, depth: integer) {
    let mutable i = 0
    while i < depth {
        out.append("  ")
        i += 1
    }
}

function stage1_hir_dump_append_line(mutable out: StringBuilder, depth: integer, text: string) {
    stage1_hir_dump_append_indent(out, depth)
    out.append(text)
    out.append("\n")
}

function stage1_hir_dump_stmt_list_into(mutable out: StringBuilder, depth: integer, stmts: [Stage1HirStmt]) {
    let mutable i = 0
    while i < stmts.length() {
        stage1_hir_dump_stmt_into(out, depth, stmts[i])
        i += 1
    }
}

function stage1_hir_dump_for_iterable(iterable: Stage1HirForIterable) -> string {
    when iterable is {
        Stage1HirForIterable.hfi_range(start: start, stop: stop, inclusive: inclusive) => {
            let mutable range_kind = "until"
            if inclusive then {
                range_kind = "through"
            }
            let mutable out = new_string_builder()
            out.append("range(")
            out.append(stage1_hir_dump_expr(start))
            out.append(" ")
            out.append(range_kind)
            out.append(" ")
            out.append(stage1_hir_dump_expr(stop))
            out.append(")")
            return out.to_string()
        }
        Stage1HirForIterable.hfi_expr(value: value) => {
            return "expr(" + stage1_hir_dump_expr(value) + ")"
        }
    }
    return "?"
}

function stage1_hir_dump_stmt_into(mutable out: StringBuilder, depth: integer, stmt: Stage1HirStmt) {
    when stmt.hs_desc is {
        Stage1HirStmtDesc.hs_let(local: local, value: value) => {
            stage1_hir_dump_append_line(out, depth,
                "let " + stage1_hir_dump_local(local) + " value=" + stage1_hir_dump_expr(value))
        }
        Stage1HirStmtDesc.hs_assign(target: target, op: op, value: value) => {
            stage1_hir_dump_append_line(out, depth,
                "assign " + stage1_hir_dump_expr(target) + " " + op + " "
                + stage1_hir_dump_expr(value))
        }
        Stage1HirStmtDesc.hs_expr(value: value) => {
            stage1_hir_dump_append_line(out, depth, "expr " + stage1_hir_dump_expr(value))
        }
        Stage1HirStmtDesc.hs_if(cond: cond, then_block: then_block, else_block: else_block) => {
            stage1_hir_dump_append_line(out, depth, "if " + stage1_hir_dump_expr(cond))
            stage1_hir_dump_append_line(out, depth + 1, "then")
            stage1_hir_dump_stmt_list_into(out, depth + 2, then_block.hblk_stmts)
            when else_block is {
                Option.some(value: eb) => {
                    stage1_hir_dump_append_line(out, depth + 1, "else")
                    stage1_hir_dump_stmt_list_into(out, depth + 2, eb.hblk_stmts)
                }
                Option.none => { }
            }
        }
        Stage1HirStmtDesc.hs_while(cond: cond, body: body) => {
            stage1_hir_dump_append_line(out, depth, "while " + stage1_hir_dump_expr(cond))
            stage1_hir_dump_append_line(out, depth + 1, "do")
            stage1_hir_dump_stmt_list_into(out, depth + 2, body.hblk_stmts)
        }
        Stage1HirStmtDesc.hs_loop(body: body) => {
            stage1_hir_dump_append_line(out, depth, "loop")
            stage1_hir_dump_append_line(out, depth + 1, "do")
            stage1_hir_dump_stmt_list_into(out, depth + 2, body.hblk_stmts)
        }
        Stage1HirStmtDesc.hs_for(bindings: bindings, iterable: iterable, body: body) => {
            let mutable line = new_string_builder()
            line.append("for ")
            line.append(stage1_hir_dump_local_list(bindings))
            line.append(" in ")
            line.append(stage1_hir_dump_for_iterable(iterable))
            stage1_hir_dump_append_line(out, depth, line.to_string())
            stage1_hir_dump_append_line(out, depth + 1, "do")
            stage1_hir_dump_stmt_list_into(out, depth + 2, body.hblk_stmts)
        }
        Stage1HirStmtDesc.hs_labeled(label: label, inner: inner) => {
            stage1_hir_dump_append_line(out, depth,
                "label " + stage1_ast.escape(label))
            stage1_hir_dump_stmt_into(out, depth + 1, inner)
        }
        Stage1HirStmtDesc.hs_break(label: label) => {
            when label is {
                Option.some(value: l) => {
                    stage1_hir_dump_append_line(out, depth,
                        "break " + stage1_ast.escape(l))
                }
                Option.none => {
                    stage1_hir_dump_append_line(out, depth, "break")
                }
            }
        }
        Stage1HirStmtDesc.hs_continue(label: label) => {
            when label is {
                Option.some(value: l) => {
                    stage1_hir_dump_append_line(out, depth,
                        "continue " + stage1_ast.escape(l))
                }
                Option.none => {
                    stage1_hir_dump_append_line(out, depth, "continue")
                }
            }
        }
        Stage1HirStmtDesc.hs_return(value: value) => {
            when value is {
                Option.some(value: e) => {
                    stage1_hir_dump_append_line(out, depth, "return " + stage1_hir_dump_expr(e))
                }
                Option.none => {
                    stage1_hir_dump_append_line(out, depth, "return")
                }
            }
        }
        Stage1HirStmtDesc.hs_block(body: body) => {
            stage1_hir_dump_append_line(out, depth, "block")
            stage1_hir_dump_stmt_list_into(out, depth + 1, body.hblk_stmts)
        }
    }
}

function stage1_hir_dump_typed_body_into(mutable out: StringBuilder, depth: integer, body: Stage1HirTypedBody) {
    stage1_hir_dump_append_line(out, depth, "body typed")
    stage1_hir_dump_append_line(out, depth + 1, "params=" + stage1_hir_dump_local_list(body.htb_params))
    stage1_hir_dump_append_line(out, depth + 1, "locals=" + stage1_hir_dump_local_list(body.htb_locals))
    stage1_hir_dump_stmt_list_into(out, depth + 1, body.htb_stmts)
}

function stage1_hir_dump_typed_body(body: Stage1HirTypedBody) -> string {
    let mutable out = new_string_builder()
    stage1_hir_dump_typed_body_into(out, 0, body)
    return out.to_string()
}

function stage1_hir_dump_function_head(fn: Stage1HirFunction) -> string {
    let mutable out = new_string_builder()
    out.append("name=")
    out.append(stage1_ast.escape(fn.hf_name))
    out.append(" declared=")
    out.append(stage1_ast.escape(fn.hf_declared_name))
    out.append(" owner=")
    out.append(stage1_hir_dump_option_string(fn.hf_owner_record))
    out.append(" method=")
    out.append(stage1_hir_bool_text(fn.hf_is_method))
    out.append(" type_params=")
    out.append(stage1_hir_dump_string_list(fn.hf_type_params))
    out.append(" where=")
    out.append(stage1_hir_dump_where_list(fn.hf_where))
    out.append(" params=")
    out.append(stage1_hir_dump_param_list(fn.hf_params))
    out.append(" ret=")
    out.append(stage1_hir_dump_option_type(fn.hf_ret))
    out.append(" ret_kind=")
    out.append(stage1_hir_scalar_kind_text(fn.hf_ret_kind))
    out.append(" naked=")
    out.append(stage1_hir_bool_text(fn.hf_naked))
    out.append(" export=")
    out.append(stage1_hir_bool_text(fn.hf_export))
    out.append(" module=")
    out.append(stage1_hir_dump_option_string(fn.hf_module))
    out.append(" captures=")
    out.append(string(fn.hf_capture_count))
    out.append(" body_stmts=")
    out.append(string(fn.hf_body.hab_stmts.length()))
    out.append(" body=")
    when fn.hf_body_repr is {
        Stage1HirBody.hb_typed(body: _body) => {
            out.append("typed")
        }
        Stage1HirBody.hb_raw_ast(reason: reason, stmts: _stmts) => {
            out.append("raw_ast reason=")
            out.append(stage1_hir_raw_body_reason_text(reason))
        }
    }
    return out.to_string()
}

function stage1_hir_dump_function(fn: Stage1HirFunction) -> string {
    let mutable out = new_string_builder()
    out.append("function ")
    out.append(stage1_hir_dump_function_head(fn))
    out.append("\n")
    when fn.hf_body_repr is {
        Stage1HirBody.hb_typed(body: body) => {
            stage1_hir_dump_typed_body_into(out, 1, body)
        }
        Stage1HirBody.hb_raw_ast(reason: _reason, stmts: _stmts) => { }
    }
    return out.to_string()
}

function stage1_hir_dump_program(program: Stage1HirProgram) -> string {
    let mutable out = new_string_builder()
    out.append("hir module=")
    out.append(stage1_hir_dump_option_string(program.hh_module_name))
    out.append("\n")
    let mutable i = 0
    while i < program.hh_imports.length() {
        let imp = program.hh_imports[i]
        out.append("import path=")
        out.append(stage1_ast.escape(imp.hi_path))
        out.append(" alias=")
        out.append(stage1_hir_dump_option_string(imp.hi_alias))
        out.append(" resolved=")
        out.append(stage1_ast.escape(imp.hi_resolved_alias))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.hh_module_imports.length() {
        let mi = program.hh_module_imports[i]
        out.append("module_import module=")
        out.append(stage1_ast.escape(mi.hmi_module))
        out.append(" bindings=[")
        let mutable j = 0
        while j < mi.hmi_bindings.length() {
            if j > 0 then {
                out.append(", ")
            }
            out.append(stage1_ast.escape(mi.hmi_bindings[j].hib_alias))
            out.append("=")
            out.append(stage1_ast.escape(mi.hmi_bindings[j].hib_path))
            j += 1
        }
        out.append("]\n")
        i += 1
    }
    i = 0
    while i < program.hh_constant_modules.length() {
        let cm = program.hh_constant_modules[i]
        out.append("constant_module name=")
        out.append(stage1_ast.escape(cm.hcm_constant))
        out.append(" module=")
        out.append(stage1_ast.escape(cm.hcm_module))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.hh_decl_exports.length() {
        out.append("decl_export name=")
        out.append(stage1_ast.escape(program.hh_decl_exports[i]))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.hh_module_exports.length() {
        let me = program.hh_module_exports[i]
        out.append("module_export module=")
        out.append(stage1_ast.escape(me.hme_module))
        out.append(" symbols=")
        out.append(stage1_hir_dump_string_list(me.hme_exports))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.hh_module_symbols.length() {
        let ms = program.hh_module_symbols[i]
        out.append("module_symbol module=")
        out.append(stage1_ast.escape(ms.hms_module))
        out.append(" symbols=")
        out.append(stage1_hir_dump_string_list(ms.hms_symbols))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.hh_globals.length() {
        let g = program.hh_globals[i]
        out.append("global ")
        out.append(stage1_ast.escape(g.hg_name))
        out.append(" type=")
        out.append(stage1_hir_dump_option_type(g.hg_type))
        out.append(" kind=")
        out.append(stage1_hir_scalar_kind_text(g.hg_kind))
        out.append(" value=")
        out.append(stage1_ast.expr_text(g.hg_value))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.hh_functions.length() {
        out.append(stage1_hir_dump_function(program.hh_functions[i]))
        i += 1
    }
    i = 0
    while i < program.hh_records.length() {
        let rd = program.hh_records[i]
        out.append("record ")
        out.append(stage1_ast.escape(rd.hr_name))
        out.append(" #")
        out.append(string(rd.hr_id))
        out.append(" type_params=")
        out.append(stage1_hir_dump_string_list(rd.hr_type_params))
        out.append(" where=")
        out.append(stage1_hir_dump_where_list(rd.hr_where))
        out.append(" export=")
        out.append(stage1_hir_bool_text(rd.hr_export))
        out.append("\n")
        let mutable fi = 0
        while fi < rd.hr_fields.length() {
            out.append("  field ")
            out.append(stage1_hir_dump_field(rd.hr_fields[fi]))
            out.append("\n")
            fi += 1
        }
        let mutable mi = 0
        while mi < rd.hr_method_names.length() {
            out.append("  method ")
            out.append(stage1_ast.escape(rd.hr_method_names[mi]))
            out.append("\n")
            mi += 1
        }
        i += 1
    }
    i = 0
    while i < program.hh_choices.length() {
        let ch = program.hh_choices[i]
        out.append("choice ")
        out.append(stage1_ast.escape(ch.hc_name))
        out.append(" #")
        out.append(string(ch.hc_id))
        out.append(" type_params=")
        out.append(stage1_hir_dump_string_list(ch.hc_type_params))
        out.append(" where=")
        out.append(stage1_hir_dump_where_list(ch.hc_where))
        out.append(" export=")
        out.append(stage1_hir_bool_text(ch.hc_export))
        out.append("\n")
        let mutable vi = 0
        while vi < ch.hc_variants.length() {
            let v = ch.hc_variants[vi]
            out.append("  variant ")
            out.append(stage1_ast.escape(v.hv_name))
            out.append(" #")
            out.append(string(v.hv_id))
            out.append("\n")
            let mutable fi = 0
            while fi < v.hv_fields.length() {
                out.append("    field ")
                out.append(stage1_hir_dump_field(v.hv_fields[fi]))
                out.append("\n")
                fi += 1
            }
            vi += 1
        }
        i += 1
    }
    i = 0
    while i < program.hh_interfaces.length() {
        let iface = program.hh_interfaces[i]
        out.append("interface ")
        out.append(stage1_ast.escape(iface.hi_name))
        out.append(" type_params=")
        out.append(stage1_hir_dump_string_list(iface.hi_type_params))
        out.append(" where=")
        out.append(stage1_hir_dump_where_list(iface.hi_where))
        out.append(" export=")
        out.append(stage1_hir_bool_text(iface.hi_export))
        out.append("\n")
        let mutable mi = 0
        while mi < iface.hi_methods.length() {
            let m = iface.hi_methods[mi]
            out.append("  method ")
            out.append(stage1_ast.escape(m.him_name))
            out.append(" type_params=")
            out.append(stage1_hir_dump_string_list(m.him_type_params))
            out.append(" where=")
            out.append(stage1_hir_dump_where_list(m.him_where))
            out.append(" params=")
            out.append(stage1_hir_dump_param_list(m.him_params))
            out.append(" ret=")
            out.append(stage1_hir_dump_option_type(m.him_ret))
            out.append(" ret_kind=")
            out.append(stage1_hir_scalar_kind_text(m.him_ret_kind))
            out.append("\n")
            mi += 1
        }
        i += 1
    }
    i = 0
    while i < program.hh_aliases.length() {
        let a = program.hh_aliases[i]
        out.append("alias ")
        out.append(stage1_ast.escape(a.ha_name))
        out.append(" type_params=")
        out.append(stage1_hir_dump_string_list(a.ha_type_params))
        out.append(" = ")
        out.append(stage1_ast.type_text(a.ha_target))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.hh_newtypes.length() {
        let nt = program.hh_newtypes[i]
        out.append("newtype ")
        out.append(stage1_ast.escape(nt.hn_name))
        out.append(" type_params=")
        out.append(stage1_hir_dump_string_list(nt.hn_type_params))
        out.append(" = ")
        out.append(stage1_ast.type_text(nt.hn_target))
        out.append("\n")
        i += 1
    }
    i = 0
    while i < program.hh_global_asm.length() {
        out.append("global_asm \"")
        out.append(stage1_ast.escape(program.hh_global_asm[i].hga_template))
        out.append("\"\n")
        i += 1
    }
    return out.to_string()
}
