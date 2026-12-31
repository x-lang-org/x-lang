// X stage1 LLVM full-program backend: uniform XVal lowering.
//
// The scalar/string/record prototype in stage1_emit_llvm handles small
// programs with static provenance tracking.  Full self-hosting programs such
// as stage1_main.x use generic choices/maps/lists and the complete runtime
// surface, so this module lowers every XIR slot as a NaN-boxed 64-bit XVal and
// calls the pure-X runtime helpers embedded as LLVM IR text in
// stage1_llvm_runtime_ir.  No C code is generated: the emitted module is pure
// LLVM IR plus the frozen XVal runtime IR.

module stage1_emit_llvm_xval

import bytes
import filesystem
import maps
import os
import path
import strings
import stage1_xir

constant XVAL_UNIT_DEC = "-1125899906842624"
constant XVAL_NONE_DEC = "-844424930131968"

function xval_try_read(path_text: string) -> string {
    when filesystem.read_text(path_text) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: _e) => { return "" }
    }
    return ""
}

function xval_push_runtime_candidates(mutable candidates: [string], dir: string) {
    if dir.length() == 0 then { return }
    candidates.push(path.join([dir, "stage1_llvm_runtime_ir.ll"]))
    candidates.push(path.join([dir, "src", "stage1_llvm_runtime_ir.ll"]))
    candidates.push(path.join([dir, "compiler", "stage1", "src", "stage1_llvm_runtime_ir.ll"]))
}

function xval_push_runtime_ancestors(mutable candidates: [string], start_dir: string) {
    if start_dir.length() == 0 then { return }
    let mutable current = start_dir
    let mutable remaining = 16
    let mutable running = true
    while running and remaining >= 0 {
        xval_push_runtime_candidates(candidates, current)
        if current.length() <= 3 then {
            running = false
        } else {
            let parent = path.directory_name(current)
            if parent == current or parent == "." or parent == "" then {
                running = false
            } else {
                current = parent
                remaining -= 1
            }
        }
    }
}

function xval_runtime_ir_path() -> string {
    let mutable candidates: [string] = []
    when os.environment("X_LLVM_RUNTIME_IR") is {
        Option.some(value: raw) => {
            if raw.length() > 0 then { candidates.push(raw) }
        }
        Option.none => { }
    }
    when os.environment("X_STDLIB") is {
        Option.some(value: dir) => {
            xval_push_runtime_candidates(candidates, dir)
            xval_push_runtime_ancestors(candidates, dir)
        }
        Option.none => { }
    }
    xval_push_runtime_ancestors(candidates, "compiler/stage1/src")
    when os.current_directory() is {
        Result.ok(value: dir) => {
            xval_push_runtime_candidates(candidates, dir)
            xval_push_runtime_ancestors(candidates, dir)
        }
        Result.error(problem: _e) => { }
    }
    when os.executable_path() is {
        Result.ok(value: exe) => {
            let dir = path.directory_name(exe)
            xval_push_runtime_candidates(candidates, dir)
            xval_push_runtime_ancestors(candidates, dir)
        }
        Result.error(problem: _e) => { }
    }
    let mutable i = 0
    while i < candidates.length() {
        if filesystem.exists(candidates[i]) then { return candidates[i] }
        i += 1
    }
    return ""
}

record Stage1EmitLlvmXvalState {
    strings: {string: integer},
    string_values: [string],
    string_lengths: [integer],
    func_map: {string: integer},
    global_map: {string: integer},
    closure_targets: [integer],
    naked_funcs: [boolean],
    next_temp: integer,
    next_block: integer,
    need_label: boolean,
    need_frames: boolean,
}

function xval_new_state(
    func_map: {string: integer},
    global_map: {string: integer},
    closure_targets: [integer],
    naked_funcs: [boolean]) -> Stage1EmitLlvmXvalState {
    return Stage1EmitLlvmXvalState(
        strings: {},
        string_values: [],
        string_lengths: [],
        func_map: func_map,
        global_map: global_map,
        closure_targets: closure_targets,
        naked_funcs: naked_funcs,
        next_temp: 0,
        next_block: 0,
        need_label: false,
        need_frames: false)
}

