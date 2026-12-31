// X stage1 pure-X XIR interpreter core (module stage1_interp)
//
// 100% X implementation of an XIR virtual machine.  It consumes the complete
// XIR produced by `stage1_xir.x` (all 67 `Stage1XirInstr` constructors),
// allocates and reclaims every heap value through `stage1_xrt_gc_facade.x`
// (default collector LXR; switchable to zgc / greentea / datas / mark-sweep),
// and evaluates programs with an explicit frame stack that is visible to the
// collector through `stage1_xrt_stackmaps` root descriptors.
//
// Entry points exposed to Round 4 CLI integration (`stage1_cli_hooks.x`):
//
//   interp_default_gc_name() -> string
//       Default GC name: `stage1_xrt_gc.kind_name(default_kind())` == "lxr".
//
//   interp_exec_program(prog: Stage1XirProgram, gc_kind_name: string,
//                       args: [string]) -> Result<integer, string>
//       Runs the program's constant initialization followed by `main` with
//       command-line arguments `args` (argv[0] is the program name "interp";
//       args fill argv[1..]).  Heap objects go through the collector named by
//       `gc_kind_name` ("" / "default" selects LXR).  On success returns
//       Result.ok(exit_code) (0 for normal completion or the code passed to
//       `exit_program`/`os.exit`).  On a runtime trap or unhandled throw
//       returns Result.error("X runtime error: ...").  Captured stdout is
//       written to the host stdout before returning (so bytes printed before
//       a trap are preserved).
//
//   interp_eval_xir_file(path: string, gc_kind_name: string)
//       -> Result<integer, string>
//       Reads a textual XIR program (`stage1_xir.dump_program` form), parses
//       it (`stage1_interp_parse.x`), then evaluates it with
//       `interp_exec_program`.
//
//   interp_run_capture(prog: Stage1XirProgram, gc_kind_name: string,
//                      args: [string]) -> InterpRunOutcome
//       Same execution without touching host stdout; returns captured stdout/
//       stderr, exit code, error text and GC statistics (selftest hook).
//
// Additional helpers:
//   interp_active_gc_name(prog, gc_kind_name) -> Result<string, string>
//   interp_eval_in_state(prog, gc_kind_name, args) -> Result<integer, string>
//       (alias of interp_exec_program kept for round-4 adapters)
//
// GC integration notes:
//   - Every interpreter object holds one facade cell (see stage1_interp_heap).
//     Reference fields are mirrored with `set_ref`, so the active collector's
//     write barrier and tracing see the real interpreter object graph.
//   - Before every collection the interpreter objects reachable from globals,
//     frames, pending thrown value and temporaries are registered as facade
//     roots (stack-map scanning path for frames); after collection every
//     facade handle is re-resolved in one batch and reclaimed objects are
//     recycled.  `maybe_collect` runs an adaptive policy collection during
//     execution.

module stage1_interp

import errors
import stage1_interp_heap
import stage1_interp_format
import stage1_interp_builtins
import stage1_xir
import stage1_xrt_gc
import stage1_interp_xir_parse
import stage1_xrt_gc_facade

// ---------------------------------------------------------------- outcome type

record InterpRunOutcome {
    ro_ok: boolean,
    ro_exit_code: integer,
    ro_error: string,
    ro_stdout: string,
    ro_stderr: string,
    ro_gc_name: string,
    ro_gc_cycles: integer,
    ro_gc_reclaimed_objects: integer,
    ro_gc_live_objects: integer,
    ro_gc_live_bytes: integer,
    ro_gc_allocations: integer,
    ro_items: integer,
}

// ---------------------------------------------------------------- small helpers

function interp_internal_label_target(state: Stage1XrtInterpState, fr_func: integer, label: integer) -> integer {
    if fr_func < 0 then {
        if label in state.st_init_labels then {
            return state.st_init_labels[label]
        }
        stage1_interp_heap_panic("interpreter: no such label L" + string(label))
    }
    if fr_func >= 0 and fr_func < state.st_fn_labels.length() then {
        let m = state.st_fn_labels[fr_func]
        if label in m then {
            return m[label]
        }
    }
    stage1_interp_heap_panic("interpreter: no such label L" + string(label))
    return -1
}

function interp_internal_body(state: Stage1XrtInterpState, fr_func: integer) -> [Stage1XirInstr] {
    if fr_func < 0 then {
        return state.st_prog.init_body
    }
    return state.st_prog.functions[fr_func].xbody
}

function interp_internal_new_slots(n: integer) -> [any] {
    let mutable out: [any] = []
    let mutable i = 0
    while i < n {
        out.push(none)
        i += 1
    }
    return out
}

function interp_internal_slot_set(mutable state: Stage1XrtInterpState, top: integer, slot: integer, value: any) {
    let mutable slots = state.st_frame_stack[top].fr_slots
    if slot >= 0 and slot < slots.length() then {
        slots[slot] = value
    }
}

function interp_internal_slot_get(state: Stage1XrtInterpState, top: integer, slot: integer) -> any {
    let slots = state.st_frame_stack[top].fr_slots
    if slot >= 0 and slot < slots.length() then {
        return slots[slot]
    }
    return none
}

function interp_internal_set_pc(mutable state: Stage1XrtInterpState, top: integer, pc: integer) {
    state.st_frame_stack[top].fr_pc = pc
}

// Pops the current frame, stores `value` into the parent's return slot when
// one exists, and leaves the remaining frame stack for the main loop.
function interp_internal_return(mutable state: Stage1XrtInterpState, value: any) {
    let mutable fs = state.st_frame_stack
    let popped = fs.pop() as Stage1XrtInterpFrame
    let rs = popped.fr_return_slot
    if fs.length() > 0 and rs >= 0 then {
        let parent = state.st_frame_stack[fs.length() - 1]
        let mutable pslots = parent.fr_slots
        pslots[rs] = value
    } else if fs.length() == 0 and popped.fr_func >= 0 then {
        // Top-level `main` return value becomes the process exit code,
        // matching the C/native/JIT backends.
        if value is integer then {
            state.st_exit_requested = true
            state.st_exit_code = value as integer
        }
    }
}

