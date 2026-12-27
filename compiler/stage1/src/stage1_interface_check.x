// X stage1 self-hosting compiler: interface consistency checks
// (module stage1_interface_check)
//
// A from-scratch X port of compiler/lib/interface_check.ml operating on the
// stage1 AST from stage1_ast.x.  It performs the syntax-independent frontend
// checks that run after module loading and before lowering:
//
//   - duplicate interface declaration names;
//   - duplicate method names or type parameters inside an interface;
//   - malformed method signatures (repeated/out-of-place `self`, duplicate
//     parameter names);
//   - opt-in record implementation checks for the `<I>Impl` naming
//     convention: a record named `<I>Impl` claims to implement an interface
//     `<I>` declared in the same program.  Records ending in `Impl` with no
//     matching interface are ignored so legacy modules such as `TraitImpl`
//     remain unaffected;
//   - generic declaration checks mirroring compiler/lib/interface_check.ml
//     `check_decl_type_params`: unique type parameters per declaration; every
//     `where T: Bound` constraint must name a declared type parameter (or an
//     enclosing record/interface type parameter for methods), must have a
//     non-`_` bound that names a type/interface/type parameter, may appear at
//     most once per parameter, and a method constraint on an outer type
//     parameter may not narrow it to an incompatible bound.
//
// Type comparisons use the AST type structure.  Signatures that mention
// generic type parameters (`<T>` / method `<U>`), aliases, `Self`, `any` or
// `_` are treated conservatively as compatible so generic or aliased legacy
// code is not rejected.  Concrete mismatches such as `integer` versus
// `string`, different named types, wrong tuple/list/function shape, or
// parameter/return arity differences are reported.
//
// Public API:
//   stage1_interface_check_program(program: Stage1AstProgram)
//       -> Result<unit, Stage1InterfaceError>
// Diagnostics carry the 1-based line / UTF-8 byte column position of the
// AST node reported by the OCaml checker, with the same message wording.

module stage1_interface_check

import errors
import stage1_ast

record Stage1InterfaceError {
    message: string,
    line: integer,
    column: integer,
}

// ---------------------------------------------------------------- error helper

function stage1_interface_check_fail(pos: Stage1AstPos, message: string) {
    throw Stage1InterfaceError(message: message, line: pos.line, column: pos.column)
}

// ---------------------------------------------------------------- small helpers

