// X stage1 self-hosting compiler: `where` generic constraint solving smoke
// test (module layout via X_STDLIB).
//
// Run from the repository root:
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/where_constraints_wangben_smoke.x
//
// Covers the Stage 1 `where` constraint implementation:
//   - parser records `where T: Bound` constraints on functions, records,
//     choices and interfaces;
//   - stage1_interface_check validates well-formedness (declared parameter,
//     non-infer bound, bound kind, duplicates, outer-bound conflict);
//   - stage1_hir validates the same constraints (including outer conflict);
//   - stage1_lower binds a constrained type parameter to its bound inside the
//     declaration body and solves constraints at call sites.

module where_constraints_wangben_smoke

import stage1_ast
import stage1_hir
import stage1_interface_check
import stage1_lower
import stage1_parser
import stage1_xir
import strings
import testing

function wb_parse(label: string, source: string) -> Stage1AstProgram {
    when stage1_parser.parse(source) is {
        Result.ok(value: program) => { return program }
        Result.error(problem: e) => {
            testing.fail(label + ": parse failed at " + string(e.line) + ":" + string(e.column) + ": " + e.message)
        }
    }
    return Stage1AstProgram(
        module_name: Option.none,
        declarations: [],
        module_imports: [],
        constant_modules: [],
        decl_exports: [],
        module_exports: [],
        module_symbols: [])
}

function wb_iface_error(label: string, source: string) -> string {
    let program = wb_parse(label, source)
    when stage1_interface_check.program(program) is {
        Result.ok(value: _) => { return "" }
        Result.error(problem: e) => { return e.message }
    }
    return ""
}

function wb_hir_error(label: string, source: string) -> string {
    let program = wb_parse(label, source)
    when stage1_hir.from_ast(program) is {
        Result.ok(value: _) => { return "" }
        Result.error(problem: e) => { return stage1_hir.error_text(e) }
    }
    return ""
}

function wb_lower_error(label: string, source: string) -> string {
    let program = wb_parse(label, source)
    when stage1_interface_check.program(program) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { return "iface: " + e.message }
    }
    when stage1_lower.lower_program_result(program) is {
        Result.ok(value: _) => { return "" }
        Result.error(problem: e) => { return e.message }
    }
    return ""
}

function wb_lower_dump(label: string, source: string) -> string {
    let program = wb_parse(label, source)
    when stage1_interface_check.program(program) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail(label + ": interface check failed: " + e.message)
        }
    }
    when stage1_lower.lower_program_result(program) is {
        Result.ok(value: xir) => { return stage1_xir.dump_program(xir) }
        Result.error(problem: e) => {
            testing.fail(label + ": lower failed: " + e.message)
        }
    }
    return ""
}

