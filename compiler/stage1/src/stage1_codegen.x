// X stage1 self-hosting compiler: C23 backend (module stage1_codegen)
//
// A from-scratch X port of compiler/lib/codegen.ml: takes a
// Stage1XirProgram and emits the complete C23 translation unit string:
// embedded runtime + Unicode tables (stage1_runtime_c), type descriptors,
// function declarations, closure wrappers/descriptors, boxed-or-unboxed
// instruction translation, dead boxed-slot liveness, and the C `main` stub.
// The emitted bytes are intended to match OCaml `Codegen.emit_program`
// byte-for-byte for the same XIR.
//
// Public API:
//   stage1_codegen_emit_program(program) -> string
//
// String escaping in emitted C follows OCaml's byte-wise c_string_literal and
// Printf "%S" conventions; raw string bytes are read through stdlib `bytes`
// so non-ASCII UTF-8 input is emitted byte-for-byte.

module stage1_codegen

import bytes
import stage1_ast
import stage1_runtime_c
import stage1_xir

record Stage1CodegenError {
    message: string,
}

function stage1_codegen_fail(message: string) {
    throw Stage1CodegenError(message: message)
}

choice Stage1CodegenConstScalar {
    cs_unknown,
    cs_int(value: integer),
    cs_float(bits: integer),
    cs_bool(value: boolean),
    cs_char(value: integer),
    cs_str(text: string),
}

record Stage1CodegenGlobalInit {
    name: string,
    count: integer,
    value: Stage1CodegenConstScalar,
}

record Stage1CodegenGlobalConst {
    index: integer,
    value: Stage1CodegenConstScalar,
}

record Stage1CodegenConstString {
    name: string,
    index: integer,
    text: string,
}

record Stage1CodegenStrAlias {
    slot: integer,
    index: integer,
    text: string,
}

record Stage1CodegenConstAnalysis {
    const_globals: [Stage1CodegenGlobalConst],
    const_string_globals: [Stage1CodegenConstString],
    program_may_throw: boolean,
}

function stage1_codegen_const_code(c: Stage1CodegenConstScalar) -> integer {
    when c is {
        Stage1CodegenConstScalar.cs_unknown => { return 0 }
        Stage1CodegenConstScalar.cs_int(value: _v) => { return 1 }
        Stage1CodegenConstScalar.cs_float(bits: _b) => { return 2 }
        Stage1CodegenConstScalar.cs_bool(value: _b) => { return 3 }
        Stage1CodegenConstScalar.cs_char(value: _c) => { return 4 }
        Stage1CodegenConstScalar.cs_str(text: _t) => { return 5 }
    }
    return 0
}

function stage1_codegen_list_contains_string(items: [string], value: string) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_codegen_string_starts_with(text: string, prefix: string) -> boolean {
    let plen = prefix.length()
    if text.length() < plen then {
        return false
    }
    let mutable i = 0
    while i < plen {
        if text[i] != prefix[i] then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_codegen_int64_min() -> integer {
    return -9223372036854775807 - 1
}

function stage1_codegen_checked_add(a: integer, b: integer) -> Option<integer> {
    let min = stage1_codegen_int64_min()
    let max = 9223372036854775807
    if b > 0 then {
        if a > max - b then {
            return Option.none
        }
    } else if b < 0 then {
        if a < min - b then {
            return Option.none
        }
    }
    return Option.some(value: a + b)
}

function stage1_codegen_checked_sub(a: integer, b: integer) -> Option<integer> {
    let min = stage1_codegen_int64_min()
    let max = 9223372036854775807
    if b > 0 then {
        if a < min + b then {
            return Option.none
        }
    } else if b < 0 then {
        if a > max + b then {
            return Option.none
        }
    }
    return Option.some(value: a - b)
}

function stage1_codegen_checked_mul(a: integer, b: integer) -> Option<integer> {
    let min = stage1_codegen_int64_min()
    let max = 9223372036854775807
    if a == 0 or b == 0 then {
        return Option.some(value: 0)
    }
    if b == 1 then {
        return Option.some(value: a)
    }
    if a == 1 then {
        return Option.some(value: b)
    }
    if b == -1 then {
        if a == min then {
            return Option.none
        }
        return Option.some(value: -a)
    }
    if a == -1 then {
        if b == min then {
            return Option.none
        }
        return Option.some(value: -b)
    }
    if b > 0 then {
        if a > max / b or a < min / b then {
            return Option.none
        }
    } else {
        if a > min / b or a < max / b then {
            return Option.none
        }
    }
    return Option.some(value: a * b)
}

function stage1_codegen_checked_neg(a: integer) -> Option<integer> {
    if a == stage1_codegen_int64_min() then {
        return Option.none
    }
    return Option.some(value: -a)
}

function stage1_codegen_float_from_bits(bits: integer) -> float {
    return _runtime_binary_f64_from_bits(bits) as float
}

function stage1_codegen_float_to_bits(value: float) -> integer {
    return _runtime_binary_f64_bits_from_double(value) as integer
}

function stage1_codegen_cs_float_bin(op: string, a: integer, b: integer) -> Stage1CodegenConstScalar {
    let x = stage1_codegen_float_from_bits(a)
    let y = stage1_codegen_float_from_bits(b)
    if op == "+" then {
        let r = x + y
        if r != r then { return Stage1CodegenConstScalar.cs_unknown }
        return Stage1CodegenConstScalar.cs_float(bits: stage1_codegen_float_to_bits(r))
    } else if op == "-" then {
        let r = x - y
        if r != r then { return Stage1CodegenConstScalar.cs_unknown }
        return Stage1CodegenConstScalar.cs_float(bits: stage1_codegen_float_to_bits(r))
    } else if op == "*" then {
        let r = x * y
        if r != r then { return Stage1CodegenConstScalar.cs_unknown }
        return Stage1CodegenConstScalar.cs_float(bits: stage1_codegen_float_to_bits(r))
    } else if op == "/" then {
        let r = x / y
        if r != r then { return Stage1CodegenConstScalar.cs_unknown }
        return Stage1CodegenConstScalar.cs_float(bits: stage1_codegen_float_to_bits(r))
    }
    return Stage1CodegenConstScalar.cs_unknown
}

function stage1_codegen_cs_fold_binary(op: string, a: Stage1CodegenConstScalar, b: Stage1CodegenConstScalar) -> Stage1CodegenConstScalar {
    when a is {
        Stage1CodegenConstScalar.cs_int(value: x) => {
            when b is {
                Stage1CodegenConstScalar.cs_int(value: y) => {
                    if op == "+" then {
                        when stage1_codegen_checked_add(x, y) is {
                            Option.some(value: r) => { return Stage1CodegenConstScalar.cs_int(value: r) }
                            Option.none => { return Stage1CodegenConstScalar.cs_unknown }
                        }
                    } else if op == "-" then {
                        when stage1_codegen_checked_sub(x, y) is {
                            Option.some(value: r) => { return Stage1CodegenConstScalar.cs_int(value: r) }
                            Option.none => { return Stage1CodegenConstScalar.cs_unknown }
                        }
                    } else if op == "*" then {
                        when stage1_codegen_checked_mul(x, y) is {
                            Option.some(value: r) => { return Stage1CodegenConstScalar.cs_int(value: r) }
                            Option.none => { return Stage1CodegenConstScalar.cs_unknown }
                        }
                    } else if op == "/" then {
                        if y == 0 or (x == stage1_codegen_int64_min() and y == -1) then {
                            return Stage1CodegenConstScalar.cs_unknown
                        }
                        return Stage1CodegenConstScalar.cs_int(value: x / y)
                    }
                    return Stage1CodegenConstScalar.cs_unknown
                }
                _ => { return Stage1CodegenConstScalar.cs_unknown }
            }
        }
        Stage1CodegenConstScalar.cs_float(bits: xb) => {
            when b is {
                Stage1CodegenConstScalar.cs_float(bits: yb) => {
                    if op == "+" or op == "-" or op == "*" or op == "/" then {
                        return stage1_codegen_cs_float_bin(op, xb, yb)
                    }
                    return Stage1CodegenConstScalar.cs_unknown
                }
                _ => { return Stage1CodegenConstScalar.cs_unknown }
            }
        }
        Stage1CodegenConstScalar.cs_bool(value: xb) => {
            when b is {
                Stage1CodegenConstScalar.cs_bool(value: yb) => {
                    if op == "and" then {
                        return Stage1CodegenConstScalar.cs_bool(value: xb and yb)
                    } else if op == "or" then {
                        return Stage1CodegenConstScalar.cs_bool(value: xb or yb)
                    } else if op == "==" then {
                        return Stage1CodegenConstScalar.cs_bool(value: xb == yb)
                    } else if op == "!=" then {
                        return Stage1CodegenConstScalar.cs_bool(value: xb != yb)
                    }
                    return Stage1CodegenConstScalar.cs_unknown
                }
                _ => { return Stage1CodegenConstScalar.cs_unknown }
            }
        }
        _ => { return Stage1CodegenConstScalar.cs_unknown }
    }
    return Stage1CodegenConstScalar.cs_unknown
}

function stage1_codegen_find_global_init(items: [Stage1CodegenGlobalInit], name: string) -> Option<Stage1CodegenGlobalInit> {
    let mutable i = 0
    while i < items.length() {
        if items[i].name == name then {
            return Option.some(value: items[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_codegen_set_global_init(items: [Stage1CodegenGlobalInit], name: string, count: integer, value: Stage1CodegenConstScalar) -> [Stage1CodegenGlobalInit] {
    let mutable out: [Stage1CodegenGlobalInit] = []
    let mutable found = false
    let mutable i = 0
    while i < items.length() {
        if items[i].name == name then {
            if not found then {
                out.push(Stage1CodegenGlobalInit(name: name, count: count, value: value))
                found = true
            }
        } else {
            out.push(items[i])
        }
        i += 1
    }
    if not found then {
        out.push(Stage1CodegenGlobalInit(name: name, count: count, value: value))
    }
    return out
}

function stage1_codegen_find_global_const(items: [Stage1CodegenGlobalConst], index: integer) -> Option<Stage1CodegenGlobalConst> {
    let mutable i = 0
    while i < items.length() {
        if items[i].index == index then {
            return Option.some(value: items[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_codegen_find_const_string(items: [Stage1CodegenConstString], name: string) -> Option<Stage1CodegenConstString> {
    let mutable i = 0
    while i < items.length() {
        if items[i].name == name then {
            return Option.some(value: items[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_codegen_string_is_ascii(text: string) -> boolean {
    let n = text.length()
    let mutable i = 0
    while i < n {
        if (text[i] as integer) >= 128 then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_codegen_analyze_program(prog: Stage1XirProgram) -> Stage1CodegenConstAnalysis {
    let mutable assigned_in_funcs: [string] = []
    let mutable may_throw = false
    let mutable i = 0
    while i < prog.init_body.length() {
        when prog.init_body[i] is {
            Stage1XirInstr.i_throw(src: _src) => { may_throw = true }
            Stage1XirInstr.i_set_throw(src: _src) => { may_throw = true }
            _ => { }
        }
        i += 1
    }
    i = 0
    while i < prog.functions.length() {
        let f = prog.functions[i]
        let mutable j = 0
        while j < f.xbody.length() {
            when f.xbody[j] is {
                Stage1XirInstr.i_set_global(payload: p) => {
                    if not stage1_codegen_list_contains_string(assigned_in_funcs, p.name) then {
                        assigned_in_funcs.push(p.name)
                    }
                }
                Stage1XirInstr.i_throw(src: _src) => { may_throw = true }
                Stage1XirInstr.i_set_throw(src: _src) => { may_throw = true }
                Stage1XirInstr.i_builtin(payload: p) => {
                    if stage1_codegen_string_starts_with(p.name, "_runtime_task_") or stage1_codegen_string_starts_with(p.name, "_runtime_thread_") then {
                        may_throw = true
                    }
                }
                _ => { }
            }
            j += 1
        }
        i += 1
    }
    let mutable init_n = prog.init_slots
    if init_n < 1 then {
        init_n = 1
    }
    let mutable slot_cs: [Stage1CodegenConstScalar] = []
    i = 0
    while i < init_n {
        slot_cs.push(Stage1CodegenConstScalar.cs_unknown)
        i += 1
    }
    let mutable init_vals: [Stage1CodegenGlobalInit] = []
    i = 0
    while i < prog.init_body.length() {
        let instr = prog.init_body[i]
        let ud = stage1_codegen_uses_defs(instr)
        let mutable di = 0
        while di < ud.defs.length() {
            let s = ud.defs[di]
            if s >= 0 and s < init_n then {
                slot_cs[s] = Stage1CodegenConstScalar.cs_unknown
            }
            di += 1
        }
        when instr is {
            Stage1XirInstr.i_const_int(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    slot_cs[p.dst] = Stage1CodegenConstScalar.cs_int(value: p.value)
                }
            }
            Stage1XirInstr.i_const_float_bits(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    slot_cs[p.dst] = Stage1CodegenConstScalar.cs_float(bits: p.bits)
                }
            }
            Stage1XirInstr.i_const_bool(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    slot_cs[p.dst] = Stage1CodegenConstScalar.cs_bool(value: p.value)
                }
            }
            Stage1XirInstr.i_const_char(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    slot_cs[p.dst] = Stage1CodegenConstScalar.cs_char(value: p.value)
                }
            }
            Stage1XirInstr.i_const_string(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    slot_cs[p.dst] = Stage1CodegenConstScalar.cs_str(text: p.text)
                }
            }
            Stage1XirInstr.i_move(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    if p.src >= 0 and p.src < init_n then {
                        slot_cs[p.dst] = slot_cs[p.src]
                    } else {
                        slot_cs[p.dst] = Stage1CodegenConstScalar.cs_unknown
                    }
                }
            }
            Stage1XirInstr.i_get_global(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    when stage1_codegen_find_global_init(init_vals, p.name) is {
                        Option.some(value: entry) => { slot_cs[p.dst] = entry.value }
                        Option.none => { slot_cs[p.dst] = Stage1CodegenConstScalar.cs_unknown }
                    }
                }
            }
            Stage1XirInstr.i_unary(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    let mutable v = Stage1CodegenConstScalar.cs_unknown
                    if p.src >= 0 and p.src < init_n then {
                        v = slot_cs[p.src]
                    }
                    when v is {
                        Stage1CodegenConstScalar.cs_int(value: x) => {
                            if p.op == "-" then {
                                when stage1_codegen_checked_neg(x) is {
                                    Option.some(value: r) => { slot_cs[p.dst] = Stage1CodegenConstScalar.cs_int(value: r) }
                                    Option.none => { slot_cs[p.dst] = Stage1CodegenConstScalar.cs_unknown }
                                }
                            } else if p.op == "+" then {
                                slot_cs[p.dst] = v
                            } else {
                                slot_cs[p.dst] = Stage1CodegenConstScalar.cs_unknown
                            }
                        }
                        Stage1CodegenConstScalar.cs_float(bits: b) => {
                            if p.op == "-" then {
                                slot_cs[p.dst] = Stage1CodegenConstScalar.cs_float(bits: b ^ stage1_codegen_int64_min())
                            } else if p.op == "+" then {
                                slot_cs[p.dst] = v
                            } else {
                                slot_cs[p.dst] = Stage1CodegenConstScalar.cs_unknown
                            }
                        }
                        _ => { slot_cs[p.dst] = Stage1CodegenConstScalar.cs_unknown }
                    }
                }
            }
            Stage1XirInstr.i_binary(payload: p) => {
                if p.dst >= 0 and p.dst < init_n then {
                    let mutable va = Stage1CodegenConstScalar.cs_unknown
                    let mutable vb = Stage1CodegenConstScalar.cs_unknown
                    if p.left >= 0 and p.left < init_n then {
                        va = slot_cs[p.left]
                    }
                    if p.right >= 0 and p.right < init_n then {
                        vb = slot_cs[p.right]
                    }
                    slot_cs[p.dst] = stage1_codegen_cs_fold_binary(p.op, va, vb)
                }
            }
            Stage1XirInstr.i_set_global(payload: p) => {
                let mutable v = Stage1CodegenConstScalar.cs_unknown
                if p.src >= 0 and p.src < init_n then {
                    v = slot_cs[p.src]
                }
                when stage1_codegen_find_global_init(init_vals, p.name) is {
                    Option.some(value: prev) => {
                        init_vals = stage1_codegen_set_global_init(init_vals, p.name, prev.count + 1, v)
                    }
                    Option.none => {
                        init_vals = stage1_codegen_set_global_init(init_vals, p.name, 1, v)
                    }
                }
            }
            _ => { }
        }
        i += 1
    }
    let mutable const_globals: [Stage1CodegenGlobalConst] = []
    i = 0
    while i < prog.globals.length() {
        let name = prog.globals[i]
        let gk = stage1_codegen_global_kind_at(prog.global_kinds, i)
        if not stage1_codegen_list_contains_string(assigned_in_funcs, name) then {
            when stage1_codegen_find_global_init(init_vals, name) is {
                Option.some(value: entry) => {
                    if entry.count == 1 then {
                        let vc = stage1_codegen_const_code(entry.value)
                        let gkc = stage1_codegen_kind_code(gk)
                        let ok = (vc == 1 and gkc == 1) or (vc == 2 and gkc == 2) or (vc == 3 and gkc == 3) or (vc == 4 and gkc == 4) or (vc == 5 and gkc == 0)
                        if ok then {
                            const_globals.push(Stage1CodegenGlobalConst(index: i, value: entry.value))
                        }
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    let mutable const_string_globals: [Stage1CodegenConstString] = []
    i = 0
    while i < prog.globals.length() {
        let name = prog.globals[i]
        when stage1_codegen_find_global_const(const_globals, i) is {
            Option.some(value: gc) => {
                when gc.value is {
                    Stage1CodegenConstScalar.cs_str(text: txt) => {
                        if stage1_codegen_string_is_ascii(txt) then {
                            const_string_globals.push(Stage1CodegenConstString(name: name, index: i, text: txt))
                        }
                    }
                    _ => { }
                }
            }
            Option.none => { }
        }
        i += 1
    }
    return Stage1CodegenConstAnalysis(
        const_globals: const_globals,
        const_string_globals: const_string_globals,
        program_may_throw: may_throw)
}

function stage1_codegen_sort_ints(items: [integer]) -> [integer] {
    let mutable arr: [integer] = []
    let mutable i = 0
    while i < items.length() {
        arr.push(items[i])
        i += 1
    }
    i = 1
    while i < arr.length() {
        let key = arr[i]
        let mutable j = i - 1
        while j >= 0 and arr[j] > key {
            arr[j + 1] = arr[j]
            j -= 1
        }
        arr[j + 1] = key
        i += 1
    }
    return arr
}

function stage1_codegen_string_cache_slots_for(kinds: [Stage1XirScalarKind], body: [Stage1XirInstr]) -> [integer] {
    let mutable used: [integer] = []
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                let ok = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.obj)) == 0 and stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.index)) == 1
                if ok and not stage1_codegen_list_contains_int(used, p.obj) then {
                    used.push(p.obj)
                }
            }
            _ => { }
        }
        i += 1
    }
    return stage1_codegen_sort_ints(used)
}

record Stage1CodegenMutator {
    name: string,
    mutates: boolean,
}

record Stage1CodegenListCacheEntry {
    slot: integer,
    kind: integer,
}

record Stage1CodegenLabelPos {
    label: integer,
    index: integer,
}

function stage1_codegen_mutator_find(items: [Stage1CodegenMutator], name: string) -> Option<Stage1CodegenMutator> {
    let mutable i = 0
    while i < items.length() {
        if items[i].name == name then {
            return Option.some(value: items[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_codegen_mutator_set(items: [Stage1CodegenMutator], name: string, mutates: boolean) -> [Stage1CodegenMutator] {
    let mutable out: [Stage1CodegenMutator] = []
    let mutable found = false
    let mutable i = 0
    while i < items.length() {
        if items[i].name == name then {
            if not found then {
                out.push(Stage1CodegenMutator(name: name, mutates: mutates))
                found = true
            }
        } else {
            out.push(items[i])
        }
        i += 1
    }
    if not found then {
        out.push(Stage1CodegenMutator(name: name, mutates: mutates))
    }
    return out
}

function stage1_codegen_label_pos_find(items: [Stage1CodegenLabelPos], label: integer) -> Option<integer> {
    let mutable i = 0
    while i < items.length() {
        if items[i].label == label then {
            return Option.some(value: items[i].index)
        }
        i += 1
    }
    return Option.none
}

function stage1_codegen_instr_direct_structural_mutator(instr: Stage1XirInstr, mutators: [Stage1CodegenMutator]) -> boolean {
    when instr is {
        Stage1XirInstr.i_method_call(payload: p) => {
            return p.name == "push" or p.name == "pop" or p.name == "clear"
        }
        Stage1XirInstr.i_index_set(payload: _p) => { return true }
        Stage1XirInstr.i_typed_index_set(payload: _p) => { return true }
        Stage1XirInstr.i_iter_new(payload: _p) => { return true }
        Stage1XirInstr.i_iter_step(payload: _p) => { return true }
        Stage1XirInstr.i_inline_asm(payload: _p) => { return true }
        Stage1XirInstr.i_call_closure(payload: _p) => { return true }
        Stage1XirInstr.i_call(payload: p) => {
            when stage1_codegen_mutator_find(mutators, p.name) is {
                Option.some(value: entry) => { return entry.mutates }
                Option.none => { return true }
            }
        }
        _ => { return false }
    }
    return false
}

function stage1_codegen_compute_mutators(prog: Stage1XirProgram) -> [Stage1CodegenMutator] {
    let mutable mutators: [Stage1CodegenMutator] = []
    let mutable i = 0
    while i < prog.functions.length() {
        mutators.push(Stage1CodegenMutator(name: prog.functions[i].xname, mutates: false))
        i += 1
    }
    let mutable changed = true
    while changed {
        changed = false
        i = 0
        while i < prog.functions.length() {
            let f = prog.functions[i]
            let mutable m = false
            let mutable j = 0
            while j < f.xbody.length() {
                if stage1_codegen_instr_direct_structural_mutator(f.xbody[j], mutators) then {
                    m = true
                }
                j += 1
            }
            when stage1_codegen_mutator_find(mutators, f.xname) is {
                Option.some(value: entry) => {
                    if entry.mutates != m then {
                        mutators = stage1_codegen_mutator_set(mutators, f.xname, m)
                        changed = true
                    }
                }
                Option.none => {
                    mutators = stage1_codegen_mutator_set(mutators, f.xname, m)
                    changed = true
                }
            }
            i += 1
        }
    }
    return mutators
}

function stage1_codegen_instr_invalidates_lists(instr: Stage1XirInstr, mutators: [Stage1CodegenMutator]) -> boolean {
    when instr is {
        Stage1XirInstr.i_method_call(payload: p) => {
            return p.name == "push" or p.name == "pop" or p.name == "clear"
        }
        Stage1XirInstr.i_index_set(payload: _p) => { return true }
        Stage1XirInstr.i_iter_new(payload: _p) => { return true }
        Stage1XirInstr.i_iter_step(payload: _p) => { return true }
        Stage1XirInstr.i_inline_asm(payload: _p) => { return true }
        Stage1XirInstr.i_call_closure(payload: _p) => { return true }
        Stage1XirInstr.i_call(payload: p) => {
            when stage1_codegen_mutator_find(mutators, p.name) is {
                Option.some(value: entry) => { return entry.mutates }
                Option.none => { return true }
            }
        }
        _ => { return false }
    }
    return false
}

function stage1_codegen_list_entry_add(mutable entries: [Stage1CodegenListCacheEntry], mutable conflicts: [integer], slot: integer, kind: integer) {
    let mutable found = -1
    let mutable i = 0
    while i < entries.length() {
        if entries[i].slot == slot then {
            found = i
            break
        }
        i += 1
    }
    if found < 0 then {
        entries.push(Stage1CodegenListCacheEntry(slot: slot, kind: kind))
    } else if entries[found].kind != kind and not stage1_codegen_list_contains_int(conflicts, slot) then {
        conflicts.push(slot)
    }
}

function stage1_codegen_list_cache_entries_for(kinds: [Stage1XirScalarKind], body: [Stage1XirInstr], mutators: [Stage1CodegenMutator]) -> [Stage1CodegenListCacheEntry] {
    let n = body.length()
    let mutable label_pos: [Stage1CodegenLabelPos] = []
    let mutable i = 0
    while i < n {
        when body[i] is {
            Stage1XirInstr.i_label(label: label) => {
                label_pos.push(Stage1CodegenLabelPos(label: label, index: i))
            }
            _ => { }
        }
        i += 1
    }
    let mutable in_loop: [boolean] = []
    i = 0
    while i < n {
        in_loop.push(false)
        i += 1
    }
    i = 0
    while i < n {
        let mutable target_label = -1
        when body[i] is {
            Stage1XirInstr.i_jump(label: label) => { target_label = label }
            Stage1XirInstr.i_jump_if_false(payload: p) => { target_label = p.label }
            Stage1XirInstr.i_jump_if_true(payload: p) => { target_label = p.label }
            Stage1XirInstr.i_jump_if_throw(label: label) => { target_label = label }
            _ => { }
        }
        if target_label >= 0 then {
            when stage1_codegen_label_pos_find(label_pos, target_label) is {
                Option.some(value: t) => {
                    if t <= i then {
                        let mutable k = t
                        while k <= i {
                            in_loop[k] = true
                            k += 1
                        }
                    }
                }
                Option.none => { }
            }
        }
        i += 1
    }
    let mutable has_call_in_loop = false
    i = 0
    while i < n {
        if in_loop[i] then {
            when body[i] is {
                Stage1XirInstr.i_call(payload: p) => {
                    when stage1_codegen_mutator_find(mutators, p.name) is {
                        Option.some(value: entry) => {
                            if entry.mutates then { has_call_in_loop = true }
                        }
                        Option.none => { has_call_in_loop = true }
                    }
                }
                Stage1XirInstr.i_call_closure(payload: _p) => { has_call_in_loop = true }
                _ => { }
            }
        }
        i += 1
    }
    if has_call_in_loop then { return [] }
    let mutable entries: [Stage1CodegenListCacheEntry] = []
    let mutable conflicts: [integer] = []
    i = 0
    while i < n {
        when body[i] is {
            Stage1XirInstr.i_typed_index_get(payload: p) => {
                let ok = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.obj)) == 0 and stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.index)) == 1 and stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.dst)) != 0
                if ok then {
                    stage1_codegen_list_entry_add(entries, conflicts, p.obj, stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.dst)))
                }
            }
            Stage1XirInstr.i_typed_index_set(payload: p) => {
                let ok = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.obj)) == 0 and stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.index)) == 1 and stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.value)) != 0
                if ok then {
                    stage1_codegen_list_entry_add(entries, conflicts, p.obj, stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.value)))
                }
            }
            _ => { }
        }
        i += 1
    }
    let mutable arr: [Stage1CodegenListCacheEntry] = []
    i = 0
    while i < entries.length() {
        if not stage1_codegen_list_contains_int(conflicts, entries[i].slot) then {
            arr.push(entries[i])
        }
        i += 1
    }
    i = 1
    while i < arr.length() {
        let key = arr[i]
        let mutable j = i - 1
        while j >= 0 and arr[j].slot > key.slot {
            arr[j + 1] = arr[j]
            j -= 1
        }
        arr[j + 1] = key
        i += 1
    }
    return arr
}

