// X stage1 self-hosting compiler: AST types and dump (module stage1_ast)
//
// A from-scratch X port of the core subset of compiler/lib/ast.ml used by
// stage1_parser and the selftests.  Positions are 1-based line / UTF-8 byte
// column pairs carried by every expression, statement, declaration and
// pattern-bearing node.  Inline assembly (`e_inline_asm`) and top-level
// `asm` declarations (`d_global_asm`) are modelled like OCaml's
// EInlineAsm / DGlobalAsm.
//
// `stage1_ast_dump(program)` renders a deterministic, indented textual dump
// used by tests/parser_selftest.x.  Expressions, types and patterns use a
// compact tagged single-line form so operator precedence and nesting are
// unambiguous; blocks and declarations are emitted one per line with
// two-space indentation.

module stage1_ast

import errors

record Stage1AstPos {
    line: integer,
    column: integer,
}

choice Stage1AstTyp {
    basic(name: string),
    named(name: string, args: [Stage1AstTyp]),
    list_of(elem: Stage1AstTyp),
    array_of(elem: Stage1AstTyp, length: integer),
    map_of(key: Stage1AstTyp, value: Stage1AstTyp),
    tuple_of(items: [Stage1AstTyp]),
    union_of(items: [Stage1AstTyp]),
    func_of(args: [Stage1AstTyp], ret: Stage1AstTyp),
    channel_of(elem: Stage1AstTyp, direction: Option<string>),
    infer,
}

choice Stage1AstStrFrag {
    str_lit(text: string),
    str_interp(expr: Stage1AstExpr),
}

choice Stage1AstLiteral {
    int_lit(value: integer),
    float_lit(value: float),
    bool_lit(value: boolean),
    char_lit(value: integer),
    string_lit(fragments: [Stage1AstStrFrag]),
    raw_string_lit(value: string),
    none_lit,
}

record Stage1AstCallArg {
    arg_name: Option<string>,
    arg_value: Stage1AstExpr,
}

choice Stage1AstSliceStart {
    slice_start_omitted,
    slice_start_from(value: Stage1AstExpr),
}

choice Stage1AstSliceStop {
    slice_stop_omitted,
    slice_stop_until(value: Stage1AstExpr),
    slice_stop_through(value: Stage1AstExpr),
}

record Stage1AstMapEntry {
    map_key: Stage1AstExpr,
    map_value: Stage1AstExpr,
}

record Stage1AstAsmOperand {
    ao_constraint: string,
    ao_expr: Stage1AstExpr,
    ao_pos: Stage1AstPos,
}

record Stage1AstInlineAsm {
    ia_template: string,
    ia_outputs: [Stage1AstAsmOperand],
    ia_inputs: [Stage1AstAsmOperand],
    ia_clobbers: [string],
    ia_naked: boolean,
    ia_pos: Stage1AstPos,
}

record Stage1AstExpr {
    desc: Stage1AstExprDesc,
    pos: Stage1AstPos,
}

choice Stage1AstExprDesc {
    e_lit(lit: Stage1AstLiteral),
    e_unit,
    e_var(name: string),
    e_self,
    e_unary(op: string, operand: Stage1AstExpr),
    e_binary(op: string, left: Stage1AstExpr, right: Stage1AstExpr),
    e_range(start: Stage1AstExpr, stop: Stage1AstExpr, inclusive: boolean),
    e_is(value: Stage1AstExpr, ty: Stage1AstTyp),
    e_as(value: Stage1AstExpr, ty: Stage1AstTyp),
    e_call(callee: Stage1AstExpr, args: [Stage1AstCallArg]),
    e_method_call(receiver: Stage1AstExpr, name: string, args: [Stage1AstCallArg]),
    e_member(receiver: Stage1AstExpr, name: string),
    e_index(target: Stage1AstExpr, index: Stage1AstExpr),
    e_slice(target: Stage1AstExpr, start_kind: Stage1AstSliceStart, stop_kind: Stage1AstSliceStop),
    e_list(items: [Stage1AstExpr]),
    e_map(entries: [Stage1AstMapEntry]),
    e_tuple(items: [Stage1AstExpr]),
    e_anon_func(value: Stage1AstFuncDecl),
    e_channel_new(elem: Stage1AstTyp, direction: Option<string>),
    e_inline_asm(value: Stage1AstInlineAsm),
}

record Stage1AstPatArg {
    pat_name: Option<string>,
    pat_value: Stage1AstPattern,
}

choice Stage1AstPattern {
    p_wild,
    p_lit(lit: Stage1AstLiteral),
    p_var(name: string),
    p_qual(segments: [string], args: Option<[Stage1AstPatArg]>),
    p_type(ty: Stage1AstTyp, name: Option<string>),
    p_tuple(items: [Stage1AstPattern]),
}

choice Stage1AstBinding {
    b_name(name: string),
    b_wild,
    b_tuple(items: [Stage1AstBinding]),
}

record Stage1AstWhenArm {
    arm_patterns: [Stage1AstPattern],
    arm_guard: Option<Stage1AstExpr>,
    arm_body: [Stage1AstStmt],
    arm_pos: Stage1AstPos,
}