function interp_internal_push_frame(mutable state: Stage1XrtInterpState, fr_func: integer, return_slot: integer, slots: [any]) {
    let frame = Stage1XrtInterpFrame(
        fr_func: fr_func,
        fr_return_slot: return_slot,
        fr_pc: 0,
        fr_slots: slots,
        fr_nslots: slots.length())
    state.st_frame_stack.push(frame)
}

// ---------------------------------------------------------------- field / member helpers

function interp_internal_find_record_field(state: Stage1XrtInterpState, record_id: integer, name: string) -> integer {
    if record_id in state.st_record_fields then {
        let fields = state.st_record_fields[record_id]
        let mutable i = 0
        while i < fields.length() {
            if fields[i] == name then {
                return i
            }
            i += 1
        }
    }
    return -1
}

function interp_internal_find_choice_field(state: Stage1XrtInterpState, choice_id: integer, variant_id: integer, name: string) -> integer {
    let key = string(choice_id) + "#" + string(variant_id)
    if key in state.st_choice_variant_fields then {
        let fields = state.st_choice_variant_fields[key]
        let mutable i = 0
        while i < fields.length() {
            if fields[i] == name then {
                return i
            }
            i += 1
        }
    }
    return -1
}

function interp_internal_member_get(mutable state: Stage1XrtInterpState, objv: any, name: string) -> any {
    if not (objv is InterpRef) then {
        stage1_interp_heap_panic("member access needs a record value")
    }
    let h = (objv as InterpRef).h
    let obj = state.st_objs[h]
    if obj.o_kind == STAGE1_INTERP_KIND_RECORD then {
        let idx = interp_internal_find_record_field(state, obj.o_aux, name)
        if idx < 0 or idx >= obj.o_fields.length() then {
            stage1_interp_heap_panic("record/choice has no such field")
        }
        return obj.o_fields[idx]
    }
    if obj.o_kind == STAGE1_INTERP_KIND_CHOICE then {
        let idx = interp_internal_find_choice_field(state, obj.o_aux, obj.o_aux2, name)
        if idx < 0 or idx >= obj.o_fields.length() then {
            stage1_interp_heap_panic("record/choice has no such field")
        }
        return obj.o_fields[idx]
    }
    stage1_interp_heap_panic("member access needs a record or choice value")
    return none
}

function interp_internal_member_set(mutable state: Stage1XrtInterpState, objv: any, name: string, value: any) {
    if not (objv is InterpRef) then {
        stage1_interp_heap_panic("member assignment needs a record value")
    }
    let h = (objv as InterpRef).h
    let obj = state.st_objs[h]
    if obj.o_kind == STAGE1_INTERP_KIND_RECORD then {
        let idx = interp_internal_find_record_field(state, obj.o_aux, name)
        if idx < 0 or idx >= obj.o_fields.length() then {
            stage1_interp_heap_panic("record/choice has no such field")
        }
        stage1_interp_heap_edge_set(state, h, idx, value)
        return
    }
    if obj.o_kind == STAGE1_INTERP_KIND_CHOICE then {
        let idx = interp_internal_find_choice_field(state, obj.o_aux, obj.o_aux2, name)
        if idx < 0 or idx >= obj.o_fields.length() then {
            stage1_interp_heap_panic("record/choice has no such field")
        }
        stage1_interp_heap_edge_set(state, h, idx, value)
        return
    }
    stage1_interp_heap_panic("member assignment needs a record or choice value")
}

function interp_internal_list_index(state: Stage1XrtInterpState, objv: any, message_not_list: string) -> integer {
    if not (objv is InterpRef) then {
        stage1_interp_heap_panic(message_not_list)
    }
    let h = (objv as InterpRef).h
    if h < 0 or h >= state.st_objs.length() then {
        stage1_interp_heap_panic(message_not_list)
    }
    if state.st_objs[h].o_kind != STAGE1_INTERP_KIND_LIST then {
        stage1_interp_heap_panic(message_not_list)
    }
    return h
}

// ---------------------------------------------------------------- calls

function interp_internal_make_call_slots(mutable state: Stage1XrtInterpState, func_idx: integer, arg_values: [any]) -> [any] {
    let func = state.st_prog.functions[func_idx]
    let slots = interp_internal_new_slots(func.xnslots)
    let mutable s = slots
    let mutable i = 0
    while i < func.xparams.length() and i < arg_values.length() {
        let ps = func.xparams[i]
        if ps >= 0 and ps < s.length() then {
            s[ps] = arg_values[i]
        }
        i += 1
    }
    return slots
}

function interp_internal_push_call(mutable state: Stage1XrtInterpState, func_idx: integer, arg_values: [any], return_slot: integer) {
    let slots = interp_internal_make_call_slots(state, func_idx, arg_values)
    interp_internal_push_frame(state, func_idx, return_slot, slots)
    state.st_call_count += 1
}

// Builds ordered user arguments for a closure call (named-argument support
// mirroring runtime x_call_closure).
function interp_internal_order_closure_args(func: Stage1XirFunc, args: [Stage1XirClosureArg], slot_values: [any]) -> [any] {
    let nuser = func.xparams.length() - func.xcapture_count
    let mutable has_named = false
    let mutable i = 0
    while i < args.length() {
        when args[i].arg_name is {
            Option.some(value: _n) => { has_named = true }
            Option.none => { }
        }
        i += 1
    }
    if not has_named then {
        if args.length() != nuser then {
            stage1_interp_heap_panic("function value called with the wrong number of arguments")
        }
        let mutable out: [any] = []
        i = 0
        while i < args.length() {
            out.push(slot_values[i])
            i += 1
        }
        return out
    }
    // Named-argument ordering.
    let mutable used: [boolean] = []
    let mutable ordered: [any] = []
    i = 0
    while i < nuser {
        used.push(false)
        ordered.push(())
        i += 1
    }
    let mutable next_pos = 0
    i = 0
    while i < args.length() {
        let arg = args[i]
        let mutable idx = -1
        when arg.arg_name is {
            Option.none => {
                while next_pos < nuser and used[next_pos] {
                    next_pos += 1
                }
                if next_pos >= nuser then {
                    stage1_interp_heap_panic("too many arguments for function value")
                }
                idx = next_pos
                next_pos += 1
            }
            Option.some(value: nm) => {
                if func.xparam_names.length() == 0 then {
                    stage1_interp_heap_panic("function value has no parameter names")
                }
                let mutable j = 0
                while j < nuser and j < func.xparam_names.length() {
                    if func.xparam_names[j] == nm then {
                        idx = j
                        break
                    }
                    j += 1
                }
                if idx < 0 then {
                    stage1_interp_heap_panic("function value has no such named parameter")
                }
            }
        }
        if used[idx] then {
            stage1_interp_heap_panic("function value argument is given more than once")
        }
        used[idx] = true
        ordered[idx] = slot_values[i]
        i += 1
    }
    i = 0
    while i < nuser {
        if not used[i] then {
            stage1_interp_heap_panic("missing argument for function value")
        }
        i += 1
    }
    return ordered
}