function stage1_codegen_list_cache_slots_for(kinds: [Stage1XirScalarKind], body: [Stage1XirInstr], mutators: [Stage1CodegenMutator]) -> [integer] {
    let entries = stage1_codegen_list_cache_entries_for(kinds, body, mutators)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < entries.length() {
        out.push(entries[i].slot)
        i += 1
    }
    return out
}

function stage1_codegen_builder_cache_slots_for(kinds: [Stage1XirScalarKind], body: [Stage1XirInstr]) -> [integer] {
    let mutable used: [integer] = []
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_typed_builder_clear(payload: p) => {
                if stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.obj)) == 0 and not stage1_codegen_list_contains_int(used, p.obj) then {
                    used.push(p.obj)
                }
            }
            Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
                if stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.obj)) == 0 and not stage1_codegen_list_contains_int(used, p.obj) then {
                    used.push(p.obj)
                }
            }
            Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
                let o = p.obj
                let vk = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.value))
                let ok = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0 and (vk == 4 or vk == 1)
                if ok and not stage1_codegen_list_contains_int(used, o) then {
                    used.push(o)
                }
            }
            _ => { }
        }
        i += 1
    }
    return stage1_codegen_sort_ints(used)
}

function stage1_codegen_emit_cache_decls(mutable out: StringBuilder, kinds: [Stage1XirScalarKind], body: [Stage1XirInstr], mutators: [Stage1CodegenMutator]) {
    let strings = stage1_codegen_string_cache_slots_for(kinds, body)
    let mutable i = 0
    while i < strings.length() {
        let s = string(strings[i])
        stage1_codegen_line(out, "  XVal xstrv_" + s + " = XV_NONE; const char *xstrd_" + s + " = NULL; size_t xstrl_" + s + " = 0;")
        i += 1
    }
    let builders = stage1_codegen_builder_cache_slots_for(kinds, body)
    i = 0
    while i < builders.length() {
        let s = string(builders[i])
        stage1_codegen_line(out, "  XVal xbuildv_" + s + " = XV_NONE; XBuilder *xbuildp_" + s + " = NULL;")
        i += 1
    }
    let lists = stage1_codegen_list_cache_slots_for(kinds, body, mutators)
    i = 0
    while i < lists.length() {
        let s = string(lists[i])
        stage1_codegen_line(out, "  XList *xlc_p_" + s + " = NULL; size_t xlc_len_" + s + " = 0; void *xlc_data_" + s + " = NULL;")
        i += 1
    }
}

function stage1_codegen_list_inv_all(slots: [integer]) -> string {
    let mutable parts: [string] = []
    let mutable i = 0
    while i < slots.length() {
        parts.push("xlc_p_" + string(slots[i]) + " = NULL;")
        i += 1
    }
    return stage1_codegen_join_strings(parts, " ")
}