record Stage1AstCatchClause {
    catch_name: Option<string>,
    catch_type: Option<Stage1AstTyp>,
    catch_body: [Stage1AstStmt],
    catch_pos: Stage1AstPos,
}

record Stage1AstWaitClause {
    wait_binding: Option<Stage1AstPattern>,
    wait_expr: Stage1AstExpr,
    wait_body: [Stage1AstStmt],
    wait_pos: Stage1AstPos,
}

record Stage1AstStmt {
    desc: Stage1AstStmtDesc,
    pos: Stage1AstPos,
}

choice Stage1AstStmtDesc {
    s_let(is_mutable: boolean, binding: Stage1AstBinding, ty: Option<Stage1AstTyp>, value: Stage1AstExpr),
    s_assign(target: Stage1AstExpr, op: string, value: Stage1AstExpr),
    s_expr(value: Stage1AstExpr),
    s_if(cond: Stage1AstExpr, then_block: [Stage1AstStmt], else_block: Option<[Stage1AstStmt]>),
    s_while(cond: Stage1AstExpr, body: [Stage1AstStmt]),
    s_loop(body: [Stage1AstStmt]),
    s_labeled(label: string, inner: Stage1AstStmt),
    s_for(bindings: [string], iterable: Stage1AstExpr, body: [Stage1AstStmt]),
    s_when(subject: Stage1AstExpr, arms: [Stage1AstWhenArm]),
    s_break(label: Option<string>),
    s_continue(label: Option<string>),
    s_return(value: Option<Stage1AstExpr>),
    s_throw(value: Stage1AstExpr),
    s_try(body: [Stage1AstStmt], catches: [Stage1AstCatchClause], finally_block: Option<[Stage1AstStmt]>),
    s_concurrently(body: [Stage1AstStmt]),
    s_wait_any(clauses: [Stage1AstWaitClause]),
}

record Stage1AstParam {
    pname: string,
    ptype: Stage1AstTyp,
    pdefault: Option<Stage1AstExpr>,
    pmutable: boolean,
    pself: boolean,
    ppos: Stage1AstPos,
}

// A `where` constraint: `where T: Bound`.  Mirrors OCaml ast.ml
// `where_constraint`; the parser records every constraint so the interface
// checker and lowerer can validate it (declared type parameter, non-infer
// bound, no duplicates, no conflicting narrowing of an outer bound).
record Stage1AstWhereConstraint {
    wc_param: string,
    wc_bound: Stage1AstTyp,
    wc_pos: Stage1AstPos,
}

record Stage1AstFuncDecl {
    fname: string,
    ftype_params: [string],
    fwhere: [Stage1AstWhereConstraint],
    fparams: [Stage1AstParam],
    fret: Option<Stage1AstTyp>,
    fbody: [Stage1AstStmt],
    fmethod: boolean,
    fexport: boolean,
    fnaked: boolean,
    fpos: Stage1AstPos,
    fmodule: Option<string>,
}

record Stage1AstFieldDecl {
    fld_name: string,
    fld_type: Stage1AstTyp,
    fld_pos: Stage1AstPos,
}

record Stage1AstVariantDecl {
    var_name: string,
    var_fields: [Stage1AstFieldDecl],
    var_pos: Stage1AstPos,
}

record Stage1AstRecordDecl {
    rec_name: string,
    rec_type_params: [string],
    rec_where: [Stage1AstWhereConstraint],
    rec_fields: [Stage1AstFieldDecl],
    rec_methods: [Stage1AstFuncDecl],
    rec_pos: Stage1AstPos,
    rec_export: boolean,
}

record Stage1AstChoiceDecl {
    choice_name: string,
    choice_type_params: [string],
    choice_where: [Stage1AstWhereConstraint],
    choice_variants: [Stage1AstVariantDecl],
    choice_pos: Stage1AstPos,
    choice_export: boolean,
}

record Stage1AstInterfaceDecl {
    iface_name: string,
    iface_type_params: [string],
    iface_where: [Stage1AstWhereConstraint],
    iface_methods: [(Stage1AstFuncDecl, Stage1AstPos)],
    iface_pos: Stage1AstPos,
    iface_export: boolean,
}

choice Stage1AstDecl {
    d_module(name: string, pos: Stage1AstPos),
    d_import(path: string, alias_name: Option<string>, pos: Stage1AstPos),
    d_function(value: Stage1AstFuncDecl),
    d_record(value: Stage1AstRecordDecl),
    d_choice(value: Stage1AstChoiceDecl),
    d_interface(value: Stage1AstInterfaceDecl),
    d_newtype(name: string, type_params: [string], ty: Stage1AstTyp, pos: Stage1AstPos),
    d_alias(name: string, type_params: [string], ty: Stage1AstTyp, pos: Stage1AstPos),
    d_constant(name: string, ty: Option<Stage1AstTyp>, value: Stage1AstExpr, pos: Stage1AstPos),
    d_global_asm(template: string, pos: Stage1AstPos),
}

record Stage1AstProgram {
    module_name: Option<string>,
    declarations: [Stage1AstDecl],
    module_imports: [(string, [(string, string)])],
    constant_modules: [(string, string)],
    decl_exports: [string],
    module_exports: [(string, [string])],
    module_symbols: [(string, [string])],
}