function xval_program_needs_frames(prog: Stage1XirProgram) -> boolean {
    let mutable fi = 0
    while fi <= prog.functions.length() {
        let mutable body: [Stage1XirInstr] = prog.init_body
        if fi < prog.functions.length() then { body = prog.functions[fi].xbody }
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_builtin(payload: p) => {
                    if strings.starts_with(p.name, "_runtime_backtrace_") or strings.starts_with(p.name, "_runtime_profile_") then {
                        return true
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    return false
}

function xval_fresh_temp(mutable st: Stage1EmitLlvmXvalState) -> string {
    let name = "%t" + string(st.next_temp)
    st.next_temp += 1
    return name
}

function xval_fresh_block(mutable st: Stage1EmitLlvmXvalState) -> string {
    let name = "Lf" + string(st.next_block)
    st.next_block += 1
    return name
}

function xval_intern(mutable st: Stage1EmitLlvmXvalState, text: string) -> integer {
    when maps.get(st.strings, text) is {
        Option.some(value: idx) => { return idx }
        Option.none => { }
    }
    let idx = st.string_values.length()
    let data = bytes.from_string(text)
    maps.set(st.strings, text, idx)
    st.string_values.push(text)
    st.string_lengths.push(bytes.length(data))
    return idx
}

function xval_str_ptr(idx: integer) -> string {
    return "@x_s_" + string(idx)
}

function xval_escape_c(data: Bytes) -> string {
    let hex = "0123456789abcdef"
    let n = bytes.length(data)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < n {
        let b = bytes.at(data, i)
        if b == 34 then {
            out.append("\\22")
        } else if b == 92 then {
            out.append("\\5c")
        } else if b == 96 then {
            out.append("\\60")
        } else if b >= 32 and b < 127 then {
            out.append_char(b as character)
        } else {
            out.append("\\")
            out.append_char(hex[(b >> 4) & 15])
            out.append_char(hex[b & 15])
        }
        i += 1
    }
    return out.to_string()
}

function xval_emit_string_globals(mutable out: StringBuilder, st: Stage1EmitLlvmXvalState) {
    let mutable i = 0
    while i < st.string_values.length() {
        let text = st.string_values[i]
        let data = bytes.from_string(text)
        let n = bytes.length(data)
        out.append("@x_s_")
        out.append(string(i))
        out.append(" = private unnamed_addr constant [")
        out.append(string(n + 1))
        out.append(" x i8] ")
        if n == 0 then {
            out.append("zeroinitializer")
        } else {
            out.append("c\"")
            out.append(xval_escape_c(data))
            out.append("\\00\"")
        }
        out.append(", align 1\n")
        i += 1
    }
    out.append("\n")
}

function xval_slot_addr(mutable out: StringBuilder, mutable st: Stage1EmitLlvmXvalState, slot: integer) -> string {
    let p = xval_fresh_temp(st)
    out.append("  ")
    out.append(p)
    out.append(" = getelementptr i64, ptr %slots, i64 ")
    out.append(string(slot))
    out.append("\n")
    return p
}

function xval_load_slot(mutable out: StringBuilder, mutable st: Stage1EmitLlvmXvalState, slot: integer) -> string {
    let p = xval_slot_addr(out, st, slot)
    let v = xval_fresh_temp(st)
    out.append("  ")
    out.append(v)
    out.append(" = load i64, ptr ")
    out.append(p)
    out.append("\n")
    return v
}

function xval_store_slot(mutable out: StringBuilder, mutable st: Stage1EmitLlvmXvalState, slot: integer, value: string) {
    let p = xval_slot_addr(out, st, slot)
    out.append("  store i64 ")
    out.append(value)
    out.append(", ptr ")
    out.append(p)
    out.append("\n")
}

function xval_scratch_addr(mutable out: StringBuilder, mutable st: Stage1EmitLlvmXvalState, base: integer) -> string {
    if base == 0 then {
        return "%scratch"
    }
    let p = xval_fresh_temp(st)
    out.append("  ")
    out.append(p)
    out.append(" = getelementptr i64, ptr %scratch, i64 ")
    out.append(string(base))
    out.append("\n")
    return p
}

function xval_store_scratch(mutable out: StringBuilder, mutable st: Stage1EmitLlvmXvalState, idx: integer, value: string) {
    let p = xval_fresh_temp(st)
    out.append("  ")
    out.append(p)
    out.append(" = getelementptr i64, ptr %scratch, i64 ")
    out.append(string(idx))
    out.append("\n")
    out.append("  store i64 ")
    out.append(value)
    out.append(", ptr ")
    out.append(p)
    out.append("\n")
}

function xval_fill_scratch_slots(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    slots: [integer],
    base: integer) {
    let mutable i = 0
    while i < slots.length() {
        let v = xval_load_slot(out, st, slots[i])
        xval_store_scratch(out, st, base + i, v)
        i += 1
    }
}

function xval_call_i64_typed(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    fn_name: string,
    args: [string]) -> string {
    let t = xval_fresh_temp(st)
    out.append("  ")
    out.append(t)
    out.append(" = call i64 @")
    out.append(fn_name)
    out.append("(")
    let mutable i = 0
    while i < args.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(args[i])
        i += 1
    }
    out.append(")\n")
    return t
}

function xval_call_void_typed(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    fn_name: string,
    args: [string]) {
    out.append("  call void @")
    out.append(fn_name)
    out.append("(")
    let mutable i = 0
    while i < args.length() {
        if i > 0 then {
            out.append(", ")
        }
        out.append(args[i])
        i += 1
    }
    out.append(")\n")
}

function xval_slot_i64(mutable out: StringBuilder, mutable st: Stage1EmitLlvmXvalState, slot: integer) -> string {
    return "i64 " + xval_load_slot(out, st, slot)
}

function xval_load_args(mutable out: StringBuilder, mutable st: Stage1EmitLlvmXvalState, slots: [integer]) -> [string] {
    let mutable vals: [string] = []
    let mutable i = 0
    while i < slots.length() {
        vals.push(xval_load_slot(out, st, slots[i]))
        i += 1
    }
    return vals
}

function xval_typed_i64_args(vals: [string]) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < vals.length() {
        out.push("i64 " + vals[i])
        i += 1
    }
    return out
}

function xval_builtin_arg(vals: [string], idx: integer) -> string {
    if idx >= 0 and idx < vals.length() then {
        return "i64 " + vals[idx]
    }
    return "i64 " + XVAL_UNIT_DEC
}

function xval_unop_name(op: string) -> string {
    if op == "not" then { return "x_not" }
    if op == "-" then { return "x_neg" }
    if op == "+" then { return "x_pos" }
    if op == "~" then { return "x_bitnot" }
    return "x_pos"
}

function xval_binop_name(op: string) -> string {
    if op == "+" then { return "x_add" }
    if op == "-" then { return "x_sub" }
    if op == "*" then { return "x_mul" }
    if op == "/" then { return "x_div" }
    if op == "%" then { return "x_mod" }
    if op == "==" then { return "x_eq" }
    if op == "!=" then { return "x_ne" }
    if op == "<" then { return "x_lt" }
    if op == "<=" then { return "x_le" }
    if op == ">" then { return "x_gt" }
    if op == ">=" then { return "x_ge" }
    if op == "&" then { return "x_bitand" }
    if op == "|" then { return "x_bitor" }
    if op == "^" then { return "x_bitxor" }
    if op == "<<" then { return "x_shl" }
    if op == ">>" then { return "x_shr" }
    if op == "in" then { return "x_in_op" }
    if op == "and" then { return "x_bool_and" }
    if op == "or" then { return "x_bool_or" }
    return "x_add"
}

function xval_method_code(name: string) -> integer {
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

function xval_typetest_code(ty: Stage1XirTypetest) -> integer {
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

function xval_typetest_tid(ty: Stage1XirTypetest) -> integer {
    when ty is {
        Stage1XirTypetest.tt_record(id: record_id) => { return record_id }
        Stage1XirTypetest.tt_choice(id: choice_id) => { return choice_id }
        _ => { return 0 }
    }
    return 0
}

function xval_scratch_need(instr: Stage1XirInstr) -> integer {
    when instr is {
        Stage1XirInstr.i_make_list(payload: p) => { return p.items.length() }
        Stage1XirInstr.i_make_map(payload: p) => { return p.entries.length() * 2 }
        Stage1XirInstr.i_make_tuple(payload: p) => { return p.items.length() }
        Stage1XirInstr.i_record_new(payload: p) => { return p.fields.length() }
        Stage1XirInstr.i_choice_new(payload: p) => { return p.fields.length() }
        Stage1XirInstr.i_call(payload: p) => { return p.args.length() }
        Stage1XirInstr.i_call_closure(payload: p) => { return p.args.length() }
        Stage1XirInstr.i_make_closure(payload: p) => { return p.captures.length() }
        Stage1XirInstr.i_method_call(payload: p) => { return p.args.length() }
        Stage1XirInstr.i_builtin(payload: p) => { return p.args.length() }
        Stage1XirInstr.i_typed_builder_append_char(payload: _p) => { return 1 }
        _ => { return 0 }
    }
    return 0
}

function xval_body_max_scratch(body: [Stage1XirInstr]) -> integer {
    let mutable mx = 1
    let mutable i = 0
    while i < body.length() {
        let n = xval_scratch_need(body[i])
        if n > mx then { mx = n }
        i += 1
    }
    return mx
}

function xval_append_quoted_string(mutable out: StringBuilder, text: string) {
    out.append("\"")
    out.append(xval_escape_c(bytes.from_string(text)))
    out.append("\"")
}

function xval_asm_template_convert(
    template: string,
    nouts: integer,
    nplus: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    let n = template.length()
    while i < n {
        let ch = template[i]
        if ch == '$' then {
            out.append("$$")
            i += 1
        } else if ch == '%' then {
            if i + 1 < n and template[i + 1] == '%' then {
                out.append("%")
                i += 2
            } else {
                let mutable j = i + 1
                let mutable mod = ""
                if j < n then {
                    let mc = template[j] as integer
                    let is_mod = mc == 107 or mc == 113 or mc == 98 or mc == 119 or mc == 104
                    if is_mod then {
                        mod = string(template[j])
                        j += 1
                    }
                }
                let mutable num = 0
                let mutable digits = 0
                while j < n {
                    let c = template[j] as integer
                    if c >= 48 and c <= 57 then {
                        num = num * 10 + (c - 48)
                        digits += 1
                        j += 1
                    } else {
                        break
                    }
                }
                if digits > 0 then {
                    let mutable mapped = num
                    if num >= nouts then {
                        mapped = num + nplus
                    }
                    if mod.length() > 0 then {
                        out.append("$")
                        out.append("{{")
                        out.append(string(mapped))
                        out.append(":")
                        out.append(mod)
                        out.append("}}")
                    } else {
                        out.append("$")
                        out.append(string(mapped))
                    }
                    i = j
                } else {
                    out.append("%")
                    i += 1
                }
            }
        } else {
            out.append(ch)
            i += 1
        }
    }
    return out.to_string()
}

function xval_unbox_asm_slot(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    slot: integer) -> string {
    let v = xval_load_slot(out, st, slot)
    let r = xval_call_i64_typed(out, st, "x_asm_unbox_int", ["i64 " + v])
    return r
}

function xval_emit_inline_asm(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    p: Stage1XirInlineAsm) {
    let nouts = p.outputs.length()
    let nins = p.inputs.length()
    let mutable nplus = 0
    let mutable oi = 0
    while oi < nouts {
        let op = p.outputs[oi].operand
        if op.length() > 0 and op[0] == '+' then { nplus += 1 }
        oi += 1
    }
    let tpl = xval_asm_template_convert(p.template, nouts, nplus)
    let mutable cons = new_string_builder()
    oi = 0
    while oi < nouts {
        if oi > 0 then { cons.append(",") }
        let op = p.outputs[oi].operand
        if op.length() > 0 and op[0] == '+' then {
            cons.append("=")
            cons.append(op[from 1 until op.length()])
        } else {
            cons.append(op)
        }
        oi += 1
    }
    oi = 0
    while oi < nouts {
        let op = p.outputs[oi].operand
        if op.length() > 0 and op[0] == '+' then {
            if cons.to_string().length() > 0 then { cons.append(",") }
            cons.append(string(oi))
        }
        oi += 1
    }
    let mutable ii = 0
    while ii < nins {
        if cons.to_string().length() > 0 then { cons.append(",") }
        cons.append(p.inputs[ii].operand)
        ii += 1
    }
    let mutable ci = 0
    while ci < p.clobbers.length() {
        if cons.to_string().length() > 0 then { cons.append(",") }
        let c = p.clobbers[ci]
        if c == "memory" then {
            cons.append("~{{memory}}")
        } else if c == "cc" then {
            cons.append("~{{dirflag}},~{{fpsr}},~{{flags}}")
        } else {
            cons.append("~{{")
            cons.append(c)
            cons.append("}}")
        }
        ci += 1
    }
    let mutable args = new_string_builder()
    let mutable need_arg = false
    oi = 0
    while oi < nouts {
        let op = p.outputs[oi].operand
        if op.length() > 0 and op[0] == '+' then {
            let raw = xval_unbox_asm_slot(out, st, p.outputs[oi].slot)
            if need_arg then { args.append(", ") }
            args.append("i64 ")
            args.append(raw)
            need_arg = true
        }
        oi += 1
    }
    ii = 0
    while ii < nins {
        let raw = xval_unbox_asm_slot(out, st, p.inputs[ii].slot)
        if need_arg then { args.append(", ") }
        args.append("i64 ")
        args.append(raw)
        need_arg = true
        ii += 1
    }
    let cons_text = cons.to_string()
    if nouts == 0 then {
        out.append("  call void asm sideeffect ")
        xval_append_quoted_string(out, tpl)
        out.append(", ")
        xval_append_quoted_string(out, cons_text)
        out.append("(")
        out.append(args.to_string())
        out.append(")\n")
    } else if nouts == 1 then {
        let r = xval_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 asm sideeffect ")
        xval_append_quoted_string(out, tpl)
        out.append(", ")
        xval_append_quoted_string(out, cons_text)
        out.append("(")
        out.append(args.to_string())
        out.append(")\n")
        let boxed = xval_call_i64_typed(out, st, "x_emit_box_int", ["i64 " + r])
        xval_store_slot(out, st, p.outputs[0].slot, boxed)
    } else {
        let resname = "%asmres_" + string(st.next_temp)
        st.next_temp += 1
        out.append("  ")
        out.append(resname)
        out.append(" = call {{")
        let mutable ti = 0
        while ti < nouts {
            if ti > 0 then { out.append(", ") }
            out.append("i64")
            ti += 1
        }
        out.append("}} asm sideeffect ")
        xval_append_quoted_string(out, tpl)
        out.append(", ")
        xval_append_quoted_string(out, cons_text)
        out.append("(")
        out.append(args.to_string())
        out.append(")\n")
        oi = 0
        while oi < nouts {
            let ex = xval_fresh_temp(st)
            out.append("  ")
            out.append(ex)
            out.append(" = extractvalue {{")
            let mutable ti2 = 0
            while ti2 < nouts {
                if ti2 > 0 then { out.append(", ") }
                out.append("i64")
                ti2 += 1
            }
            out.append("}} ")
            out.append(resname)
            out.append(", ")
            out.append(string(oi))
            out.append("\n")
            let boxed = xval_call_i64_typed(out, st, "x_emit_box_int", ["i64 " + ex])
            xval_store_slot(out, st, p.outputs[oi].slot, boxed)
            oi += 1
        }
    }
    xval_store_slot(out, st, p.dst, XVAL_UNIT_DEC)
}

function xval_builtin_call(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    p: Stage1XirBuiltin) -> string {
    let vals = xval_load_args(out, st, p.args)
    let nargs = vals.length()
    if p.name == "print" then {
        if nargs > 0 then {
            let mutable i = 0
            while i < nargs {
                xval_store_scratch(out, st, i, vals[i])
                i += 1
            }
            return xval_call_i64_typed(out, st, "x_builtin_print", ["i32 " + string(nargs), "ptr %scratch"])
        }
        return xval_call_i64_typed(out, st, "x_builtin_print", ["i32 0", "ptr null"])
    }
    if p.name == "write_string" then {
        return xval_call_i64_typed(out, st, "x_builtin_write_string", [xval_builtin_arg(vals, 0)])
    }
    if p.name == "length" or p.name == "strings.length" then {
        return xval_call_i64_typed(out, st, "x_builtin_length", [xval_builtin_arg(vals, 0)])
    }
    if p.name == "sqrt" then {
        return xval_call_i64_typed(out, st, "x_builtin_sqrt", [xval_builtin_arg(vals, 0)])
    }
    if p.name == "abs" then {
        return xval_call_i64_typed(out, st, "x_builtin_abs", [xval_builtin_arg(vals, 0)])
    }
    if p.name == "exit_program" or p.name == "exit" then {
        return xval_call_i64_typed(out, st, "x_builtin_exit", [xval_builtin_arg(vals, 0)])
    }
    if p.name == "new_string_builder" or p.name == "StringBuilder" then {
        return xval_call_i64_typed(out, st, "x_new_builder", [])
    }
    if p.name == "read_stdin_all" then {
        return xval_call_i64_typed(out, st, "x_builtin_read_stdin_all", [])
    }
    if p.name == "clock_seconds" then {
        return xval_call_i64_typed(out, st, "x_builtin_clock_seconds", [])
    }
    if p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" then {
        return xval_call_i64_typed(out, st, "x_builtin_format_fixed",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1)])
    }
    if p.name == "argument_integer" then {
        return xval_call_i64_typed(out, st, "x_builtin_argument_integer",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1)])
    }
    if p.name == "argument_string" then {
        return xval_call_i64_typed(out, st, "x_builtin_argument_string",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1)])
    }
    if p.name == "parse_integer" then {
        return xval_call_i64_typed(out, st, "x_builtin_parse_integer", [xval_builtin_arg(vals, 0)])
    }
    if p.name == "strings.pad_left" then {
        return xval_call_i64_typed(out, st, "x_builtin_pad_left",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1), xval_builtin_arg(vals, 2)])
    }
    if p.name == "strings.join" then {
        return xval_call_i64_typed(out, st, "x_builtin_join",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1)])
    }
    if p.name == "_runtime_fail" then {
        return xval_call_i64_typed(out, st, "x_builtin_fail", [xval_builtin_arg(vals, 0)])
    }
    if p.name == "_runtime_parse_float" then {
        return xval_call_i64_typed(out, st, "x_builtin_parse_float", [xval_builtin_arg(vals, 0)])
    }
    if p.name == "_runtime_format_scientific" then {
        return xval_call_i64_typed(out, st, "x_builtin_format_scientific",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1)])
    }
    if p.name == "_runtime_math_wrapping_add" then {
        return xval_call_i64_typed(out, st, "x_builtin_wrapping_add",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1)])
    }
    if p.name == "_runtime_math_wrapping_sub" then {
        return xval_call_i64_typed(out, st, "x_builtin_wrapping_sub",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1)])
    }
    if p.name == "_runtime_math_wrapping_mul" then {
        return xval_call_i64_typed(out, st, "x_builtin_wrapping_mul",
            [xval_builtin_arg(vals, 0), xval_builtin_arg(vals, 1)])
    }
    if p.name == "_runtime_math_wrapping_negate" then {
        return xval_call_i64_typed(out, st, "x_builtin_wrapping_negate",
            [xval_builtin_arg(vals, 0)])
    }
    if p.name.length() > 9 and p.name[from 0 until 9] == "_runtime_" then {
        let suffix = p.name[from 9 until p.name.length()]
        let fn_name = "x_builtin_" + suffix
        let mutable typed: [string] = []
        let mutable i = 0
        while i < vals.length() {
            typed.push("i64 " + vals[i])
            i += 1
        }
        return xval_call_i64_typed(out, st, fn_name, typed)
    }
    let t = xval_fresh_temp(st)
    out.append("  ")
    out.append(t)
    out.append(" = add i64 0, ")
    out.append(XVAL_UNIT_DEC)
    out.append("\n")
    return t
}