function stage1_interface_check_list_contains(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_interface_check_extend_strings(mutable target: [string], items: [string]) {
    let mutable i = 0
    while i < items.length() {
        target.push(items[i])
        i += 1
    }
}

function stage1_interface_check_option_string_equal(a: Option<string>, b: Option<string>) -> boolean {
    when a is {
        Option.some(value: x) => {
            when b is {
                Option.some(value: y) => { return x == y }
                Option.none => { return false }
            }
        }
        Option.none => {
            when b is {
                Option.some(value: _y) => { return false }
                Option.none => { return true }
            }
        }
    }
    return false
}

// Byte-order / scalar-order string comparison (identical for UTF-8).
function stage1_interface_check_string_compare(a: string, b: string) -> integer {
    let a_length = a.length()
    let b_length = b.length()
    let mutable limit = a_length
    if b_length < limit then {
        limit = b_length
    }
    let mutable i = 0
    while i < limit {
        let a_code = a[i] as integer
        let b_code = b[i] as integer
        if a_code < b_code then {
            return -1
        }
        if a_code > b_code then {
            return 1
        }
        i += 1
    }
    if a_length < b_length then {
        return -1
    }
    if a_length > b_length then {
        return 1
    }
    return 0
}

function stage1_interface_check_sort_strings(items: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < items.length() {
        out.push(items[i])
        i += 1
    }
    let mutable j = 1
    while j < out.length() {
        let key = out[j]
        let mutable k = j - 1
        while k >= 0 and stage1_interface_check_string_compare(out[k], key) > 0 {
            out[k + 1] = out[k]
            k -= 1
        }
        out[k + 1] = key
        j += 1
    }
    return out
}

function stage1_interface_check_string_lists_equal(xs: [string], ys: [string]) -> boolean {
    if xs.length() != ys.length() then {
        return false
    }
    let mutable i = 0
    while i < xs.length() {
        if xs[i] != ys[i] then {
            return false
        }
        i += 1
    }
    return true
}

// Renders a type exactly like Ast.string_of_type in interface_check.ml.
// Note that function types follow the OCaml layout
// `function(args -> ret)` (omitting ` -> unit`), which differs from the
// stage1_ast dump helper for non-unit returns.
function stage1_interface_check_join_type_texts(items: [Stage1AstTyp], separator: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < items.length() {
        if i > 0 then {
            out.append(separator)
        }
        out.append(stage1_interface_check_type_text(items[i]))
        i += 1
    }
    return out.to_string()
}

function stage1_interface_check_type_text(ty: Stage1AstTyp) -> string {
    when ty is {
        Stage1AstTyp.basic(name: n) => { return n }
        Stage1AstTyp.named(name: n, args: args) => {
            if args.length() == 0 then {
                return n
            }
            return n + "<" + stage1_interface_check_join_type_texts(args, ", ") + ">"
        }
        Stage1AstTyp.list_of(elem: e) => {
            return "[" + stage1_interface_check_type_text(e) + "]"
        }
        Stage1AstTyp.array_of(elem: e, length: n) => {
            return "[" + stage1_interface_check_type_text(e) + "; " + string(n) + "]"
        }
        Stage1AstTyp.map_of(key: k, value: v) => {
            return "{{" + stage1_interface_check_type_text(k) + ": " + stage1_interface_check_type_text(v) + "}}"
        }
        Stage1AstTyp.tuple_of(items: items) => {
            return "(" + stage1_interface_check_join_type_texts(items, ", ") + ")"
        }
        Stage1AstTyp.union_of(items: items) => {
            return stage1_interface_check_join_type_texts(items, " | ")
        }
        Stage1AstTyp.func_of(args: args, ret: r) => {
            let mutable head = "function(" + stage1_interface_check_join_type_texts(args, ", ")
            let mutable suffix = ""
            when r is {
                Stage1AstTyp.basic(name: n) => {
                    if n != "unit" then {
                        suffix = " -> " + stage1_interface_check_type_text(r)
                    }
                }
                _ => {
                    suffix = " -> " + stage1_interface_check_type_text(r)
                }
            }
            return head + suffix + ")"
        }
        Stage1AstTyp.channel_of(elem: e, direction: dir) => {
            when dir is {
                Option.some(value: d) => {
                    return "Channel<" + d + ": " + stage1_interface_check_type_text(e) + ">"
                }
                Option.none => {
                    return "Channel<" + stage1_interface_check_type_text(e) + ">"
                }
            }
        }
        Stage1AstTyp.infer => { return "_" }
    }
    return "?"
}

function stage1_interface_check_normalize_union(items: [Stage1AstTyp]) -> [string] {
    let mutable texts: [string] = []
    let mutable i = 0
    while i < items.length() {
        texts.push(stage1_interface_check_type_text(items[i]))
        i += 1
    }
    return stage1_interface_check_sort_strings(texts)
}

// ---------------------------------------------------------------- type compatibility

// A type is conservatively compatible when it mentions a declared type
// parameter, an alias, `Self`, or the dynamic/wildcard top type.
function stage1_interface_check_mentions_compatible_symbol(aliases: {string: boolean}, vars: [string], ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.infer => { return true }
        Stage1AstTyp.basic(name: _n) => { return false }
        Stage1AstTyp.named(name: n, args: args) => {
            if stage1_interface_check_list_contains(vars, n) then {
                return true
            }
            if n == "Self" or n == "any" then {
                return true
            }
            if n in aliases then {
                return true
            }
            let mutable i = 0
            while i < args.length() {
                if stage1_interface_check_mentions_compatible_symbol(aliases, vars, args[i]) then {
                    return true
                }
                i += 1
            }
            return false
        }
        Stage1AstTyp.list_of(elem: elem) => {
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, elem)
        }
        Stage1AstTyp.array_of(elem: elem, length: _n) => {
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, elem)
        }
        Stage1AstTyp.map_of(key: key, value: value) => {
            if stage1_interface_check_mentions_compatible_symbol(aliases, vars, key) then {
                return true
            }
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, value)
        }
        Stage1AstTyp.tuple_of(items: items) => {
            return stage1_interface_check_mentions_any(aliases, vars, items)
        }
        Stage1AstTyp.union_of(items: items) => {
            return stage1_interface_check_mentions_any(aliases, vars, items)
        }
        Stage1AstTyp.func_of(args: args, ret: ret) => {
            if stage1_interface_check_mentions_any(aliases, vars, args) then {
                return true
            }
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, ret)
        }
        Stage1AstTyp.channel_of(elem: elem, direction: _dir) => {
            return stage1_interface_check_mentions_compatible_symbol(aliases, vars, elem)
        }
    }
    return false
}