function stage1_codegen_str_alias_find(items: [Stage1CodegenStrAlias], slot: integer) -> Option<Stage1CodegenStrAlias> {
    let mutable i = 0
    while i < items.length() {
        if items[i].slot == slot then {
            return Option.some(value: items[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_codegen_str_alias_remove(items: [Stage1CodegenStrAlias], slot: integer) -> [Stage1CodegenStrAlias] {
    let mutable out: [Stage1CodegenStrAlias] = []
    let mutable i = 0
    while i < items.length() {
        if items[i].slot != slot then {
            out.push(items[i])
        }
        i += 1
    }
    return out
}

function stage1_codegen_str_alias_put(items: [Stage1CodegenStrAlias], item: Stage1CodegenStrAlias) -> [Stage1CodegenStrAlias] {
    let mutable out = stage1_codegen_str_alias_remove(items, item.slot)
    out.push(item)
    return out
}

// ---------------------------------------------------------------- scalar kinds

// Maps Stage1XirScalarKind to a stable integer for cheap comparisons:
//   0 = unknown (boxed XVal), 1 = int, 2 = float, 3 = bool, 4 = char.
function stage1_codegen_kind_code(kind: Stage1XirScalarKind) -> integer {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return 0 }
        Stage1XirScalarKind.sk_int => { return 1 }
        Stage1XirScalarKind.sk_float => { return 2 }
        Stage1XirScalarKind.sk_bool => { return 3 }
        Stage1XirScalarKind.sk_char => { return 4 }
    }
    return 0
}

function stage1_codegen_kind_at(kinds: [Stage1XirScalarKind], slot: integer) -> Stage1XirScalarKind {
    if slot >= 0 and slot < kinds.length() then {
        return kinds[slot]
    }
    return Stage1XirScalarKind.sk_unknown
}

function stage1_codegen_global_kind_at(kinds: [Stage1XirScalarKind], index: integer) -> Stage1XirScalarKind {
    if index >= 0 and index < kinds.length() then {
        return kinds[index]
    }
    return Stage1XirScalarKind.sk_unknown
}

function stage1_codegen_c_type_of_kind(kind: Stage1XirScalarKind) -> string {
    when kind is {
        Stage1XirScalarKind.sk_int => { return "int64_t" }
        Stage1XirScalarKind.sk_float => { return "double" }
        Stage1XirScalarKind.sk_bool => { return "bool" }
        Stage1XirScalarKind.sk_char => { return "uint32_t" }
        Stage1XirScalarKind.sk_unknown => { return "XVal" }
    }
    return "XVal"
}

function stage1_codegen_storage_of(kind: Stage1XirScalarKind, slot: integer) -> string {
    when kind is {
        Stage1XirScalarKind.sk_int => { return "ti[" + string(slot) + "]" }
        Stage1XirScalarKind.sk_float => { return "tf[" + string(slot) + "]" }
        Stage1XirScalarKind.sk_bool => { return "tb[" + string(slot) + "]" }
        Stage1XirScalarKind.sk_char => { return "tc[" + string(slot) + "]" }
        Stage1XirScalarKind.sk_unknown => { return "t[" + string(slot) + "]" }
    }
    return "t[" + string(slot) + "]"
}

function stage1_codegen_boxed_expr_of_kind(kind: Stage1XirScalarKind, expr: string) -> string {
    when kind is {
        Stage1XirScalarKind.sk_int => { return "x_int(" + expr + ")" }
        Stage1XirScalarKind.sk_float => { return "x_double(" + expr + ")" }
        Stage1XirScalarKind.sk_bool => { return "x_bool(" + expr + ")" }
        Stage1XirScalarKind.sk_char => { return "x_char(" + expr + ")" }
        Stage1XirScalarKind.sk_unknown => { return expr }
    }
    return expr
}

function stage1_codegen_unbox_expr_of_kind(kind: Stage1XirScalarKind, expr: string) -> string {
    when kind is {
        Stage1XirScalarKind.sk_int => { return "x_unbox_i64(" + expr + ")" }
        Stage1XirScalarKind.sk_float => { return "x_unbox_f64(" + expr + ")" }
        Stage1XirScalarKind.sk_bool => { return "x_unbox_bool(" + expr + ")" }
        Stage1XirScalarKind.sk_char => { return "x_unbox_char(" + expr + ")" }
        Stage1XirScalarKind.sk_unknown => { return expr }
    }
    return expr
}

function stage1_codegen_convert_value_expr(src_k: Stage1XirScalarKind, expr: string, dst_k: Stage1XirScalarKind) -> string {
    let src_code = stage1_codegen_kind_code(src_k)
    let dst_code = stage1_codegen_kind_code(dst_k)
    if src_code == dst_code then {
        return expr
    }
    if src_code == 0 then {
        return stage1_codegen_unbox_expr_of_kind(dst_k, expr)
    }
    if dst_code == 0 then {
        return stage1_codegen_boxed_expr_of_kind(src_k, expr)
    }
    return stage1_codegen_unbox_expr_of_kind(dst_k, stage1_codegen_boxed_expr_of_kind(src_k, expr))
}

function stage1_codegen_slot_boxed(kinds: [Stage1XirScalarKind], slot: integer) -> string {
    let kind = stage1_codegen_kind_at(kinds, slot)
    return stage1_codegen_boxed_expr_of_kind(kind, stage1_codegen_storage_of(kind, slot))
}

function stage1_codegen_convert_slot(kinds: [Stage1XirScalarKind], slot: integer, dst_k: Stage1XirScalarKind) -> string {
    let src_k = stage1_codegen_kind_at(kinds, slot)
    let expr = stage1_codegen_storage_of(src_k, slot)
    return stage1_codegen_convert_value_expr(src_k, expr, dst_k)
}

// ---------------------------------------------------------------- lookup tables

function stage1_codegen_method_code(name: string) -> integer {
    if name == "length" then { return 0 }
    if name == "to_string" then { return 1 }
    if name == "push" then { return 2 }
    if name == "pop" then { return 3 }
    if name == "clear" then { return 4 }
    if name == "contains" then { return 5 }
    if name == "append" then { return 6 }
    if name == "append_string" then { return 6 }
    if name == "append_integer" then { return 7 }
    if name == "append_char" then { return 8 }
    if name == "append_byte" then { return 9 }
    if name == "keys" then { return 10 }
    if name == "values" then { return 11 }
    if name == "send" then { return 12 }
    if name == "receive" then { return 13 }
    return -1
}

function stage1_codegen_typetest_code(ty: Stage1XirTypetest) -> integer {
    when ty is {
        Stage1XirTypetest.tt_integer => { return 1 }
        Stage1XirTypetest.tt_float => { return 2 }
        Stage1XirTypetest.tt_boolean => { return 3 }
        Stage1XirTypetest.tt_character => { return 4 }
        Stage1XirTypetest.tt_string => { return 5 }
        Stage1XirTypetest.tt_unit => { return 6 }
        Stage1XirTypetest.tt_none => { return 7 }
        Stage1XirTypetest.tt_list => { return 8 }
        Stage1XirTypetest.tt_map => { return 9 }
        Stage1XirTypetest.tt_record(id: _id) => { return 10 }
        Stage1XirTypetest.tt_choice(id: _id) => { return 11 }
        Stage1XirTypetest.tt_any => { return 12 }
        Stage1XirTypetest.tt_tuple => { return 13 }
    }
    return 0
}

function stage1_codegen_typetest_tid(ty: Stage1XirTypetest) -> integer {
    when ty is {
        Stage1XirTypetest.tt_record(id: record_id) => { return record_id }
        Stage1XirTypetest.tt_choice(id: choice_id) => { return choice_id }
        _ => { return 0 }
    }
    return 0
}

// ---------------------------------------------------------------- string helpers

function stage1_codegen_join_strings(items: [string], separator: string) -> string {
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

function stage1_codegen_line(mutable out: StringBuilder, text: string) {
    out.append(text)
    out.append("\n")
}

function stage1_codegen_bool_text(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

function stage1_codegen_int64_hex(bits: integer) -> string {
    let hex = "0123456789abcdef"
    let mutable out = new_string_builder()
    let mutable started = false
    let mutable shift = 60
    while shift >= 0 {
        let digit = (bits >> shift) & 15
        if started or digit != 0 then {
            started = true
            out.append_char(hex[digit])
        }
        shift -= 4
    }
    if not started then {
        out.append_char('0')
    }
    return out.to_string()
}

function stage1_codegen_byte_at(data: Bytes, index: integer) -> integer {
    when bytes.get(data, index) is {
        Option.some(value: byte_value) => { return byte_value }
        Option.none => { return 0 }
    }
    return 0
}

// OCaml c_string_literal: byte-wise C string literal with \\ \n \r \t
// escapes, printable ASCII 32..126 verbatim, and three-digit octal otherwise.
function stage1_codegen_c_string_literal(text: string) -> string {
    let data = bytes.from_string(text)
    let total = bytes.length(data)
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < total {
        let byte_value = stage1_codegen_byte_at(data, i)
        if byte_value == 34 then {
            out.append("\\\"")
        } else if byte_value == 92 then {
            out.append("\\\\")
        } else if byte_value == 10 then {
            out.append("\\n")
        } else if byte_value == 13 then {
            out.append("\\r")
        } else if byte_value == 9 then {
            out.append("\\t")
        } else if byte_value >= 32 and byte_value < 127 then {
            out.append_byte(byte_value)
        } else {
            out.append("\\")
            out.append_char((48 + byte_value / 100) as character)
            out.append_char((48 + (byte_value / 10) % 10) as character)
            out.append_char((48 + byte_value % 10) as character)
        }
        i += 1
    }
    out.append_char('"')
    return out.to_string()
}

function stage1_codegen_c_int64(value: integer) -> string {
    if value == (-9223372036854775807 - 1) then {
        return "(-INT64_C(9223372036854775807) - 1)"
    }
    if value < 0 then {
        return "(-INT64_C(" + string(-value) + "))"
    }
    return "INT64_C(" + string(value) + ")"
}

// ---------------------------------------------------------------- builtin expressions

function stage1_codegen_builtin_arg(arr: string, arg_count: integer, index: integer) -> string {
    if arr == "NULL" then {
        return "XV_UNIT"
    }
    if index >= 0 and index < arg_count then {
        return arr + "[" + string(index) + "]"
    }
    return "XV_UNIT"
}

function stage1_codegen_builtin_expr(name: string, nargs: integer, arr: string) -> string {
    if name == "print" then {
        return "x_builtin_print(" + string(nargs) + ", " + arr + ")"
    }
    if name == "write_string" then {
        return "x_builtin_write_string(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "clock_seconds" then {
        return "x_builtin_clock_seconds()"
    }
    if name == "format_fixed" or name == "strings.fixed" or name == "_runtime_format_fixed" then {
        return "x_builtin_format_fixed(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "sqrt" then {
        return "x_builtin_sqrt(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "new_string_builder" then {
        return "x_new_builder()"
    }
    if name == "argument_integer" then {
        return "x_builtin_argument_integer(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "argument_string" then {
        return "x_builtin_argument_string(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "read_stdin_all" then {
        return "x_builtin_read_stdin_all()"
    }
    if name == "abs" then {
        return "x_builtin_abs(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "parse_integer" then {
        return "x_builtin_parse_integer(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "length" or name == "strings.length" then {
        return "x_builtin_length(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "exit_program" then {
        return "x_builtin_exit(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "strings.pad_left" then {
        return "x_builtin_pad_left(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ", " + stage1_codegen_builtin_arg(arr, nargs, 2) + ")"
    }
    if name == "strings.join" then {
        return "x_builtin_join(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_fail" then {
        return "x_builtin_fail(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_parse_float" then {
        return "x_builtin_parse_float(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_format_scientific" then {
        return "x_builtin_format_scientific(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_math_floor" then {
        return "x_builtin_math_floor(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_ceil" then {
        return "x_builtin_math_ceil(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_round" then {
        return "x_builtin_math_round(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_trunc" then {
        return "x_builtin_math_trunc(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_pow" then {
        return "x_builtin_math_pow(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_math_exp" then {
        return "x_builtin_math_exp(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_log" then {
        return "x_builtin_math_log(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_log10" then {
        return "x_builtin_math_log10(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_sin" then {
        return "x_builtin_math_sin(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_cos" then {
        return "x_builtin_math_cos(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_tan" then {
        return "x_builtin_math_tan(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_asin" then {
        return "x_builtin_math_asin(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_acos" then {
        return "x_builtin_math_acos(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_atan" then {
        return "x_builtin_math_atan(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_atan2" then {
        return "x_builtin_math_atan2(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_math_hypot" then {
        return "x_builtin_math_hypot(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_math_is_nan" then {
        return "x_builtin_math_is_nan(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_is_finite" then {
        return "x_builtin_math_is_finite(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_is_infinite" then {
        return "x_builtin_math_is_infinite(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_math_wrapping_add" then {
        return "x_builtin_wrapping_add(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_math_wrapping_sub" then {
        return "x_builtin_wrapping_sub(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_math_wrapping_mul" then {
        return "x_builtin_wrapping_mul(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_math_wrapping_negate" then {
        return "x_builtin_wrapping_negate(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_bytes_new" then {
        return "x_builtin_bytes_new(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_bytes_from_string" then {
        return "x_builtin_bytes_from_string(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_bytes_to_string" then {
        return "x_builtin_bytes_to_string(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_bytes_length" then {
        return "x_builtin_bytes_length(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_bytes_copy" then {
        return "x_builtin_bytes_copy(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_bytes_clear" then {
        return "x_builtin_bytes_clear(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ")"
    }
    if name == "_runtime_bytes_get" then {
        return "x_builtin_bytes_get(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_bytes_set" then {
        return "x_builtin_bytes_set(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ", " + stage1_codegen_builtin_arg(arr, nargs, 2) + ")"
    }
    if name == "_runtime_bytes_append_byte" then {
        return "x_builtin_bytes_append_byte(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_bytes_append_bytes" then {
        return "x_builtin_bytes_append_bytes(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_bytes_append_string" then {
        return "x_builtin_bytes_append_string(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ")"
    }
    if name == "_runtime_bytes_slice" then {
        return "x_builtin_bytes_slice(" + stage1_codegen_builtin_arg(arr, nargs, 0) + ", " + stage1_codegen_builtin_arg(arr, nargs, 1) + ", " + stage1_codegen_builtin_arg(arr, nargs, 2) + ")"
    }
    if name.length() > 9 and name[from 0 until 9] == "_runtime_" then {
        let cname = "x_builtin_" + name[from 9 until name.length()]
        let mutable args: [string] = []
        let mutable i = 0
        while i < nargs {
            args.push(stage1_codegen_builtin_arg(arr, nargs, i))
            i += 1
        }
        return cname + "(" + stage1_codegen_join_strings(args, ", ") + ")"
    }
    stage1_codegen_fail("unknown builtin in codegen: " + name)
    return ""
}

// ---------------------------------------------------------------- metadata

function stage1_codegen_find_record_by_id(records: [Stage1XirRecordMeta], id: integer) -> Option<Stage1XirRecordMeta> {
    let mutable i = records.length() - 1
    while i >= 0 {
        if records[i].rm_id == id then {
            return Option.some(value: records[i])
        }
        i -= 1
    }
    return Option.none
}

function stage1_codegen_find_choice_by_id(choices: [Stage1XirChoiceMeta], id: integer) -> Option<Stage1XirChoiceMeta> {
    let mutable i = choices.length() - 1
    while i >= 0 {
        if choices[i].cm_id == id then {
            return Option.some(value: choices[i])
        }
        i -= 1
    }
    return Option.none
}

function stage1_codegen_emit_metadata(prog: Stage1XirProgram) -> string {
    let mutable out = new_string_builder()
    let mutable max_id = -1
    let mutable i = 0
    while i < prog.records.length() {
        if prog.records[i].rm_id > max_id then {
            max_id = prog.records[i].rm_id
        }
        i += 1
    }
    i = 0
    while i < prog.choices.length() {
        if prog.choices[i].cm_id > max_id then {
            max_id = prog.choices[i].cm_id
        }
        i += 1
    }
    let ntypes = max_id + 1
    // x_fields_<id> per record with fields.
    i = 0
    while i < prog.records.length() {
        let record_meta = prog.records[i]
        if record_meta.rm_fields.length() != 0 then {
            let mutable literals: [string] = []
            let mutable j = 0
            while j < record_meta.rm_fields.length() {
                literals.push(stage1_codegen_c_string_literal(record_meta.rm_fields[j]))
                j += 1
            }
            out.append("static const char *const x_fields_" + string(record_meta.rm_id) + "[] = {{ " + stage1_codegen_join_strings(literals, ", ") + " }};\n")
        }
        i += 1
    }
    // Variant field tables and per-choice variant descriptors.
    i = 0
    while i < prog.choices.length() {
        let choice_meta = prog.choices[i]
        let mutable v = 0
        while v < choice_meta.cm_variants.length() {
            let variant_meta = choice_meta.cm_variants[v]
            if variant_meta.vm_fields.length() != 0 then {
                let mutable literals: [string] = []
                let mutable j = 0
                while j < variant_meta.vm_fields.length() {
                    literals.push(stage1_codegen_c_string_literal(variant_meta.vm_fields[j]))
                    j += 1
                }
                out.append("static const char *const x_vfields_" + string(choice_meta.cm_id) + "_" + string(variant_meta.vm_id) + "[] = {{ " + stage1_codegen_join_strings(literals, ", ") + " }};\n")
            }
            v += 1
        }
        if choice_meta.cm_variants.length() != 0 then {
            let mutable entries: [string] = []
            v = 0
            while v < choice_meta.cm_variants.length() {
                let variant_meta = choice_meta.cm_variants[v]
                let mutable fields_ptr = ""
                if variant_meta.vm_fields.length() == 0 then {
                    fields_ptr = "NULL"
                } else {
                    fields_ptr = "x_vfields_" + string(choice_meta.cm_id) + "_" + string(variant_meta.vm_id)
                }
                entries.push("{{ " + stage1_codegen_c_string_literal(variant_meta.vm_name) + ", " + string(variant_meta.vm_fields.length()) + ", " + fields_ptr + " }}")
                v += 1
            }
            out.append("static const XVariantDesc x_variants_" + string(choice_meta.cm_id) + "[] = {{ " + stage1_codegen_join_strings(entries, ", ") + " }};\n")
        }
        i += 1
    }
    out.append("const XTypeDesc x_type_descs[] = {{\n")
    let mutable type_id = 0
    while type_id < ntypes {
        when stage1_codegen_find_record_by_id(prog.records, type_id) is {
            Option.some(value: record_meta) => {
                let mutable fields_ptr = ""
                if record_meta.rm_fields.length() == 0 then {
                    fields_ptr = "NULL"
                } else {
                    fields_ptr = "x_fields_" + string(type_id)
                }
                out.append("  {{ " + stage1_codegen_c_string_literal(record_meta.rm_name) + ", 0, " + string(record_meta.rm_fields.length()) + ", " + fields_ptr + ", 0, NULL }},\n")
            }
            Option.none => {
                when stage1_codegen_find_choice_by_id(prog.choices, type_id) is {
                    Option.some(value: choice_meta) => {
                        let mutable variants_ptr = ""
                        if choice_meta.cm_variants.length() == 0 then {
                            variants_ptr = "NULL"
                        } else {
                            variants_ptr = "x_variants_" + string(type_id)
                        }
                        out.append("  {{ " + stage1_codegen_c_string_literal(choice_meta.cm_name) + ", 1, 0, NULL, " + string(choice_meta.cm_variants.length()) + ", " + variants_ptr + " }},\n")
                    }
                    Option.none => {
                        out.append("  {{ \"<unused>\", 0, 0, NULL, 0, NULL }},\n")
                    }
                }
            }
        }
        type_id += 1
    }
    if ntypes == 0 then {
        out.append("  {{ \"<none>\", 0, 0, NULL, 0, NULL }},\n")
    }
    out.append("}};\n")
    out.append("const int x_ntype_descs = " + string(ntypes) + ";\n\n")
    return out.to_string()
}

// ---------------------------------------------------------------- typed field cache order

// Replicates OCaml's Hashtbl (create 7: 16 buckets, resize when size > 2*len)
// with integer keys upgraded through caml_hash_mix_intnat + FINAL_MIX.  The
// exact bucket traversal order matters because `XObj *xrc_<slot>` declarations
// are emitted with Hashtbl.iter over this table.
record Stage1CodegenFieldEntry {
    slot: integer,
    tid: Option<integer>,
}

record Stage1CodegenFieldTable {
    buckets: [[Stage1CodegenFieldEntry]],
    count: integer,
}

function stage1_codegen_mul32(a: integer, b: integer) -> integer {
    let a0 = a & 0xffffffff
    let b0 = b & 0xffffffff
    let alo = a0 & 65535
    let ahi = (a0 >> 16) & 65535
    let blo = b0 & 65535
    let bhi = (b0 >> 16) & 65535
    let lo = alo * blo
    let mid = (alo * bhi + ahi * blo) & 65535
    return (lo + (mid << 16)) & 0xffffffff
}

function stage1_codegen_rotl32(x: integer, n: integer) -> integer {
    let m = x & 0xffffffff
    return ((m << n) | (m >> (32 - n))) & 0xffffffff
}

function stage1_codegen_hash_mix(h: integer, d_in: integer) -> integer {
    let d1 = stage1_codegen_mul32(d_in, 0xcc9e2d51)
    let d2 = stage1_codegen_rotl32(d1, 15)
    let d3 = stage1_codegen_mul32(d2, 0x1b873593)
    let h1 = (h ^ d3) & 0xffffffff
    let h2 = stage1_codegen_rotl32(h1, 13)
    return (h2 * 5 + 0xe6546b64) & 0xffffffff
}

// seeded_hash_param 10 100 0 (tagged slot) land 0x3fffffff
function stage1_codegen_field_hash(slot: integer) -> integer {
    let tagged = slot * 2 + 1
    let n = ((tagged >> 32) ^ (tagged >> 63) ^ tagged) & 0xffffffff
    let h0 = stage1_codegen_hash_mix(0, n)
    let h1 = h0 ^ (h0 >> 16)
    let h2 = stage1_codegen_mul32(h1, 0x85ebca6b)
    let h3 = h2 ^ (h2 >> 13)
    let h4 = stage1_codegen_mul32(h3, 0xc2b2ae35)
    let h5 = h4 ^ (h4 >> 16)
    return h5 & 0x3fffffff
}

function stage1_codegen_field_table_new() -> Stage1CodegenFieldTable {
    let mutable buckets: [[Stage1CodegenFieldEntry]] = []
    let mutable i = 0
    while i < 16 {
        let mutable bucket: [Stage1CodegenFieldEntry] = []
        buckets.push(bucket)
        i += 1
    }
    return Stage1CodegenFieldTable(buckets: buckets, count: 0)
}

function stage1_codegen_field_find(tbl: Stage1CodegenFieldTable, slot: integer) -> Option<Stage1CodegenFieldEntry> {
    if tbl.buckets.length() == 0 then {
        return Option.none
    }
    let idx = stage1_codegen_field_hash(slot) & (tbl.buckets.length() - 1)
    let bucket = tbl.buckets[idx]
    let mutable i = 0
    while i < bucket.length() {
        if bucket[i].slot == slot then {
            return Option.some(value: bucket[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_codegen_cached_tid(field_slots: Stage1CodegenFieldTable, slot: integer) -> Option<integer> {
    when stage1_codegen_field_find(field_slots, slot) is {
        Option.some(value: entry) => {
            when entry.tid is {
                Option.some(value: tid) => { return Option.some(value: tid) }
                Option.none => { return Option.none }
            }
        }
        Option.none => { return Option.none }
    }
    return Option.none
}

function stage1_codegen_field_replace_entry(mutable tbl: Stage1CodegenFieldTable, bucket_index: integer, slot: integer, new_tid: Option<integer>) {
    let old_bucket = tbl.buckets[bucket_index]
    let mutable nb: [Stage1CodegenFieldEntry] = []
    let mutable j = 0
    while j < old_bucket.length() {
        if old_bucket[j].slot == slot then {
            nb.push(Stage1CodegenFieldEntry(slot: slot, tid: new_tid))
        } else {
            nb.push(old_bucket[j])
        }
        j += 1
    }
    tbl.buckets[bucket_index] = nb
}

function stage1_codegen_field_resize(mutable tbl: Stage1CodegenFieldTable) {
    let old = tbl.buckets
    let old_len = old.length()
    let new_len = old_len * 2
    let mutable nb: [[Stage1CodegenFieldEntry]] = []
    let mutable k = 0
    while k < new_len {
        let mutable bucket: [Stage1CodegenFieldEntry] = []
        nb.push(bucket)
        k += 1
    }
    let mutable i = 0
    while i < old_len {
        let bucket = old[i]
        let mutable j = 0
        while j < bucket.length() {
            let entry = bucket[j]
            let idx = stage1_codegen_field_hash(entry.slot) & (new_len - 1)
            let mutable target_bucket = nb[idx]
            target_bucket.push(entry)
            j += 1
        }
        i += 1
    }
    tbl.buckets = nb
}

function stage1_codegen_field_add(mutable tbl: Stage1CodegenFieldTable, slot: integer, tid: integer) {
    let idx = stage1_codegen_field_hash(slot) & (tbl.buckets.length() - 1)
    let bucket = tbl.buckets[idx]
    let mutable found_at = -1
    let mutable i = 0
    while i < bucket.length() {
        if bucket[i].slot == slot then {
            found_at = i
            break
        }
        i += 1
    }
    if found_at >= 0 then {
        when bucket[found_at].tid is {
            Option.some(value: old_tid) => {
                if old_tid != tid then {
                    stage1_codegen_field_replace_entry(tbl, idx, slot, Option.none)
                }
            }
            Option.none => { }
        }
        return
    }
    let mutable nb: [Stage1CodegenFieldEntry] = []
    nb.push(Stage1CodegenFieldEntry(slot: slot, tid: Option.some(value: tid)))
    let mutable j = 0
    while j < bucket.length() {
        nb.push(bucket[j])
        j += 1
    }
    tbl.buckets[idx] = nb
    tbl.count += 1
    if tbl.count > tbl.buckets.length() * 2 then {
        stage1_codegen_field_resize(tbl)
    }
}

function stage1_codegen_typed_field_object_slots(body: [Stage1XirInstr]) -> Stage1CodegenFieldTable {
    let mutable tbl = stage1_codegen_field_table_new()
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_typed_field_get(payload: p) => {
                stage1_codegen_field_add(tbl, p.obj, p.record_id)
            }
            Stage1XirInstr.i_typed_field_set(payload: p) => {
                stage1_codegen_field_add(tbl, p.obj, p.record_id)
            }
            _ => { }
        }
        i += 1
    }
    return tbl
}

// ---------------------------------------------------------------- uses/defs

record Stage1CodegenUsesDefs {
    uses: [integer],
    defs: [integer],
}

function stage1_codegen_list_contains_int(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_codegen_uses_defs(instr: Stage1XirInstr) -> Stage1CodegenUsesDefs {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [dst])
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [dst])
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [p.dst])
        }
        Stage1XirInstr.i_move(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_unary(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_binary(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.left, p.right], defs: [p.dst])
        }
        Stage1XirInstr.i_make_range(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.start, p.stop], defs: [p.dst])
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.left, p.right], defs: [p.dst])
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            return Stage1CodegenUsesDefs(uses: p.items, defs: [p.dst])
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            return Stage1CodegenUsesDefs(uses: p.items, defs: [p.dst])
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            return Stage1CodegenUsesDefs(uses: p.fields, defs: [p.dst])
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            return Stage1CodegenUsesDefs(uses: p.fields, defs: [p.dst])
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            let mutable uses: [integer] = []
            let mutable i = 0
            while i < p.entries.length() {
                uses.push(p.entries[i].key)
                uses.push(p.entries[i].value)
                i += 1
            }
            return Stage1CodegenUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.index], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.index], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.index], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.value], defs: [p.dst])
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.index, p.value], defs: [])
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.index, p.value], defs: [])
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let mutable uses: [integer] = [p.obj]
            when p.start is {
                Stage1XirSliceStart.start_slot(slot: start_slot) => { uses.push(start_slot) }
                Stage1XirSliceStart.start_none => { }
            }
            when p.stop is {
                Stage1XirSliceStop.stop_until(slot: stop_slot) => { uses.push(stop_slot) }
                Stage1XirSliceStop.stop_through(slot: stop_slot) => { uses.push(stop_slot) }
                Stage1XirSliceStop.stop_none => { }
            }
            return Stage1CodegenUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.value], defs: [])
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.value], defs: [])
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj, p.value], defs: [])
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_call(payload: p) => {
            return Stage1CodegenUsesDefs(uses: p.args, defs: [p.dst])
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            return Stage1CodegenUsesDefs(uses: p.args, defs: [p.dst])
        }
        Stage1XirInstr.i_inline_asm(payload: p) => {
            let mutable uses: [integer] = []
            let mutable i = 0
            while i < p.inputs.length() {
                uses.push(p.inputs[i].slot)
                i += 1
            }
            i = 0
            while i < p.outputs.length() {
                let operand = p.outputs[i].operand
                if operand.length() > 0 and (operand[0] as integer) == 43 then {
                    uses.push(p.outputs[i].slot)
                }
                i += 1
            }
            let mutable defs: [integer] = [p.dst]
            i = 0
            while i < p.outputs.length() {
                defs.push(p.outputs[i].slot)
                i += 1
            }
            return Stage1CodegenUsesDefs(uses: uses, defs: defs)
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            let mutable uses: [integer] = [p.fn]
            let mutable i = 0
            while i < p.args.length() {
                uses.push(p.args[i].slot)
                i += 1
            }
            return Stage1CodegenUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            return Stage1CodegenUsesDefs(uses: p.captures, defs: [p.dst])
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.init], defs: [p.dst])
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.box], defs: [p.dst])
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.box, p.value], defs: [])
        }
        Stage1XirInstr.i_channel_new(dst: dst) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [dst])
        }
        Stage1XirInstr.i_channel_send(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.channel, p.value], defs: [])
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.channel], defs: [p.dst])
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            let mutable uses: [integer] = [p.receiver]
            let mutable i = 0
            while i < p.args.length() {
                uses.push(p.args[i])
                i += 1
            }
            return Stage1CodegenUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.obj], defs: [p.dst])
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [p.dst])
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.iter], defs: [p.dst, p.key, p.value])
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [])
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [])
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            return Stage1CodegenUsesDefs(uses: [p.src], defs: [])
        }
        Stage1XirInstr.i_throw(src: src) => {
            return Stage1CodegenUsesDefs(uses: [src], defs: [])
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            return Stage1CodegenUsesDefs(uses: [src], defs: [])
        }
        Stage1XirInstr.i_return(value: value) => {
            when value is {
                Option.some(value: slot) => {
                    return Stage1CodegenUsesDefs(uses: [slot], defs: [])
                }
                Option.none => {
                    return Stage1CodegenUsesDefs(uses: [], defs: [])
                }
            }
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [dst])
        }
        Stage1XirInstr.i_jump(label: _label) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_jump_if_throw(label: _label) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_clear_throw => {
            return Stage1CodegenUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_rethrow => {
            return Stage1CodegenUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_fail(message: _message) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_nop => {
            return Stage1CodegenUsesDefs(uses: [], defs: [])
        }
        Stage1XirInstr.i_label(label: _label) => {
            return Stage1CodegenUsesDefs(uses: [], defs: [])
        }
    }
    return Stage1CodegenUsesDefs(uses: [], defs: [])
}