// ---------------------------------------------------------------- helpers

function stage1_ast_pos(line: integer, column: integer) -> Stage1AstPos {
    return Stage1AstPos(line: line, column: column)
}

function stage1_ast_join_strings(items: [string], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(items[i])
        i += 1
    }
    return out.to_string()
}

function stage1_ast_hex_digit(value: integer) -> character {
    if value < 10 then {
        return (48 + value) as character
    }
    return (65 + value - 10) as character
}

// Escapes text for the quoted fragments of a dump (not a source round-trip):
// backslash, double quote and control characters become visible escapes.
function stage1_ast_escape(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code == 92 then {
            out.append("\\\\")
        } else if code == 34 then {
            out.append("\\\"")
        } else if code == 10 then {
            out.append("\\n")
        } else if code == 13 then {
            out.append("\\r")
        } else if code == 9 then {
            out.append("\\t")
        } else if code < 32 then {
            out.append("\\x")
            out.append_char(stage1_ast_hex_digit((code >> 4) & 15))
            out.append_char(stage1_ast_hex_digit(code & 15))
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- type text

function stage1_ast_type_text(ty: Stage1AstTyp) -> string {
    when ty is {
        Stage1AstTyp.basic(name: n) => { return n }
        Stage1AstTyp.named(name: n, args: args) => {
            if args.length() == 0 then {
                return n
            }
            return n + "<" + stage1_ast_type_list_text(args) + ">"
        }
        Stage1AstTyp.list_of(elem: e) => {
            return "[" + stage1_ast_type_text(e) + "]"
        }
        Stage1AstTyp.array_of(elem: e, length: n) => {
            return "[" + stage1_ast_type_text(e) + "; " + string(n) + "]"
        }
        Stage1AstTyp.map_of(key: k, value: v) => {
            return "{{" + stage1_ast_type_text(k) + ": " + stage1_ast_type_text(v) + "}}"
        }
        Stage1AstTyp.tuple_of(items: items) => {
            return "(" + stage1_ast_type_list_text(items) + ")"
        }
        Stage1AstTyp.union_of(items: items) => {
            return stage1_ast_join_types(items, " | ")
        }
        Stage1AstTyp.func_of(args: args, ret: r) => {
            let mutable head = "function(" + stage1_ast_type_list_text(args) + ")"
            when r is {
                Stage1AstTyp.basic(name: n) => {
                    if n != "unit" then {
                        head = head + " -> " + stage1_ast_type_text(r)
                    }
                }
                _ => {
                    head = head + " -> " + stage1_ast_type_text(r)
                }
            }
            return head
        }
        Stage1AstTyp.channel_of(elem: e, direction: dir) => {
            when dir is {
                Option.some(value: d) => {
                    return "Channel<" + d + ": " + stage1_ast_type_text(e) + ">"
                }
                Option.none => {
                    return "Channel<" + stage1_ast_type_text(e) + ">"
                }
            }
            return "Channel<" + stage1_ast_type_text(e) + ">"
        }
        Stage1AstTyp.infer => { return "_" }
    }
    return "?"
}

function stage1_ast_join_types(items: [Stage1AstTyp], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_ast_type_text(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_ast_type_list_text(items: [Stage1AstTyp]) -> string {
    return stage1_ast_join_types(items, ", ")
}

function stage1_ast_type_params_text(names: [string]) -> string {
    if names.length() == 0 then {
        return ""
    }
    return "<" + stage1_ast_join_strings(names, ", ") + ">"
}

// ---------------------------------------------------------------- literal / expression text

function stage1_ast_string_lit_text(fragments: [Stage1AstStrFrag]) -> string {
    let mutable out = new_string_builder()
    out.append("str(")
    let mutable i = 0
    while i < fragments.length() {
        if i > 0 then {
            out.append(", ")
        }
        when fragments[i] is {
            Stage1AstStrFrag.str_lit(text: text) => {
                out.append("\"")
                out.append(stage1_ast_escape(text))
                out.append("\"")
            }
            Stage1AstStrFrag.str_interp(expr: inner) => {
                out.append("interp(")
                out.append(stage1_ast_expr_text(inner))
                out.append(")")
            }
        }
        i += 1
    }
    out.append(")")
    return out.to_string()
}

function stage1_ast_literal_text(lit: Stage1AstLiteral) -> string {
    when lit is {
        Stage1AstLiteral.int_lit(value: v) => { return "int(" + string(v) + ")" }
        Stage1AstLiteral.float_lit(value: v) => { return "float(" + string(v) + ")" }
        Stage1AstLiteral.bool_lit(value: b) => {
            if b then {
                return "bool(true)"
            }
            return "bool(false)"
        }
        Stage1AstLiteral.char_lit(value: c) => { return "char(" + string(c) + ")" }
        Stage1AstLiteral.string_lit(fragments: fragments) => {
            return stage1_ast_string_lit_text(fragments)
        }
        Stage1AstLiteral.raw_string_lit(value: text) => {
            return "raw(\"" + stage1_ast_escape(text) + "\")"
        }
        Stage1AstLiteral.none_lit => { return "none" }
    }
    return "?"
}

function stage1_ast_slice_start_text(start_kind: Stage1AstSliceStart) -> string {
    when start_kind is {
        Stage1AstSliceStart.slice_start_omitted => { return "omitted" }
        Stage1AstSliceStart.slice_start_from(value: e) => {
            return "from(" + stage1_ast_expr_text(e) + ")"
        }
    }
    return "?"
}

function stage1_ast_slice_stop_text(stop_kind: Stage1AstSliceStop) -> string {
    when stop_kind is {
        Stage1AstSliceStop.slice_stop_omitted => { return "omitted" }
        Stage1AstSliceStop.slice_stop_until(value: e) => {
            return "until(" + stage1_ast_expr_text(e) + ")"
        }
        Stage1AstSliceStop.slice_stop_through(value: e) => {
            return "through(" + stage1_ast_expr_text(e) + ")"
        }
    }
    return "?"
}

function stage1_ast_args_text(args: [Stage1AstCallArg]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < args.length() {
        out.append(", ")
        let a = args[i]
        when a.arg_name is {
            Option.some(value: n) => {
                out.append(n)
                out.append(": ")
            }
            Option.none => { }
        }
        out.append(stage1_ast_expr_text(a.arg_value))
        i += 1
    }
    return out.to_string()
}

function stage1_ast_asm_operands_text(operands: [Stage1AstAsmOperand]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < operands.length() {
        if i > 0 then {
            out.append(", ")
        }
        let op = operands[i]
        out.append("[\"")
        out.append(stage1_ast_escape(op.ao_constraint))
        out.append("\", ")
        out.append(stage1_ast_expr_text(op.ao_expr))
        out.append("]")
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_ast_asm_clobbers_text(items: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("[")
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append("\"")
        out.append(stage1_ast_escape(items[i]))
        out.append("\"")
        i += 1
    }
    out.append("]")
    return out.to_string()
}

function stage1_ast_join_exprs(items: [Stage1AstExpr], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_ast_expr_text(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_ast_expr_text(e: Stage1AstExpr) -> string {
    when e.desc is {
        Stage1AstExprDesc.e_lit(lit: lit) => { return stage1_ast_literal_text(lit) }
        Stage1AstExprDesc.e_unit => { return "unit" }
        Stage1AstExprDesc.e_var(name: n) => { return "var(" + n + ")" }
        Stage1AstExprDesc.e_self => { return "self" }
        Stage1AstExprDesc.e_unary(op: op, operand: a) => {
            return "unary(" + op + ", " + stage1_ast_expr_text(a) + ")"
        }
        Stage1AstExprDesc.e_binary(op: op, left: l, right: r) => {
            return "binary(" + op + ", " + stage1_ast_expr_text(l) + ", " + stage1_ast_expr_text(r) + ")"
        }
        Stage1AstExprDesc.e_range(start: s, stop: t, inclusive: inclusive) => {
            let mutable kind = "until"
            if inclusive then {
                kind = "through"
            }
            return "range(" + kind + ", " + stage1_ast_expr_text(s) + ", " + stage1_ast_expr_text(t) + ")"
        }
        Stage1AstExprDesc.e_is(value: v, ty: ty) => {
            return "is(" + stage1_ast_expr_text(v) + ", " + stage1_ast_type_text(ty) + ")"
        }
        Stage1AstExprDesc.e_as(value: v, ty: ty) => {
            return "as(" + stage1_ast_expr_text(v) + ", " + stage1_ast_type_text(ty) + ")"
        }
        Stage1AstExprDesc.e_call(callee: callee, args: args) => {
            return "call(" + stage1_ast_expr_text(callee) + stage1_ast_args_text(args) + ")"
        }
        Stage1AstExprDesc.e_method_call(receiver: recv, name: n, args: args) => {
            return "method_call(" + stage1_ast_expr_text(recv) + ", " + n + stage1_ast_args_text(args) + ")"
        }
        Stage1AstExprDesc.e_member(receiver: recv, name: n) => {
            return "member(" + stage1_ast_expr_text(recv) + ", " + n + ")"
        }
        Stage1AstExprDesc.e_index(target: t, index: idx) => {
            return "index(" + stage1_ast_expr_text(t) + ", " + stage1_ast_expr_text(idx) + ")"
        }
        Stage1AstExprDesc.e_slice(target: t, start_kind: s, stop_kind: stop) => {
            let mutable head = "slice(" + stage1_ast_expr_text(t) + ", "
            head = head + stage1_ast_slice_start_text(s) + ", " + stage1_ast_slice_stop_text(stop) + ")"
            return head
        }
        Stage1AstExprDesc.e_list(items: items) => {
            return "list(" + stage1_ast_join_exprs(items, ", ") + ")"
        }
        Stage1AstExprDesc.e_map(entries: entries) => {
            let mutable out = new_string_builder()
            out.append("map(")
            let mutable i = 0
            while i < entries.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_ast_expr_text(entries[i].map_key))
                out.append(": ")
                out.append(stage1_ast_expr_text(entries[i].map_value))
                i += 1
            }
            out.append(")")
            return out.to_string()
        }
        Stage1AstExprDesc.e_tuple(items: items) => {
            return "tuple(" + stage1_ast_join_exprs(items, ", ") + ")"
        }
        Stage1AstExprDesc.e_anon_func(value: fd) => {
            return stage1_ast_anon_func_text(fd)
        }
        Stage1AstExprDesc.e_channel_new(elem: ty, direction: dir) => {
            when dir is {
                Option.some(value: d) => {
                    return "channel(" + stage1_ast_type_text(ty) + ", " + d + ")"
                }
                Option.none => {
                    return "channel(" + stage1_ast_type_text(ty) + ")"
                }
            }
            return "channel(" + stage1_ast_type_text(ty) + ")"
        }
        Stage1AstExprDesc.e_inline_asm(value: ia) => {
            let mutable naked_text = "false"
            if ia.ia_naked then {
                naked_text = "true"
            }
            let mutable head = "inline_asm(\"" + stage1_ast_escape(ia.ia_template) + "\", outs"
            head = head + stage1_ast_asm_operands_text(ia.ia_outputs)
            head = head + ", ins" + stage1_ast_asm_operands_text(ia.ia_inputs)
            head = head + ", clobbers" + stage1_ast_asm_clobbers_text(ia.ia_clobbers)
            head = head + ", naked=" + naked_text + ")"
            return head
        }
    }
    return "?"
}

function stage1_ast_param_text(p: Stage1AstParam) -> string {
    let mutable head = ""
    if p.pmutable then {
        head = "mutable "
    }
    if p.pself then {
        return head + "self"
    }
    head = head + p.pname + ": " + stage1_ast_type_text(p.ptype)
    when p.pdefault is {
        Option.some(value: d) => { head = head + " = " + stage1_ast_expr_text(d) }
        Option.none => { }
    }
    return head
}

function stage1_ast_params_text(params: [Stage1AstParam]) -> string {
    let mutable out = new_string_builder()
    out.append("(")
    let mutable i = 0
    while i < params.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(stage1_ast_param_text(params[i]))
        i += 1
    }
    out.append(")")
    return out.to_string()
}

function stage1_ast_func_head_text(fd: Stage1AstFuncDecl, keyword: string) -> string {
    let mutable head = ""
    if keyword == "function" then {
        if fd.fexport then {
            head = head + "export "
        }
        if fd.fnaked then {
            head = head + "naked "
        }
    }
    head = head + keyword + " " + fd.fname + stage1_ast_type_params_text(fd.ftype_params)
    head = head + stage1_ast_params_text(fd.fparams)
    when fd.fret is {
        Option.some(value: r) => { head = head + " -> " + stage1_ast_type_text(r) }
        Option.none => { }
    }
    return head
}

function stage1_ast_anon_func_text(fd: Stage1AstFuncDecl) -> string {
    let mutable head = "anon" + stage1_ast_type_params_text(fd.ftype_params)
    head = head + stage1_ast_params_text(fd.fparams)
    when fd.fret is {
        Option.some(value: r) => { head = head + " -> " + stage1_ast_type_text(r) }
        Option.none => { }
    }
    return head + " " + stage1_ast_block_text(fd.fbody)
}

// ---------------------------------------------------------------- patterns and bindings

function stage1_ast_pattern_text(pat: Stage1AstPattern) -> string {
    when pat is {
        Stage1AstPattern.p_wild => { return "_" }
        Stage1AstPattern.p_lit(lit: lit) => { return stage1_ast_literal_text(lit) }
        Stage1AstPattern.p_var(name: n) => { return n }
        Stage1AstPattern.p_qual(segments: segs, args: args) => {
            let mutable head = stage1_ast_join_strings(segs, ".")
            when args is {
                Option.some(value: items) => {
                    head = head + "("
                    let mutable i = 0
                    while i < items.length() {
                        if i > 0 then {
                            head = head + ", "
                        }
                        let a = items[i]
                        when a.pat_name is {
                            Option.some(value: name) => { head = head + name + ": " }
                            Option.none => { }
                        }
                        head = head + stage1_ast_pattern_text(a.pat_value)
                        i += 1
                    }
                    head = head + ")"
                }
                Option.none => { }
            }
            return head
        }
        Stage1AstPattern.p_type(ty: ty, name: nm) => {
            let mutable head = "type " + stage1_ast_type_text(ty)
            when nm is {
                Option.some(value: n) => { head = head + " named " + n }
                Option.none => { }
            }
            return head
        }
        Stage1AstPattern.p_tuple(items: items) => {
            let mutable out = new_string_builder()
            out.append("(")
            let mutable i = 0
            while i < items.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_ast_pattern_text(items[i]))
                i += 1
            }
            out.append(")")
            return out.to_string()
        }
    }
    return "?"
}

function stage1_ast_binding_text(binding: Stage1AstBinding) -> string {
    when binding is {
        Stage1AstBinding.b_name(name: n) => { return n }
        Stage1AstBinding.b_wild => { return "_" }
        Stage1AstBinding.b_tuple(items: items) => {
            let mutable out = new_string_builder()
            out.append("(")
            let mutable i = 0
            while i < items.length() {
                if i > 0 then {
                    out.append(", ")
                }
                out.append(stage1_ast_binding_text(items[i]))
                i += 1
            }
            out.append(")")
            return out.to_string()
        }
    }
    return "?"
}

function stage1_ast_join_patterns(items: [Stage1AstPattern], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_ast_pattern_text(items[i]))
        i += 1
    }
    return out.to_string()
}