function stage1_interface_check_mentions_any(aliases: {string: boolean}, vars: [string], items: [Stage1AstTyp]) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if stage1_interface_check_mentions_compatible_symbol(aliases, vars, items[i]) then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_interface_check_types_list_compatible(aliases: {string: boolean}, vars: [string], xs: [Stage1AstTyp], ys: [Stage1AstTyp]) -> boolean {
    if xs.length() != ys.length() then {
        return false
    }
    let mutable i = 0
    while i < xs.length() {
        if not stage1_interface_check_types_compatible(aliases, vars, xs[i], ys[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_interface_check_types_compatible(aliases: {string: boolean}, vars: [string], a: Stage1AstTyp, b: Stage1AstTyp) -> boolean {
    if (stage1_interface_check_mentions_compatible_symbol(aliases, vars, a)
        or stage1_interface_check_mentions_compatible_symbol(aliases, vars, b)) then {
        return true
    }
    when a is {
        Stage1AstTyp.infer => { return true }
        Stage1AstTyp.basic(name: x) => {
            when b is {
                Stage1AstTyp.basic(name: y) => { return x == y }
                _ => { return false }
            }
        }
        Stage1AstTyp.named(name: n1, args: a1) => {
            when b is {
                Stage1AstTyp.named(name: n2, args: a2) => {
                    if n1 != n2 then {
                        return false
                    }
                    if a1.length() != a2.length() then {
                        return false
                    }
                    return stage1_interface_check_types_list_compatible(aliases, vars, a1, a2)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.list_of(elem: x) => {
            when b is {
                Stage1AstTyp.list_of(elem: y) => {
                    return stage1_interface_check_types_compatible(aliases, vars, x, y)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.array_of(elem: x, length: nx) => {
            when b is {
                Stage1AstTyp.array_of(elem: y, length: ny) => {
                    if nx != ny then {
                        return false
                    }
                    return stage1_interface_check_types_compatible(aliases, vars, x, y)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.map_of(key: k1, value: v1) => {
            when b is {
                Stage1AstTyp.map_of(key: k2, value: v2) => {
                    if not stage1_interface_check_types_compatible(aliases, vars, k1, k2) then {
                        return false
                    }
                    return stage1_interface_check_types_compatible(aliases, vars, v1, v2)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.tuple_of(items: xs) => {
            when b is {
                Stage1AstTyp.tuple_of(items: ys) => {
                    return stage1_interface_check_types_list_compatible(aliases, vars, xs, ys)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.union_of(items: xs) => {
            when b is {
                Stage1AstTyp.union_of(items: ys) => {
                    let nx = stage1_interface_check_normalize_union(xs)
                    let ny = stage1_interface_check_normalize_union(ys)
                    return stage1_interface_check_string_lists_equal(nx, ny)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.func_of(args: xs, ret: r1) => {
            when b is {
                Stage1AstTyp.func_of(args: ys, ret: r2) => {
                    if not stage1_interface_check_types_list_compatible(aliases, vars, xs, ys) then {
                        return false
                    }
                    return stage1_interface_check_types_compatible(aliases, vars, r1, r2)
                }
                _ => { return false }
            }
        }
        Stage1AstTyp.channel_of(elem: x, direction: d1) => {
            when b is {
                Stage1AstTyp.channel_of(elem: y, direction: d2) => {
                    if not stage1_interface_check_option_string_equal(d1, d2) then {
                        return false
                    }
                    return stage1_interface_check_types_compatible(aliases, vars, x, y)
                }
                _ => { return false }
            }
        }
    }
    return false
}

function stage1_interface_check_normalize_return(ret: Option<Stage1AstTyp>) -> Stage1AstTyp {
    when ret is {
        Option.some(value: t) => { return t }
        Option.none => { return Stage1AstTyp.basic(name: "unit") }
    }
    return Stage1AstTyp.basic(name: "unit")
}

// ---------------------------------------------------------------- interface declaration checks

function stage1_interface_check_unique_type_params(context: string, names: [string], pos: Stage1AstPos) {
    let mutable seen: {string: boolean} = {}
    let mutable i = 0
    while i < names.length() {
        let name = names[i]
        if name in seen then {
            stage1_interface_check_fail(pos,
                context + " declares type parameter `" + name + "` more than once")
            return
        }
        seen[name] = true
        i += 1
    }
}

function stage1_interface_check_self_params(iface: Stage1AstInterfaceDecl, m: Stage1AstFuncDecl) {
    let mutable selfs: [Stage1AstParam] = []
    let mutable i = 0
    while i < m.fparams.length() {
        if m.fparams[i].pself then {
            selfs.push(m.fparams[i])
        }
        i += 1
    }
    if selfs.length() == 0 then {
        return
    }
    if selfs.length() >= 2 then {
        let second = selfs[1]
        stage1_interface_check_fail(second.ppos,
            "interface `" + iface.iface_name + "` method `" + m.fname + "` declares `self` more than once")
        return
    }
    if m.fparams.length() > 0 and m.fparams[0].pself then {
        return
    }
    let only = selfs[0]
    stage1_interface_check_fail(only.ppos,
        "interface `" + iface.iface_name + "` method `" + m.fname + "` must declare `self` as its first parameter")
}

function stage1_interface_check_unique_params(iface: Stage1AstInterfaceDecl, m: Stage1AstFuncDecl) {
    let mutable seen: {string: boolean} = {}
    let mutable i = 0
    while i < m.fparams.length() {
        let p = m.fparams[i]
        if not p.pself then {
            if p.pname in seen then {
                stage1_interface_check_fail(p.ppos,
                    "interface `" + iface.iface_name + "` method `" + m.fname
                    + "` has duplicate parameter `" + p.pname + "`")
                return
            }
            seen[p.pname] = true
        }
        i += 1
    }
}

function stage1_interface_check_interface_decl(iface: Stage1AstInterfaceDecl) {
    stage1_interface_check_unique_type_params(
        "interface `" + iface.iface_name + "`",
        iface.iface_type_params,
        iface.iface_pos)
    let mutable methods: {string: Stage1AstPos} = {}
    let mutable i = 0
    while i < iface.iface_methods.length() {
        let (m, mpos) = iface.iface_methods[i]
        if m.fname in methods then {
            stage1_interface_check_fail(mpos,
                "interface `" + iface.iface_name + "` declares method `" + m.fname + "` more than once")
            return
        }
        methods[m.fname] = mpos
        stage1_interface_check_unique_type_params(
            "interface `" + iface.iface_name + "` method `" + m.fname + "`",
            m.ftype_params,
            mpos)
        stage1_interface_check_self_params(iface, m)
        stage1_interface_check_unique_params(iface, m)
        i += 1
    }
}

// ---------------------------------------------------------------- record implementation checks

function stage1_interface_check_impl_interface_name(rec_name: string) -> Option<string> {
    let suffix = "Impl"
    let n = rec_name.length()
    let s = suffix.length()
    if n > s then {
        let start = n - s
        let mutable i = 0
        let mutable matches = true
        while i < s {
            let a = rec_name[start + i] as integer
            let b = suffix[i] as integer
            if a != b then {
                matches = false
            }
            i += 1
        }
        if matches then {
            return Option.some(value: rec_name[from 0 until start])
        }
    }
    return Option.none
}

function stage1_interface_check_record_method_against_interface(
    aliases: {string: boolean},
    iface: Stage1AstInterfaceDecl,
    rd: Stage1AstRecordDecl,
    im: Stage1AstFuncDecl,
    rm: Stage1AstFuncDecl) {
    let mutable vars: [string] = []
    stage1_interface_check_extend_strings(vars, iface.iface_type_params)
    stage1_interface_check_extend_strings(vars, im.ftype_params)
    stage1_interface_check_extend_strings(vars, rd.rec_type_params)
    stage1_interface_check_extend_strings(vars, rm.ftype_params)
    let prefix = "record `" + rd.rec_name + "` method `" + im.fname + "` does not match interface `" + iface.iface_name + "`: "
    let iparams = im.fparams
    let rparams = rm.fparams
    let ni = iparams.length()
    let nr = rparams.length()
    if ni != nr then {
        let mutable plural = "s"
        if ni == 1 then {
            plural = ""
        }
        stage1_interface_check_fail(rm.fpos,
            prefix + "parameter count mismatch (interface has " + string(ni)
            + " parameter" + plural + ", record has " + string(nr) + ")")
        return
    }
    let mutable idx = 0
    while idx < ni {
        let ip = iparams[idx]
        let rp = rparams[idx]
        let param_no = idx + 1
        if ip.pself != rp.pself then {
            let mutable iface_desc = "does not use `self`"
            if ip.pself then {
                iface_desc = "expects `self`"
            }
            let mutable record_desc = "does not use `self`"
            if rp.pself then {
                record_desc = "uses `self`"
            }
            stage1_interface_check_fail(rm.fpos,
                prefix + "receiver mismatch at parameter " + string(param_no)
                + " (interface " + iface_desc + ", record " + record_desc + ")")
            return
        }
        if ip.pself then {
            if ip.pmutable != rp.pmutable then {
                let mutable iface_self = "self"
                if ip.pmutable then {
                    iface_self = "mutable self"
                }
                let mutable record_self = "self"
                if rp.pmutable then {
                    record_self = "mutable self"
                }
                stage1_interface_check_fail(rm.fpos,
                    prefix + "receiver mutability mismatch (interface expects `"
                    + iface_self + "`, record has `" + record_self + "`)")
                return
            }
        } else {
            if not stage1_interface_check_types_compatible(aliases, vars, ip.ptype, rp.ptype) then {
                stage1_interface_check_fail(rm.fpos,
                    prefix + "parameter " + string(param_no) + " (`" + rp.pname
                    + "`) type mismatch (interface expects `" + stage1_interface_check_type_text(ip.ptype)
                    + "`, record has `" + stage1_interface_check_type_text(rp.ptype) + "`)")
                return
            }
        }
        idx += 1
    }
    let iret = stage1_interface_check_normalize_return(im.fret)
    let rret = stage1_interface_check_normalize_return(rm.fret)
    if not stage1_interface_check_types_compatible(aliases, vars, iret, rret) then {
        stage1_interface_check_fail(rm.fpos,
            prefix + "return type mismatch (interface expects `" + stage1_interface_check_type_text(iret)
            + "`, record has `" + stage1_interface_check_type_text(rret) + "`)")
    }
}

function stage1_interface_check_collect_aliases(decls: [Stage1AstDecl]) -> {string: boolean} {
    let mutable aliases: {string: boolean} = {}
    let mutable i = 0
    while i < decls.length() {
        when decls[i] is {
            Stage1AstDecl.d_alias(name: n, type_params: _tps, ty: _ty, pos: _pos) => {
                aliases[n] = true
            }
            _ => { }
        }
        i += 1
    }
    return aliases
}

function stage1_interface_check_record_impl(
    aliases: {string: boolean},
    interfaces: {string: Stage1AstInterfaceDecl},
    rd: Stage1AstRecordDecl) {
    when stage1_interface_check_impl_interface_name(rd.rec_name) is {
        Option.some(value: iname) => {
            if iname in interfaces then {
                let iface = interfaces[iname]
                let mutable methods: {string: Stage1AstFuncDecl} = {}
                let mutable i = 0
                while i < rd.rec_methods.length() {
                    let m = rd.rec_methods[i]
                    if not (m.fname in methods) then {
                        methods[m.fname] = m
                    }
                    i += 1
                }
                let mutable j = 0
                while j < iface.iface_methods.length() {
                    let (im, _impos) = iface.iface_methods[j]
                    if im.fname in methods then {
                        let rm = methods[im.fname]
                        stage1_interface_check_record_method_against_interface(aliases, iface, rd, im, rm)
                    } else {
                        stage1_interface_check_fail(rd.rec_pos,
                            "record `" + rd.rec_name + "` does not implement interface `"
                            + iface.iface_name + "`: missing method `" + im.fname + "`")
                        return
                    }
                    j += 1
                }
            }
        }
        Option.none => { }
    }
}

// ---------------------------------------------------------------- generic declaration and where checks

// A `where` bound must name a type, an interface, or a declared type
// parameter: list/map/tuple/union/function/channel forms are rejected.  Unknown
// named bounds stay conservative (they may be interfaces or imported types).
function stage1_interface_check_valid_where_bound(ty: Stage1AstTyp) -> boolean {
    when ty is {
        Stage1AstTyp.basic(name: _n) => { return true }
        Stage1AstTyp.named(name: _n, args: _a) => { return true }
        _ => { return false }
    }
    return false
}

function stage1_interface_check_find_outer_where(
    items: [Stage1AstWhereConstraint],
    param: string) -> Option<Stage1AstWhereConstraint> {
    let mutable i = 0
    while i < items.length() {
        if items[i].wc_param == param then {
            return Option.some(value: items[i])
        }
        i += 1
    }
    return Option.none
}

// Mirrors OCaml interface_check.ml `check_type_params_and_where`.
function stage1_interface_check_check_type_params_and_where(
    aliases: {string: boolean},
    outer_params: [string],
    outer_where: [Stage1AstWhereConstraint],
    outer_context: string,
    context: string,
    params: [string],
    where_list: [Stage1AstWhereConstraint],
    pos: Stage1AstPos) {
    stage1_interface_check_unique_type_params(context, params, pos)
    let mutable allowed: [string] = []
    let mutable ai = 0
    while ai < params.length() {
        allowed.push(params[ai])
        ai += 1
    }
    ai = 0
    while ai < outer_params.length() {
        allowed.push(outer_params[ai])
        ai += 1
    }
    let mutable seen: {string: boolean} = {}
    let mutable i = 0
    while i < where_list.length() {
        let wc = where_list[i]
        if not stage1_interface_check_list_contains(allowed, wc.wc_param) then {
            stage1_interface_check_fail(wc.wc_pos,
                context + " has a `where` constraint for `" + wc.wc_param
                + "`, but `" + wc.wc_param + "` is not one of its type parameters")
            return
        }
        when wc.wc_bound is {
            Stage1AstTyp.infer => {
                stage1_interface_check_fail(wc.wc_pos,
                    context + " has a `where " + wc.wc_param
                    + ":` constraint with no bound type; name a type, an interface, or a declared type parameter")
                return
            }
            _ => { }
        }
        if not stage1_interface_check_valid_where_bound(wc.wc_bound) then {
            stage1_interface_check_fail(wc.wc_pos,
                context + " has a `where " + wc.wc_param + ":` constraint with bound `"
                + stage1_interface_check_type_text(wc.wc_bound)
                + "`; a constraint bound must be a basic type, an interface, a declared type, or a type parameter")
            return
        }
        if wc.wc_param in seen then {
            stage1_interface_check_fail(wc.wc_pos,
                context + " has more than one `where` constraint for `" + wc.wc_param + "`")
            return
        }
        seen[wc.wc_param] = true
        // Method-local type parameters shadow same-named outer parameters, so
        // only constraints on an outer parameter can conflict with it.
        if outer_context != "" and not stage1_interface_check_list_contains(params, wc.wc_param) then {
            when stage1_interface_check_find_outer_where(outer_where, wc.wc_param) is {
                Option.some(value: outer_wc) => {
                    if not stage1_interface_check_types_compatible(aliases, allowed,
                            outer_wc.wc_bound, wc.wc_bound) then {
                        stage1_interface_check_fail(wc.wc_pos,
                            context + " has a `where` constraint for `" + wc.wc_param
                            + "` with bound `" + stage1_interface_check_type_text(wc.wc_bound)
                            + "`, conflicting with the `where " + wc.wc_param + ": "
                            + stage1_interface_check_type_text(outer_wc.wc_bound)
                            + "` constraint on " + outer_context)
                        return
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
}

function stage1_interface_check_decl_where(
    aliases: {string: boolean},
    decl: Stage1AstDecl) {
    let mutable no_constraints: [Stage1AstWhereConstraint] = []
    let mutable no_params: [string] = []
    when decl is {
        Stage1AstDecl.d_function(value: fd) => {
            stage1_interface_check_check_type_params_and_where(
                aliases, no_params, no_constraints, "",
                "function `" + fd.fname + "`",
                fd.ftype_params, fd.fwhere, fd.fpos)
        }
        Stage1AstDecl.d_record(value: rd) => {
            let rctx = "record `" + rd.rec_name + "`"
            stage1_interface_check_check_type_params_and_where(
                aliases, no_params, no_constraints, "",
                rctx, rd.rec_type_params, rd.rec_where, rd.rec_pos)
            let mutable i = 0
            while i < rd.rec_methods.length() {
                let m = rd.rec_methods[i]
                stage1_interface_check_check_type_params_and_where(
                    aliases, rd.rec_type_params, rd.rec_where, rctx,
                    rctx + " method `" + m.fname + "`",
                    m.ftype_params, m.fwhere, m.fpos)
                i += 1
            }
        }
        Stage1AstDecl.d_choice(value: cd) => {
            stage1_interface_check_check_type_params_and_where(
                aliases, no_params, no_constraints, "",
                "choice `" + cd.choice_name + "`",
                cd.choice_type_params, cd.choice_where, cd.choice_pos)
        }
        Stage1AstDecl.d_interface(value: idf) => {
            let ictx = "interface `" + idf.iface_name + "`"
            stage1_interface_check_check_type_params_and_where(
                aliases, no_params, no_constraints, "",
                ictx, idf.iface_type_params, idf.iface_where, idf.iface_pos)
            let mutable i = 0
            while i < idf.iface_methods.length() {
                let entry = idf.iface_methods[i]
                let (m, mpos) = entry
                stage1_interface_check_check_type_params_and_where(
                    aliases, idf.iface_type_params, idf.iface_where, ictx,
                    ictx + " method `" + m.fname + "`",
                    m.ftype_params, m.fwhere, mpos)
                i += 1
            }
        }
        _ => { }
    }
}

// ---------------------------------------------------------------- program entry

// Throwing checker: raises Stage1InterfaceError on the first problem found.
function stage1_interface_check_program_or_throw(program: Stage1AstProgram) {
    let decls = program.declarations
    let aliases = stage1_interface_check_collect_aliases(decls)
    let mutable wi = 0
    while wi < decls.length() {
        stage1_interface_check_decl_where(aliases, decls[wi])
        wi += 1
    }
    let mutable interfaces: {string: Stage1AstInterfaceDecl} = {}
    let mutable seen_interfaces: {string: Stage1AstPos} = {}
    let mutable i = 0
    while i < decls.length() {
        when decls[i] is {
            Stage1AstDecl.d_interface(value: iface) => {
                if iface.iface_name in seen_interfaces then {
                    let first = seen_interfaces[iface.iface_name]
                    stage1_interface_check_fail(iface.iface_pos,
                        "interface `" + iface.iface_name
                        + "` is declared more than once (first declaration at line "
                        + string(first.line) + ", column " + string(first.column) + ")")
                    return
                }
                seen_interfaces[iface.iface_name] = iface.iface_pos
                stage1_interface_check_interface_decl(iface)
                interfaces[iface.iface_name] = iface
            }
            _ => { }
        }
        i += 1
    }
    let mutable j = 0
    while j < decls.length() {
        when decls[j] is {
            Stage1AstDecl.d_record(value: rd) => {
                stage1_interface_check_record_impl(aliases, interfaces, rd)
            }
            _ => { }
        }
        j += 1
    }
}

// Public API: run all interface checks on `program`.  Diagnostics are
// returned as Result.error with the 1-based line / UTF-8 byte column.
function stage1_interface_check_program(program: Stage1AstProgram) -> Result<unit, Stage1InterfaceError> {
    try {
        stage1_interface_check_program_or_throw(program)
        return Result.ok(value: ())
    } catch err: Stage1InterfaceError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1InterfaceError(message: "unreachable", line: 0, column: 0))
}