function interp_internal_push_closure_call(mutable state: Stage1XrtInterpState, fnv: any, args: [Stage1XirClosureArg], slot_values: [any], return_slot: integer) {
    if not (fnv is InterpRef) then {
        stage1_interp_heap_panic("call target is not a function")
    }
    let h = (fnv as InterpRef).h
    if h < 0 or h >= state.st_objs.length() or state.st_objs[h].o_kind != STAGE1_INTERP_KIND_CLOSURE then {
        stage1_interp_heap_panic("call target is not a function")
    }
    let closure = state.st_objs[h]
    let fname = closure.o_name
    if not (fname in state.st_function_index) then {
        stage1_interp_heap_panic("call target is not a function")
    }
    let func_idx = state.st_function_index[fname]
    let func = state.st_prog.functions[func_idx]
    let user_values = interp_internal_order_closure_args(func, args, slot_values)
    let slots = interp_internal_new_slots(func.xnslots)
    let mutable s = slots
    // Captures fill the first xcapture_count parameter slots.
    let captures = closure.o_fields
    let mutable ci = 0
    while ci < func.xcapture_count and ci < func.xparams.length() {
        let ps = func.xparams[ci]
        let mutable cv: any = none
        if ci < captures.length() then {
            cv = captures[ci]
        }
        if ps >= 0 and ps < s.length() then {
            s[ps] = cv
        }
        ci += 1
    }
    let mutable ui = 0
    while ui < user_values.length() and func.xcapture_count + ui < func.xparams.length() {
        let ps = func.xparams[func.xcapture_count + ui]
        if ps >= 0 and ps < s.length() then {
            s[ps] = user_values[ui]
        }
        ui += 1
    }
    interp_internal_push_frame(state, func_idx, return_slot, slots)
    state.st_call_count += 1
}

// ---------------------------------------------------------------- iterator helpers

function interp_internal_iter_new(mutable state: Stage1XrtInterpState, src: any) -> any {
    if src is string then {
        when stage1_interp_heap_new_iter(state, "string", none, none, none, false) is {
            Result.ok(value: r) => {
                let h = (r as InterpRef).h
                state.st_objs[h].o_any = src
                state.st_objs[h].o_aux2 = 0
                return r
            }
            Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
        }
    }
    if not (src is InterpRef) then {
        stage1_interp_heap_panic("`for` needs a list, map, string, or range")
    }
    let h = (src as InterpRef).h
    let obj = state.st_objs[h]
    if obj.o_kind == STAGE1_INTERP_KIND_LIST then {
        when stage1_interp_heap_new_iter(state, "list", src, none, none, false) is {
            Result.ok(value: r) => {
                let ih = (r as InterpRef).h
                state.st_objs[ih].o_aux2 = 0
                return r
            }
            Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
        }
    }
    if obj.o_kind == STAGE1_INTERP_KIND_MAP then {
        when stage1_interp_heap_new_iter(state, "map", src, none, none, false) is {
            Result.ok(value: r) => {
                let ih = (r as InterpRef).h
                state.st_objs[ih].o_aux2 = 0
                return r
            }
            Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
        }
    }
    if obj.o_kind == STAGE1_INTERP_KIND_RANGE then {
        let start = obj.o_fields[0]
        let stop = obj.o_fields[1]
        if not stage1_interp_format_is_integer(start) then {
            stage1_interp_heap_panic("range start must be an integer")
        }
        let inclusive = obj.o_aux == 1
        when stage1_interp_heap_new_iter(state, "range", none, start, stop, inclusive) is {
            Result.ok(value: r) => {
                let ih = (r as InterpRef).h
                let mutable fields: [any] = []
                fields.push(start)
                fields.push(stop)
                fields.push(false)
                fields.push(0)
                state.st_objs[ih].o_fields = fields
                state.st_objs[ih].o_aux2 = start as integer
                return r
            }
            Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
        }
    }
    stage1_interp_heap_panic("`for` needs a list, map, string, or range")
    return none
}