function xval_emit_instr(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    instr_index: integer,
    instr: Stage1XirInstr,
    is_init: boolean) {
    when instr is {
        Stage1XirInstr.i_label(label: label) => {
            if not st.need_label then {
                out.append("  br label %L")
                out.append(string(label))
                out.append("\n")
            }
            out.append("L")
            out.append(string(label))
            out.append(":\n")
            st.need_label = false
            return
        }
        _ => { }
    }
    if st.need_label then {
        let l = xval_fresh_block(st)
        out.append(l)
        out.append(":\n")
        st.need_label = false
    }
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            let v = xval_call_i64_typed(out, st, "x_emit_box_int", ["i64 " + string(p.value)])
            xval_store_slot(out, st, p.dst, v)
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            let v = xval_call_i64_typed(out, st, "x_double_from_bits", ["i64 " + string(p.bits)])
            xval_store_slot(out, st, p.dst, v)
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            let mutable b = "i1 false"
            if p.value then { b = "i1 true" }
            let v = xval_call_i64_typed(out, st, "x_bool", [b])
            xval_store_slot(out, st, p.dst, v)
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            let v = xval_call_i64_typed(out, st, "x_char", ["i32 " + string(p.value)])
            xval_store_slot(out, st, p.dst, v)
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            let idx = xval_intern(st, p.text)
            let len = st.string_lengths[idx]
            let v = xval_call_i64_typed(out, st, "x_make_string",
                ["ptr " + xval_str_ptr(idx), "i64 " + string(len)])
            xval_store_slot(out, st, p.dst, v)
        }
        Stage1XirInstr.i_const_unit(dst: dst) => {
            xval_store_slot(out, st, dst, XVAL_UNIT_DEC)
        }
        Stage1XirInstr.i_const_none(dst: dst) => {
            xval_store_slot(out, st, dst, XVAL_NONE_DEC)
        }
        Stage1XirInstr.i_move(payload: p) => {
            let v = xval_load_slot(out, st, p.src)
            xval_store_slot(out, st, p.dst, v)
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let v = xval_load_slot(out, st, p.src)
            let r = xval_call_i64_typed(out, st, xval_unop_name(p.op), ["i64 " + v])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let a = xval_load_slot(out, st, p.left)
            let b = xval_load_slot(out, st, p.right)
            let r = xval_call_i64_typed(out, st, xval_binop_name(p.op),
                ["i64 " + a, "i64 " + b])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_make_range(payload: p) => {
            let a = xval_load_slot(out, st, p.start)
            let b = xval_load_slot(out, st, p.stop)
            let mutable inc = "i32 0"
            if p.inclusive then { inc = "i32 1" }
            let r = xval_call_i64_typed(out, st, "x_make_range",
                ["i64 " + a, "i64 " + b, inc])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            let a = xval_load_slot(out, st, p.src)
            let r = xval_call_i64_typed(out, st, "x_is_type",
                ["i64 " + a, "i32 " + string(xval_typetest_code(p.ty)),
                 "i32 " + string(xval_typetest_tid(p.ty))])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            let a = xval_load_slot(out, st, p.src)
            let r = xval_call_i64_typed(out, st, "x_convert",
                ["i64 " + a, "i32 " + string(xval_typetest_code(p.ty)),
                 "i32 " + string(xval_typetest_tid(p.ty))])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            let a = xval_load_slot(out, st, p.src)
            let r = xval_call_i64_typed(out, st, "x_to_string_val", ["i64 " + a])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            let a = xval_load_slot(out, st, p.left)
            let b = xval_load_slot(out, st, p.right)
            let r = xval_call_i64_typed(out, st, "x_concat_strings",
                ["i64 " + a, "i64 " + b])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            let n = p.items.length()
            xval_fill_scratch_slots(out, st, p.items, 0)
            let mutable arr = "ptr null"
            if n > 0 then { arr = "ptr %scratch" }
            let r = xval_call_i64_typed(out, st, "x_make_list",
                ["i32 " + string(n), arr])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            let n = p.entries.length()
            let mutable keys: [integer] = []
            let mutable vals: [integer] = []
            let mutable i = 0
            while i < n {
                keys.push(p.entries[i].key)
                vals.push(p.entries[i].value)
                i += 1
            }
            xval_fill_scratch_slots(out, st, keys, 0)
            xval_fill_scratch_slots(out, st, vals, n)
            let r = xval_call_i64_typed(out, st, "x_make_map",
                ["i32 " + string(n), "ptr %scratch", "ptr " + xval_scratch_addr(out, st, n)])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            let n = p.items.length()
            xval_fill_scratch_slots(out, st, p.items, 0)
            let mutable arr = "ptr null"
            if n > 0 then { arr = "ptr %scratch" }
            let r = xval_call_i64_typed(out, st, "x_make_tuple",
                ["i32 " + string(n), arr])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let b = xval_load_slot(out, st, p.index)
            let r = xval_call_i64_typed(out, st, "x_index_get",
                ["i64 " + a, "i64 " + b])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let b = xval_load_slot(out, st, p.index)
            let c = xval_load_slot(out, st, p.value)
            xval_call_void_typed(out, st, "x_index_set",
                ["i64 " + a, "i64 " + b, "i64 " + c])
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let b = xval_load_slot(out, st, p.index)
            let r = xval_call_i64_typed(out, st, "x_index_get",
                ["i64 " + a, "i64 " + b])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let b = xval_load_slot(out, st, p.index)
            let c = xval_load_slot(out, st, p.value)
            xval_call_void_typed(out, st, "x_index_set",
                ["i64 " + a, "i64 " + b, "i64 " + c])
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let b = xval_load_slot(out, st, p.index)
            let r = xval_call_i64_typed(out, st, "x_index_get",
                ["i64 " + a, "i64 " + b])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let r = xval_call_i64_typed(out, st, "x_builtin_length", ["i64 " + a])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let r = xval_call_i64_typed(out, st, "x_method_call_id",
                ["i64 " + a, "i32 4", "i32 0", "ptr null"])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let c = xval_load_slot(out, st, p.value)
            xval_store_scratch(out, st, 0, c)
            let r = xval_call_i64_typed(out, st, "x_method_call_id",
                ["i64 " + a, "i32 8", "i32 1", "ptr %scratch"])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let r = xval_call_i64_typed(out, st, "x_method_call_id",
                ["i64 " + a, "i32 1", "i32 0", "ptr null"])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let mutable sv = XVAL_NONE_DEC
            when p.start is {
                Stage1XirSliceStart.start_slot(slot: s) => { sv = xval_load_slot(out, st, s) }
                Stage1XirSliceStart.start_none => { }
            }
            let mutable ev = XVAL_NONE_DEC
            let mutable sk = 0
            when p.stop is {
                Stage1XirSliceStop.stop_until(slot: s) => {
                    ev = xval_load_slot(out, st, s)
                    sk = 1
                }
                Stage1XirSliceStop.stop_through(slot: s) => {
                    ev = xval_load_slot(out, st, s)
                    sk = 2
                }
                Stage1XirSliceStop.stop_none => { }
            }
            let r = xval_call_i64_typed(out, st, "x_slice_get",
                ["i64 " + a, "i64 " + sv, "i64 " + ev, "i32 " + string(sk)])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let r = xval_call_i64_typed(out, st, "x_field_get",
                ["i64 " + a, "i32 " + string(p.index)])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let v = xval_load_slot(out, st, p.value)
            let r = xval_call_i64_typed(out, st, "x_field_set",
                ["i64 " + a, "i32 " + string(p.index), "i64 " + v])
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let ni = xval_intern(st, p.name)
            let r = xval_call_i64_typed(out, st, "x_typed_field_get",
                ["i64 " + a, "ptr " + xval_str_ptr(ni),
                 "i32 " + string(p.record_id), "i32 " + string(p.index)])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let v = xval_load_slot(out, st, p.value)
            let ni = xval_intern(st, p.name)
            let r = xval_call_i64_typed(out, st, "x_typed_field_set",
                ["i64 " + a, "ptr " + xval_str_ptr(ni),
                 "i32 " + string(p.record_id), "i32 " + string(p.index), "i64 " + v])
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let ni = xval_intern(st, p.name)
            let r = xval_call_i64_typed(out, st, "x_member_get",
                ["i64 " + a, "ptr " + xval_str_ptr(ni)])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let v = xval_load_slot(out, st, p.value)
            let ni = xval_intern(st, p.name)
            let r = xval_call_i64_typed(out, st, "x_member_set",
                ["i64 " + a, "ptr " + xval_str_ptr(ni), "i64 " + v])
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            let n = p.fields.length()
            xval_fill_scratch_slots(out, st, p.fields, 0)
            let mutable arr = "ptr null"
            if n > 0 then { arr = "ptr %scratch" }
            let r = xval_call_i64_typed(out, st, "x_record_new",
                ["i32 " + string(p.record_id), "i32 " + string(n), arr])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            let n = p.fields.length()
            xval_fill_scratch_slots(out, st, p.fields, 0)
            let mutable arr = "ptr null"
            if n > 0 then { arr = "ptr %scratch" }
            let r = xval_call_i64_typed(out, st, "x_choice_new",
                ["i32 " + string(p.choice_id), "i32 " + string(p.variant_id),
                 "i32 " + string(n), arr])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            let a = xval_load_slot(out, st, p.src)
            let r = xval_call_i64_typed(out, st, "x_choice_test",
                ["i64 " + a, "i32 " + string(p.choice_id), "i32 " + string(p.variant_id)])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            let a = xval_load_slot(out, st, p.obj)
            let r = xval_call_i64_typed(out, st, "x_tuple_get",
                ["i64 " + a, "i32 " + string(p.index)])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_call(payload: p) => {
            let vals = xval_load_args(out, st, p.args)
            when maps.get(st.func_map, p.name) is {
                Option.some(value: fi) => {
                    let mutable is_naked_callee = false
                    if fi >= 0 and fi < st.naked_funcs.length() then {
                        is_naked_callee = st.naked_funcs[fi]
                    }
                    if is_naked_callee then {
                        let mutable raw_args: [string] = []
                        let mutable ui = 0
                        while ui < vals.length() {
                            let raw = xval_call_i64_typed(out, st, "x_asm_unbox_int", ["i64 " + vals[ui]])
                            raw_args.push("i64 " + raw)
                            ui += 1
                        }
                        let rr = xval_call_i64_typed(out, st, "x_fn_" + string(fi), raw_args)
                        let rb = xval_call_i64_typed(out, st, "x_emit_box_int", ["i64 " + rr])
                        xval_store_slot(out, st, p.dst, rb)
                    } else {
                        let typed = xval_typed_i64_args(vals)
                        let r = xval_call_i64_typed(out, st, "x_fn_" + string(fi), typed)
                        xval_store_slot(out, st, p.dst, r)
                    }
                }
                Option.none => {
                    let ni = xval_intern(st, "unknown function " + p.name)
                    xval_call_void_typed(out, st, "x_panic", ["ptr " + xval_str_ptr(ni)])
                    xval_store_slot(out, st, p.dst, XVAL_UNIT_DEC)
                }
            }
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            let fnv = xval_load_slot(out, st, p.fn)
            let n = p.args.length()
            let mutable has_names = false
            let mutable i = 0
            while i < n {
                let v = xval_load_slot(out, st, p.args[i].slot)
                xval_store_scratch(out, st, i, v)
                when p.args[i].arg_name is {
                    Option.some(value: nm) => {
                        has_names = true
                        let ni = xval_intern(st, nm)
                        let np = xval_fresh_temp(st)
                        out.append("  ")
                        out.append(np)
                        out.append(" = getelementptr ptr, ptr %names, i64 ")
                        out.append(string(i))
                        out.append("\n")
                        out.append("  store ptr ")
                        out.append(xval_str_ptr(ni))
                        out.append(", ptr ")
                        out.append(np)
                        out.append("\n")
                    }
                    Option.none => {
                        let np = xval_fresh_temp(st)
                        out.append("  ")
                        out.append(np)
                        out.append(" = getelementptr ptr, ptr %names, i64 ")
                        out.append(string(i))
                        out.append("\n")
                        out.append("  store ptr null, ptr ")
                        out.append(np)
                        out.append("\n")
                    }
                }
                i += 1
            }
            let mutable aptr = "ptr null"
            if n > 0 then { aptr = "ptr %scratch" }
            let mutable nptr = "ptr null"
            if has_names then { nptr = "ptr %names" }
            let r = xval_call_i64_typed(out, st, "x_call_closure",
                ["i64 " + fnv, "i32 " + string(n), aptr, nptr])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            when maps.get(st.func_map, p.name) is {
                Option.some(value: fi) => {
                    let n = p.captures.length()
                    xval_fill_scratch_slots(out, st, p.captures, 0)
                    let mutable arr = "ptr null"
                    if n > 0 then { arr = "ptr %scratch" }
                    let r = xval_call_i64_typed(out, st, "x_make_closure",
                        ["ptr @x_desc_" + string(fi), "i32 " + string(n), arr])
                    xval_store_slot(out, st, p.dst, r)
                }
                Option.none => {
                    xval_store_slot(out, st, p.dst, XVAL_NONE_DEC)
                }
            }
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            let a = xval_load_slot(out, st, p.init)
            let r = xval_call_i64_typed(out, st, "x_box_new", ["i64 " + a])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            let a = xval_load_slot(out, st, p.box)
            let r = xval_call_i64_typed(out, st, "x_box_get", ["i64 " + a])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            let a = xval_load_slot(out, st, p.box)
            let v = xval_load_slot(out, st, p.value)
            xval_call_void_typed(out, st, "x_box_set", ["i64 " + a, "i64 " + v])
        }
        Stage1XirInstr.i_channel_new(dst: dst) => {
            let r = xval_call_i64_typed(out, st, "x_channel_new", [])
            xval_store_slot(out, st, dst, r)
        }
        Stage1XirInstr.i_channel_send(payload: p) => {
            let a = xval_load_slot(out, st, p.channel)
            let v = xval_load_slot(out, st, p.value)
            let r = xval_call_i64_typed(out, st, "x_channel_send",
                ["i64 " + a, "i64 " + v])
        }
        Stage1XirInstr.i_channel_receive(payload: p) => {
            let a = xval_load_slot(out, st, p.channel)
            let r = xval_call_i64_typed(out, st, "x_channel_receive", ["i64 " + a])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            let r = xval_builtin_call(out, st, p)
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_inline_asm(payload: p) => {
            xval_emit_inline_asm(out, st, p)
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            let recv = xval_load_slot(out, st, p.receiver)
            let n = p.args.length()
            xval_fill_scratch_slots(out, st, p.args, 0)
            let mutable aptr = "ptr null"
            if n > 0 then { aptr = "ptr %scratch" }
            let r = xval_call_i64_typed(out, st, "x_method_call_id",
                ["i64 " + recv, "i32 " + string(xval_method_code(p.name)),
                 "i32 " + string(n), aptr])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            let a = xval_load_slot(out, st, p.src)
            let r = xval_call_i64_typed(out, st, "x_make_iter", ["i64 " + a])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            let it = xval_load_slot(out, st, p.iter)
            let kp = xval_slot_addr(out, st, p.key)
            let vp = xval_slot_addr(out, st, p.value)
            let r = xval_call_i64_typed(out, st, "x_iter_step",
                ["i64 " + it, "ptr " + kp, "ptr " + vp])
            xval_store_slot(out, st, p.dst, r)
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            when maps.get(st.global_map, p.name) is {
                Option.some(value: gi) => {
                    let gp = xval_fresh_temp(st)
                    out.append("  ")
                    out.append(gp)
                    out.append(" = getelementptr i64, ptr @x_user_globals, i64 ")
                    out.append(string(gi))
                    out.append("\n")
                    let v = xval_fresh_temp(st)
                    out.append("  ")
                    out.append(v)
                    out.append(" = load i64, ptr ")
                    out.append(gp)
                    out.append("\n")
                    xval_store_slot(out, st, p.dst, v)
                }
                Option.none => {
                    xval_store_slot(out, st, p.dst, XVAL_UNIT_DEC)
                }
            }
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            when maps.get(st.global_map, p.name) is {
                Option.some(value: gi) => {
                    let v = xval_load_slot(out, st, p.src)
                    let gp = xval_fresh_temp(st)
                    out.append("  ")
                    out.append(gp)
                    out.append(" = getelementptr i64, ptr @x_user_globals, i64 ")
                    out.append(string(gi))
                    out.append("\n")
                    out.append("  store i64 ")
                    out.append(v)
                    out.append(", ptr ")
                    out.append(gp)
                    out.append("\n")
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump(label: label) => {
            out.append("  br label %L")
            out.append(string(label))
            out.append("\n")
            st.need_label = true
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            let v = xval_load_slot(out, st, p.src)
            let c = xval_fresh_temp(st)
            out.append("  ")
            out.append(c)
            out.append(" = call i1 @xv_bool(i64 ")
            out.append(v)
            out.append(")\n")
            let fb = xval_fresh_block(st)
            out.append("  br i1 ")
            out.append(c)
            out.append(", label %")
            out.append(fb)
            out.append(", label %L")
            out.append(string(p.label))
            out.append("\n")
            out.append(fb)
            out.append(":\n")
            st.need_label = false
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            let v = xval_load_slot(out, st, p.src)
            let c = xval_fresh_temp(st)
            out.append("  ")
            out.append(c)
            out.append(" = call i1 @xv_bool(i64 ")
            out.append(v)
            out.append(")\n")
            let fb = xval_fresh_block(st)
            out.append("  br i1 ")
            out.append(c)
            out.append(", label %L")
            out.append(string(p.label))
            out.append(", label %")
            out.append(fb)
            out.append("\n")
            out.append(fb)
            out.append(":\n")
            st.need_label = false
        }
        Stage1XirInstr.i_return(value: ret_value) => {
            let mutable rv = XVAL_UNIT_DEC
            when ret_value is {
                Option.some(value: slot) => {
                    rv = xval_load_slot(out, st, slot)
                }
                Option.none => { }
            }
            xval_call_void_typed(out, st, "x_emit_frame_pop", ["ptr %frame"])
            if is_init then {
                out.append("  ret void\n")
            } else {
                out.append("  ret i64 ")
                out.append(rv)
                out.append("\n")
            }
            st.need_label = true
        }
        Stage1XirInstr.i_throw(src: src) => {
            let v = xval_load_slot(out, st, src)
            xval_call_void_typed(out, st, "x_set_throw", ["i64 " + v])
            xval_call_void_typed(out, st, "x_emit_frame_pop", ["ptr %frame"])
            if is_init then {
                out.append("  ret void\n")
            } else {
                out.append("  ret i64 ")
                out.append(XVAL_UNIT_DEC)
                out.append("\n")
            }
            st.need_label = true
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            let v = xval_load_slot(out, st, src)
            xval_call_void_typed(out, st, "x_set_throw", ["i64 " + v])
        }
        Stage1XirInstr.i_clear_throw => {
            xval_call_void_typed(out, st, "x_clear_throw", [])
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            let r = xval_call_i64_typed(out, st, "x_get_throw", [])
            xval_store_slot(out, st, dst, r)
        }
        Stage1XirInstr.i_jump_if_throw(label: label) => {
            let c = xval_fresh_temp(st)
            out.append("  ")
            out.append(c)
            out.append(" = call i1 @x_has_throw()\n")
            let fb = xval_fresh_block(st)
            out.append("  br i1 ")
            out.append(c)
            out.append(", label %L")
            out.append(string(label))
            out.append(", label %")
            out.append(fb)
            out.append("\n")
            out.append(fb)
            out.append(":\n")
            st.need_label = false
        }
        Stage1XirInstr.i_rethrow => {
            xval_call_void_typed(out, st, "x_emit_frame_pop", ["ptr %frame"])
            if is_init then {
                out.append("  ret void\n")
            } else {
                out.append("  ret i64 ")
                out.append(XVAL_UNIT_DEC)
                out.append("\n")
            }
            st.need_label = true
        }
        Stage1XirInstr.i_fail(message: message) => {
            let ni = xval_intern(st, message)
            xval_call_void_typed(out, st, "x_panic", ["ptr " + xval_str_ptr(ni)])
            out.append("  unreachable\n")
            st.need_label = true
        }
        Stage1XirInstr.i_nop => { }
        Stage1XirInstr.i_label(label: _l) => { }
    }
}

function xval_emit_function(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    f: Stage1XirFunc,
    fi: integer) {
    st.next_temp = 0
    st.next_block = 0
    st.need_label = false
    let mutable n = f.xnslots
    if n < 1 then { n = 1 }
    let maxs = xval_body_max_scratch(f.xbody)
    if f.xnaked then {
        out.append("define internal i64 @x_fn_")
        out.append(string(fi))
        out.append("(")
        let mutable nj = 0
        while nj < f.xparams.length() {
            if nj > 0 then { out.append(", ") }
            out.append("i64 %a")
            out.append(string(nj))
            nj += 1
        }
        out.append(") naked noinline {{\nentry:\n")
        let mutable nk = 0
        while nk < f.xbody.length() {
            when f.xbody[nk] is {
                Stage1XirInstr.i_inline_asm(payload: p) => {
                    let tpl = xval_asm_template_convert(p.template, p.outputs.length(), 0)
                    out.append("  call void asm sideeffect ")
                    xval_append_quoted_string(out, tpl)
                    out.append(", \"\"()\n")
                }
                _ => { }
            }
            nk += 1
        }
        out.append("  unreachable\n}}\n\n")
        return
    }
    out.append("define internal i64 @x_fn_")
    out.append(string(fi))
    out.append("(")
    let mutable j = 0
    while j < f.xparams.length() {
        if j > 0 then { out.append(", ") }
        out.append("i64 %a")
        out.append(string(j))
        j += 1
    }
    if st.need_frames then {
        out.append(") noinline uwtable {{\nentry:\n")
    } else {
        out.append(") {{\nentry:\n")
    }
    out.append("  %slots = alloca [")
    out.append(string(n))
    out.append(" x i64], align 8\n")
    out.append("  call void @llvm.memset.p0.i64(ptr %slots, i8 0, i64 ")
    out.append(string(n * 8))
    out.append(", i1 false)\n")
    out.append("  %frame = alloca [24 x i8], align 8\n")
    out.append("  call void @x_emit_frame_push(ptr %slots, i32 ")
    out.append(string(n))
    out.append(", ptr %frame)\n")
    out.append("  %scratch = alloca [")
    out.append(string(maxs))
    out.append(" x i64], align 8\n")
    out.append("  %names = alloca [")
    out.append(string(maxs))
    out.append(" x ptr], align 8\n")
    j = 0
    while j < f.xparams.length() {
        let p = xval_slot_addr(out, st, f.xparams[j])
        out.append("  store i64 %a")
        out.append(string(j))
        out.append(", ptr ")
        out.append(p)
        out.append("\n")
        j += 1
    }
    let mutable ii = 0
    while ii < f.xbody.length() {
        xval_emit_instr(out, st, ii, f.xbody[ii], false)
        ii += 1
    }
    if st.need_label then {
        let l = xval_fresh_block(st)
        out.append(l)
        out.append(":\n")
    }
    xval_call_void_typed(out, st, "x_emit_frame_pop", ["ptr %frame"])
    out.append("  ret i64 ")
    out.append(XVAL_UNIT_DEC)
    out.append("\n}}\n\n")
}

function xval_emit_init_function(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    prog: Stage1XirProgram) {
    st.next_temp = 0
    st.next_block = 0
    st.need_label = false
    let mutable n = prog.init_slots
    if n < 1 then { n = 1 }
    let maxs = xval_body_max_scratch(prog.init_body)
    if st.need_frames then {
        out.append("define internal void @x_init_program() noinline uwtable {{\nentry:\n")
    } else {
        out.append("define internal void @x_init_program() {{\nentry:\n")
    }
    out.append("  %slots = alloca [")
    out.append(string(n))
    out.append(" x i64], align 8\n")
    out.append("  call void @llvm.memset.p0.i64(ptr %slots, i8 0, i64 ")
    out.append(string(n * 8))
    out.append(", i1 false)\n")
    out.append("  %frame = alloca [24 x i8], align 8\n")
    out.append("  call void @x_emit_frame_push(ptr %slots, i32 ")
    out.append(string(n))
    out.append(", ptr %frame)\n")
    out.append("  %scratch = alloca [")
    out.append(string(maxs))
    out.append(" x i64], align 8\n")
    out.append("  %names = alloca [")
    out.append(string(maxs))
    out.append(" x ptr], align 8\n")
    let mutable ii = 0
    while ii < prog.init_body.length() {
        xval_emit_instr(out, st, ii, prog.init_body[ii], true)
        ii += 1
    }
    if st.need_label then {
        let l = xval_fresh_block(st)
        out.append(l)
        out.append(":\n")
    }
    xval_call_void_typed(out, st, "x_emit_frame_pop", ["ptr %frame"])
    out.append("  ret void\n}}\n\n")
}

function xval_emit_closure_wrappers(
    mutable out: StringBuilder,
    mutable decl: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    prog: Stage1XirProgram) {
    let mutable ti = 0
    while ti < st.closure_targets.length() {
        let fi = st.closure_targets[ti]
        if fi >= 0 and fi < prog.functions.length() then {
            let f = prog.functions[fi]
            let ncap = f.xcapture_count
            let mutable nuser = f.xparams.length() - ncap
            if nuser < 0 then { nuser = 0 }
            out.append("define internal i64 @x_wrap_")
            out.append(string(fi))
            if st.need_frames then {
                out.append("(ptr %xcap, i32 %nargs, ptr %xargs) noinline uwtable {{\nentry:\n")
            } else {
                out.append("(ptr %xcap, i32 %nargs, ptr %xargs) {{\nentry:\n")
            }
            let mutable args: [string] = []
            let mutable j = 0
            while j < f.xparams.length() {
                let mutable src = ""
                if j < ncap then {
                    let p = "%cp" + string(j)
                    out.append("  ")
                    out.append(p)
                    out.append(" = getelementptr i64, ptr %xcap, i64 ")
                    out.append(string(j))
                    out.append("\n")
                    let v = "%cv" + string(j)
                    out.append("  ")
                    out.append(v)
                    out.append(" = load i64, ptr ")
                    out.append(p)
                    out.append("\n")
                    src = v
                } else {
                    let k = j - ncap
                    let p = "%ap" + string(k)
                    out.append("  ")
                    out.append(p)
                    out.append(" = getelementptr i64, ptr %xargs, i64 ")
                    out.append(string(k))
                    out.append("\n")
                    let v = "%av" + string(k)
                    out.append("  ")
                    out.append(v)
                    out.append(" = load i64, ptr ")
                    out.append(p)
                    out.append("\n")
                    src = v
                }
                args.push("i64 " + src)
                j += 1
            }
            out.append("  %wr = call i64 @x_fn_")
            out.append(string(fi))
            out.append("(")
            j = 0
            while j < args.length() {
                if j > 0 then { out.append(", ") }
                out.append(args[j])
                j += 1
            }
            out.append(")\n  ret i64 %wr\n}}\n\n")
            let mutable names_ptr = "null"
            if nuser > 0 then {
                let mutable nlist: [string] = []
                let mutable k = 0
                while k < nuser {
                    let mutable nm = "arg" + string(k)
                    if f.xparam_names.length() == nuser and k < f.xparam_names.length() then {
                        nm = f.xparam_names[k]
                    }
                    let ni = xval_intern(st, nm)
                    nlist.push("ptr " + xval_str_ptr(ni))
                    k += 1
                }
                decl.append("@x_pn_")
                decl.append(string(fi))
                decl.append(" = private constant [")
                decl.append(string(nuser))
                decl.append(" x ptr] [")
                k = 0
                while k < nlist.length() {
                    if k > 0 then { decl.append(", ") }
                    decl.append(nlist[k])
                    k += 1
                }
                decl.append("], align 8\n")
                names_ptr = "@x_pn_" + string(fi)
            }
            decl.append("@x_desc_")
            decl.append(string(fi))
            decl.append(" = private constant %struct.XClosureDesc {{ ptr @x_wrap_")
            decl.append(string(fi))
            decl.append(", i32 ")
            decl.append(string(nuser))
            decl.append(", i32 ")
            decl.append(string(ncap))
            decl.append(", ptr ")
            decl.append(names_ptr)
            decl.append(" }}, align 8\n")
        }
        ti += 1
    }
    decl.append("\n")
}

function xval_emit_metadata(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmXvalState,
    prog: Stage1XirProgram) {
    let mutable max_id = -1
    let mutable i = 0
    while i < prog.records.length() {
        if prog.records[i].rm_id > max_id then { max_id = prog.records[i].rm_id }
        i += 1
    }
    i = 0
    while i < prog.choices.length() {
        if prog.choices[i].cm_id > max_id then { max_id = prog.choices[i].cm_id }
        i += 1
    }
    if max_id < 0 then {
        out.append("@x_type_descs = global [0 x %struct.XTypeDesc] zeroinitializer, align 8\n")
        out.append("@x_ntype_descs = global i32 0, align 4\n\n")
        return
    }
    let ntypes = max_id + 1
    let mutable recs: [Option<Stage1XirRecordMeta>] = []
    let mutable chcs: [Option<Stage1XirChoiceMeta>] = []
    i = 0
    while i < ntypes {
        recs.push(Option.none)
        chcs.push(Option.none)
        i += 1
    }
    i = 0
    while i < prog.records.length() {
        let rm = prog.records[i]
        if rm.rm_id >= 0 and rm.rm_id < ntypes then {
            recs[rm.rm_id] = Option.some(value: rm)
        }
        i += 1
    }
    i = 0
    while i < prog.choices.length() {
        let cm = prog.choices[i]
        if cm.cm_id >= 0 and cm.cm_id < ntypes then {
            chcs[cm.cm_id] = Option.some(value: cm)
        }
        i += 1
    }
    let mutable descs: [string] = []
    i = 0
    while i < ntypes {
        let mutable done = false
        when recs[i] is {
            Option.some(value: rm) => {
                let nf = rm.rm_fields.length()
                let mutable fptr = "null"
                if nf > 0 then {
                    out.append("@x_mf_")
                    out.append(string(i))
                    out.append(" = private constant [")
                    out.append(string(nf))
                    out.append(" x ptr] [")
                    let mutable j = 0
                    while j < nf {
                        if j > 0 then { out.append(", ") }
                        let ni = xval_intern(st, rm.rm_fields[j])
                        out.append("ptr ")
                        out.append(xval_str_ptr(ni))
                        j += 1
                    }
                    out.append("], align 8\n")
                    fptr = "@x_mf_" + string(i)
                }
                let ni = xval_intern(st, rm.rm_name)
                descs.push("%struct.XTypeDesc {{ ptr " + xval_str_ptr(ni) + ", i32 0, i32 " + string(nf)
                    + ", ptr " + fptr + ", i32 0, ptr null }}")
                done = true
            }
            Option.none => { }
        }
        if not done then {
            when chcs[i] is {
                Option.some(value: cm) => {
                    let nv = cm.cm_variants.length()
                    let mutable vptr = "null"
                    if nv > 0 then {
                        out.append("@x_cvv_")
                        out.append(string(i))
                        out.append(" = private constant [")
                        out.append(string(nv))
                        out.append(" x %struct.XVariantDesc] [")
                        let mutable v = 0
                        while v < nv {
                            if v > 0 then { out.append(", ") }
                            let vm = cm.cm_variants[v]
                            let vnf = vm.vm_fields.length()
                            if vnf > 0 then {
                                out.append("%struct.XVariantDesc {{ ptr ")
                                let vni = xval_intern(st, vm.vm_name)
                                out.append(xval_str_ptr(vni))
                                out.append(", i32 ")
                                out.append(string(vnf))
                                out.append(", ptr ")
                                // nested field array emitted before variant array is
                                // impossible here, so emit the variant descriptor with
                                // a forward pointer to a pre-emitted global below.
                                out.append("@x_cvf_")
                                out.append(string(i))
                                out.append("_")
                                out.append(string(v))
                                out.append(" }}")
                            } else {
                                let vni = xval_intern(st, vm.vm_name)
                                out.append("%struct.XVariantDesc {{ ptr ")
                                out.append(xval_str_ptr(vni))
                                out.append(", i32 0, ptr null }}")
                            }
                            v += 1
                        }
                        out.append("], align 8\n")
                        vptr = "@x_cvv_" + string(i)
                    }
                    // Emit variant field arrays separately after variant array.
                    let mutable v2 = 0
                    while v2 < nv {
                        let vm = cm.cm_variants[v2]
                        let vnf = vm.vm_fields.length()
                        if vnf > 0 then {
                            out.append("@x_cvf_")
                            out.append(string(i))
                            out.append("_")
                            out.append(string(v2))
                            out.append(" = private constant [")
                            out.append(string(vnf))
                            out.append(" x ptr] [")
                            let mutable k = 0
                            while k < vnf {
                                if k > 0 then { out.append(", ") }
                                let ni = xval_intern(st, vm.vm_fields[k])
                                out.append("ptr ")
                                out.append(xval_str_ptr(ni))
                                k += 1
                            }
                            out.append("], align 8\n")
                        }
                        v2 += 1
                    }
                    let cni = xval_intern(st, cm.cm_name)
                    descs.push("%struct.XTypeDesc {{ ptr " + xval_str_ptr(cni) + ", i32 1, i32 0, ptr null, i32 "
                        + string(nv) + ", ptr " + vptr + " }}")
                    done = true
                }
                Option.none => { }
            }
        }
        if not done then {
            descs.push("%struct.XTypeDesc {{ ptr null, i32 0, i32 0, ptr null, i32 0, ptr null }}")
        }
        i += 1
    }
    out.append("@x_type_descs = global [")
    out.append(string(ntypes))
    out.append(" x %struct.XTypeDesc] [")
    i = 0
    while i < descs.length() {
        if i > 0 then { out.append(", ") }
        out.append(descs[i])
        i += 1
    }
    out.append("], align 8\n")
    out.append("@x_ntype_descs = global i32 ")
    out.append(string(ntypes))
    out.append(", align 4\n\n")
}

function xval_collect_closure_targets(
    prog: Stage1XirProgram,
    func_map: {string: integer}) -> [integer] {
    let mutable targets: [integer] = []
    let mutable seen: {integer: boolean} = {}
    let mutable fi = 0
    while fi < prog.functions.length() {
        let body = prog.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_make_closure(payload: p) => {
                    when maps.get(func_map, p.name) is {
                        Option.some(value: ti) => {
                            when maps.get(seen, ti) is {
                                Option.some(value: _b) => { }
                                Option.none => {
                                    maps.set(seen, ti, true)
                                    targets.push(ti)
                                }
                            }
                        }
                        Option.none => { }
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let mutable ii2 = 0
    while ii2 < prog.init_body.length() {
        when prog.init_body[ii2] is {
            Stage1XirInstr.i_make_closure(payload: p) => {
                when maps.get(func_map, p.name) is {
                    Option.some(value: ti) => {
                        when maps.get(seen, ti) is {
                            Option.some(value: _b) => { }
                            Option.none => {
                                maps.set(seen, ti, true)
                                targets.push(ti)
                            }
                        }
                    }
                    Option.none => { }
                }
            }
            _ => { }
        }
        ii2 += 1
    }
    return targets
}

function xval_emit_symbol_table(mutable out: StringBuilder, prog: Stage1XirProgram) {
    let nfunc = prog.functions.length()
    let total = nfunc + 1
    let mutable fi = 0
    while fi < nfunc {
        let nm = "x_fn_" + string(fi)
        out.append("@x_sym_name_")
        out.append(string(fi))
        out.append(" = private unnamed_addr constant [")
        out.append(string(nm.length() + 1))
        out.append(" x i8] c\"")
        out.append(xval_escape_c(bytes.from_string(nm)))
        out.append("\\00\", align 1\n")
        fi += 1
    }
    out.append("@x_sym_name_main = private unnamed_addr constant [5 x i8] c\"main\\00\", align 1\n")
    out.append("@x_sym_ptrs = internal global [")
    out.append(string(total))
    out.append(" x ptr] [")
    fi = 0
    while fi < nfunc {
        if fi > 0 then { out.append(", ") }
        out.append("ptr @x_fn_")
        out.append(string(fi))
        fi += 1
    }
    if nfunc > 0 then { out.append(", ") }
    out.append("ptr @main], align 8\n")
    out.append("@x_sym_names = internal global [")
    out.append(string(total))
    out.append(" x ptr] [")
    fi = 0
    while fi < nfunc {
        if fi > 0 then { out.append(", ") }
        out.append("ptr @x_sym_name_")
        out.append(string(fi))
        fi += 1
    }
    if nfunc > 0 then { out.append(", ") }
    out.append("ptr @x_sym_name_main], align 8\n")
    out.append("@x_sym_lines = internal global [")
    out.append(string(total))
    out.append(" x i32] [")
    fi = 0
    while fi < nfunc {
        if fi > 0 then { out.append(", ") }
        let ln = prog.functions[fi].xpos.line
        if ln < 1 then { out.append("i32 1") } else { out.append("i32 " + string(ln)) }
        fi += 1
    }
    if nfunc > 0 then { out.append(", ") }
    out.append("i32 1], align 4\n")
    out.append("@x_sym_count = internal global i32 ")
    out.append(string(total))
    out.append(", align 4\n")
    out.append("@x_sym_fmt = private unnamed_addr constant [19 x i8] c\"%s+0x%llx (x.x:%d)\\00\", align 1\n")
    out.append("define internal i32 @x_user_symbolize(i64 %addr, ptr %out, i64 %cap) {{\n")
    out.append("entry:\n")
    out.append("  %cnt = load i32, ptr @x_sym_count, align 4\n")
    out.append("  %n64 = sext i32 %cnt to i64\n")
    out.append("  br label %loop\n")
    out.append("loop:\n")
    out.append("  %i = phi i64 [ 0, %entry ], [ %inext, %next ]\n")
    out.append("  %best = phi i64 [ 0, %entry ], [ %best2, %next ]\n")
    out.append("  %bestaddr = phi i64 [ 0, %entry ], [ %bestaddr2, %next ]\n")
    out.append("  %done = icmp sge i64 %i, %n64\n")
    out.append("  br i1 %done, label %finish, label %body\n")
    out.append("body:\n")
    out.append("  %pp = getelementptr ptr, ptr @x_sym_ptrs, i64 %i\n")
    out.append("  %fp = load ptr, ptr %pp, align 8\n")
    out.append("  %a = ptrtoint ptr %fp to i64\n")
    out.append("  %le = icmp ule i64 %a, %addr\n")
    out.append("  %diff = sub i64 %addr, %a\n")
    out.append("  %within = icmp ult i64 %diff, 16777216\n")
    out.append("  %ok = and i1 %le, %within\n")
    out.append("  %better = icmp ugt i64 %a, %bestaddr\n")
    out.append("  %take = and i1 %ok, %better\n")
    out.append("  %best2 = select i1 %take, i64 %i, i64 %best\n")
    out.append("  %bestaddr2 = select i1 %take, i64 %a, i64 %bestaddr\n")
    out.append("  %inext = add i64 %i, 1\n")
    out.append("  br label %next\n")
    out.append("next:\n")
    out.append("  br label %loop\n")
    out.append("finish:\n")
    out.append("  %found = icmp sgt i64 %bestaddr, 0\n")
    out.append("  br i1 %found, label %emit, label %no\n")
    out.append("no:\n")
    out.append("  ret i32 0\n")
    out.append("emit:\n")
    out.append("  %np = getelementptr ptr, ptr @x_sym_names, i64 %best\n")
    out.append("  %name = load ptr, ptr %np, align 8\n")
    out.append("  %lp = getelementptr i32, ptr @x_sym_lines, i64 %best\n")
    out.append("  %line = load i32, ptr %lp, align 4\n")
    out.append("  %off = sub i64 %addr, %bestaddr\n")
    out.append("  %w = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %out, i64 %cap, ptr @x_sym_fmt, ptr %name, i64 %off, i32 %line)\n")
    out.append("  ret i32 1\n")
    out.append("}}\n\n")
}

function xval_emit_main_wrapper(
    mutable out: StringBuilder,
    st: Stage1EmitLlvmXvalState,
    prog: Stage1XirProgram) {
    let mutable main_idx = -1
    if prog.main_name.length() > 0 then {
        when maps.get(st.func_map, prog.main_name) is {
            Option.some(value: fi) => { main_idx = fi }
            Option.none => { }
        }
    }
    let ng = prog.globals.length()
    if st.need_frames then {
        out.append("define i32 @main(i32 %argc, ptr %argv) noinline uwtable {{\nentry:\n")
    } else {
        out.append("define i32 @main(i32 %argc, ptr %argv) {{\nentry:\n")
    }
    out.append("  call i32 @_setmode(i32 1, i32 32768)\n")
    out.append("  call i32 @_setmode(i32 0, i32 32768)\n")
    out.append("  call void @x_gc_runtime_init()\n")
    out.append("  call void @x_set_args(i32 %argc, ptr %argv)\n")
    out.append("  call void @x_rt_start_main()\n")
    if ng > 0 then {
        out.append("  %gi = alloca i64, align 8\n")
        out.append("  store i64 0, ptr %gi\n")
        out.append("  br label %x_gi_loop\n")
        out.append("x_gi_loop:\n")
        out.append("  %gv = load i64, ptr %gi\n")
        out.append("  %gc = icmp slt i64 %gv, ")
        out.append(string(ng))
        out.append("\n  br i1 %gc, label %x_gi_body, label %x_gi_done\n")
        out.append("x_gi_body:\n")
        out.append("  %gp = getelementptr i64, ptr @x_user_globals, i64 %gv\n")
        out.append("  store i64 ")
        out.append(XVAL_UNIT_DEC)
        out.append(", ptr %gp\n")
        out.append("  %gn = add i64 %gv, 1\n")
        out.append("  store i64 %gn, ptr %gi\n")
        out.append("  br label %x_gi_loop\n")
        out.append("x_gi_done:\n")
    }
    out.append("  call void @x_register_globals(ptr @x_user_globals, i32 ")
    out.append(string(ng))
    out.append(")\n")
    out.append("  call void @x_init_program()\n")
    out.append("  %th_init = call i1 @x_has_throw()\n")
    out.append("  br i1 %th_init, label %x_unhandled, label %x_after_init\n")
    out.append("x_after_init:\n")
    if main_idx >= 0 then {
        let f = prog.functions[main_idx]
        let mutable args: [string] = []
        let mutable j = 0
        while j < f.xparams.length() {
            args.push("i64 " + XVAL_UNIT_DEC)
            j += 1
        }
        out.append("  %mr = call i64 @x_fn_")
        out.append(string(main_idx))
        out.append("(")
        j = 0
        while j < args.length() {
            if j > 0 then { out.append(", ") }
            out.append(args[j])
            j += 1
        }
        out.append(")\n")
        out.append("  %th_main = call i1 @x_has_throw()\n")
        out.append("  br i1 %th_main, label %x_unhandled, label %x_after_main\n")
        out.append("x_after_main:\n")
    }
    out.append("  %fp = call ptr @__acrt_iob_func(i32 1)\n")
    out.append("  %ff = call i32 @fflush(ptr %fp)\n")
    out.append("  call void @x_rt_stop_main()\n")
    out.append("  ret i32 0\n")
    out.append("x_unhandled:\n")
    out.append("  call void @x_unhandled_throw()\n")
    out.append("  unreachable\n}}\n")
}

function xval_gc_mode_of(gc_kind: string) -> integer {
    if gc_kind == "zgc" then { return 1 }
    if gc_kind == "greentea" then { return 2 }
    if gc_kind == "datas" then { return 3 }
    return 0
}

function xval_gc_mode_name(gc_kind: string) -> string {
    let m = xval_gc_mode_of(gc_kind)
    if m == 1 then { return "zgc" }
    if m == 2 then { return "greentea" }
    if m == 3 then { return "datas" }
    return "lxr"
}

function stage1_emit_llvm_xval_emit_program_result(
    prog: Stage1XirProgram,
    is_release: boolean) -> Result<string, string> {
    return stage1_emit_llvm_xval_emit_program_result_gc(prog, is_release, "lxr")
}

function stage1_emit_llvm_xval_emit_program_result_gc(
    prog: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<string, string> {
    let mutable func_map: {string: integer} = {}
    let mutable fi = 0
    while fi < prog.functions.length() {
        maps.set(func_map, prog.functions[fi].xname, fi)
        fi += 1
    }
    let mutable global_map: {string: integer} = {}
    let mutable gi = 0
    while gi < prog.globals.length() {
        maps.set(global_map, prog.globals[gi], gi)
        gi += 1
    }
    let targets = xval_collect_closure_targets(prog, func_map)
    let mutable naked_funcs: [boolean] = []
    let mutable nfi = 0
    while nfi < prog.functions.length() {
        naked_funcs.push(prog.functions[nfi].xnaked)
        nfi += 1
    }
    let mutable st = xval_new_state(func_map, global_map, targets, naked_funcs)
    st.need_frames = xval_program_needs_frames(prog)
    let mutable fn_buf = new_string_builder()
    let mutable decl_buf = new_string_builder()
    // emit user functions first so all strings are interned before globals
    fi = 0
    while fi < prog.functions.length() {
        xval_emit_function(fn_buf, st, prog.functions[fi], fi)
        fi += 1
    }
    xval_emit_init_function(fn_buf, st, prog)
    xval_emit_closure_wrappers(fn_buf, decl_buf, st, prog)
    xval_emit_metadata(decl_buf, st, prog)
    if st.need_frames then {
        xval_emit_symbol_table(decl_buf, prog)
    } else {
        decl_buf.append("define internal i32 @x_user_symbolize(i64 %addr, ptr %out, i64 %cap) {{\nentry:\n  ret i32 0\n}}\n\n")
    }
    let ng = prog.globals.length()
    let nalloc = ng
    let mutable gsz = nalloc
    if gsz < 1 then { gsz = 1 }
    let gc_mode = xval_gc_mode_of(gc_kind)
    let gc_mode_name = xval_gc_mode_name(gc_kind)
    decl_buf.append("; gc: default=" + gc_mode_name + " mode=" + string(gc_mode) + " selectable X_GC=lxr|zgc|greentea|datas policy=LXR|ZGC|GREENTEA|DATAS dispatch=@x_gc_dispatch\n")
    decl_buf.append("@x_gc_default_mode = internal global i32 ")
    decl_buf.append(string(gc_mode))
    decl_buf.append(", align 4\n")
    decl_buf.append("@x_user_globals = global [")
    decl_buf.append(string(gsz))
    decl_buf.append(" x i64] zeroinitializer, align 8\n")
    decl_buf.append("define internal i1 @xv_bool(i64 %v) {{\nentry:\n")
    decl_buf.append("  %tag = lshr i64 %v, 48\n")
    decl_buf.append("  %ok = icmp eq i64 %tag, 65531\n")
    decl_buf.append("  br i1 %ok, label %yes, label %no\n")
    decl_buf.append("yes:\n")
    decl_buf.append("  %b = trunc i64 %v to i1\n")
    decl_buf.append("  ret i1 %b\n")
    decl_buf.append("no:\n")
    decl_buf.append("  call void @llvm.trap()\n")
    decl_buf.append("  unreachable\n}}\n\n")
    xval_emit_main_wrapper(fn_buf, st, prog)
    let mutable out = new_string_builder()
    out.append("; stage1_emit_llvm: uniform XVal full-program backend\n")
    let rt_path = xval_runtime_ir_path()
    if rt_path.length() == 0 then {
        return Result.error(problem: "cannot locate stage1_llvm_runtime_ir.ll (set X_LLVM_RUNTIME_IR or X_STDLIB to the X source/stdlib tree)")
    }
    let rt_text = xval_try_read(rt_path)
    if rt_text.length() == 0 then {
        return Result.error(problem: "cannot read runtime IR file: " + rt_path)
    }
    out.append(rt_text)
    out.append("\n")
    xval_emit_string_globals(out, st)
    out.append(decl_buf.to_string())
    out.append("\n")
    out.append(fn_buf.to_string())
    return Result.ok(value: out.to_string())
}

function stage1_emit_llvm_xval_emit_program(prog: Stage1XirProgram, is_release: boolean) -> string {
    when stage1_emit_llvm_xval_emit_program_result(prog, is_release) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: _e) => { return "" }
    }
    return ""
}