// ---------------------------------------------------------------- liveness

function stage1_codegen_bitset_has(words: [integer], slot: integer) -> boolean {
    let w = slot / 62
    let bit = slot % 62
    return ((words[w] >> bit) & 1) != 0
}

function stage1_codegen_find_label_index(body: [Stage1XirInstr], label: integer) -> Option<integer> {
    let mutable i = body.length() - 1
    while i >= 0 {
        when body[i] is {
            Stage1XirInstr.i_label(label: found) => {
                if found == label then {
                    return Option.some(value: i)
                }
            }
            _ => { }
        }
        i -= 1
    }
    return Option.none
}

function stage1_codegen_instr_succs(body: [Stage1XirInstr], index: integer) -> [integer] {
    let mutable out: [integer] = []
    let n = body.length()
    when body[index] is {
        Stage1XirInstr.i_jump(label: label) => {
            when stage1_codegen_find_label_index(body, label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            if index + 1 < n then {
                out.push(index + 1)
            }
            when stage1_codegen_find_label_index(body, p.label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            if index + 1 < n then {
                out.push(index + 1)
            }
            when stage1_codegen_find_label_index(body, p.label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_throw(label: label) => {
            if index + 1 < n then {
                out.push(index + 1)
            }
            when stage1_codegen_find_label_index(body, label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_return(value: _value) => { }
        Stage1XirInstr.i_throw(src: _src) => { }
        Stage1XirInstr.i_rethrow => { }
        Stage1XirInstr.i_fail(message: _message) => { }
        _ => {
            if index + 1 < n then {
                out.push(index + 1)
            }
        }
    }
    return out
}

function stage1_codegen_compute_dead_after(f: Stage1XirFunc) -> [[integer]] {
    let mutable ns = f.xnslots
    if ns < 1 then {
        ns = 1
    }
    let body = f.xbody
    let n = body.length()
    let mutable dead_after: [[integer]] = []
    if n == 0 then {
        return dead_after
    }
    let mutable boxed_slots: [integer] = []
    let mutable s = 0
    while s < ns {
        let kind = stage1_codegen_kind_at(f.xslot_kinds, s)
        if stage1_codegen_kind_code(kind) == 0 then {
            boxed_slots.push(s)
        }
        s += 1
    }
    if boxed_slots.length() == 0 then {
        return dead_after
    }
    let nw = (ns + 61) / 62
    let mutable succs: [[integer]] = []
    let mutable uses_rows: [[integer]] = []
    let mutable defs_rows: [[integer]] = []
    let mutable i = 0
    while i < n {
        succs.push(stage1_codegen_instr_succs(body, i))
        let ud = stage1_codegen_uses_defs(body[i])
        uses_rows.push(ud.uses)
        defs_rows.push(ud.defs)
        i += 1
    }
    let mutable live_in: [[integer]] = []
    let mutable live_out: [[integer]] = []
    i = 0
    while i < n {
        let mutable row_in: [integer] = []
        let mutable row_out: [integer] = []
        let mutable w = 0
        while w < nw {
            row_in.push(0)
            row_out.push(0)
            w += 1
        }
        live_in.push(row_in)
        live_out.push(row_out)
        i += 1
    }
    let mutable changed = true
    while changed {
        changed = false
        let mutable ii = n - 1
        while ii >= 0 {
            let mutable scratch_out: [integer] = []
            let mutable w = 0
            while w < nw {
                scratch_out.push(0)
                w += 1
            }
            let slist = succs[ii]
            let mutable k = 0
            while k < slist.length() {
                let j = slist[k]
                let succ_live = live_in[j]
                w = 0
                while w < nw {
                    scratch_out[w] = scratch_out[w] | succ_live[w]
                    w += 1
                }
                k += 1
            }
            let mutable lo = live_out[ii]
            let mutable out_changed = false
            w = 0
            while w < nw {
                if scratch_out[w] != lo[w] then {
                    lo[w] = scratch_out[w]
                    out_changed = true
                }
                w += 1
            }
            let mutable scratch_inn: [integer] = []
            w = 0
            while w < nw {
                scratch_inn.push(scratch_out[w])
                w += 1
            }
            let defs_i = defs_rows[ii]
            k = 0
            while k < defs_i.length() {
                let def_slot = defs_i[k]
                if def_slot >= 0 and def_slot < ns then {
                    let wi = def_slot / 62
                    let bit = 1 << (def_slot % 62)
                    scratch_inn[wi] = scratch_inn[wi] & (~bit)
                }
                k += 1
            }
            let uses_i = uses_rows[ii]
            k = 0
            while k < uses_i.length() {
                let use_slot = uses_i[k]
                if use_slot >= 0 and use_slot < ns then {
                    let wi = use_slot / 62
                    let bit = 1 << (use_slot % 62)
                    scratch_inn[wi] = scratch_inn[wi] | bit
                }
                k += 1
            }
            let mutable li = live_in[ii]
            let mutable in_changed = false
            w = 0
            while w < nw {
                if scratch_inn[w] != li[w] then {
                    li[w] = scratch_inn[w]
                    in_changed = true
                }
                w += 1
            }
            if out_changed or in_changed then {
                changed = true
            }
            ii -= 1
        }
    }
    i = 0
    while i < n {
        let mutable dead: [integer] = []
        let li = live_in[i]
        let lo = live_out[i]
        let defs_i = defs_rows[i]
        let mutable k = boxed_slots.length() - 1
        while k >= 0 {
            let slot = boxed_slots[k]
            let in_live = stage1_codegen_bitset_has(li, slot)
            let out_live = stage1_codegen_bitset_has(lo, slot)
            let dying = (in_live or stage1_codegen_list_contains_int(defs_i, slot)) and not out_live
            if dying then {
                dead.push(slot)
            }
            k -= 1
        }
        dead_after.push(dead)
        i += 1
    }
    return dead_after
}

// ---------------------------------------------------------------- emit state / lookups

record Stage1CodegenFnMeta {
    param_kinds: [Stage1XirScalarKind],
    ret_kind: Stage1XirScalarKind,
}

record Stage1CodegenState {
    functions: [Stage1XirFunc],
    globals: [string],
    global_kinds: [Stage1XirScalarKind],
    lit_counter: integer,
    const_globals: [Stage1CodegenGlobalConst],
    const_string_globals: [Stage1CodegenConstString],
    program_may_throw: boolean,
    str_alias: [Stage1CodegenStrAlias],
    list_slots: [integer],
    mutators: [Stage1CodegenMutator],
}

function stage1_codegen_lookup_func_index(functions: [Stage1XirFunc], name: string) -> Option<integer> {
    let mutable i = functions.length() - 1
    while i >= 0 {
        if functions[i].xname == name then {
            return Option.some(value: i)
        }
        i -= 1
    }
    return Option.none
}

function stage1_codegen_c_name_of_func(state: Stage1CodegenState, name: string) -> string {
    when stage1_codegen_lookup_func_index(state.functions, name) is {
        Option.some(value: index) => {
            return "x_fn_" + string(index)
        }
        Option.none => {
            stage1_codegen_fail("unknown function in codegen: " + name)
        }
    }
    return ""
}

function stage1_codegen_closure_func_index(state: Stage1CodegenState, name: string) -> integer {
    when stage1_codegen_lookup_func_index(state.functions, name) is {
        Option.some(value: index) => {
            return index
        }
        Option.none => {
            stage1_codegen_fail("unknown closure function in codegen: " + name)
        }
    }
    return -1
}

function stage1_codegen_fn_meta(state: Stage1CodegenState, name: string) -> Stage1CodegenFnMeta {
    when stage1_codegen_lookup_func_index(state.functions, name) is {
        Option.some(value: index) => {
            let f = state.functions[index]
            let mutable param_kinds: [Stage1XirScalarKind] = []
            let mutable i = 0
            while i < f.xparams.length() {
                param_kinds.push(stage1_codegen_kind_at(f.xslot_kinds, f.xparams[i]))
                i += 1
            }
            return Stage1CodegenFnMeta(param_kinds: param_kinds, ret_kind: f.xret_kind)
        }
        Option.none => {
            stage1_codegen_fail("unknown callee metadata: " + name)
        }
    }
    return Stage1CodegenFnMeta(param_kinds: [], ret_kind: Stage1XirScalarKind.sk_unknown)
}

function stage1_codegen_lookup_global(globals: [string], name: string) -> Option<integer> {
    let mutable i = globals.length() - 1
    while i >= 0 {
        if globals[i] == name then {
            return Option.some(value: i)
        }
        i -= 1
    }
    return Option.none
}

function stage1_codegen_global_index(state: Stage1CodegenState, name: string) -> integer {
    when stage1_codegen_lookup_global(state.globals, name) is {
        Option.some(value: index) => {
            return index
        }
        Option.none => {
            stage1_codegen_fail("unknown global in codegen: " + name)
        }
    }
    return -1
}

// ---------------------------------------------------------------- instruction emit helpers

function stage1_codegen_assign_value(mutable out: StringBuilder, kinds: [Stage1XirScalarKind], dst: integer, val_k: Stage1XirScalarKind, expr: string) {
    let dk = stage1_codegen_kind_at(kinds, dst)
    if stage1_codegen_kind_code(val_k) == stage1_codegen_kind_code(dk) then {
        stage1_codegen_line(out, "  " + stage1_codegen_storage_of(dk, dst) + " = " + expr + ";")
    } else if stage1_codegen_kind_code(dk) == 0 then {
        stage1_codegen_line(out, "  t[" + string(dst) + "] = " + stage1_codegen_boxed_expr_of_kind(val_k, expr) + ";")
    } else {
        stage1_codegen_line(out, "  " + stage1_codegen_storage_of(dk, dst) + " = " + stage1_codegen_convert_value_expr(val_k, expr, dk) + ";")
    }
}

function stage1_codegen_assign_xval(mutable out: StringBuilder, kinds: [Stage1XirScalarKind], dst: integer, expr: string) {
    stage1_codegen_assign_value(out, kinds, dst, Stage1XirScalarKind.sk_unknown, expr)
}

function stage1_codegen_rooted_open(mutable out: StringBuilder, exprs: [string]) -> string {
    if exprs.length() == 0 then {
        return "NULL"
    }
    stage1_codegen_line(out, "  {{")
    stage1_codegen_line(out, "    XVal xa[" + string(exprs.length()) + "] = {{0}};")
    stage1_codegen_line(out, "    XFrame xfr; xfr.slots = xa; xfr.n = " + string(exprs.length()) + "; xfr.prev = x_frames; x_frames = &xfr;")
    let mutable i = 0
    while i < exprs.length() {
        stage1_codegen_line(out, "    xa[" + string(i) + "] = " + exprs[i] + ";")
        i += 1
    }
    return "xa"
}

function stage1_codegen_rooted_close(mutable out: StringBuilder, exprs: [string]) {
    if exprs.length() != 0 then {
        stage1_codegen_line(out, "    x_frames = xfr.prev;")
        stage1_codegen_line(out, "  }}")
    }
}

function stage1_codegen_emit_instr(mutable st: Stage1CodegenState, mutable out: StringBuilder, kinds: [Stage1XirScalarKind], ret_kind: Stage1XirScalarKind, has_frame: boolean, field_slots: Stage1CodegenFieldTable, dead_after: [integer], instr: Stage1XirInstr) {
    let ud = stage1_codegen_uses_defs(instr)
    let xdefs = ud.defs
    let mutable sa = st.str_alias
    let mutable sdi = 0
    while sdi < xdefs.length() {
        sa = stage1_codegen_str_alias_remove(sa, xdefs[sdi])
        sdi += 1
    }
    st.str_alias = sa
    let all_list_inv = stage1_codegen_list_inv_all(st.list_slots)
    when instr is {
        Stage1XirInstr.i_label(label: label) => {
            st.str_alias = []
            stage1_codegen_line(out, "L" + string(label) + ": ;")
        }
        Stage1XirInstr.i_const_int(payload: p) => {
            let d = p.dst
            let k = stage1_codegen_kind_at(kinds, d)
            let expr = stage1_codegen_c_int64(p.value)
            if stage1_codegen_kind_code(k) == 1 then {
                stage1_codegen_line(out, "  ti[" + string(d) + "] = " + expr + ";")
            } else {
                stage1_codegen_assign_value(out, kinds, d, Stage1XirScalarKind.sk_int, expr)
            }
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            let d = p.dst
            let e = "x_double_value(UINT64_C(0x" + stage1_codegen_int64_hex(p.bits) + "))"
            if stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, d)) == 2 then {
                stage1_codegen_line(out, "  tf[" + string(d) + "] = " + e + ";")
            } else {
                stage1_codegen_assign_value(out, kinds, d, Stage1XirScalarKind.sk_float, e)
            }
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            let d = p.dst
            let text = stage1_codegen_bool_text(p.value)
            if stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, d)) == 3 then {
                stage1_codegen_line(out, "  tb[" + string(d) + "] = " + text + ";")
            } else {
                stage1_codegen_assign_value(out, kinds, d, Stage1XirScalarKind.sk_bool, text)
            }
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            let d = p.dst
            let text = string(p.value) + "U"
            if stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, d)) == 4 then {
                stage1_codegen_line(out, "  tc[" + string(d) + "] = " + text + ";")
            } else {
                stage1_codegen_assign_value(out, kinds, d, Stage1XirScalarKind.sk_char, text)
            }
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            let id = st.lit_counter
            st.lit_counter += 1
            let data = bytes.from_string(p.text)
            let n = bytes.length(data)
            let hex = "0123456789abcdef"
            if n == 0 then {
                stage1_codegen_line(out, "  {{ static const unsigned char lit_" + string(id) + "[1] = {{0}}; t[" + string(p.dst) + "] = x_make_string((const char *)lit_" + string(id) + ", 0); }}")
            } else {
                let mutable bs = new_string_builder()
                let mutable i = 0
                while i < n {
                    if i > 0 then {
                        bs.append_char(',')
                    }
                    bs.append("0x")
                    let byte_value = stage1_codegen_byte_at(data, i)
                    bs.append_char(hex[(byte_value >> 4) & 15])
                    bs.append_char(hex[byte_value & 15])
                    i += 1
                }
                stage1_codegen_line(out, "  {{ static const unsigned char lit_" + string(id) + "[" + string(n) + "] = {{ " + bs.to_string() + " }}; t[" + string(p.dst) + "] = x_make_string((const char *)lit_" + string(id) + ", " + string(n) + "); }}")
            }
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            stage1_codegen_assign_xval(out, kinds, dst, "XV_UNIT")
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            stage1_codegen_assign_xval(out, kinds, dst, "XV_NONE")
        }
        Stage1XirInstr.i_move(payload: p) => {
            let sk = stage1_codegen_kind_at(kinds, p.src)
            stage1_codegen_assign_value(out, kinds, p.dst, sk, stage1_codegen_storage_of(sk, p.src))
            when stage1_codegen_str_alias_find(st.str_alias, p.src) is {
                Option.some(value: al) => {
                    st.str_alias = stage1_codegen_str_alias_put(st.str_alias, Stage1CodegenStrAlias(slot: p.dst, index: al.index, text: al.text))
                }
                Option.none => {
                    st.str_alias = stage1_codegen_str_alias_remove(st.str_alias, p.dst)
                }
            }
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let d = p.dst
            let a = p.src
            let ka = stage1_codegen_kind_at(kinds, a)
            let kd = stage1_codegen_kind_at(kinds, d)
            let kac = stage1_codegen_kind_code(ka)
            let kdc = stage1_codegen_kind_code(kd)
            let sd = string(d)
            let sa = string(a)
            if p.op == "not" and kac == 3 and kdc == 3 then {
                stage1_codegen_line(out, "  tb[" + sd + "] = !tb[" + sa + "];")
            } else if p.op == "-" and kac == 2 and kdc == 2 then {
                stage1_codegen_line(out, "  tf[" + sd + "] = -tf[" + sa + "];")
            } else if p.op == "-" and kac == 1 and kdc == 1 then {
                stage1_codegen_line(out, "  {{ if (__builtin_expect(ti[" + sa + "] == INT64_MIN, 0)) x_panic(\"integer negation overflow\"); ti[" + sd + "] = -ti[" + sa + "]; }}")
            } else if p.op == "+" and kac == 2 and kdc == 2 then {
                stage1_codegen_line(out, "  tf[" + sd + "] = tf[" + sa + "];")
            } else if p.op == "+" and kac == 1 and kdc == 1 then {
                stage1_codegen_line(out, "  ti[" + sd + "] = ti[" + sa + "];")
            } else if p.op == "~" and kac == 1 and kdc == 1 then {
                stage1_codegen_line(out, "  ti[" + sd + "] = ~ti[" + sa + "];")
            } else {
                let mutable fn = ""
                if p.op == "not" then {
                    fn = "x_not"
                } else if p.op == "-" then {
                    fn = "x_neg"
                } else if p.op == "+" then {
                    fn = "x_pos"
                } else if p.op == "~" then {
                    fn = "x_bitnot"
                } else {
                    stage1_codegen_fail("unknown unary op " + p.op)
                }
                let mutable exprs: [string] = []
                exprs.push(stage1_codegen_slot_boxed(kinds, a))
                let arr = stage1_codegen_rooted_open(out, exprs)
                let mutable arg_expr = ""
                if arr == "NULL" then {
                    arg_expr = "XV_UNIT"
                } else {
                    arg_expr = arr + "[0]"
                }
                stage1_codegen_assign_xval(out, kinds, d, fn + "(" + arg_expr + ")")
                stage1_codegen_rooted_close(out, exprs)
            }
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let d = p.dst
            let a = p.left
            let b = p.right
            let sd = string(d)
            let sa = string(a)
            let sb = string(b)
            let ka = stage1_codegen_kind_at(kinds, a)
            let kb = stage1_codegen_kind_at(kinds, b)
            let kd = stage1_codegen_kind_at(kinds, d)
            let kac = stage1_codegen_kind_code(ka)
            let kbc = stage1_codegen_kind_code(kb)
            let kdc = stage1_codegen_kind_code(kd)
            let both_int = kac == 1 and kbc == 1
            let both_float = kac == 2 and kbc == 2
            let op = p.op
            let is_cmp = op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">="
            let mutable handled = false
            if op == "in" and kac == 1 and kbc == 0 then {
                stage1_codegen_assign_value(out, kinds, d, Stage1XirScalarKind.sk_bool, "x_in_op_i64_bool(ti[" + sa + "], t[" + sb + "])")
                handled = true
            } else if both_int and kdc == 3 and is_cmp then {
                stage1_codegen_line(out, "  tb[" + sd + "] = (ti[" + sa + "] " + op + " ti[" + sb + "]);")
                handled = true
            } else if both_float and kdc == 3 and is_cmp then {
                stage1_codegen_line(out, "  tb[" + sd + "] = (tf[" + sa + "] " + op + " tf[" + sb + "]);")
                handled = true
            } else if both_float and kdc == 2 and (op == "+" or op == "-" or op == "*" or op == "/") then {
                stage1_codegen_line(out, "  tf[" + sd + "] = tf[" + sa + "] " + op + " tf[" + sb + "];")
                handled = true
            } else if both_int and kdc == 1 then {
                if op == "+" then {
                    stage1_codegen_line(out, "  {{ int64_t xr; if (__builtin_expect(__builtin_add_overflow(ti[" + sa + "], ti[" + sb + "], &xr), 0)) x_panic(\"integer addition overflow\"); ti[" + sd + "] = xr; }}")
                    handled = true
                } else if op == "-" then {
                    stage1_codegen_line(out, "  {{ int64_t xr; if (__builtin_expect(__builtin_sub_overflow(ti[" + sa + "], ti[" + sb + "], &xr), 0)) x_panic(\"integer subtraction overflow\"); ti[" + sd + "] = xr; }}")
                    handled = true
                } else if op == "*" then {
                    stage1_codegen_line(out, "  {{ int64_t xr; if (__builtin_expect(__builtin_mul_overflow(ti[" + sa + "], ti[" + sb + "], &xr), 0)) x_panic(\"integer multiplication overflow\"); ti[" + sd + "] = xr; }}")
                    handled = true
                } else if op == "/" then {
                    stage1_codegen_line(out, "  {{ if (__builtin_expect(ti[" + sb + "] == 0, 0)) x_panic(\"division by zero\"); if (__builtin_expect(ti[" + sa + "] == INT64_MIN && ti[" + sb + "] == -1, 0)) x_panic(\"integer division overflow\"); ti[" + sd + "] = ti[" + sa + "] / ti[" + sb + "]; }}")
                    handled = true
                } else if op == "%" then {
                    stage1_codegen_line(out, "  {{ if (__builtin_expect(ti[" + sb + "] == 0, 0)) x_panic(\"remainder by zero\"); ti[" + sd + "] = (ti[" + sa + "] == INT64_MIN && ti[" + sb + "] == -1) ? 0 : (ti[" + sa + "] % ti[" + sb + "]); }}")
                    handled = true
                } else if op == "&" then {
                    stage1_codegen_line(out, "  ti[" + sd + "] = ti[" + sa + "] & ti[" + sb + "];")
                    handled = true
                } else if op == "|" then {
                    stage1_codegen_line(out, "  ti[" + sd + "] = ti[" + sa + "] | ti[" + sb + "];")
                    handled = true
                } else if op == "^" then {
                    stage1_codegen_line(out, "  ti[" + sd + "] = ti[" + sa + "] ^ ti[" + sb + "];")
                    handled = true
                } else if op == "<<" then {
                    stage1_codegen_line(out, "  {{ int64_t xb = ti[" + sb + "]; if (__builtin_expect(xb < 0 || xb >= 64, 0)) x_panic(\"shift amount must be between 0 and 63\"); ti[" + sd + "] = (int64_t)((uint64_t)ti[" + sa + "] << (unsigned)xb); }}")
                    handled = true
                } else if op == ">>" then {
                    stage1_codegen_line(out, "  {{ int64_t xb = ti[" + sb + "]; if (__builtin_expect(xb < 0 || xb >= 64, 0)) x_panic(\"shift amount must be between 0 and 63\"); ti[" + sd + "] = ti[" + sa + "] >> (unsigned)xb; }}")
                    handled = true
                }
            } else if kac == 4 and kbc == 4 and kdc == 3 and is_cmp then {
                stage1_codegen_line(out, "  tb[" + sd + "] = (tc[" + sa + "] " + op + " tc[" + sb + "]);")
                handled = true
            } else if kac == 3 and kbc == 3 and kdc == 3 and is_cmp then {
                stage1_codegen_line(out, "  tb[" + sd + "] = (tb[" + sa + "] " + op + " tb[" + sb + "]);")
                handled = true
            } else if kac == 3 and kbc == 3 and kdc == 3 and (op == "and" or op == "or") then {
                let mutable cop = ""
                if op == "and" then {
                    cop = "&&"
                } else {
                    cop = "||"
                }
                stage1_codegen_line(out, "  tb[" + sd + "] = tb[" + sa + "] " + cop + " tb[" + sb + "];")
                handled = true
            }
            if not handled then {
                let mutable fn = ""
                if op == "+" then {
                    fn = "x_add"
                } else if op == "-" then {
                    fn = "x_sub"
                } else if op == "*" then {
                    fn = "x_mul"
                } else if op == "/" then {
                    fn = "x_div"
                } else if op == "%" then {
                    fn = "x_mod"
                } else if op == "==" then {
                    fn = "x_eq"
                } else if op == "!=" then {
                    fn = "x_ne"
                } else if op == "<" then {
                    fn = "x_lt"
                } else if op == "<=" then {
                    fn = "x_le"
                } else if op == ">" then {
                    fn = "x_gt"
                } else if op == ">=" then {
                    fn = "x_ge"
                } else if op == "&" then {
                    fn = "x_bitand"
                } else if op == "|" then {
                    fn = "x_bitor"
                } else if op == "^" then {
                    fn = "x_bitxor"
                } else if op == "<<" then {
                    fn = "x_shl"
                } else if op == ">>" then {
                    fn = "x_shr"
                } else if op == "in" then {
                    fn = "x_in_op"
                } else if op == "and" then {
                    fn = "x_bool_and"
                } else if op == "or" then {
                    fn = "x_bool_or"
                } else {
                    stage1_codegen_fail("unknown binary op " + op)
                }
                let mutable exprs: [string] = []
                exprs.push(stage1_codegen_slot_boxed(kinds, a))
                exprs.push(stage1_codegen_slot_boxed(kinds, b))
                let arr = stage1_codegen_rooted_open(out, exprs)
                let mutable xa0 = ""
                if arr == "NULL" then {
                    xa0 = "XV_UNIT"
                } else {
                    xa0 = arr + "[0]"
                }
                let mutable xa1 = ""
                if arr == "NULL" then {
                    xa1 = "XV_UNIT"
                } else {
                    xa1 = arr + "[1]"
                }
                stage1_codegen_assign_xval(out, kinds, d, fn + "(" + xa0 + ", " + xa1 + ")")
                stage1_codegen_rooted_close(out, exprs)
            }
        }
        Stage1XirInstr.i_make_range(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.start))
            exprs.push(stage1_codegen_slot_boxed(kinds, p.stop))
            let arr = stage1_codegen_rooted_open(out, exprs)
            let mutable inc = ""
            if p.inclusive then {
                inc = "1"
            } else {
                inc = "0"
            }
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_make_range(" + arr + "[0], " + arr + "[1], " + inc + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            let code = stage1_codegen_typetest_code(p.ty)
            let tid = stage1_codegen_typetest_tid(p.ty)
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.src))
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_is_type(" + arr + "[0], " + string(code) + ", " + string(tid) + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            let d = p.dst
            let s = p.src
            let code = stage1_codegen_typetest_code(p.ty)
            let tid = stage1_codegen_typetest_tid(p.ty)
            let ka = stage1_codegen_kind_at(kinds, s)
            let kd = stage1_codegen_kind_at(kinds, d)
            let kac = stage1_codegen_kind_code(ka)
            let kdc = stage1_codegen_kind_code(kd)
            let sd = string(d)
            let ss = string(s)
            if code == 2 and kac == 2 and kdc == 2 then {
                stage1_codegen_line(out, "  tf[" + sd + "] = tf[" + ss + "];")
            } else if code == 2 and kac == 1 and kdc == 2 then {
                stage1_codegen_line(out, "  tf[" + sd + "] = (double)ti[" + ss + "];")
            } else if code == 2 and kac == 2 and kdc == 0 then {
                stage1_codegen_line(out, "  t[" + sd + "] = x_double(tf[" + ss + "]);")
            } else if code == 2 and kac == 1 and kdc == 0 then {
                stage1_codegen_line(out, "  t[" + sd + "] = x_double((double)ti[" + ss + "]);")
            } else if code == 1 and kac == 1 and kdc == 1 then {
                stage1_codegen_line(out, "  ti[" + sd + "] = ti[" + ss + "];")
            } else if code == 1 and kac == 1 and kdc == 0 then {
                stage1_codegen_line(out, "  t[" + sd + "] = x_int(ti[" + ss + "]);")
            } else if code == 1 and kac == 4 and kdc == 1 then {
                stage1_codegen_line(out, "  ti[" + sd + "] = (int64_t)tc[" + ss + "];")
            } else if code == 1 and kac == 4 and kdc == 0 then {
                stage1_codegen_line(out, "  t[" + sd + "] = x_int((int64_t)tc[" + ss + "]);")
            } else if code == 1 and kac == 2 and kdc == 1 then {
                stage1_codegen_line(out, "  {{ double xv = tf[" + ss + "]; if (__builtin_expect(!(xv >= -9223372036854775808.0 && xv < 9223372036854775808.0), 0)) x_panic(\"float cannot be converted to integer: out of range\"); ti[" + sd + "] = (int64_t)xv; }}")
            } else if code == 1 and kac == 2 and kdc == 0 then {
                stage1_codegen_line(out, "  {{ double xv = tf[" + ss + "]; if (__builtin_expect(!(xv >= -9223372036854775808.0 && xv < 9223372036854775808.0), 0)) x_panic(\"float cannot be converted to integer: out of range\"); t[" + sd + "] = x_int((int64_t)xv); }}")
            } else if code == 4 and kac == 4 and kdc == 4 then {
                stage1_codegen_line(out, "  tc[" + sd + "] = tc[" + ss + "];")
            } else if code == 4 and kac == 4 and kdc == 0 then {
                stage1_codegen_line(out, "  t[" + sd + "] = x_char(tc[" + ss + "]);")
            } else if code == 4 and kac == 1 and kdc == 4 then {
                stage1_codegen_line(out, "  {{ int64_t xv = ti[" + ss + "]; if (__builtin_expect(xv < 0 || xv > 0x10FFFF || (xv >= 0xD800 && xv <= 0xDFFF), 0)) x_panic(\"integer is not a valid character code\"); tc[" + sd + "] = (uint32_t)xv; }}")
            } else {
                let mutable exprs: [string] = []
                exprs.push(stage1_codegen_slot_boxed(kinds, s))
                let arr = stage1_codegen_rooted_open(out, exprs)
                stage1_codegen_assign_xval(out, kinds, d, "x_convert(" + arr + "[0], " + string(code) + ", " + string(tid) + ")")
                stage1_codegen_rooted_close(out, exprs)
            }
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.src))
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_to_string_val(" + arr + "[0])")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.left))
            exprs.push(stage1_codegen_slot_boxed(kinds, p.right))
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_concat_strings(" + arr + "[0], " + arr + "[1])")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            let mutable exprs: [string] = []
            let mutable i = 0
            while i < p.items.length() {
                exprs.push(stage1_codegen_slot_boxed(kinds, p.items[i]))
                i += 1
            }
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_make_list(" + string(p.items.length()) + ", " + arr + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            let mutable exprs: [string] = []
            let mutable i = 0
            while i < p.entries.length() {
                exprs.push(stage1_codegen_slot_boxed(kinds, p.entries[i].key))
                i += 1
            }
            i = 0
            while i < p.entries.length() {
                exprs.push(stage1_codegen_slot_boxed(kinds, p.entries[i].value))
                i += 1
            }
            let arr = stage1_codegen_rooted_open(out, exprs)
            let n = p.entries.length()
            if n == 0 then {
                stage1_codegen_assign_xval(out, kinds, p.dst, "x_make_map(0, NULL, NULL)")
            } else {
                stage1_codegen_assign_xval(out, kinds, p.dst, "x_make_map(" + string(n) + ", " + arr + ", " + arr + " + " + string(n) + ")")
            }
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            let mutable exprs: [string] = []
            let mutable i = 0
            while i < p.items.length() {
                exprs.push(stage1_codegen_slot_boxed(kinds, p.items[i]))
                i += 1
            }
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_make_tuple(" + string(p.items.length()) + ", " + arr + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            let o = p.obj
            let idx = p.index
            let so = string(o)
            let si = string(idx)
            let i_is_int = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, idx)) == 1
            let o_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0
            if i_is_int and o_is_unknown then {
                if stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.dst)) == 1 then {
                    stage1_codegen_line(out, "  ti[" + string(p.dst) + "] = x_index_get_i64_i64(t[" + so + "], ti[" + si + "]);")
                } else {
                    stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_unknown, "x_index_get_i64_key(t[" + so + "], ti[" + si + "])")
                }
            } else {
                let mutable exprs: [string] = []
                exprs.push(stage1_codegen_slot_boxed(kinds, o))
                exprs.push(stage1_codegen_slot_boxed(kinds, idx))
                let arr = stage1_codegen_rooted_open(out, exprs)
                stage1_codegen_assign_xval(out, kinds, p.dst, "x_index_get(" + arr + "[0], " + arr + "[1])")
                stage1_codegen_rooted_close(out, exprs)
            }
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            let o = p.obj
            let idx = p.index
            let v = p.value
            let so = string(o)
            let si = string(idx)
            let sv = string(v)
            let i_is_int = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, idx)) == 1
            let o_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0
            if i_is_int and o_is_unknown then {
                let vkc = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, v))
                if vkc == 1 then {
                    stage1_codegen_line(out, "  x_index_set_i64_i64(t[" + so + "], ti[" + si + "], ti[" + sv + "]);")
                } else if vkc == 0 then {
                    stage1_codegen_line(out, "  x_index_set_i64_key(t[" + so + "], ti[" + si + "], t[" + sv + "]);")
                } else if vkc == 2 then {
                    stage1_codegen_line(out, "  x_index_set_i64_key(t[" + so + "], ti[" + si + "], x_double(tf[" + sv + "]));")
                } else if vkc == 4 then {
                    stage1_codegen_line(out, "  x_index_set_i64_key(t[" + so + "], ti[" + si + "], x_char(tc[" + sv + "]));")
                } else {
                    stage1_codegen_line(out, "  x_index_set_i64_key(t[" + so + "], ti[" + si + "], x_bool(tb[" + sv + "]));")
                }
            } else {
                let mutable exprs: [string] = []
                exprs.push(stage1_codegen_slot_boxed(kinds, o))
                exprs.push(stage1_codegen_slot_boxed(kinds, idx))
                exprs.push(stage1_codegen_slot_boxed(kinds, v))
                let arr = stage1_codegen_rooted_open(out, exprs)
                stage1_codegen_line(out, "  x_index_set(" + arr + "[0], " + arr + "[1], " + arr + "[2]);")
                stage1_codegen_rooted_close(out, exprs)
            }
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            let d = p.dst
            let o = p.obj
            let idx = p.index
            let si = string(idx)
            let sd = string(d)
            let so = string(o)
            let i_is_int = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, idx)) == 1
            let o_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0
            if i_is_int and o_is_unknown then {
                let dk = stage1_codegen_kind_at(kinds, d)
                let kdc = stage1_codegen_kind_code(dk)
                if kdc >= 1 and kdc <= 4 then {
                    let mutable expected_kind = ""
                    let mutable expr = ""
                    let mutable slow_expr = ""
                    let mutable store = ""
                    if kdc == 1 then {
                        expected_kind = "K_ILIST"
                        expr = "((int64_t *)xlc_data_" + so + ")[(size_t)ti[" + si + "]]"
                        slow_expr = "x_list_tget_int(t[" + so + "], ti[" + si + "])"
                        store = "ti"
                    } else if kdc == 2 then {
                        expected_kind = "K_FLIST"
                        expr = "((double *)xlc_data_" + so + ")[(size_t)ti[" + si + "]]"
                        slow_expr = "x_list_tget_f64(t[" + so + "], ti[" + si + "])"
                        store = "tf"
                    } else if kdc == 4 then {
                        expected_kind = "K_CLIST"
                        expr = "((uint32_t *)xlc_data_" + so + ")[(size_t)ti[" + si + "]]"
                        slow_expr = "x_list_tget_char(t[" + so + "], ti[" + si + "])"
                        store = "tc"
                    } else {
                        expected_kind = "K_BLIST"
                        expr = "(((uint8_t *)xlc_data_" + so + ")[(size_t)ti[" + si + "]] != 0)"
                        slow_expr = "x_list_tget_bool(t[" + so + "], ti[" + si + "])"
                        store = "tb"
                    }
                    if stage1_codegen_list_contains_int(st.list_slots, o) then {
                        stage1_codegen_line(out, "  {{ if (__builtin_expect(xlc_p_" + so + " == NULL, 0)) {{ XVal xv_l = t[" + so + "]; if (xv_is_ptr(xv_l)) {{ XObj *lo = (XObj *)x_ptr_value(xv_l); if (X_KIND(lo) == " + expected_kind + ") {{ XList *ll = (XList *)lo; xlc_p_" + so + " = ll; xlc_len_" + so + " = ll->len; xlc_data_" + so + " = (void *)ll->items; }} }} }}")
                        stage1_codegen_line(out, "    if (__builtin_expect(xlc_p_" + so + " != NULL && (uint64_t)ti[" + si + "] < (uint64_t)xlc_len_" + so + ", 1)) {{ " + store + "[" + sd + "] = " + expr + "; }} else {{ " + all_list_inv + " " + store + "[" + sd + "] = " + slow_expr + "; }} }}")
                    } else {
                        stage1_codegen_assign_value(out, kinds, d, dk, slow_expr)
                    }
                } else {
                    let expr = "x_list_get_i64(t[" + so + "], ti[" + si + "])"
                    stage1_codegen_assign_value(out, kinds, d, dk, expr)
                    if all_list_inv != "" then {
                        stage1_codegen_line(out, "  " + all_list_inv)
                    }
                }
            } else {
                stage1_codegen_assign_xval(out, kinds, d, "x_index_get(" + stage1_codegen_slot_boxed(kinds, o) + ", " + stage1_codegen_slot_boxed(kinds, idx) + ")")
                if all_list_inv != "" then {
                    stage1_codegen_line(out, "  " + all_list_inv)
                }
            }
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            let o = p.obj
            let idx = p.index
            let v = p.value
            let so = string(o)
            let si = string(idx)
            let sv = string(v)
            let i_is_int = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, idx)) == 1
            let o_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0
            if i_is_int and o_is_unknown then {
                let vk = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, v))
                if vk >= 1 and vk <= 4 then {
                    let mutable expected_kind = ""
                    let mutable expr = ""
                    let mutable slow_expr = ""
                    if vk == 1 then {
                        expected_kind = "K_ILIST"
                        expr = "((int64_t *)xlc_data_" + so + ")[(size_t)ti[" + si + "]] = ti[" + sv + "]"
                        slow_expr = "x_list_tset_int(t[" + so + "], ti[" + si + "], ti[" + sv + "])"
                    } else if vk == 2 then {
                        expected_kind = "K_FLIST"
                        expr = "((double *)xlc_data_" + so + ")[(size_t)ti[" + si + "]] = tf[" + sv + "]"
                        slow_expr = "x_list_tset_f64(t[" + so + "], ti[" + si + "], tf[" + sv + "])"
                    } else if vk == 4 then {
                        expected_kind = "K_CLIST"
                        expr = "((uint32_t *)xlc_data_" + so + ")[(size_t)ti[" + si + "]] = tc[" + sv + "]"
                        slow_expr = "x_list_tset_char(t[" + so + "], ti[" + si + "], tc[" + sv + "])"
                    } else {
                        expected_kind = "K_BLIST"
                        expr = "((uint8_t *)xlc_data_" + so + ")[(size_t)ti[" + si + "]] = (uint8_t)(tb[" + sv + "] ? 1 : 0)"
                        slow_expr = "x_list_tset_bool(t[" + so + "], ti[" + si + "], tb[" + sv + "])"
                    }
                    if stage1_codegen_list_contains_int(st.list_slots, o) then {
                        stage1_codegen_line(out, "  {{ if (__builtin_expect(xlc_p_" + so + " == NULL, 0)) {{ XVal xv_l = t[" + so + "]; if (xv_is_ptr(xv_l)) {{ XObj *lo = (XObj *)x_ptr_value(xv_l); if (X_KIND(lo) == " + expected_kind + ") {{ XList *ll = (XList *)lo; xlc_p_" + so + " = ll; xlc_len_" + so + " = ll->len; xlc_data_" + so + " = (void *)ll->items; }} }} }}")
                        stage1_codegen_line(out, "    if (__builtin_expect(xlc_p_" + so + " != NULL && (uint64_t)ti[" + si + "] < (uint64_t)xlc_len_" + so + ", 1)) {{ " + expr + "; }} else {{ " + all_list_inv + " " + slow_expr + "; }} }}")
                    } else {
                        stage1_codegen_line(out, "  " + slow_expr + ";")
                        if all_list_inv != "" then {
                            stage1_codegen_line(out, "  " + all_list_inv)
                        }
                    }
                } else {
                    stage1_codegen_line(out, "  x_list_set_i64(t[" + so + "], ti[" + si + "], " + stage1_codegen_slot_boxed(kinds, v) + ");")
                    if all_list_inv != "" then {
                        stage1_codegen_line(out, "  " + all_list_inv)
                    }
                }
            } else {
                stage1_codegen_line(out, "  x_index_set(" + stage1_codegen_slot_boxed(kinds, o) + ", " + stage1_codegen_slot_boxed(kinds, idx) + ", " + stage1_codegen_slot_boxed(kinds, v) + ");")
                if all_list_inv != "" then {
                    stage1_codegen_line(out, "  " + all_list_inv)
                }
            }
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            let o = p.obj
            let idx = p.index
            let d = p.dst
            let so = string(o)
            let si = string(idx)
            let sd = string(d)
            let i_is_int = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, idx)) == 1
            let o_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0
            let kdc = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, d))
            let mutable handled_alias = false
            when stage1_codegen_str_alias_find(st.str_alias, o) is {
                Option.some(value: al) => {
                    let n = al.text.length()
                    let gi = string(al.index)
                    if i_is_int and kdc == 4 then {
                        stage1_codegen_line(out, "  {{ int64_t xsi_" + sd + " = ti[" + si + "]; if (__builtin_expect((uint64_t)xsi_" + sd + " < " + string(n) + "ULL, 1)) tc[" + sd + "] = (uint32_t)x_gconst_s_" + gi + "[xsi_" + sd + "]; else x_panic(\"string index is out of range\"); }}")
                        handled_alias = true
                    } else if i_is_int and kdc == 0 then {
                        stage1_codegen_line(out, "  {{ int64_t xsi_" + sd + " = ti[" + si + "]; if (__builtin_expect((uint64_t)xsi_" + sd + " < " + string(n) + "ULL, 1)) t[" + sd + "] = x_char((uint32_t)x_gconst_s_" + gi + "[xsi_" + sd + "]); else x_panic(\"string index is out of range\"); }}")
                        handled_alias = true
                    }
                }
                Option.none => { }
            }
            if not handled_alias then {
                if i_is_int and o_is_unknown and (kdc == 4 or kdc == 0) then {
                    let mutable fast_store = ""
                    let mutable slow_store = ""
                    if kdc == 4 then {
                        fast_store = "tc[" + sd + "] = (uint32_t)(uint8_t)xstrd_" + so + "[ti[" + si + "]];"
                        slow_store = "tc[" + sd + "] = x_string_get_char_i64(xv_s, ti[" + si + "]);"
                    } else {
                        fast_store = "t[" + sd + "] = x_char((uint32_t)(uint8_t)xstrd_" + so + "[ti[" + si + "]]);"
                        slow_store = "t[" + sd + "] = x_string_get_i64(xv_s, ti[" + si + "]);"
                    }
                    stage1_codegen_line(out, "  {{ XVal xv_s = t[" + so + "];")
                    stage1_codegen_line(out, "    if (__builtin_expect(xv_s != xstrv_" + so + ", 0)) {{ xstrv_" + so + " = xv_s; xstrd_" + so + " = NULL; xstrl_" + so + " = 0; if (xv_is_ptr(xv_s)) {{ XObj *so = (XObj *)x_ptr_value(xv_s); if (X_KIND(so) == K_STRING) {{ XStr *ss = (XStr *)so; if (ss->ascii) {{ xstrd_" + so + " = ss->data; xstrl_" + so + " = ss->len; }} }} }} }}")
                    stage1_codegen_line(out, "    if (__builtin_expect(xstrd_" + so + " != NULL && (uint64_t)ti[" + si + "] < (uint64_t)xstrl_" + so + ", 1)) {{ " + fast_store + " }} else {{ " + slow_store + " }} }}")
                } else if i_is_int and o_is_unknown then {
                    if kdc == 4 then {
                        stage1_codegen_line(out, "  tc[" + sd + "] = x_string_get_char_i64(t[" + so + "], ti[" + si + "]);")
                    } else {
                        stage1_codegen_assign_xval(out, kinds, d, "x_string_get_i64(t[" + so + "], ti[" + si + "])")
                    }
                } else {
                    stage1_codegen_assign_xval(out, kinds, d, "x_index_get(" + stage1_codegen_slot_boxed(kinds, o) + ", " + stage1_codegen_slot_boxed(kinds, idx) + ")")
                }
            }
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_int, "x_list_length_i64(" + stage1_codegen_slot_boxed(kinds, p.obj) + ")")
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            let o = p.obj
            let d = p.dst
            let so = string(o)
            let o_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0
            if o_is_unknown then {
                stage1_codegen_line(out, "  {{ XVal xv_b = t[" + so + "]; if (__builtin_expect(xv_b != xbuildv_" + so + ", 0)) {{ xbuildv_" + so + " = xv_b; xbuildp_" + so + " = NULL; if (xv_is_ptr(xv_b)) {{ XObj *bo = (XObj *)x_ptr_value(xv_b); if (X_KIND(bo) == K_BUILDER) xbuildp_" + so + " = (XBuilder *)bo; }} }}")
                stage1_codegen_line(out, "    if (__builtin_expect(xbuildp_" + so + " != NULL, 1)) {{ xbuildp_" + so + "->len = 0; if (xbuildp_" + so + "->data) xbuildp_" + so + "->data[0] = '\\0'; }} else {{ x_builder_clear_fast(xv_b); }} }}")
            } else {
                stage1_codegen_line(out, "  x_builder_clear_fast(" + stage1_codegen_slot_boxed(kinds, o) + ");")
            }
            if not stage1_codegen_list_contains_int(dead_after, d) then {
                stage1_codegen_assign_xval(out, kinds, d, "XV_UNIT")
            }
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            let db = p.dst
            let o = p.obj
            let v = p.value
            let so = string(o)
            let sv = string(v)
            let obj_expr = stage1_codegen_slot_boxed(kinds, o)
            let vk = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, v))
            let o_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0
            if vk == 4 then {
                if o_is_unknown then {
                    stage1_codegen_line(out, "  {{ XVal xv_b = t[" + so + "]; if (__builtin_expect(xv_b != xbuildv_" + so + ", 0)) {{ xbuildv_" + so + " = xv_b; xbuildp_" + so + " = NULL; if (xv_is_ptr(xv_b)) {{ XObj *bo = (XObj *)x_ptr_value(xv_b); if (X_KIND(bo) == K_BUILDER) xbuildp_" + so + " = (XBuilder *)bo; }} }}")
                    stage1_codegen_line(out, "    if (__builtin_expect(xbuildp_" + so + " != NULL, 1)) {{ x_builder_append_code(xbuildp_" + so + ", tc[" + sv + "]); }} else {{ x_builder_append_char_slow(xv_b, tc[" + sv + "]); }} }}")
                    if not stage1_codegen_list_contains_int(dead_after, db) then {
                        stage1_codegen_assign_xval(out, kinds, db, "XV_UNIT")
                    }
                } else {
                    stage1_codegen_line(out, "  x_builder_append_char_fast(" + obj_expr + ", tc[" + sv + "]);")
                    if not stage1_codegen_list_contains_int(dead_after, db) then {
                        stage1_codegen_assign_xval(out, kinds, db, "XV_UNIT")
                    }
                }
            } else if vk == 1 then {
                if o_is_unknown then {
                    stage1_codegen_line(out, "  {{ XVal xv_b = t[" + so + "]; if (__builtin_expect(xv_b != xbuildv_" + so + ", 0)) {{ xbuildv_" + so + " = xv_b; xbuildp_" + so + " = NULL; if (xv_is_ptr(xv_b)) {{ XObj *bo = (XObj *)x_ptr_value(xv_b); if (X_KIND(bo) == K_BUILDER) xbuildp_" + so + " = (XBuilder *)bo; }} }}")
                    stage1_codegen_line(out, "    if (__builtin_expect(xbuildp_" + so + " != NULL && (uint64_t)ti[" + sv + "] < 128ULL, 1)) {{ x_builder_append_code(xbuildp_" + so + ", (uint32_t)ti[" + sv + "]); }} else {{ x_builder_append_int_fast(xv_b, ti[" + sv + "]); }} }}")
                    if not stage1_codegen_list_contains_int(dead_after, db) then {
                        stage1_codegen_assign_xval(out, kinds, db, "XV_UNIT")
                    }
                } else {
                    stage1_codegen_line(out, "  x_builder_append_int_fast(" + obj_expr + ", ti[" + sv + "]);")
                    if not stage1_codegen_list_contains_int(dead_after, db) then {
                        stage1_codegen_assign_xval(out, kinds, db, "XV_UNIT")
                    }
                }
            } else {
                let mutable exprs: [string] = []
                exprs.push(stage1_codegen_slot_boxed(kinds, v))
                let arr = stage1_codegen_rooted_open(out, exprs)
                stage1_codegen_assign_xval(out, kinds, db, "x_method_call_id(" + obj_expr + ", 8, 1, " + arr + ")")
                stage1_codegen_rooted_close(out, exprs)
            }
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            let o = p.obj
            let d = p.dst
            let so = string(o)
            let sd = string(d)
            let o_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, o)) == 0
            let d_is_unknown = stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, d)) == 0
            if o_is_unknown and d_is_unknown then {
                stage1_codegen_line(out, "  {{ XVal xv_b = t[" + so + "]; if (__builtin_expect(xv_b != xbuildv_" + so + ", 0)) {{ xbuildv_" + so + " = xv_b; xbuildp_" + so + " = NULL; if (xv_is_ptr(xv_b)) {{ XObj *bo = (XObj *)x_ptr_value(xv_b); if (X_KIND(bo) == K_BUILDER) xbuildp_" + so + " = (XBuilder *)bo; }} }}")
                stage1_codegen_line(out, "    if (__builtin_expect(xbuildp_" + so + " != NULL, 1)) {{ t[" + sd + "] = x_make_string(xbuildp_" + so + "->data ? xbuildp_" + so + "->data : \"\", xbuildp_" + so + "->len); }} else {{ t[" + sd + "] = x_builder_to_string_fast(xv_b); }} }}")
            } else {
                stage1_codegen_assign_xval(out, kinds, d, "x_builder_to_string_fast(" + stage1_codegen_slot_boxed(kinds, o) + ")")
            }
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.obj))
            let mutable start_index = -1
            let mutable stop_index = -1
            let mutable stop_kind = 0
            when p.start is {
                Stage1XirSliceStart.start_slot(slot: start_slot) => {
                    start_index = exprs.length()
                    exprs.push(stage1_codegen_slot_boxed(kinds, start_slot))
                }
                Stage1XirSliceStart.start_none => { }
            }
            when p.stop is {
                Stage1XirSliceStop.stop_until(slot: stop_slot) => {
                    stop_index = exprs.length()
                    stop_kind = 1
                    exprs.push(stage1_codegen_slot_boxed(kinds, stop_slot))
                }
                Stage1XirSliceStop.stop_through(slot: stop_slot) => {
                    stop_index = exprs.length()
                    stop_kind = 2
                    exprs.push(stage1_codegen_slot_boxed(kinds, stop_slot))
                }
                Stage1XirSliceStop.stop_none => { }
            }
            let arr = stage1_codegen_rooted_open(out, exprs)
            let mutable sv = ""
            if start_index < 0 then {
                sv = "XV_NONE"
            } else {
                sv = arr + "[" + string(start_index) + "]"
            }
            let mutable ev = ""
            if stop_index < 0 then {
                ev = "XV_NONE"
            } else {
                ev = arr + "[" + string(stop_index) + "]"
            }
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_slice_get(" + arr + "[0], " + sv + ", " + ev + ", " + string(stop_kind) + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_field_get(" + stage1_codegen_slot_boxed(kinds, p.obj) + ", " + string(p.index) + ")")
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            stage1_codegen_line(out, "  (void)x_field_set(" + stage1_codegen_slot_boxed(kinds, p.obj) + ", " + string(p.index) + ", " + stage1_codegen_slot_boxed(kinds, p.value) + ");")
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            let d = p.dst
            let o = p.obj
            let so = string(o)
            let obj_expr = stage1_codegen_slot_boxed(kinds, o)
            let lname = stage1_codegen_c_string_literal(p.name)
            let tid_text = string(p.record_id)
            let idx_text = string(p.index)
            let kd = stage1_codegen_kind_at(kinds, d)
            let kdc = stage1_codegen_kind_code(kd)
            let base = "x_typed_field_get(" + obj_expr + ", " + lname + ", " + tid_text + ", " + idx_text + ")"
            let mutable slow_expr = base
            if kdc == 2 then {
                slow_expr = "x_typed_field_get_f64(" + obj_expr + ", " + lname + ", " + tid_text + ", " + idx_text + ")"
            } else if kdc == 1 then {
                slow_expr = "x_typed_field_get_i64(" + obj_expr + ", " + lname + ", " + tid_text + ", " + idx_text + ")"
            } else if kdc == 3 then {
                slow_expr = "x_unbox_bool(" + base + ")"
            } else if kdc == 4 then {
                slow_expr = "x_unbox_char(" + base + ")"
            }
            let mutable cached = false
            when stage1_codegen_cached_tid(field_slots, o) is {
                Option.some(value: _tid) => { cached = true }
                Option.none => { }
            }
            if cached then {
                stage1_codegen_line(out, "  if (!xrc_" + so + ") xrc_" + so + " = x_need_record_ptr(" + obj_expr + ", " + tid_text + ");")
                let field_access = "X_FIELDS(xrc_" + so + ")[" + idx_text + "]"
                let mutable fast_expr = field_access
                if kdc == 2 then {
                    fast_expr = "x_double_value(" + field_access + ")"
                } else if kdc == 1 then {
                    fast_expr = "x_unbox_i64(" + field_access + ")"
                } else if kdc == 3 then {
                    fast_expr = "x_unbox_bool(" + field_access + ")"
                } else if kdc == 4 then {
                    fast_expr = "x_unbox_char(" + field_access + ")"
                }
                let dst_storage = stage1_codegen_storage_of(kd, d)
                stage1_codegen_line(out, "  " + dst_storage + " = " + fast_expr + ";")
            } else if kdc == 2 then {
                stage1_codegen_line(out, "  tf[" + string(d) + "] = " + slow_expr + ";")
            } else if kdc == 1 then {
                stage1_codegen_line(out, "  ti[" + string(d) + "] = " + slow_expr + ";")
            } else if kdc == 3 then {
                stage1_codegen_line(out, "  tb[" + string(d) + "] = " + slow_expr + ";")
            } else if kdc == 4 then {
                stage1_codegen_line(out, "  tc[" + string(d) + "] = " + slow_expr + ";")
            } else {
                stage1_codegen_line(out, "  t[" + string(d) + "] = " + slow_expr + ";")
            }
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            let o = p.obj
            let so = string(o)
            let obj_expr = stage1_codegen_slot_boxed(kinds, o)
            let lname = stage1_codegen_c_string_literal(p.name)
            let boxed_v = stage1_codegen_slot_boxed(kinds, p.value)
            let tid_text = string(p.record_id)
            let idx_text = string(p.index)
            let mutable cached = false
            when stage1_codegen_cached_tid(field_slots, o) is {
                Option.some(value: _tid) => { cached = true }
                Option.none => { }
            }
            if cached then {
                stage1_codegen_line(out, "  if (!xrc_" + so + ") xrc_" + so + " = x_need_record_ptr(" + obj_expr + ", " + tid_text + ");")
                stage1_codegen_line(out, "  {{ XVal xv = " + boxed_v + "; X_FIELDS(xrc_" + so + ")[" + idx_text + "] = xv; }}")
            } else {
                stage1_codegen_line(out, "  (void)x_typed_field_set(" + obj_expr + ", " + lname + ", " + tid_text + ", " + idx_text + ", " + boxed_v + ");")
            }
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_member_get(" + stage1_codegen_slot_boxed(kinds, p.obj) + ", " + stage1_codegen_c_string_literal(p.name) + ")")
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            stage1_codegen_line(out, "  (void)x_member_set(" + stage1_codegen_slot_boxed(kinds, p.obj) + ", " + stage1_codegen_c_string_literal(p.name) + ", " + stage1_codegen_slot_boxed(kinds, p.value) + ");")
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            let mutable exprs: [string] = []
            let mutable i = 0
            while i < p.fields.length() {
                exprs.push(stage1_codegen_slot_boxed(kinds, p.fields[i]))
                i += 1
            }
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_record_new(" + string(p.record_id) + ", " + string(p.fields.length()) + ", " + arr + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            let mutable exprs: [string] = []
            let mutable i = 0
            while i < p.fields.length() {
                exprs.push(stage1_codegen_slot_boxed(kinds, p.fields[i]))
                i += 1
            }
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_choice_new(" + string(p.choice_id) + ", " + string(p.variant_id) + ", " + string(p.fields.length()) + ", " + arr + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.src))
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_choice_test(" + arr + "[0], " + string(p.choice_id) + ", " + string(p.variant_id) + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_tuple_get(" + stage1_codegen_slot_boxed(kinds, p.obj) + ", " + string(p.index) + ")")
        }
        Stage1XirInstr.i_call(payload: p) => {
            let cname = stage1_codegen_c_name_of_func(st, p.name)
            let meta = stage1_codegen_fn_meta(st, p.name)
            let mutable arg_kinds: [Stage1XirScalarKind] = []
            let mutable arg_exprs: [string] = []
            let mutable i = 0
            if p.args.length() == meta.param_kinds.length() then {
                while i < p.args.length() {
                    let k = meta.param_kinds[i]
                    arg_kinds.push(k)
                    arg_exprs.push(stage1_codegen_convert_slot(kinds, p.args[i], k))
                    i += 1
                }
            } else {
                while i < p.args.length() {
                    arg_kinds.push(Stage1XirScalarKind.sk_unknown)
                    arg_exprs.push(stage1_codegen_slot_boxed(kinds, p.args[i]))
                    i += 1
                }
            }
            let mutable boxed_exprs: [string] = []
            i = 0
            while i < arg_kinds.length() {
                if stage1_codegen_kind_code(arg_kinds[i]) == 0 then {
                    boxed_exprs.push(arg_exprs[i])
                }
                i += 1
            }
            if boxed_exprs.length() == 0 then {
                let call = cname + "(" + stage1_codegen_join_strings(arg_exprs, ", ") + ")"
                stage1_codegen_assign_value(out, kinds, p.dst, meta.ret_kind, call)
            } else {
                let arr = stage1_codegen_rooted_open(out, boxed_exprs)
                let mutable next_boxed = 0
                let mutable final_args: [string] = []
                i = 0
                while i < arg_kinds.length() {
                    if stage1_codegen_kind_code(arg_kinds[i]) == 0 then {
                        final_args.push(arr + "[" + string(next_boxed) + "]")
                        next_boxed += 1
                    } else {
                        final_args.push(arg_exprs[i])
                    }
                    i += 1
                }
                let call = cname + "(" + stage1_codegen_join_strings(final_args, ", ") + ")"
                stage1_codegen_assign_value(out, kinds, p.dst, meta.ret_kind, call)
                stage1_codegen_rooted_close(out, boxed_exprs)
            }
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            let d = p.dst
            if p.name == "sqrt" and p.args.length() == 1 and stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, d)) == 2 and stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, p.args[0])) == 2 then {
                stage1_codegen_line(out, "  tf[" + string(d) + "] = sqrt(tf[" + string(p.args[0]) + "]);")
            } else {
                let mutable exprs: [string] = []
                let mutable i = 0
                while i < p.args.length() {
                    exprs.push(stage1_codegen_slot_boxed(kinds, p.args[i]))
                    i += 1
                }
                let arr = stage1_codegen_rooted_open(out, exprs)
                let expr = stage1_codegen_builtin_expr(p.name, p.args.length(), arr)
                stage1_codegen_assign_xval(out, kinds, d, expr)
                stage1_codegen_rooted_close(out, exprs)
            }
        }
        Stage1XirInstr.i_inline_asm(payload: p) => {
            if p.outputs.length() == 0 and p.inputs.length() == 0 and p.clobbers.length() == 0 then {
                stage1_codegen_line(out, "  __asm__(" + stage1_codegen_c_string_literal(p.template) + ");")
            } else {
                let mutable out_parts: [string] = []
                let mutable i = 0
                while i < p.outputs.length() {
                    let operand = p.outputs[i]
                    let kind = stage1_codegen_kind_at(kinds, operand.slot)
                    out_parts.push(stage1_codegen_c_string_literal(operand.operand) + "(" + stage1_codegen_storage_of(kind, operand.slot) + ")")
                    i += 1
                }
                let mutable in_parts: [string] = []
                i = 0
                while i < p.inputs.length() {
                    let operand = p.inputs[i]
                    let kind = stage1_codegen_kind_at(kinds, operand.slot)
                    in_parts.push(stage1_codegen_c_string_literal(operand.operand) + "(" + stage1_codegen_storage_of(kind, operand.slot) + ")")
                    i += 1
                }
                let mutable clob_parts: [string] = []
                i = 0
                while i < p.clobbers.length() {
                    clob_parts.push(stage1_codegen_c_string_literal(p.clobbers[i]))
                    i += 1
                }
                let out_part = stage1_codegen_join_strings(out_parts, ", ")
                let in_part = stage1_codegen_join_strings(in_parts, ", ")
                let clob_part = stage1_codegen_join_strings(clob_parts, ", ")
                let mutable line_text = "  __asm__ volatile(" + stage1_codegen_c_string_literal(p.template) + " : " + out_part
                if p.inputs.length() != 0 or p.clobbers.length() != 0 then {
                    line_text = line_text + " : " + in_part
                }
                if p.clobbers.length() != 0 then {
                    line_text = line_text + " : " + clob_part
                }
                line_text = line_text + ");"
                stage1_codegen_line(out, line_text)
            }
            stage1_codegen_assign_xval(out, kinds, p.dst, "XV_UNIT")
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.receiver))
            let mutable i = 0
            while i < p.args.length() {
                exprs.push(stage1_codegen_slot_boxed(kinds, p.args[i]))
                i += 1
            }
            let arr = stage1_codegen_rooted_open(out, exprs)
            let mutable args_ptr = ""
            if p.args.length() == 0 then {
                args_ptr = "NULL"
            } else {
                args_ptr = arr + " + 1"
            }
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_method_call_id(" + arr + "[0], " + string(stage1_codegen_method_code(p.name)) + ", " + string(p.args.length()) + ", " + args_ptr + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_make_iter(" + stage1_codegen_slot_boxed(kinds, p.src) + ")")
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_iter_step(t[" + string(p.iter) + "], &t[" + string(p.key) + "], &t[" + string(p.value) + "])")
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            let gi = stage1_codegen_global_index(st, p.name)
            let gk = stage1_codegen_global_kind_at(st.global_kinds, gi)
            let gkc = stage1_codegen_kind_code(gk)
            let sgi = string(gi)
            let mutable sa = stage1_codegen_str_alias_remove(st.str_alias, p.dst)
            when stage1_codegen_find_const_string(st.const_string_globals, p.name) is {
                Option.some(value: cs) => {
                    sa = stage1_codegen_str_alias_put(sa, Stage1CodegenStrAlias(slot: p.dst, index: cs.index, text: cs.text))
                }
                Option.none => { }
            }
            st.str_alias = sa
            let mutable handled = false
            when stage1_codegen_find_global_const(st.const_globals, gi) is {
                Option.some(value: gc) => {
                    when gc.value is {
                        Stage1CodegenConstScalar.cs_int(value: _iv) => {
                            stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_int, "x_gconst_i_" + sgi)
                            handled = true
                        }
                        Stage1CodegenConstScalar.cs_float(bits: _fb) => {
                            stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_float, "x_double_value(x_gconst_f_" + sgi + ")")
                            handled = true
                        }
                        Stage1CodegenConstScalar.cs_bool(value: _bv) => {
                            stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_bool, "x_gconst_b_" + sgi)
                            handled = true
                        }
                        Stage1CodegenConstScalar.cs_char(value: _cv) => {
                            stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_char, "x_gconst_c_" + sgi)
                            handled = true
                        }
                        _ => { }
                    }
                }
                Option.none => { }
            }
            if not handled then {
                if gkc == 1 then {
                    stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_int, "x_user_gint[" + sgi + "]")
                } else if gkc == 2 then {
                    stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_float, "x_user_gfloat[" + sgi + "]")
                } else if gkc == 3 then {
                    stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_bool, "x_user_gbool[" + sgi + "]")
                } else if gkc == 4 then {
                    stage1_codegen_assign_value(out, kinds, p.dst, Stage1XirScalarKind.sk_char, "x_user_gchar[" + sgi + "]")
                } else {
                    stage1_codegen_assign_xval(out, kinds, p.dst, "x_user_globals[" + sgi + "]")
                }
            }
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            let gi = stage1_codegen_global_index(st, p.name)
            let gk = stage1_codegen_global_kind_at(st.global_kinds, gi)
            let gkc = stage1_codegen_kind_code(gk)
            let sgi = string(gi)
            let boxed = stage1_codegen_slot_boxed(kinds, p.src)
            if gkc == 1 then {
                stage1_codegen_line(out, "  {{ XVal gv = " + boxed + "; x_user_globals[" + sgi + "] = gv; x_user_gint[" + sgi + "] = x_unbox_i64(gv); }}")
            } else if gkc == 2 then {
                stage1_codegen_line(out, "  {{ XVal gv = " + boxed + "; x_user_globals[" + sgi + "] = gv; x_user_gfloat[" + sgi + "] = x_unbox_f64(gv); }}")
            } else if gkc == 3 then {
                stage1_codegen_line(out, "  {{ XVal gv = " + boxed + "; x_user_globals[" + sgi + "] = gv; x_user_gbool[" + sgi + "] = x_unbox_bool(gv); }}")
            } else if gkc == 4 then {
                stage1_codegen_line(out, "  {{ XVal gv = " + boxed + "; x_user_globals[" + sgi + "] = gv; x_user_gchar[" + sgi + "] = x_unbox_char(gv); }}")
            } else {
                stage1_codegen_line(out, "  x_user_globals[" + sgi + "] = " + boxed + ";")
            }
        }
        Stage1XirInstr.i_jump(label: label) => {
            stage1_codegen_line(out, "  goto L" + string(label) + ";")
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            let s = p.src
            if stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, s)) == 3 then {
                stage1_codegen_line(out, "  if (!tb[" + string(s) + "]) goto L" + string(p.label) + ";")
            } else {
                stage1_codegen_line(out, "  if (!x_bool_req(" + stage1_codegen_slot_boxed(kinds, s) + ", \"condition must be a boolean\")) goto L" + string(p.label) + ";")
            }
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            let s = p.src
            if stage1_codegen_kind_code(stage1_codegen_kind_at(kinds, s)) == 3 then {
                stage1_codegen_line(out, "  if (tb[" + string(s) + "]) goto L" + string(p.label) + ";")
            } else {
                stage1_codegen_line(out, "  if (x_bool_req(" + stage1_codegen_slot_boxed(kinds, s) + ", \"condition must be a boolean\")) goto L" + string(p.label) + ";")
            }
        }
        Stage1XirInstr.i_return(value: value) => {
            let mutable restore = ""
            if has_frame then {
                restore = "x_frames = fr.prev; "
            } else {
                restore = ""
            }
            when value is {
                Option.none => {
                    if stage1_codegen_kind_code(ret_kind) == 0 then {
                        stage1_codegen_line(out, "  {{ " + restore + "return XV_UNIT; }}")
                    } else {
                        stage1_codegen_line(out, "  x_panic(\"function reached its end without returning a value\");")
                    }
                }
                Option.some(value: slot) => {
                    let e = stage1_codegen_convert_slot(kinds, slot, ret_kind)
                    if has_frame then {
                        stage1_codegen_line(out, "  {{ " + stage1_codegen_c_type_of_kind(ret_kind) + " x_ret = " + e + "; x_frames = fr.prev; return x_ret; }}")
                    } else {
                        stage1_codegen_line(out, "  return " + e + ";")
                    }
                }
            }
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            let idx = stage1_codegen_closure_func_index(st, p.name)
            if p.captures.length() == 0 then {
                stage1_codegen_assign_xval(out, kinds, p.dst, "x_make_closure(&x_desc_" + string(idx) + ", 0, NULL)")
            } else {
                let mutable exprs: [string] = []
                let mutable i = 0
                while i < p.captures.length() {
                    exprs.push(stage1_codegen_slot_boxed(kinds, p.captures[i]))
                    i += 1
                }
                let arr = stage1_codegen_rooted_open(out, exprs)
                stage1_codegen_assign_xval(out, kinds, p.dst, "x_make_closure(&x_desc_" + string(idx) + ", " + string(p.captures.length()) + ", " + arr + ")")
                stage1_codegen_rooted_close(out, exprs)
            }
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.fn))
            let mutable i = 0
            while i < p.args.length() {
                exprs.push(stage1_codegen_slot_boxed(kinds, p.args[i].slot))
                i += 1
            }
            let nargs = p.args.length()
            let arr = stage1_codegen_rooted_open(out, exprs)
            let mutable args_ptr = ""
            if nargs == 0 then {
                args_ptr = "NULL"
            } else {
                args_ptr = arr + " + 1"
            }
            let mutable has_named = false
            i = 0
            while i < p.args.length() {
                when p.args[i].arg_name is {
                    Option.some(value: _name) => { has_named = true }
                    Option.none => { }
                }
                i += 1
            }
            let mutable names_ptr = "NULL"
            if has_named then {
                let mutable items: [string] = []
                i = 0
                while i < p.args.length() {
                    when p.args[i].arg_name is {
                        Option.some(value: name) => { items.push(stage1_codegen_c_string_literal(name)) }
                        Option.none => { items.push("NULL") }
                    }
                    i += 1
                }
                names_ptr = "(const char *const[]){{ " + stage1_codegen_join_strings(items, ", ") + " }}"
            }
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_call_closure(" + arr + "[0], " + string(nargs) + ", " + args_ptr + ", " + names_ptr + ")")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.init))
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_box_new(" + arr + "[0])")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_box_get(" + stage1_codegen_slot_boxed(kinds, p.box) + ")")
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            stage1_codegen_line(out, "  x_box_set(" + stage1_codegen_slot_boxed(kinds, p.box) + ", " + stage1_codegen_slot_boxed(kinds, p.value) + ");")
        }
        Stage1XirInstr.i_channel_new(dst: dst) => {
            stage1_codegen_assign_xval(out, kinds, dst, "x_channel_new()")
        }
        Stage1XirInstr.i_channel_send(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.channel))
            exprs.push(stage1_codegen_slot_boxed(kinds, p.value))
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_line(out, "  (void)x_channel_send(" + arr + "[0], " + arr + "[1]);")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            let mutable exprs: [string] = []
            exprs.push(stage1_codegen_slot_boxed(kinds, p.channel))
            let arr = stage1_codegen_rooted_open(out, exprs)
            stage1_codegen_assign_xval(out, kinds, p.dst, "x_channel_receive(" + arr + "[0])")
            stage1_codegen_rooted_close(out, exprs)
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            stage1_codegen_line(out, "  x_set_throw(" + stage1_codegen_slot_boxed(kinds, src) + ");")
        }
        Stage1XirInstr.i_clear_throw => {
            stage1_codegen_line(out, "  x_clear_throw();")
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            stage1_codegen_assign_xval(out, kinds, dst, "x_get_throw()")
        }
        Stage1XirInstr.i_jump_if_throw(label: label) => {
            if st.program_may_throw then {
                stage1_codegen_line(out, "  if (x_has_throw()) goto L" + string(label) + ";")
            }
        }
        Stage1XirInstr.i_throw(src: src) => {
            let mutable restore = ""
            if has_frame then {
                restore = "x_frames = fr.prev; "
            } else {
                restore = ""
            }
            let zero = stage1_codegen_zero_value(ret_kind)
            stage1_codegen_line(out, "  {{ x_set_throw(" + stage1_codegen_slot_boxed(kinds, src) + "); " + restore + "return " + zero + "; }}")
        }
        Stage1XirInstr.i_rethrow => {
            let mutable restore = ""
            if has_frame then {
                restore = "x_frames = fr.prev; "
            } else {
                restore = ""
            }
            let zero = stage1_codegen_zero_value(ret_kind)
            stage1_codegen_line(out, "  {{ " + restore + "return " + zero + "; }}")
        }
        Stage1XirInstr.i_fail(message: message) => {
            stage1_codegen_line(out, "  x_panic(" + stage1_codegen_c_string_literal(message) + ");")
        }
        Stage1XirInstr.i_nop => {
            stage1_codegen_line(out, "  ;")
        }
    }
    if field_slots.count > 0 then {
        let mutable i = 0
        while i < xdefs.length() {
            let slot = xdefs[i]
            when stage1_codegen_cached_tid(field_slots, slot) is {
                Option.some(value: _tid) => {
                    stage1_codegen_line(out, "  xrc_" + string(slot) + " = NULL;")
                }
                Option.none => { }
            }
            i += 1
        }
    }
    if st.list_slots.length() > 0 then {
        let mutable inv_parts: [string] = []
        let mutable i = 0
        while i < xdefs.length() {
            let slot = xdefs[i]
            if stage1_codegen_list_contains_int(st.list_slots, slot) then {
                inv_parts.push("xlc_p_" + string(slot) + " = NULL;")
            }
            i += 1
        }
        let inv_defs = stage1_codegen_join_strings(inv_parts, " ")
        if inv_defs != "" then {
            stage1_codegen_line(out, "  " + inv_defs)
        }
        if stage1_codegen_instr_invalidates_lists(instr, st.mutators) then {
            stage1_codegen_line(out, "  " + all_list_inv)
        }
    }
    let mutable di = 0
    while di < dead_after.length() {
        stage1_codegen_line(out, "  t[" + string(dead_after[di]) + "] = 0;")
        di += 1
    }
}