function interp_internal_iter_step(mutable state: Stage1XrtInterpState, itv: any, set_key: any, set_value: any) -> any {
    // Returns (has_next: boolean, key: any, value: any)
    if not (itv is InterpRef) then {
        stage1_interp_heap_panic("internal: bad iterator")
    }
    let ih = (itv as InterpRef).h
    if ih < 0 or ih >= state.st_objs.length() or state.st_objs[ih].o_kind != STAGE1_INTERP_KIND_ITER then {
        stage1_interp_heap_panic("internal: bad iterator")
    }
    let it = state.st_objs[ih]
    let tag = it.o_name
    if tag == "list" then {
        let src = it.o_fields[0]
        let mutable sh = -1
        if src is InterpRef then {
            sh = (src as InterpRef).h
        }
        if sh < 0 or sh >= state.st_objs.length() or not state.st_objs[sh].o_live then {
            return (false, none, none)
        }
        let xs = state.st_objs[sh].o_fields
        let pos = it.o_aux2
        if pos < 0 or pos >= xs.length() then {
            return (false, none, none)
        }
        state.st_objs[ih].o_aux2 = pos + 1
        return (true, pos, xs[pos])
    }
    if tag == "map" then {
        let src = it.o_fields[0]
        let mutable sh = -1
        if src is InterpRef then {
            sh = (src as InterpRef).h
        }
        if sh < 0 or sh >= state.st_objs.length() or not state.st_objs[sh].o_live then {
            return (false, none, none)
        }
        let xs = state.st_objs[sh].o_fields
        let mutable cursor = it.o_aux2
        while cursor + 1 < xs.length() {
            let k = xs[cursor]
            let v = xs[cursor + 1]
            cursor += 2
            state.st_objs[ih].o_aux2 = cursor
            return (true, k, v)
        }
        state.st_objs[ih].o_aux2 = cursor
        return (false, none, none)
    }
    if tag == "string" then {
        let s: string = it.o_any as string
        let step = it.o_aux2
        if step < 0 or step >= s.length() then {
            return (false, none, none)
        }
        let ch = s[step]
        state.st_objs[ih].o_aux2 = step + 1
        return (true, step, ch)
    }
    if tag == "range" then {
        let fields = it.o_fields
        let done_v: any = fields[2]
        let mutable done = false
        if done_v is boolean then {
            done = done_v as boolean
        }
        if done then {
            return (false, none, none)
        }
        let startv = fields[0]
        let stopv = fields[1]
        if not stage1_interp_format_is_integer(startv) then {
            stage1_interp_heap_panic("range start must be an integer")
        }
        if not stage1_interp_format_is_integer(stopv) then {
            stage1_interp_heap_panic("range end must be an integer")
        }
        let a: integer = startv as integer
        let b: integer = stopv as integer
        if a > b then {
            let mutable f = state.st_objs[ih].o_fields
            f[2] = true
            return (false, none, none)
        }
        let pos = it.o_aux2
        let inclusive = it.o_aux == 1
        let mutable ok = false
        if inclusive then {
            ok = pos <= b
        } else {
            ok = pos < b
        }
        if not ok then {
            let mutable f = state.st_objs[ih].o_fields
            f[2] = true
            return (false, none, none)
        }
        let step = fields[3] as integer
        state.st_objs[ih].o_fields[3] = step + 1
        if inclusive and pos == b then {
            state.st_objs[ih].o_fields[2] = true
        } else {
            state.st_objs[ih].o_aux2 = pos + 1
        }
        return (true, step, pos)
    }
    return (false, none, none)
}

// ---------------------------------------------------------------- instruction execution