// ---------------------------------------------------------------- inline statement / block text

function stage1_ast_block_text(stmts: [Stage1AstStmt]) -> string {
    if stmts.length() == 0 then {
        return "{{ }}"
    }
    let mutable out = new_string_builder()
    out.append("{{ ")
    let mutable i = 0
    while i < stmts.length() {
        if i > 0 then {
            out.append("; ")
        }
        out.append(stage1_ast_stmt_text(stmts[i]))
        i += 1
    }
    out.append(" }}")
    return out.to_string()
}

function stage1_ast_stmt_text(stmt: Stage1AstStmt) -> string {
    when stmt.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: mut, binding: binding, ty: ty, value: value) => {
            let mutable head = "let "
            if mut then {
                head = head + "mutable "
            }
            head = head + stage1_ast_binding_text(binding)
            when ty is {
                Option.some(value: t) => { head = head + ": " + stage1_ast_type_text(t) }
                Option.none => { }
            }
            return head + " = " + stage1_ast_expr_text(value)
        }
        Stage1AstStmtDesc.s_assign(target: target, op: op, value: value) => {
            return stage1_ast_expr_text(target) + " " + op + " " + stage1_ast_expr_text(value)
        }
        Stage1AstStmtDesc.s_expr(value: value) => {
            return stage1_ast_expr_text(value)
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            let mutable head = "if " + stage1_ast_expr_text(cond) + " then " + stage1_ast_block_text(then_block)
            when else_block is {
                Option.some(value: eb) => { head = head + " else " + stage1_ast_block_text(eb) }
                Option.none => { }
            }
            return head
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            return "while " + stage1_ast_expr_text(cond) + " " + stage1_ast_block_text(body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            return "loop " + stage1_ast_block_text(body)
        }
        Stage1AstStmtDesc.s_labeled(label: label, inner: inner) => {
            return label + ": " + stage1_ast_stmt_text(inner)
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            let mutable head = "for " + stage1_ast_join_strings(bindings, ", ") + " in "
            head = head + stage1_ast_expr_text(iterable) + " " + stage1_ast_block_text(body)
            return head
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            let mutable out = new_string_builder()
            out.append("when ")
            out.append(stage1_ast_expr_text(subject))
            out.append(" is {{ ")
            let mutable i = 0
            while i < arms.length() {
                if i > 0 then {
                    out.append("; ")
                }
                let arm = arms[i]
                out.append(stage1_ast_join_patterns(arm.arm_patterns, ", "))
                when arm.arm_guard is {
                    Option.some(value: guard) => {
                        out.append(" if ")
                        out.append(stage1_ast_expr_text(guard))
                    }
                    Option.none => { }
                }
                out.append(" => ")
                out.append(stage1_ast_block_text(arm.arm_body))
                i += 1
            }
            out.append(" }}")
            return out.to_string()
        }
        Stage1AstStmtDesc.s_break(label: label) => {
            when label is {
                Option.some(value: l) => { return "break " + l }
                Option.none => { return "break" }
            }
            return "break"
        }
        Stage1AstStmtDesc.s_continue(label: label) => {
            when label is {
                Option.some(value: l) => { return "continue " + l }
                Option.none => { return "continue" }
            }
            return "continue"
        }
        Stage1AstStmtDesc.s_return(value: value) => {
            when value is {
                Option.some(value: v) => { return "return " + stage1_ast_expr_text(v) }
                Option.none => { return "return" }
            }
            return "return"
        }
        Stage1AstStmtDesc.s_throw(value: value) => {
            return "throw " + stage1_ast_expr_text(value)
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            let mutable out = new_string_builder()
            out.append("try ")
            out.append(stage1_ast_block_text(body))
            let mutable i = 0
            while i < catches.length() {
                let c = catches[i]
                out.append(" catch")
                when c.catch_name is {
                    Option.some(value: n) => {
                        out.append(" ")
                        out.append(n)
                    }
                    Option.none => { }
                }
                when c.catch_type is {
                    Option.some(value: t) => {
                        out.append(": ")
                        out.append(stage1_ast_type_text(t))
                    }
                    Option.none => { }
                }
                out.append(" ")
                out.append(stage1_ast_block_text(c.catch_body))
                i += 1
            }
            when finally_block is {
                Option.some(value: fb) => {
                    out.append(" finally ")
                    out.append(stage1_ast_block_text(fb))
                }
                Option.none => { }
            }
            return out.to_string()
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            return "concurrently " + stage1_ast_block_text(body)
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            let mutable out = new_string_builder()
            out.append("wait for any {{ ")
            let mutable i = 0
            while i < clauses.length() {
                if i > 0 then {
                    out.append("; ")
                }
                let c = clauses[i]
                when c.wait_binding is {
                    Option.some(value: pat) => {
                        out.append("let ")
                        out.append(stage1_ast_pattern_text(pat))
                        out.append(" = ")
                    }
                    Option.none => { }
                }
                out.append(stage1_ast_expr_text(c.wait_expr))
                out.append(" => ")
                out.append(stage1_ast_block_text(c.wait_body))
                i += 1
            }
            out.append(" }}")
            return out.to_string()
        }
    }
    return "?"
}