function main() {
    // ---- parser records where constraints ----
    let generic = `function maximum<T>(a: T, b: T) -> T where T: integer {
    if a >= b then { return a }
    return b
}
function main() { print(maximum(3, 7)) }
`
    let parsed = wb_parse("generic", generic)
    let mutable found_where = false
    let mutable di = 0
    while di < parsed.declarations.length() {
        when parsed.declarations[di] is {
            Stage1AstDecl.d_function(value: fd) => {
                if fd.fname == "maximum" and fd.fwhere.length() == 1 then {
                    found_where = fd.fwhere[0].wc_param == "T"
                }
            }
            _ => { }
        }
        di += 1
    }
    testing.is_true(found_where, "parser records where T: integer on maximum")

    // ---- positive: well-formed generic passes interface check, HIR and lower ----
    testing.equal(wb_iface_error("ok", generic), "", "well-formed where accepted by interface check")
    testing.equal(wb_hir_error("ok", generic), "", "well-formed where accepted by HIR")
    testing.equal(wb_lower_error("ok", generic), "", "well-formed where accepted by lower")
    let dump = wb_lower_dump("ok", generic)
    // The constrained parameter behaves as its bound inside the body: the
    // comparison `a >= b` infers a boolean result slot.
    testing.is_true(strings.contains(dump, "t2 = t0 >= t1"), "where T: integer body comparison lowered")
    testing.is_true(strings.contains(dump, "call maximum(t0, t1)"), "where T: integer call lowered")

    // ---- negative: unknown parameter ----
    let unknown_param = `function f<T>(a: T) -> T where U: integer { return a }
function main() { print(f(1)) }
`
    let e1 = wb_iface_error("unknown", unknown_param)
    testing.is_true(strings.contains(e1, "not one of its type parameters"), "unknown where parameter rejected: " + e1)
    let h1 = wb_hir_error("unknown", unknown_param)
    testing.is_true(strings.contains(h1, "not one of its type parameters"), "HIR rejects unknown where parameter: " + h1)

    // ---- negative: duplicate constraint ----
    let dup = `function f<T>(a: T) -> T where T: integer, T: integer { return a }
function main() { print(f(1)) }
`
    let e2 = wb_iface_error("dup", dup)
    testing.is_true(strings.contains(e2, "more than one `where` constraint"), "duplicate where constraint rejected: " + e2)
    let h2 = wb_hir_error("dup", dup)
    testing.is_true(strings.contains(h2, "more than one `where` constraint"), "HIR rejects duplicate where constraint: " + h2)

    // ---- negative: infer bound (`any`) ----
    let infer_bound = `function f<T>(a: T) -> T where T: any { return a }
function main() { print(f(1)) }
`
    let e3 = wb_iface_error("infer", infer_bound)
    testing.is_true(strings.contains(e3, "no bound type"), "infer where bound rejected: " + e3)
    let h3 = wb_hir_error("infer", infer_bound)
    testing.is_true(strings.contains(h3, "no bound type"), "HIR rejects infer where bound: " + h3)

    // ---- negative: non-type bound kind ----
    let bad_bound = `function f<T>(a: T) -> T where T: [integer] { return a }
function main() { print(f(1)) }
`
    let e4 = wb_iface_error("bad-bound", bad_bound)
    testing.is_true(strings.contains(e4, "constraint bound must be"), "list where bound rejected: " + e4)
    let h4 = wb_hir_error("bad-bound", bad_bound)
    testing.is_true(strings.contains(h4, "constraint bound must be"), "HIR rejects list where bound: " + h4)

    // ---- negative: method narrows an outer record constraint ----
    let conflict = `record Box<T> where T: integer {
    value: T,
    function get(self) -> T where T: string { return self.value }
}
function main() { print(Box(value: 1).get()) }
`
    let e5 = wb_iface_error("conflict", conflict)
    testing.is_true(strings.contains(e5, "conflicting with"), "conflicting outer where bound rejected: " + e5)
    let h5 = wb_hir_error("conflict", conflict)
    testing.is_true(strings.contains(h5, "conflicting with"), "HIR rejects conflicting outer where bound: " + h5)

    // ---- negative: call-site type argument does not satisfy the bound ----
    let bad_call = `function maximum<T>(a: T, b: T) -> T where T: integer {
    if a >= b then { return a }
    return b
}
function main() { print(maximum("a", "b")) }
`
    let e6 = wb_lower_error("bad-call", bad_call)
    testing.is_true(strings.contains(e6, "does not satisfy `where T: integer`"), "call-site where violation rejected: " + e6)

    // ---- positive: marker interface bound accepts ordered basic types ----
    let ordered = `interface Ordered {
}
function maximum<T>(a: T, b: T) -> T where T: Ordered {
    if a >= b then { return a }
    return b
}
function main() { print(maximum(3, 7)) }
`
    testing.equal(wb_iface_error("ordered", ordered), "", "marker interface bound accepted")
    testing.equal(wb_lower_error("ordered", ordered), "", "marker interface bound satisfied by integer")

    let ordered_bad = `interface Ordered {
}
function maximum<T>(a: T, b: T) -> T where T: Ordered {
    if a >= b then { return a }
    return b
}
function main() { print(maximum(true, false)) }
`
    let e7 = wb_lower_error("ordered-bad", ordered_bad)
    testing.is_true(strings.contains(e7, "does not satisfy `where T: Ordered`"), "marker interface bound rejects boolean: " + e7)

    // ---- positive/negative: interface bound requires <Interface>Impl ----
    let printable = `interface Printable {
    function show(self) -> string,
}
record PrintableImpl {
    name: string,
    function show(self) -> string { return self.name }
}
function show_it<T>(x: T) -> string where T: Printable { return "ok" }
function main() { print(show_it(PrintableImpl(name: "hi"))) }
`
    testing.equal(wb_iface_error("printable", printable), "", "interface bound accepted")
    testing.equal(wb_lower_error("printable", printable), "", "interface bound satisfied by PrintableImpl")

    let printable_bad = `interface Printable {
    function show(self) -> string,
}
record PrintableImpl {
    name: string,
    function show(self) -> string { return self.name }
}
function show_it<T>(x: T) -> string where T: Printable { return "ok" }
function main() { print(show_it(42)) }
`
    let e8 = wb_lower_error("printable-bad", printable_bad)
    testing.is_true(strings.contains(e8, "does not satisfy `where T: Printable`"), "interface bound rejects integer: " + e8)

    // ---- positive: unconstrained generic keeps the dynamic fallback ----
    let unconstrained = `function max2<T>(a: T, b: T) -> T {
    if a >= b then { return a }
    return b
}
function main() { print(max2(1, 2)) }
`
    testing.equal(wb_iface_error("unconstrained", unconstrained), "", "unconstrained generic accepted")
    testing.equal(wb_lower_error("unconstrained", unconstrained), "", "unconstrained generic lowered")

    // ---- positive: record and choice where constraints are recorded ----
    let record_where = `record Pair<T> where T: integer {
    first: T,
    second: T,
}
function main() { let p = Pair(first: 1, second: 2) }
`
    testing.equal(wb_iface_error("record-where", record_where), "", "record where accepted")
    testing.equal(wb_lower_error("record-where", record_where), "", "record where lowered")

    let record_bad = `record Pair<T> where T: integer {
    first: T,
    second: T,
}
function main() { let p = Pair(first: "a", second: "b") }
`
    let e9 = wb_lower_error("record-bad", record_bad)
    testing.is_true(strings.contains(e9, "does not satisfy `where T: integer`"), "record call-site where violation rejected: " + e9)

    print("stage1 where constraints smoke: all checks passed")
}