// Executes instructions until the frame stack is empty.  Any host signal
// (`InterpSig.sig_trap` / `InterpSig.sig_exit`) raised during evaluation
// propagates to the caller (the public entry points catch it).
function interp_internal_run(mutable state: Stage1XrtInterpState) {
    let mutable running = true
    while running and state.st_frame_stack.length() > 0 {
        let top = state.st_frame_stack.length() - 1
        let frame = state.st_frame_stack[top]
        let fr_func = frame.fr_func
        let pc = frame.fr_pc
        let body = interp_internal_body(state, fr_func)
        if pc < 0 or pc >= body.length() then {
            stage1_interp_heap_panic("function reached its end without returning a value")
        }
        let instr = body[pc]
        state.st_frame_stack[top].fr_pc = pc + 1
        let mutable slots = frame.fr_slots
        when instr is {
            Stage1XirInstr.i_label(label: label) => { }
            Stage1XirInstr.i_const_int(payload: p) => {
                slots[p.dst] = p.value
            }
            Stage1XirInstr.i_const_float_bits(payload: p) => {
                let d: any = _runtime_binary_f64_from_bits(p.bits)
                slots[p.dst] = d
            }
            Stage1XirInstr.i_const_bool(payload: p) => {
                slots[p.dst] = p.value
            }
            Stage1XirInstr.i_const_char(payload: p) => {
                let code = p.value
                if code < 0 or code > 1114111 or (code >= 55296 and code <= 57343) then {
                    stage1_interp_heap_panic("integer is not a valid character code")
                }
                let ch: character = code as character
                slots[p.dst] = ch
            }
            Stage1XirInstr.i_const_string(payload: p) => {
                slots[p.dst] = p.text
            }
            Stage1XirInstr.i_const_unit(dst: dst) => {
                slots[dst] = ()
            }
            Stage1XirInstr.i_const_none(dst: dst) => {
                slots[dst] = none
            }
            Stage1XirInstr.i_move(payload: p) => {
                slots[p.dst] = slots[p.src]
            }
            Stage1XirInstr.i_unary(payload: p) => {
                slots[p.dst] = stage1_interp_format_unary(state, p.op, slots[p.src])
            }
            Stage1XirInstr.i_binary(payload: p) => {
                slots[p.dst] = stage1_interp_format_binary(state, p.op, slots[p.left], slots[p.right])
            }
            Stage1XirInstr.i_make_range(payload: p) => {
                when stage1_interp_heap_new_range(state, slots[p.start], slots[p.stop], p.inclusive) is {
                    Result.ok(value: r) => { slots[p.dst] = r }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_is_type(payload: p) => {
                slots[p.dst] = stage1_interp_format_is_type(state, slots[p.src], p.ty)
            }
            Stage1XirInstr.i_as_type(payload: p) => {
                slots[p.dst] = stage1_interp_format_as_type(state, slots[p.src], p.ty)
            }
            Stage1XirInstr.i_to_string_value(payload: p) => {
                slots[p.dst] = stage1_interp_format_value_to_string_val(state, slots[p.src])
            }
            Stage1XirInstr.i_concat_string(payload: p) => {
                let a = slots[p.left]
                let b = slots[p.right]
                if not (a is string) or not (b is string) then {
                    stage1_interp_heap_panic("string concatenation needs strings")
                }
                let sa: string = a as string
                let sb: string = b as string
                slots[p.dst] = sa + sb
            }
            Stage1XirInstr.i_make_list(payload: p) => {
                let mutable items: [any] = []
                let mutable i = 0
                while i < p.items.length() {
                    items.push(slots[p.items[i]])
                    i += 1
                }
                when stage1_interp_heap_new_list(state, items) is {
                    Result.ok(value: r) => { slots[p.dst] = r }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_make_map(payload: p) => {
                when stage1_interp_heap_new_map(state) is {
                    Result.ok(value: r) => {
                        let mh = (r as InterpRef).h
                        let mutable i = 0
                        while i < p.entries.length() {
                            let e = p.entries[i]
                            stage1_interp_heap_map_store(state, mh, slots[e.key], slots[e.value])
                            i += 1
                        }
                        slots[p.dst] = r
                    }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_make_tuple(payload: p) => {
                let mutable items: [any] = []
                let mutable i = 0
                while i < p.items.length() {
                    items.push(slots[p.items[i]])
                    i += 1
                }
                when stage1_interp_heap_new_tuple(state, items) is {
                    Result.ok(value: r) => { slots[p.dst] = r }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_index_get(payload: p) => {
                slots[p.dst] = stage1_interp_format_index_get(state, slots[p.obj], slots[p.index])
            }
            Stage1XirInstr.i_index_set(payload: p) => {
                stage1_interp_format_index_set(state, slots[p.obj], slots[p.index], slots[p.value])
            }
            Stage1XirInstr.i_typed_index_get(payload: p) => {
                slots[p.dst] = stage1_interp_format_index_get(state, slots[p.obj], slots[p.index])
            }
            Stage1XirInstr.i_typed_index_set(payload: p) => {
                stage1_interp_format_index_set(state, slots[p.obj], slots[p.index], slots[p.value])
            }
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                slots[p.dst] = stage1_interp_format_index_get(state, slots[p.obj], slots[p.index])
            }
            Stage1XirInstr.i_typed_list_length(payload: p) => {
                slots[p.dst] = stage1_interp_format_length_of(state, slots[p.obj])
            }
            Stage1XirInstr.i_typed_builder_clear(payload: p) => {
                let v = slots[p.obj]
                let h = interp_internal_builder_receiver(state, v, "clear needs a list, map, or string builder")
                let mutable sb: any = stage1_interp_heap_builder_of(state, h)
                sb.clear()
                slots[p.dst] = ()
            }
            Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
                let v = slots[p.obj]
                let h = interp_internal_builder_receiver(state, v, "append_char is available on string builders")
                let mutable sb: any = stage1_interp_heap_builder_of(state, h)
                let value = slots[p.value]
                if value is character then {
                    sb.append_char(value as character)
                } else if value is integer then {
                    let iv: integer = value as integer
                    if iv < 0 or iv > 1114111 then {
                        stage1_interp_heap_panic("append_char needs a character")
                    }
                    sb.append_char(iv as character)
                } else {
                    stage1_interp_heap_panic("append_char needs a character")
                }
                slots[p.dst] = ()
            }
            Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
                let v = slots[p.obj]
                let h = interp_internal_builder_receiver(state, v, "to_string needs a string builder")
                let sb: any = stage1_interp_heap_builder_of(state, h)
                let text: string = sb.to_string()
                slots[p.dst] = text
            }
            Stage1XirInstr.i_slice_get(payload: p) => {
                let mutable startv: any = none
                when p.start is {
                    Stage1XirSliceStart.start_none => { startv = none }
                    Stage1XirSliceStart.start_slot(slot: s) => { startv = slots[s] }
                }
                let mutable stopv: any = none
                let mutable stop_kind = 0
                when p.stop is {
                    Stage1XirSliceStop.stop_none => { stop_kind = 0 }
                    Stage1XirSliceStop.stop_until(slot: s) => { stopv = slots[s]; stop_kind = 1 }
                    Stage1XirSliceStop.stop_through(slot: s) => { stopv = slots[s]; stop_kind = 2 }
                }
                slots[p.dst] = stage1_interp_format_slice_get(state, slots[p.obj], startv, stopv, stop_kind)
            }
            Stage1XirInstr.i_field_get(payload: p) => {
                let v = slots[p.obj]
                if not (v is InterpRef) then {
                    stage1_interp_heap_panic("field access needs a record, choice, or tuple value")
                }
                let h = (v as InterpRef).h
                let obj = state.st_objs[h]
                if (obj.o_kind == STAGE1_INTERP_KIND_RECORD or obj.o_kind == STAGE1_INTERP_KIND_CHOICE or obj.o_kind == STAGE1_INTERP_KIND_TUPLE) and p.index >= 0 and p.index < obj.o_fields.length() then {
                    slots[p.dst] = obj.o_fields[p.index]
                } else {
                    stage1_interp_heap_panic("field access needs a record, choice, or tuple value")
                }
            }
            Stage1XirInstr.i_field_set(payload: p) => {
                let v = slots[p.obj]
                if not (v is InterpRef) then {
                    stage1_interp_heap_panic("field assignment needs a record, choice, or tuple value")
                }
                let h = (v as InterpRef).h
                let obj = state.st_objs[h]
                if (obj.o_kind == STAGE1_INTERP_KIND_RECORD or obj.o_kind == STAGE1_INTERP_KIND_CHOICE or obj.o_kind == STAGE1_INTERP_KIND_TUPLE) and p.index >= 0 and p.index < obj.o_fields.length() then {
                    stage1_interp_heap_edge_set(state, h, p.index, slots[p.value])
                } else {
                    stage1_interp_heap_panic("field assignment needs a record, choice, or tuple value")
                }
            }
            Stage1XirInstr.i_typed_field_get(payload: p) => {
                let v = slots[p.obj]
                if not (v is InterpRef) then {
                    stage1_interp_heap_panic("field access needs a record value of the expected type")
                }
                let h = (v as InterpRef).h
                let obj = state.st_objs[h]
                if obj.o_kind == STAGE1_INTERP_KIND_RECORD and obj.o_aux == p.record_id and p.index >= 0 and p.index < obj.o_fields.length() then {
                    slots[p.dst] = obj.o_fields[p.index]
                } else {
                    slots[p.dst] = interp_internal_member_get(state, v, p.name)
                }
            }
            Stage1XirInstr.i_typed_field_set(payload: p) => {
                let v = slots[p.obj]
                if not (v is InterpRef) then {
                    stage1_interp_heap_panic("field assignment needs a record value of the expected type")
                }
                let h = (v as InterpRef).h
                let obj = state.st_objs[h]
                if obj.o_kind == STAGE1_INTERP_KIND_RECORD and obj.o_aux == p.record_id and p.index >= 0 and p.index < obj.o_fields.length() then {
                    stage1_interp_heap_edge_set(state, h, p.index, slots[p.value])
                } else {
                    interp_internal_member_set(state, v, p.name, slots[p.value])
                }
            }
            Stage1XirInstr.i_member_get(payload: p) => {
                slots[p.dst] = interp_internal_member_get(state, slots[p.obj], p.name)
            }
            Stage1XirInstr.i_member_set(payload: p) => {
                interp_internal_member_set(state, slots[p.obj], p.name, slots[p.value])
            }
            Stage1XirInstr.i_record_new(payload: p) => {
                let mutable items: [any] = []
                let mutable i = 0
                while i < p.fields.length() {
                    items.push(slots[p.fields[i]])
                    i += 1
                }
                let mutable tname = "<record>"
                if p.record_id in state.st_record_names then {
                    tname = state.st_record_names[p.record_id]
                }
                when stage1_interp_heap_new_record(state, p.record_id, tname, items) is {
                    Result.ok(value: r) => { slots[p.dst] = r }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_choice_new(payload: p) => {
                let mutable items: [any] = []
                let mutable i = 0
                while i < p.fields.length() {
                    items.push(slots[p.fields[i]])
                    i += 1
                }
                let mutable tname = "<choice>"
                if p.choice_id in state.st_choice_names then {
                    tname = state.st_choice_names[p.choice_id]
                }
                let vkey = string(p.choice_id) + "#" + string(p.variant_id)
                let mutable vname = "variant"
                if vkey in state.st_choice_variant_names then {
                    vname = state.st_choice_variant_names[vkey]
                }
                when stage1_interp_heap_new_choice(state, p.choice_id, p.variant_id, tname, vname, items) is {
                    Result.ok(value: r) => { slots[p.dst] = r }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_choice_test(payload: p) => {
                let v = slots[p.src]
                let mutable result = false
                if v is InterpRef then {
                    let h = (v as InterpRef).h
                    let obj = state.st_objs[h]
                    if obj.o_kind == STAGE1_INTERP_KIND_CHOICE and obj.o_aux == p.choice_id and obj.o_aux2 == p.variant_id then {
                        result = true
                    }
                }
                slots[p.dst] = result
            }
            Stage1XirInstr.i_tuple_get(payload: p) => {
                let v = slots[p.obj]
                if not (v is InterpRef) then {
                    stage1_interp_heap_panic("tuple access needs a tuple value")
                }
                let h = (v as InterpRef).h
                let obj = state.st_objs[h]
                if obj.o_kind != STAGE1_INTERP_KIND_TUPLE then {
                    stage1_interp_heap_panic("tuple pattern needs a tuple value")
                }
                if p.index < 0 or p.index >= obj.o_fields.length() then {
                    stage1_interp_heap_panic("tuple index is out of range")
                }
                slots[p.dst] = obj.o_fields[p.index]
            }
            Stage1XirInstr.i_call(payload: p) => {
                if not (p.name in state.st_function_index) then {
                    stage1_interp_heap_panic("call to undefined function `" + p.name + "`")
                }
                let func_idx = state.st_function_index[p.name]
                let mutable arg_values: [any] = []
                let mutable i = 0
                while i < p.args.length() {
                    arg_values.push(slots[p.args[i]])
                    i += 1
                }
                interp_internal_push_call(state, func_idx, arg_values, p.dst)
            }
            Stage1XirInstr.i_call_closure(payload: p) => {
                let mutable slot_values: [any] = []
                let mutable i = 0
                while i < p.args.length() {
                    slot_values.push(slots[p.args[i].slot])
                    i += 1
                }
                interp_internal_push_closure_call(state, slots[p.fn], p.args, slot_values, p.dst)
            }
            Stage1XirInstr.i_make_closure(payload: p) => {
                let mutable captures: [any] = []
                let mutable i = 0
                while i < p.captures.length() {
                    captures.push(slots[p.captures[i]])
                    i += 1
                }
                when stage1_interp_heap_new_closure(state, p.name, captures) is {
                    Result.ok(value: r) => { slots[p.dst] = r }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_box_new(payload: p) => {
                when stage1_interp_heap_new_box(state, slots[p.init]) is {
                    Result.ok(value: r) => { slots[p.dst] = r }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_box_get(payload: p) => {
                let v = slots[p.box]
                if not (v is InterpRef) then {
                    stage1_interp_heap_panic("internal: boxed variable is not an object")
                }
                let h = (v as InterpRef).h
                let obj = state.st_objs[h]
                if obj.o_kind != STAGE1_INTERP_KIND_BOX then {
                    stage1_interp_heap_panic("internal: boxed variable has wrong kind")
                }
                slots[p.dst] = obj.o_fields[0]
            }
            Stage1XirInstr.i_box_set(payload: p) => {
                let v = slots[p.box]
                if not (v is InterpRef) then {
                    stage1_interp_heap_panic("internal: boxed variable is not an object")
                }
                let h = (v as InterpRef).h
                let obj = state.st_objs[h]
                if obj.o_kind != STAGE1_INTERP_KIND_BOX then {
                    stage1_interp_heap_panic("internal: boxed variable has wrong kind")
                }
                stage1_interp_heap_edge_set(state, h, 0, slots[p.value])
            }
            Stage1XirInstr.i_channel_new(dst: dst) => {
                when stage1_interp_heap_new_channel(state) is {
                    Result.ok(value: r) => { slots[dst] = r }
                    Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
                }
            }
            Stage1XirInstr.i_channel_send(payload: p) => {
                stage1_interp_builtins_method(state, slots[p.channel], "send", [slots[p.value]])
            }
            Stage1XirInstr.i_channel_receive(payload: p) => {
                let mutable arg_list: [any] = []
                slots[p.dst] = stage1_interp_builtins_method(state, slots[p.channel], "receive", arg_list)
            }
            Stage1XirInstr.i_builtin(payload: p) => {
                let mutable arg_values: [any] = []
                let mutable i = 0
                while i < p.args.length() {
                    arg_values.push(slots[p.args[i]])
                    i += 1
                }
                let result = stage1_interp_builtins_builtin(state, p.name, arg_values)
                slots[p.dst] = result
            }
            Stage1XirInstr.i_inline_asm(payload: p) => {
                stage1_interp_heap_panic("interpreter: inline assembly is not supported by the pure-X interpreter")
            }
            Stage1XirInstr.i_method_call(payload: p) => {
                let mutable arg_values: [any] = []
                let mutable i = 0
                while i < p.args.length() {
                    arg_values.push(slots[p.args[i]])
                    i += 1
                }
                slots[p.dst] = stage1_interp_builtins_method(state, slots[p.receiver], p.name, arg_values)
            }
            Stage1XirInstr.i_iter_new(payload: p) => {
                let r = interp_internal_iter_new(state, slots[p.src])
                slots[p.dst] = r
            }
            Stage1XirInstr.i_iter_step(payload: p) => {
                let r = interp_internal_iter_step(state, slots[p.iter], none, none)
                let (has_next, key, value) = r
                if has_next then {
                    slots[p.dst] = true
                    slots[p.key] = key
                    slots[p.value] = value
                } else {
                    slots[p.dst] = false
                    slots[p.key] = none
                    slots[p.value] = none
                }
            }
            Stage1XirInstr.i_get_global(payload: p) => {
                if p.name in state.st_global_index then {
                    let gi = state.st_global_index[p.name]
                    slots[p.dst] = state.st_globals[gi]
                } else {
                    stage1_interp_heap_panic("unknown global `" + p.name + "`")
                }
            }
            Stage1XirInstr.i_set_global(payload: p) => {
                if p.name in state.st_global_index then {
                    let gi = state.st_global_index[p.name]
                    let mutable gs = state.st_globals
                    gs[gi] = slots[p.src]
                } else {
                    stage1_interp_heap_panic("unknown global `" + p.name + "`")
                }
            }
            Stage1XirInstr.i_jump(label: label) => {
                state.st_frame_stack[top].fr_pc = interp_internal_label_target(state, fr_func, label)
            }
            Stage1XirInstr.i_jump_if_false(payload: p) => {
                let v = slots[p.src]
                if not (v is boolean) then {
                    stage1_interp_heap_panic("condition must be a boolean")
                }
                let b: boolean = v as boolean
                if not b then {
                    state.st_frame_stack[top].fr_pc = interp_internal_label_target(state, fr_func, p.label)
                }
            }
            Stage1XirInstr.i_jump_if_true(payload: p) => {
                let v = slots[p.src]
                if not (v is boolean) then {
                    stage1_interp_heap_panic("condition must be a boolean")
                }
                let b: boolean = v as boolean
                if b then {
                    state.st_frame_stack[top].fr_pc = interp_internal_label_target(state, fr_func, p.label)
                }
            }
            Stage1XirInstr.i_return(value: value) => {
                let mutable rv: any = ()
                when value is {
                    Option.some(value: s) => { rv = slots[s] }
                    Option.none => { rv = () }
                }
                interp_internal_return(state, rv)
            }
            Stage1XirInstr.i_throw(src: src) => {
                state.st_throw_active = true
                state.st_throw_value = slots[src]
                interp_internal_return(state, none)
            }
            Stage1XirInstr.i_set_throw(src: src) => {
                state.st_throw_active = true
                state.st_throw_value = slots[src]
            }
            Stage1XirInstr.i_clear_throw => {
                state.st_throw_active = false
                state.st_throw_value = none
            }
            Stage1XirInstr.i_get_thrown(dst: dst) => {
                slots[dst] = state.st_throw_value
            }
            Stage1XirInstr.i_jump_if_throw(label: label) => {
                if state.st_throw_active then {
                    state.st_frame_stack[top].fr_pc = interp_internal_label_target(state, fr_func, label)
                }
            }
            Stage1XirInstr.i_rethrow => {
                interp_internal_return(state, none)
            }
            Stage1XirInstr.i_fail(message: message) => {
                stage1_interp_heap_panic(message)
            }
            Stage1XirInstr.i_nop => { }
        }
        // Per-instruction bookkeeping: clear allocation temporaries (their
        // values are now reachable from frame slots/globals or garbage) and
        // run a policy collection when the allocation budget is due.
        stage1_interp_heap_temps_clear(state)
        if state.st_alloc_since_gc >= state.st_gc_period or state.st_gc_memory_limit > 0 then {
            stage1_interp_heap_maybe_collect(state)
        }
        if state.st_throw_active and state.st_frame_stack.length() == 0 then {
            // Top-level throw left the frame stack empty: stop the loop.
            running = false
        }
    }
}

function interp_internal_builder_receiver(state: Stage1XrtInterpState, v: any, message: string) -> integer {
    if v is InterpRef then {
        let h = (v as InterpRef).h
        if h >= 0 and h < state.st_objs.length() and state.st_objs[h].o_kind == STAGE1_INTERP_KIND_BUILDER then {
            return h
        }
    }
    stage1_interp_heap_panic(message)
    return -1
}

// ---------------------------------------------------------------- execution outcome

function interp_internal_gc_name_of(state: Stage1XrtInterpState) -> string {
    return stage1_xrt_gc_facade.active_name(state.st_facade)
}

function interp_internal_outcome_from_state(state: Stage1XrtInterpState, ok: boolean, exit_code: integer, error_text: string) -> InterpRunOutcome {
    return InterpRunOutcome(
        ro_ok: ok,
        ro_exit_code: exit_code,
        ro_error: error_text,
        ro_stdout: stage1_interp_heap_output_text(state),
        ro_stderr: stage1_interp_heap_stderr_text(state),
        ro_gc_name: interp_internal_gc_name_of(state),
        ro_gc_cycles: state.st_gc_cycles,
        ro_gc_reclaimed_objects: state.st_gc_reclaimed_objects,
        ro_gc_live_objects: state.st_gc_live_objects,
        ro_gc_live_bytes: state.st_gc_live_bytes,
        ro_gc_allocations: state.st_gc_total_allocations,
        ro_items: state.st_objs.length())
}

function interp_internal_argv(args: [string]) -> [string] {
    let mutable argv: [string] = []
    argv.push("interp")
    let mutable i = 0
    while i < args.length() {
        argv.push(args[i])
        i += 1
    }
    return argv
}

function interp_internal_exec_into_state(mutable state: Stage1XrtInterpState, prog: Stage1XirProgram) -> InterpRunOutcome {
    let mutable ok = false
    let mutable exit_code = 0
    let mutable error_text = ""
    try {
        // 1. constant initialization body (may be empty when no constants)
        if prog.init_body.length() > 0 then {
            let init_slots = interp_internal_new_slots(prog.init_slots)
            interp_internal_push_frame(state, -1, -1, init_slots)
            interp_internal_run(state)
        }
        if state.st_throw_active then {
            let tv = state.st_throw_value
            error_text = "X runtime error: unhandled throw: " + stage1_interp_format_value_to_string(state, tv)
        } else {
            // 2. main
            let mutable main_idx = -1
            if prog.main_name in state.st_function_index then {
                main_idx = state.st_function_index[prog.main_name]
            }
            if main_idx < 0 then {
                error_text = "interpreter: program has no `main` function"
            } else {
                let mutable empty_args: [any] = []
                interp_internal_push_call(state, main_idx, empty_args, -1)
                interp_internal_run(state)
                if state.st_throw_active then {
                    let tv = state.st_throw_value
                    error_text = "X runtime error: unhandled throw: " + stage1_interp_format_value_to_string(state, tv)
                } else {
                    ok = true
                    if state.st_exit_requested then {
                        exit_code = state.st_exit_code
                    } else {
                        exit_code = 0
                    }
                }
            }
        }
    } catch err: InterpSig {
        when err is {
            InterpSig.sig_trap(message: m) => {
                ok = false
                error_text = "X runtime error: " + m
            }
            InterpSig.sig_exit(code: c) => {
                ok = true
                exit_code = c
            }
        }
    }
    return interp_internal_outcome_from_state(state, ok, exit_code, error_text)
}

// ---------------------------------------------------------------- public entry points

function interp_default_gc_name() -> string {
    return stage1_xrt_gc.kind_name(stage1_xrt_gc.default_kind())
}

// Returns the active collector name a facade created with `gc_kind_name`
// would use without running a program ("" / "default" -> "lxr").
function interp_active_gc_name(gc_kind_name: string) -> Result<string, string> {
    when stage1_xrt_gc_facade.create_with_name(gc_kind_name) is {
        Result.ok(value: facade) => {
            return Result.ok(value: stage1_xrt_gc_facade.active_name(facade))
        }
        Result.error(problem: e) => {
            return Result.error(problem: "interpreter: " + e.message)
        }
    }
    return Result.error(problem: "interpreter: unreachable")
}

function interp_run_capture(prog: Stage1XirProgram, gc_kind_name: string, args: [string]) -> InterpRunOutcome {
    let argv = interp_internal_argv(args)
    when stage1_interp_heap_state_new(gc_kind_name, prog, argv, true) is {
        Result.ok(value: st0) => {
            let mutable state = st0
            return interp_internal_exec_into_state(state, prog)
        }
        Result.error(problem: e) => {
            return InterpRunOutcome(
                ro_ok: false,
                ro_exit_code: 1,
                ro_error: "interpreter: " + e,
                ro_stdout: "",
                ro_stderr: "",
                ro_gc_name: "",
                ro_gc_cycles: 0,
                ro_gc_reclaimed_objects: 0,
                ro_gc_live_objects: 0,
                ro_gc_live_bytes: 0,
                ro_gc_allocations: 0,
                ro_items: 0)
        }
    }
    return InterpRunOutcome(
        ro_ok: false,
        ro_exit_code: 1,
        ro_error: "interpreter: unreachable",
        ro_stdout: "",
        ro_stderr: "",
        ro_gc_name: "",
        ro_gc_cycles: 0,
        ro_gc_reclaimed_objects: 0,
        ro_gc_live_objects: 0,
        ro_gc_live_bytes: 0,
        ro_gc_allocations: 0,
        ro_items: 0)
}

function interp_exec_program(prog: Stage1XirProgram, gc_kind_name: string, args: [string]) -> Result<integer, string> {
    let out = interp_run_capture(prog, gc_kind_name, args)
    if out.ro_stdout.length() > 0 then {
        write_string(out.ro_stdout)
    }
    if out.ro_stderr.length() > 0 then {
        let ignored = _runtime_io_write(3, _runtime_bytes_from_string(out.ro_stderr))
    }
    if out.ro_ok then {
        return Result.ok(value: out.ro_exit_code)
    }
    return Result.error(problem: out.ro_error)
}

// Round-4 adapter alias.
function interp_eval_in_state(prog: Stage1XirProgram, gc_kind_name: string, args: [string]) -> Result<integer, string> {
    return interp_exec_program(prog, gc_kind_name, args)
}

// Evaluates a textual XIR program file (`stage1_xir.dump_program` format)
// with the chosen collector.  Parsing lives in `stage1_interp_parse.x`; this
// module imports it only inside `interp_eval_xir_file` callers (see
// `stage1_interp_file.x`) to keep the core evaluator dependency-light.
function interp_eval_xir_program(prog: Stage1XirProgram, gc_kind_name: string) -> Result<integer, string> {
    return interp_exec_program(prog, gc_kind_name, [])
}

// Reads a textual XIR program file (`stage1_xir.dump_program` output), parses
// it, and evaluates it with the collector named by `gc_kind_name` ("" / "default"
// -> LXR).  Returns Ok(exit_code) or Error(message).
function interp_eval_xir_file(path: string, gc_kind_name: string) -> Result<integer, string> {
    let mutable text = ""
    let r: any = _runtime_fs_read_all(path)
    let (status, payload) = r
    let stt = status as integer
    if stt != 0 then {
        return Result.error(problem: "interpreter: cannot read XIR file `" + path + "`: " + string(payload))
    }
    let decoded: any = _runtime_bytes_to_string(payload)
    if decoded == none then {
        return Result.error(problem: "interpreter: XIR file `" + path + "` is not valid UTF-8")
    }
    text = decoded as string
    when stage1_interp_xir_parse.parse(text) is {
        Result.ok(value: prog) => {
            return interp_exec_program(prog, gc_kind_name, [])
        }
        Result.error(problem: e) => {
            return Result.error(problem: "interpreter: XIR parse error in `" + path + "`: " + e)
        }
    }
    return Result.error(problem: "interpreter: unreachable")
}