function stage1_codegen_zero_value(kind: Stage1XirScalarKind) -> string {
    let code = stage1_codegen_kind_code(kind)
    if code == 1 then {
        return "0"
    }
    if code == 2 then {
        return "0.0"
    }
    if code == 3 then {
        return "false"
    }
    if code == 4 then {
        return "0U"
    }
    return "XV_UNIT"
}

// ---------------------------------------------------------------- emit_program

function stage1_codegen_emit_program(prog: Stage1XirProgram) -> string {
    let mutable out = new_string_builder()
    out.append("/* Generated by the X compiler (OCaml frontend -> XIR -> C23 backend). */\n")
    out.append(STAGE1_RUNTIME_C)
    out.append(STAGE1_UNICODE_DATA)
    out.append("\n/* ---- type metadata ---- */\n")
    out.append(stage1_codegen_emit_metadata(prog))
    if prog.global_asm.length() != 0 then {
        out.append("\n/* ---- module-level global asm ---- */\n")
        let mutable gi = 0
        while gi < prog.global_asm.length() {
            stage1_codegen_line(out, "__asm__(" + stage1_codegen_c_string_literal(prog.global_asm[gi]) + ");")
            gi += 1
        }
        stage1_codegen_line(out, "")
    }
    let analysis = stage1_codegen_analyze_program(prog)
    let mutable st = Stage1CodegenState(
        functions: prog.functions,
        globals: prog.globals,
        global_kinds: prog.global_kinds,
        lit_counter: 0,
        const_globals: analysis.const_globals,
        const_string_globals: analysis.const_string_globals,
        program_may_throw: analysis.program_may_throw,
        str_alias: [],
        list_slots: [],
        mutators: stage1_codegen_compute_mutators(prog))
    let nglobals = prog.globals.length()
    let mutable nglobals_max = nglobals
    if nglobals_max < 1 then {
        nglobals_max = 1
    }
    stage1_codegen_line(out, "static XVal x_user_globals[" + string(nglobals_max) + "];")
    if nglobals > 0 then {
        stage1_codegen_line(out, "static int64_t x_user_gint[" + string(nglobals) + "];")
        stage1_codegen_line(out, "static double x_user_gfloat[" + string(nglobals) + "];")
        stage1_codegen_line(out, "static bool x_user_gbool[" + string(nglobals) + "];")
        stage1_codegen_line(out, "static uint32_t x_user_gchar[" + string(nglobals) + "];")
    }
    let mutable cgi = 0
    while cgi < prog.globals.length() {
        when stage1_codegen_find_global_const(analysis.const_globals, cgi) is {
            Option.some(value: gc) => {
                let sgi = string(cgi)
                when gc.value is {
                    Stage1CodegenConstScalar.cs_int(value: iv) => {
                        stage1_codegen_line(out, "static const int64_t x_gconst_i_" + sgi + " = " + stage1_codegen_c_int64(iv) + ";")
                    }
                    Stage1CodegenConstScalar.cs_float(bits: fb) => {
                        stage1_codegen_line(out, "static const uint64_t x_gconst_f_" + sgi + " = UINT64_C(0x" + stage1_codegen_int64_hex(fb) + ");")
                    }
                    Stage1CodegenConstScalar.cs_bool(value: bv) => {
                        stage1_codegen_line(out, "static const bool x_gconst_b_" + sgi + " = " + stage1_codegen_bool_text(bv) + ";")
                    }
                    Stage1CodegenConstScalar.cs_char(value: cv) => {
                        stage1_codegen_line(out, "static const uint32_t x_gconst_c_" + sgi + " = " + string(cv) + "U;")
                    }
                    Stage1CodegenConstScalar.cs_str(text: txt) => {
                        let data = bytes.from_string(txt)
                        let n = bytes.length(data)
                        if n == 0 then {
                            stage1_codegen_line(out, "static const unsigned char x_gconst_s_" + sgi + "[1] = {{0}};")
                        } else {
                            let hex = "0123456789abcdef"
                            let mutable bs = new_string_builder()
                            let mutable bi = 0
                            while bi < n {
                                if bi > 0 then { bs.append_char(',') }
                                bs.append("0x")
                                let byte_value = stage1_codegen_byte_at(data, bi)
                                bs.append_char(hex[(byte_value >> 4) & 15])
                                bs.append_char(hex[byte_value & 15])
                                bi += 1
                            }
                            stage1_codegen_line(out, "static const unsigned char x_gconst_s_" + sgi + "[" + string(n) + "] = {{ " + bs.to_string() + " }};")
                        }
                    }
                    _ => { }
                }
            }
            Option.none => { }
        }
        cgi += 1
    }
    stage1_codegen_line(out, "")
    // prototypes
    let mutable i = 0
    while i < prog.functions.length() {
        let f = prog.functions[i]
        let mutable params = "void"
        if f.xparams.length() != 0 then {
            let mutable parts: [string] = []
            let mutable j = 0
            while j < f.xparams.length() {
                parts.push(stage1_codegen_c_type_of_kind(stage1_codegen_kind_at(f.xslot_kinds, f.xparams[j])))
                j += 1
            }
            params = stage1_codegen_join_strings(parts, ", ")
        }
        if f.xnaked then {
            stage1_codegen_line(out, "static __attribute__((naked,noinline)) " + stage1_codegen_c_type_of_kind(f.xret_kind) + " x_fn_" + string(i) + "(" + params + ");")
        } else {
            stage1_codegen_line(out, "static " + stage1_codegen_c_type_of_kind(f.xret_kind) + " x_fn_" + string(i) + "(" + params + ");")
        }
        i += 1
    }
    stage1_codegen_line(out, "")
    // closure wrapper descriptors
    i = 0
    while i < prog.functions.length() {
        let f = prog.functions[i]
        let nuser = f.xparams.length() - f.xcapture_count
        if nuser > 0 then {
            let mutable names: [string] = []
            let mutable j = 0
            while j < f.xparam_names.length() {
                names.push(stage1_codegen_c_string_literal(f.xparam_names[j]))
                j += 1
            }
            if names.length() != nuser then {
                names = []
                j = 0
                while j < nuser {
                    names.push(stage1_codegen_c_string_literal("arg" + string(j)))
                    j += 1
                }
            }
            stage1_codegen_line(out, "static const char *const x_param_names_" + string(i) + "[] = {{ " + stage1_codegen_join_strings(names, ", ") + " }};")
        }
        stage1_codegen_line(out, "static XVal x_wrap_" + string(i) + "(XVal *xcap, int x_nargs, const XVal *x_args);")
        let mutable pnames = ""
        if nuser > 0 then {
            pnames = "x_param_names_" + string(i)
        } else {
            pnames = "NULL"
        }
        stage1_codegen_line(out, "static const XClosureDesc x_desc_" + string(i) + " = {{ x_wrap_" + string(i) + ", " + string(nuser) + ", " + string(f.xcapture_count) + ", " + pnames + " }};")
        i += 1
    }
    stage1_codegen_line(out, "")
    st.lit_counter = 0
    // init program
    stage1_codegen_line(out, "static void x_init_program(void) {{")
    let mutable init_n = prog.init_slots
    if init_n < 1 then {
        init_n = 1
    }
    let init_n_text = string(init_n)
    stage1_codegen_line(out, "  XVal t[" + init_n_text + "] = {{0}};")
    stage1_codegen_line(out, "  XFrame fr; fr.slots = t; fr.n = " + init_n_text + "; fr.prev = x_frames; x_frames = &fr;")
    let mutable init_kinds: [Stage1XirScalarKind] = []
    let mutable k = 0
    while k < init_n {
        init_kinds.push(Stage1XirScalarKind.sk_unknown)
        k += 1
    }
    stage1_codegen_emit_cache_decls(out, init_kinds, prog.init_body, st.mutators)
    st.str_alias = []
    st.list_slots = stage1_codegen_list_cache_slots_for(init_kinds, prog.init_body, st.mutators)
    let mutable init_field_slots = stage1_codegen_field_table_new()
    i = 0
    while i < prog.init_body.length() {
        stage1_codegen_emit_instr(st, out, init_kinds, Stage1XirScalarKind.sk_unknown, true, init_field_slots, [], prog.init_body[i])
        i += 1
    }
    stage1_codegen_line(out, "  x_frames = fr.prev;")
    stage1_codegen_line(out, "}}")
    stage1_codegen_line(out, "")
    // functions
    i = 0
    while i < prog.functions.length() {
        let f = prog.functions[i]
        let mutable params = "void"
        if f.xparams.length() != 0 then {
            let mutable parts: [string] = []
            let mutable j = 0
            while j < f.xparams.length() {
                parts.push(stage1_codegen_c_type_of_kind(stage1_codegen_kind_at(f.xslot_kinds, f.xparams[j])) + " a" + string(j))
                j += 1
            }
            params = stage1_codegen_join_strings(parts, ", ")
        }
        if f.xnaked then {
            stage1_codegen_line(out, "static __attribute__((naked,noinline)) " + stage1_codegen_c_type_of_kind(f.xret_kind) + " x_fn_" + string(i) + "(" + params + ") {{")
            let mutable j = 0
            while j < f.xbody.length() {
                when f.xbody[j] is {
                    Stage1XirInstr.i_inline_asm(payload: p) => {
                        if p.outputs.length() == 0 and p.inputs.length() == 0 and p.clobbers.length() == 0 then {
                            stage1_codegen_line(out, "  __asm__(" + stage1_codegen_c_string_literal(p.template) + ");")
                        } else {
                            stage1_codegen_fail("inline asm with operands is not allowed in a naked function")
                        }
                    }
                    _ => { }
                }
                j += 1
            }
            stage1_codegen_line(out, "}}")
            stage1_codegen_line(out, "")
        } else {
            let mutable n = f.xnslots
            if n < 1 then {
                n = 1
            }
            let mutable has_boxed = false
            let mutable j = 0
            while j < f.xslot_kinds.length() {
                if stage1_codegen_kind_code(f.xslot_kinds[j]) == 0 then {
                    has_boxed = true
                }
                j += 1
            }
            stage1_codegen_line(out, "static " + stage1_codegen_c_type_of_kind(f.xret_kind) + " x_fn_" + string(i) + "(" + params + ") {{")
            stage1_codegen_line(out, "  int64_t ti[" + string(n) + "]; double tf[" + string(n) + "]; bool tb[" + string(n) + "]; uint32_t tc[" + string(n) + "];")
            if has_boxed then {
                stage1_codegen_line(out, "  XVal t[" + string(n) + "] = {{0}};")
                stage1_codegen_line(out, "  XFrame fr; fr.slots = t; fr.n = " + string(n) + "; fr.prev = x_frames; x_frames = &fr;")
            }
            let field_slots = stage1_codegen_typed_field_object_slots(f.xbody)
            let mutable b = 0
            while b < field_slots.buckets.length() {
                let bucket = field_slots.buckets[b]
                let mutable e = 0
                while e < bucket.length() {
                    when bucket[e].tid is {
                        Option.some(value: _tid) => {
                            stage1_codegen_line(out, "  XObj *xrc_" + string(bucket[e].slot) + " = NULL;")
                        }
                        Option.none => { }
                    }
                    e += 1
                }
                b += 1
            }
            stage1_codegen_emit_cache_decls(out, f.xslot_kinds, f.xbody, st.mutators)
            st.str_alias = []
            st.list_slots = stage1_codegen_list_cache_slots_for(f.xslot_kinds, f.xbody, st.mutators)
            j = 0
            while j < f.xparams.length() {
                let slot = f.xparams[j]
                let pk = stage1_codegen_kind_at(f.xslot_kinds, slot)
                stage1_codegen_line(out, "  " + stage1_codegen_storage_of(pk, slot) + " = a" + string(j) + ";")
                j += 1
            }
            let dead_after = stage1_codegen_compute_dead_after(f)
            let mutable idx = 0
            while idx < f.xbody.length() {
                let mutable da: [integer] = []
                if idx < dead_after.length() then {
                    da = dead_after[idx]
                }
                stage1_codegen_emit_instr(st, out, f.xslot_kinds, f.xret_kind, has_boxed, field_slots, da, f.xbody[idx])
                idx += 1
            }
            if has_boxed then {
                stage1_codegen_line(out, "  x_frames = fr.prev;")
            }
            stage1_codegen_line(out, "  x_panic(\"function reached its end without returning a value\");")
            stage1_codegen_line(out, "}}")
            stage1_codegen_line(out, "")
        }
        i += 1
    }
    // closure wrappers
    i = 0
    while i < prog.functions.length() {
        let f = prog.functions[i]
        stage1_codegen_line(out, "static XVal x_wrap_" + string(i) + "(XVal *xcap, int x_nargs, const XVal *x_args) {{")
        stage1_codegen_line(out, "  (void)x_nargs;")
        let mutable args: [string] = []
        let mutable idx = 0
        while idx < f.xparams.length() {
            let slot = f.xparams[idx]
            let pk = stage1_codegen_kind_at(f.xslot_kinds, slot)
            let mutable src = ""
            if idx < f.xcapture_count then {
                src = "xcap[" + string(idx) + "]"
            } else {
                src = "x_args[" + string(idx - f.xcapture_count) + "]"
            }
            if stage1_codegen_kind_code(pk) == 0 then {
                args.push(src)
            } else {
                args.push(stage1_codegen_unbox_expr_of_kind(pk, src))
            }
            idx += 1
        }
        let call = "x_fn_" + string(i) + "(" + stage1_codegen_join_strings(args, ", ") + ")"
        let mutable ret_expr = ""
        if stage1_codegen_kind_code(f.xret_kind) == 0 then {
            ret_expr = call
        } else {
            ret_expr = stage1_codegen_boxed_expr_of_kind(f.xret_kind, call)
        }
        stage1_codegen_line(out, "  return " + ret_expr + ";")
        stage1_codegen_line(out, "}}")
        stage1_codegen_line(out, "")
        i += 1
    }
    // main
    let main_cname = stage1_codegen_c_name_of_func(st, prog.main_name)
    stage1_codegen_line(out, "int main(int argc, char **argv) {{")
    stage1_codegen_line(out, "#ifdef _WIN32")
    stage1_codegen_line(out, "  _setmode(_fileno(stdout), _O_BINARY);")
    stage1_codegen_line(out, "  _setmode(_fileno(stdin), _O_BINARY);")
    stage1_codegen_line(out, "#endif")
    stage1_codegen_line(out, "  x_set_args(argc, argv);")
    stage1_codegen_line(out, "  x_rt_start_main();")
    stage1_codegen_line(out, "  for (int i = 0; i < " + string(nglobals) + "; i++) x_user_globals[i] = XV_UNIT;")
    stage1_codegen_line(out, "  x_register_globals(x_user_globals, " + string(nglobals) + ");")
    stage1_codegen_line(out, "  x_init_program();")
    stage1_codegen_line(out, "  (void)" + main_cname + "();")
    if st.program_may_throw then {
        stage1_codegen_line(out, "  if (x_has_throw()) x_unhandled_throw();")
    }
    stage1_codegen_line(out, "  fflush(stdout);")
    stage1_codegen_line(out, "  x_rt_stop_main();")
    stage1_codegen_line(out, "  return 0;")
    stage1_codegen_line(out, "}}")
    return out.to_string()
}