// ---------------------------------------------------------------- declaration / block dump

function stage1_ast_indent(mutable out: StringBuilder, depth: integer) {
    let mutable i = 0
    while i < depth {
        out.append("  ")
        i += 1
    }
}

function stage1_ast_emit_line(mutable out: StringBuilder, depth: integer, text: string) {
    stage1_ast_indent(out, depth)
    out.append(text)
    out.append("\n")
}

function stage1_ast_dump_stmt(mutable out: StringBuilder, depth: integer, stmt: Stage1AstStmt) {
    when stmt.desc is {
        Stage1AstStmtDesc.s_let(is_mutable: _m, binding: _b, ty: _t, value: _v) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_assign(target: _target, op: _op, value: _value) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_expr(value: _value) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_break(label: _label) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_continue(label: _label) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_return(value: _value) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_throw(value: _value) => {
            stage1_ast_emit_line(out, depth, stage1_ast_stmt_text(stmt))
        }
        Stage1AstStmtDesc.s_if(cond: cond, then_block: then_block, else_block: else_block) => {
            stage1_ast_emit_line(out, depth, "if " + stage1_ast_expr_text(cond) + " then")
            stage1_ast_dump_block(out, depth + 1, then_block)
            when else_block is {
                Option.some(value: eb) => {
                    stage1_ast_emit_line(out, depth, "else")
                    stage1_ast_dump_block(out, depth + 1, eb)
                }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_while(cond: cond, body: body) => {
            stage1_ast_emit_line(out, depth, "while " + stage1_ast_expr_text(cond))
            stage1_ast_dump_block(out, depth + 1, body)
        }
        Stage1AstStmtDesc.s_loop(body: body) => {
            stage1_ast_emit_line(out, depth, "loop")
            stage1_ast_dump_block(out, depth + 1, body)
        }
        Stage1AstStmtDesc.s_labeled(label: label, inner: inner) => {
            stage1_ast_emit_line(out, depth, "label " + label + ":")
            stage1_ast_dump_stmt(out, depth + 1, inner)
        }
        Stage1AstStmtDesc.s_for(bindings: bindings, iterable: iterable, body: body) => {
            stage1_ast_emit_line(out, depth,
                "for " + stage1_ast_join_strings(bindings, ", ") + " in " + stage1_ast_expr_text(iterable))
            stage1_ast_dump_block(out, depth + 1, body)
        }
        Stage1AstStmtDesc.s_when(subject: subject, arms: arms) => {
            stage1_ast_emit_line(out, depth, "when " + stage1_ast_expr_text(subject) + " is")
            let mutable i = 0
            while i < arms.length() {
                let arm = arms[i]
                let mutable head = stage1_ast_join_patterns(arm.arm_patterns, ", ")
                when arm.arm_guard is {
                    Option.some(value: guard) => {
                        head = head + " if " + stage1_ast_expr_text(guard)
                    }
                    Option.none => { }
                }
                stage1_ast_emit_line(out, depth + 1, head + " =>")
                stage1_ast_dump_block(out, depth + 2, arm.arm_body)
                i += 1
            }
        }
        Stage1AstStmtDesc.s_try(body: body, catches: catches, finally_block: finally_block) => {
            stage1_ast_emit_line(out, depth, "try")
            stage1_ast_dump_block(out, depth + 1, body)
            let mutable i = 0
            while i < catches.length() {
                let c = catches[i]
                let mutable head = "catch"
                when c.catch_name is {
                    Option.some(value: n) => { head = head + " " + n }
                    Option.none => { }
                }
                when c.catch_type is {
                    Option.some(value: t) => { head = head + ": " + stage1_ast_type_text(t) }
                    Option.none => { }
                }
                stage1_ast_emit_line(out, depth, head)
                stage1_ast_dump_block(out, depth + 1, c.catch_body)
                i += 1
            }
            when finally_block is {
                Option.some(value: fb) => {
                    stage1_ast_emit_line(out, depth, "finally")
                    stage1_ast_dump_block(out, depth + 1, fb)
                }
                Option.none => { }
            }
        }
        Stage1AstStmtDesc.s_concurrently(body: body) => {
            stage1_ast_emit_line(out, depth, "concurrently")
            stage1_ast_dump_block(out, depth + 1, body)
        }
        Stage1AstStmtDesc.s_wait_any(clauses: clauses) => {
            stage1_ast_emit_line(out, depth, "wait for any")
            let mutable i = 0
            while i < clauses.length() {
                let c = clauses[i]
                let mutable head = ""
                when c.wait_binding is {
                    Option.some(value: pat) => {
                        head = "let " + stage1_ast_pattern_text(pat) + " = "
                    }
                    Option.none => { }
                }
                head = head + stage1_ast_expr_text(c.wait_expr) + " =>"
                stage1_ast_emit_line(out, depth + 1, head)
                stage1_ast_dump_block(out, depth + 2, c.wait_body)
                i += 1
            }
        }
    }
}

function stage1_ast_dump_block(mutable out: StringBuilder, depth: integer, stmts: [Stage1AstStmt]) {
    if stmts.length() == 0 then {
        stage1_ast_emit_line(out, depth, "(empty)")
        return
    }
    let mutable i = 0
    while i < stmts.length() {
        stage1_ast_dump_stmt(out, depth, stmts[i])
        i += 1
    }
}

function stage1_ast_dump_function(mutable out: StringBuilder, depth: integer, keyword: string, fd: Stage1AstFuncDecl) {
    stage1_ast_emit_line(out, depth, stage1_ast_func_head_text(fd, keyword))
    stage1_ast_dump_block(out, depth + 1, fd.fbody)
}

function stage1_ast_dump_decl(mutable out: StringBuilder, depth: integer, decl: Stage1AstDecl) {
    when decl is {
        Stage1AstDecl.d_module(name: n, pos: _p) => {
            stage1_ast_emit_line(out, depth, "module " + n)
        }
        Stage1AstDecl.d_import(path: path, alias_name: alias_val, pos: _p) => {
            let mutable head = "import " + path
            when alias_val is {
                Option.some(value: a) => { head = head + " as " + a }
                Option.none => { }
            }
            stage1_ast_emit_line(out, depth, head)
        }
        Stage1AstDecl.d_newtype(name: n, type_params: tps, ty: ty, pos: _p) => {
            stage1_ast_emit_line(out, depth,
                "newtype " + n + stage1_ast_type_params_text(tps) + " = " + stage1_ast_type_text(ty))
        }
        Stage1AstDecl.d_alias(name: n, type_params: tps, ty: ty, pos: _p) => {
            stage1_ast_emit_line(out, depth,
                "alias " + n + stage1_ast_type_params_text(tps) + " = " + stage1_ast_type_text(ty))
        }
        Stage1AstDecl.d_constant(name: n, ty: ty, value: value, pos: _p) => {
            let mutable head = "constant " + n
            when ty is {
                Option.some(value: t) => { head = head + ": " + stage1_ast_type_text(t) }
                Option.none => { }
            }
            head = head + " = " + stage1_ast_expr_text(value)
            stage1_ast_emit_line(out, depth, head)
        }
        Stage1AstDecl.d_global_asm(template: template, pos: _p) => {
            stage1_ast_emit_line(out, depth,
                "global_asm(\"" + stage1_ast_escape(template) + "\")")
        }
        Stage1AstDecl.d_function(value: fd) => {
            stage1_ast_dump_function(out, depth, "function", fd)
        }
        Stage1AstDecl.d_record(value: rd) => {
            let mutable head = "record " + rd.rec_name + stage1_ast_type_params_text(rd.rec_type_params)
            if rd.rec_export then {
                head = "export " + head
            }
            stage1_ast_emit_line(out, depth, head)
            let mutable i = 0
            while i < rd.rec_fields.length() {
                let f = rd.rec_fields[i]
                stage1_ast_emit_line(out, depth + 1,
                    "field " + f.fld_name + ": " + stage1_ast_type_text(f.fld_type))
                i += 1
            }
            let mutable j = 0
            while j < rd.rec_methods.length() {
                stage1_ast_dump_function(out, depth + 1, "method", rd.rec_methods[j])
                j += 1
            }
        }
        Stage1AstDecl.d_choice(value: cd) => {
            let mutable head = "choice " + cd.choice_name + stage1_ast_type_params_text(cd.choice_type_params)
            if cd.choice_export then {
                head = "export " + head
            }
            stage1_ast_emit_line(out, depth, head)
            let mutable i = 0
            while i < cd.choice_variants.length() {
                let v = cd.choice_variants[i]
                let mutable line = "variant " + v.var_name
                if v.var_fields.length() > 0 then {
                    line = line + "("
                    let mutable j = 0
                    while j < v.var_fields.length() {
                        if j > 0 then {
                            line = line + ", "
                        }
                        let f = v.var_fields[j]
                        line = line + f.fld_name + ": " + stage1_ast_type_text(f.fld_type)
                        j += 1
                    }
                    line = line + ")"
                }
                stage1_ast_emit_line(out, depth + 1, line)
                i += 1
            }
        }
        Stage1AstDecl.d_interface(value: idf) => {
            let mutable head = "interface " + idf.iface_name + stage1_ast_type_params_text(idf.iface_type_params)
            if idf.iface_export then {
                head = "export " + head
            }
            stage1_ast_emit_line(out, depth, head)
            let mutable i = 0
            while i < idf.iface_methods.length() {
                let entry = idf.iface_methods[i]
                let (m, _mpos) = entry
                stage1_ast_emit_line(out, depth + 1, stage1_ast_func_head_text(m, "method"))
                i += 1
            }
        }
    }
}

function stage1_ast_dump(program: Stage1AstProgram) -> string {
    let mutable out = new_string_builder()
    when program.module_name is {
        Option.some(value: m) => { out.append("program module=" + m + "\n") }
        Option.none => { out.append("program\n") }
    }
    let mutable i = 0
    while i < program.declarations.length() {
        stage1_ast_dump_decl(out, 1, program.declarations[i])
        i += 1
    }
    return out.to_string()
}
