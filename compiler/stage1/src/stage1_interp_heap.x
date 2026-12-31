// X stage1 pure-X XIR interpreter: interpreter heap, value model, and GC binding
// (module stage1_interp_heap)
//
// This module is the heap half of the 100% X written XIR interpreter.  Every
// dynamically allocated X value (list, map, tuple, record, choice, box,
// closure, range, iterator, builder, channel, bytes, task group) is represented
// by a canonical `InterpRef{h}` handle whose `h` indexes the interpreter
// object table `st_objs`.  Scalars (integer, float, boolean, character,
// immutable string, unit, none) travel as ordinary X values.
//
// GC binding (all pure-X collectors through `stage1_xrt_gc_facade.x`, default
// LXR; switchable to zgc / greentea / datas / mark-sweep):
//   - Each interpreter object owns exactly one facade reference object
//     allocation (`alloc_refs(facade, 0)` for kind=datas and
//     `alloc_refs(facade, size)` for kinds=marksweep, greentea and lxr may fail
//     when size=0; for those kinds the allocation size is `edges_cap`, minimum
//     1).  The object's facade id (`o_gc_id`) is the collector cell; the
//     stable facade handle (`o_handle`) survives relocation, evacuation and
//     datas renumbering.
//   - Reference edges: every `InterpRef` stored inside an object is mirrored
//     into the object's facade ref slots with `set_ref` (write barrier:
//     LXR RC field-log/SATB, ZGC colored store barrier, Green Tea hybrid
//     barrier, DATAS card marking, mark-sweep plain store).  Lists, tuples,
//     records, choices, boxes, closures and ranges use one facade slot per
//     `o_fields` element (at index i).  Maps are stored as an alternating
//     key/value payload in `o_fields` (keys at even indexes, values at odd
//     indexes), so their entries are mirrored too; `o_any` additionally keeps
//     a host `{any: any}` index map for O(1) lookup.  Iterators keep the live
//     source reference in facade slot 0 and their position in o_aux/o_aux2.
//     Channels keep the pending value in facade slot 0.
//   - `alloc_obj` allocates `max(1, cap)` reference slots up front (cap is the
//     expected field count).  When an object needs to grow beyond its mirror
//     capacity (`mk_*` constructors compute the final capacity, mutation
//     `push`/map insert calls `edge_append`), the heap allocates a fresh
//     larger facade refs object, copies the edge mirror across, calls
//     `handle_update` so the handle now names the new cell, then releases the
//     old cell.  All interpreter identity is the oid (`InterpRef.h`), never a
//     backend id.
//   - Roots: the roots computed by `root_sync` are registered with the facade
//     right before a collection: every reachable interpreter object gets
//     `root_add(current backend id)`.  For frame slots the stack-map path
//     (`stage1_xrt_stackmaps` slot offsets + `root_frame` + `scan_roots`) is
//     exercised as well.  After collection every handle is re-resolved in one
//     batch (`resolve_handles`); objects whose handle no longer resolves were
//     reclaimed: their side-table entry is cleared, the handle is released and
//     the oid is recycled through `st_free_oids`.
//   - Allocation policy: `maybe_collect` runs a collection when
//     `st_alloc_since_gc >= st_gc_period` (adaptive to `st_gc_percent` and the
//     live object count) or when `st_gc_memory_limit` is exceeded.  Every
//     backend OOM makes `alloc_obj` force `collect(full=true)` and retry.
//   - DATAS performs hidden budget collections inside `alloc`; `alloc_obj`
//     compares `total_collections` before/after the call and immediately
//     refreshes all ids on a hidden collection.  Every live object is rooted
//     right after creation for DATAS so hidden collections keep it.
//   - The cycle liveness check is metadata-only and does NOT keep objects
//     alive: `internal_edge_targets` / `internal_mark_live` are used after a
//     collection to confirm which side-table objects survived.
//
// Public API (qualified as stage1_interp_heap.<name>):
//   Constants: STAGE1_INTERP_KIND_*
//   Types: InterpRef, InterpObj, Stage1XrtInterpFrame, Stage1XrtInterpState,
//          InterpSig
//   state_new(gc_name, prog, argv, capture) -> Result<Stage1XrtInterpState, string>
//   null_ref() -> InterpRef, ref_h(r) -> integer, ref_of(state, h) -> InterpRef
//   obj_at(state, h) -> InterpObj, obj_live(state, h), obj_count(state)
//   new_list(items), new_tuple(items), new_record(id, type, fields),
//   new_choice(cid, vid, type, vname, fields), new_box(init),
//   new_closure(name, captures), new_range(start, stop, inclusive),
//   new_iter(tag, src, start, stop, inclusive), new_builder(sb),
//   new_bytes(data), new_map(), new_channel(), new_taskgroup()
//     (mutable state, ...) -> Result<InterpRef, string>
//   edge_set(mutable state, h, index, target_ref)
//   edge_append(mutable state, h, ref_value) -> Result<integer, string>
//   edge_clear_all(mutable state, h), edge_capacity(state, h) -> integer
//   list_push(mutable state, h, value), list_pop(mutable state, h) -> any
//   map_key_index(state, h, key) -> integer
//   map_load(mutable state, h, key) -> any, map_store(mutable state, h, key, value)
//   map_load_opt(state, h, key) -> (boolean, any)
//   map_clear(mutable state, h), map_keys(mutable state, h) -> Result<InterpRef, string>
//   map_values(mutable state, h) -> Result<InterpRef, string>
//   map_length(state, h) -> integer
//   builder_of(state, h) -> any
//   temp_add(mutable state, h), temps_clear(mutable state)
//   refresh(mutable state), collect(mutable state, full) -> boolean,
//   maybe_collect(mutable state), gc_stats(state), live_count(state)
//   output_append(mutable state, text), output_flush(mutable state),
//   output_text(state), stderr_text(state), stderr_append(mutable state, text)
//   panic(message), exit(code)

module stage1_interp_heap

import errors
import stage1_xrt
import stage1_xrt_gc
import stage1_xrt_gc_facade
import stage1_xrt_stackmaps
import stage1_xir

// ---------------------------------------------------------------- object kinds

constant STAGE1_INTERP_KIND_LIST = 1
constant STAGE1_INTERP_KIND_MAP = 2
constant STAGE1_INTERP_KIND_TUPLE = 3
constant STAGE1_INTERP_KIND_RECORD = 4
constant STAGE1_INTERP_KIND_CHOICE = 5
constant STAGE1_INTERP_KIND_BOX = 6
constant STAGE1_INTERP_KIND_CLOSURE = 7
constant STAGE1_INTERP_KIND_RANGE = 8
constant STAGE1_INTERP_KIND_ITER = 9
constant STAGE1_INTERP_KIND_BUILDER = 10
constant STAGE1_INTERP_KIND_CHANNEL = 11
constant STAGE1_INTERP_KIND_BYTES = 12
constant STAGE1_INTERP_KIND_TASKGROUP = 13
constant STAGE1_INTERP_KIND_CELL = 14

// ---------------------------------------------------------------- types

record InterpRef {
    h: integer,
}

record InterpObj {
    o_id: integer,
    o_ref: InterpRef,         // canonical reference value for this object
    o_handle: integer,        // stable facade handle (GC cell identity)
    o_kind: integer,          // STAGE1_INTERP_KIND_*
    o_gc_id: integer,         // current backend object id (-1 when dead)
    o_fields: [any],          // list items / tuple,record,choice fields / closure captures / range [start,stop] / map alternating k,v
    o_name: string,           // closure function name, record type name, choice type name, iter source kind
    o_aux: integer,           // record id | choice id | choice variant id | iterator position | channel present | range inclusive
    o_aux2: integer,          // iterator step | map live count
    o_any: any,               // map host index map | StringBuilder | Bytes | channel value | variant name
    o_live: boolean,
    o_edge_cap: integer,      // facade ref slot capacity mirrored for this object
}

record Stage1XrtInterpFrame {
    fr_func: integer,          // function index in st_prog.functions; -1 = init body
    fr_return_slot: integer,   // caller slot receiving the result (slot index in caller frame; -1 top-level)
    fr_pc: integer,            // next instruction index
    fr_slots: [any],
    fr_nslots: integer,
}

record Stage1XrtInterpState {
    st_facade: Stage1XrtGcFacade,
    st_kind_code: integer,
    st_objs: [InterpObj],
    st_free_oids: [integer],
    st_temps: [integer],
    st_globals: [any],
    st_global_names: [string],
    st_global_index: {string: integer},
    st_prog: Stage1XirProgram,
    st_function_index: {string: integer},
    st_record_fields: {integer: [string]},
    st_record_names: {integer: string},
    st_choice_names: {integer: string},
    st_choice_variant_fields: {string: [string]},
    st_choice_variant_names: {string: string},
    st_stack_roots: [[Stage1XrtStackRoot]],   // per function: root-eligible slots (stage1_xrt_stackmaps)
    st_init_roots: [Stage1XrtStackRoot],
    st_fn_labels: [{integer: integer}],       // per function: label number -> instruction index
    st_init_labels: {integer: integer},
    st_argv: [string],
    st_capture: boolean,
    st_stdout: any,
    st_stderr: any,
    st_throw_active: boolean,
    st_throw_value: any,
    st_frame_stack: [Stage1XrtInterpFrame],
    st_call_count: integer,
    st_alloc_since_gc: integer,
    st_gc_period: integer,
    st_gc_cycles: integer,
    st_gc_reclaimed_objects: integer,
    st_gc_live_objects: integer,
    st_gc_live_bytes: integer,
    st_gc_total_allocations: integer,
    st_gc_percent: integer,
    st_gc_memory_limit: integer,
    st_in_gc: boolean,
    st_alloc_failed: boolean,
    st_alloc_failed_message: string,
    st_exit_requested: boolean,
    st_exit_code: integer,
    st_root_oid_seen: [boolean],   // scratch for reachability traversal
    st_root_queue: [integer],      // scratch for reachability traversal
    st_edge_scratch: [integer],    // scratch for mirror flush
}

// ---------------------------------------------------------------- interpreter signals

// Control-flow signals raised by the interpreter core: sig_trap is an X
// runtime error (the equivalent of the C runtime's x_panic), sig_exit is the
// effect of exit_program / os.exit.  The public entry points catch both and
// turn them into Result values.
choice InterpSig {
    sig_trap(message: string),
    sig_exit(code: integer),
}

function stage1_interp_heap_panic(message: string) {
    throw InterpSig.sig_trap(message: message)
}

function stage1_interp_heap_exit(code: integer) {
    throw InterpSig.sig_exit(code: code)
}

// ---------------------------------------------------------------- ref helpers

function stage1_interp_heap_null_ref() -> InterpRef {
    return InterpRef(h: -1)
}

function stage1_interp_heap_ref_h(r: InterpRef) -> integer {
    return r.h
}

function stage1_interp_heap_ref_of(state: Stage1XrtInterpState, h: integer) -> InterpRef {
    return state.st_objs[h].o_ref
}

// ---------------------------------------------------------------- state construction

function stage1_interp_heap_internal_stack_roots(func: Stage1XirFunc) -> [Stage1XrtStackRoot] {
    when stage1_xrt_stackmaps.analyze_function(func) is {
        Result.ok(value: m) => {
            return m.sm_all_roots
        }
        Result.error(problem: _) => { }
    }
    let mutable out: [Stage1XrtStackRoot] = []
    let mutable slot = 0
    while slot < func.xnslots {
        out.push(Stage1XrtStackRoot(
            sr_slot: slot,
            sr_offset: stage1_xrt_stackmaps.slot_offset(slot),
            sr_kind: Stage1XirScalarKind.sk_unknown))
        slot += 1
    }
    return out
}

function stage1_interp_heap_body_labels(body: [Stage1XirInstr]) -> {integer: integer} {
    let mutable m: {integer: integer} = {}
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_label(label: l) => { m[l] = i }
            _ => { }
        }
        i += 1
    }
    return m
}

function stage1_interp_heap_state_new(gc_name: string, prog: Stage1XirProgram, argv: [string], capture: boolean) -> Result<Stage1XrtInterpState, string> {
    when stage1_xrt_gc_facade.create_with_name(gc_name) is {
        Result.ok(value: facade) => {
            let kind_code = stage1_xrt_gc.kind_code(stage1_xrt_gc_facade.active_kind(facade))
            let mutable fn_index: {string: integer} = {}
            let mutable stack_roots: [[Stage1XrtStackRoot]] = []
            let mutable fn_labels: [{integer: integer}] = []
            let mutable fi = 0
            while fi < prog.functions.length() {
                fn_index[prog.functions[fi].xname] = fi
                stack_roots.push(stage1_interp_heap_internal_stack_roots(prog.functions[fi]))
                fn_labels.push(stage1_interp_heap_body_labels(prog.functions[fi].xbody))
                fi += 1
            }
            let init_labels = stage1_interp_heap_body_labels(prog.init_body)
            let mutable record_fields: {integer: [string]} = {}
            let mutable record_names: {integer: string} = {}
            let mutable ri = 0
            while ri < prog.records.length() {
                record_fields[prog.records[ri].rm_id] = prog.records[ri].rm_fields
                record_names[prog.records[ri].rm_id] = prog.records[ri].rm_name
                ri += 1
            }
            let mutable choice_names: {integer: string} = {}
            let mutable variant_fields: {string: [string]} = {}
            let mutable variant_names: {string: string} = {}
            let mutable ci = 0
            while ci < prog.choices.length() {
                let ch_meta = prog.choices[ci]
                choice_names[ch_meta.cm_id] = ch_meta.cm_name
                let mutable vi = 0
                while vi < ch_meta.cm_variants.length() {
                    let vm = ch_meta.cm_variants[vi]
                    let key = string(ch_meta.cm_id) + "#" + string(vm.vm_id)
                    variant_fields[key] = vm.vm_fields
                    variant_names[key] = vm.vm_name
                    vi += 1
                }
                ci += 1
            }
            let mutable init_roots: [Stage1XrtStackRoot] = []
            let mutable init_n = prog.init_slots
            if init_n < 1 then {
                init_n = 1
            }
            let mutable si = 0
            while si < init_n {
                init_roots.push(Stage1XrtStackRoot(
                    sr_slot: si,
                    sr_offset: stage1_xrt_stackmaps.slot_offset(si),
                    sr_kind: Stage1XirScalarKind.sk_unknown))
                si += 1
            }
            let mutable global_names: [string] = []
            let mutable global_index: {string: integer} = {}
            let mutable globals: [any] = []
            let mutable gi = 0
            while gi < prog.globals.length() {
                global_names.push(prog.globals[gi])
                global_index[prog.globals[gi]] = gi
                globals.push(())
                gi += 1
            }
            return Result.ok(value: Stage1XrtInterpState(
                st_facade: facade,
                st_kind_code: kind_code,
                st_objs: [],
                st_free_oids: [],
                st_temps: [],
                st_globals: globals,
                st_global_names: global_names,
                st_global_index: global_index,
                st_prog: prog,
                st_function_index: fn_index,
                st_record_fields: record_fields,
                st_record_names: record_names,
                st_choice_names: choice_names,
                st_choice_variant_fields: variant_fields,
                st_choice_variant_names: variant_names,
                st_stack_roots: stack_roots,
                st_init_roots: init_roots,
                st_fn_labels: fn_labels,
                st_init_labels: init_labels,
                st_argv: argv,
                st_capture: capture,
                st_stdout: new_string_builder(),
                st_stderr: new_string_builder(),
                st_throw_active: false,
                st_throw_value: none,
                st_frame_stack: [],
                st_call_count: 0,
                st_alloc_since_gc: 0,
                st_gc_period: 512,
                st_gc_cycles: 0,
                st_gc_reclaimed_objects: 0,
                st_gc_live_objects: 0,
                st_gc_live_bytes: 0,
                st_gc_total_allocations: 0,
                st_gc_percent: 100,
                st_gc_memory_limit: 0,
                st_in_gc: false,
                st_alloc_failed: false,
                st_alloc_failed_message: "",
                st_exit_requested: false,
                st_exit_code: 0,
                st_root_oid_seen: [],
                st_root_queue: [],
                st_edge_scratch: []))
        }
        Result.error(problem: e) => {
            return Result.error(problem: "interpreter: " + e.message)
        }
    }
    return Result.error(problem: "interpreter: unreachable")
}

// ---------------------------------------------------------------- object table access

function stage1_interp_heap_obj_at(state: Stage1XrtInterpState, h: integer) -> InterpObj {
    return state.st_objs[h]
}

function stage1_interp_heap_obj_live(state: Stage1XrtInterpState, h: integer) -> boolean {
    if h < 0 or h >= state.st_objs.length() then {
        return false
    }
    return state.st_objs[h].o_live
}

function stage1_interp_heap_obj_count(state: Stage1XrtInterpState) -> integer {
    return state.st_objs.length()
}

function stage1_interp_heap_gc_stats(state: Stage1XrtInterpState) -> Stage1XrtGcFacadeStats {
    return stage1_xrt_gc_facade.stats(state.st_facade)
}

function stage1_interp_heap_live_count(state: Stage1XrtInterpState) -> integer {
    let mutable n = 0
    let mutable i = 0
    while i < state.st_objs.length() {
        if state.st_objs[i].o_live then {
            n += 1
        }
        i += 1
    }
    return n
}

// ---------------------------------------------------------------- output

function stage1_interp_heap_output_append(mutable state: Stage1XrtInterpState, text: string) {
    if state.st_capture then {
        let mutable sb = state.st_stdout
        sb.append(text)
        state.st_stdout = sb
    } else {
        write_string(text)
    }
}

function stage1_interp_heap_output_flush(mutable state: Stage1XrtInterpState) {
    if not state.st_capture then {
        let (st, payload) = _runtime_io_flush(2)
    }
}

function stage1_interp_heap_output_text(state: Stage1XrtInterpState) -> string {
    return state.st_stdout.to_string()
}

function stage1_interp_heap_stderr_text(state: Stage1XrtInterpState) -> string {
    return state.st_stderr.to_string()
}

function stage1_interp_heap_stderr_append(mutable state: Stage1XrtInterpState, text: string) {
    let mutable sb = state.st_stderr
    sb.append(text)
    state.st_stderr = sb
}

// ---------------------------------------------------------------- temporaries

function stage1_interp_heap_temp_add(mutable state: Stage1XrtInterpState, h: integer) {
    state.st_temps.push(h)
}

function stage1_interp_heap_temps_clear(mutable state: Stage1XrtInterpState) {
    state.st_temps.clear()
}

// ---------------------------------------------------------------- facade allocation with hidden-collection awareness

function stage1_interp_heap_internal_is_datas(state: Stage1XrtInterpState) -> boolean {
    return state.st_kind_code == 4
}

function stage1_interp_heap_internal_datas_collections(state: Stage1XrtInterpState) -> integer {
    return state.st_facade.gf_datas_heap.total_collections
}

// Allocates a fresh facade refs object of `capacity` slots, retrying after a
// full collection when the collector is out of memory.  Returns the current
// backend id.  For DATAS the new object is rooted immediately so a later
// hidden collection keeps it alive until the next explicit root sync.
function stage1_interp_heap_internal_alloc_cell(mutable state: Stage1XrtInterpState, capacity: integer) -> Result<integer, string> {
    let mutable cap = capacity
    if cap < 1 then {
        cap = 1
    }
    when stage1_xrt_gc_facade.alloc_refs(state.st_facade, cap) is {
        Result.ok(value: id) => {
            if stage1_interp_heap_internal_is_datas(state) then {
                // Root the freshly allocated cell immediately: a later hidden
                // budget collection keeps it alive until the next root sync.
                when stage1_xrt_gc_facade.root_add(state.st_facade, id) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { }
                }
            }
            return Result.ok(value: id)
        }
        Result.error(problem: first_msg) => {
            // Out of memory: force a full collection, then retry once.
            let ignored = stage1_interp_heap_collect(state, true)
            when stage1_xrt_gc_facade.alloc_refs(state.st_facade, cap) is {
                Result.ok(value: id) => {
                    if stage1_interp_heap_internal_is_datas(state) then {
                        when stage1_xrt_gc_facade.root_add(state.st_facade, id) is {
                            Result.ok(value: _) => { }
                            Result.error(problem: _) => { }
                        }
                    }
                    return Result.ok(value: id)
                }
                Result.error(problem: second_msg) => {
                    return Result.error(problem: "interpreter: out of memory allocating heap object: " + second_msg)
                }
            }
            return Result.error(problem: first_msg)
        }
    }
    return Result.error(problem: "interpreter: allocation failed")
}

// ---------------------------------------------------------------- edge mirroring

// Writes one reference edge into the object's facade mirror slot.  `target`
// is the interpreter oid of the referent or -1 for null.  Store barriers of
// the active collector run here.
function stage1_interp_heap_internal_mirror_slot(mutable state: Stage1XrtInterpState, h: integer, index: integer, target_oid: integer) {
    let obj = state.st_objs[h]
    if not obj.o_live then {
        return
    }
    let mutable target_id = -1
    if target_oid >= 0 and target_oid < state.st_objs.length() then {
        if state.st_objs[target_oid].o_live then {
            target_id = state.st_objs[target_oid].o_gc_id
        }
    }
    when stage1_xrt_gc_facade.set_ref(state.st_facade, obj.o_gc_id, index, target_id) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function stage1_interp_heap_internal_flush_edges(mutable state: Stage1XrtInterpState, h: integer) {
    let obj = state.st_objs[h]
    if not obj.o_live then {
        return
    }
    let xs = obj.o_fields
    let mutable i = 0
    while i < xs.length() and i < obj.o_edge_cap {
        let mutable t = -1
        if xs[i] is InterpRef then {
            t = (xs[i] as InterpRef).h
        }
        stage1_interp_heap_internal_mirror_slot(state, h, i, t)
        i += 1
    }
}

// Ensures object `h` owns a facade mirror with at least `need` slots.  When
// the mirror is too small, a fresh refs cell is allocated, all existing edges
// are copied, the handle is updated to the new cell, and the old cell is
// released (marksweep free / explicit release for other collectors is a no-op
// once the old object is unreachable).
function stage1_interp_heap_internal_ensure_edges(mutable state: Stage1XrtInterpState, h: integer, need: integer) -> Result<unit, string> {
    let obj = state.st_objs[h]
    if not obj.o_live then {
        return Result.error(problem: "interpreter: edge update on dead object")
    }
    if need <= obj.o_edge_cap then {
        return Result.ok(value: ())
    }
    let mutable new_cap = obj.o_edge_cap * 2
    if new_cap < 4 then {
        new_cap = 4
    }
    while new_cap < need {
        new_cap = new_cap * 2
    }
    when stage1_interp_heap_internal_alloc_cell(state, new_cap) is {
        Result.ok(value: new_id) => {
            let mutable live = state.st_objs[h]
            if not live.o_live then {
                return Result.error(problem: "interpreter: object died during edge growth")
            }
            // Copy existing edges into the new cell before switching handle.
            let xs = live.o_fields
            let mutable i = 0
            while i < xs.length() and i < live.o_edge_cap {
                let mutable t = -1
                if xs[i] is InterpRef then {
                    t = (xs[i] as InterpRef).h
                }
                let mutable tid = -1
                if t >= 0 and t < state.st_objs.length() and state.st_objs[t].o_live then {
                    tid = state.st_objs[t].o_gc_id
                }
                when stage1_xrt_gc_facade.set_ref(state.st_facade, new_id, i, tid) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { }
                }
                i += 1
            }
            // Fill new slots with null.
            while i < new_cap {
                when stage1_xrt_gc_facade.set_ref(state.st_facade, new_id, i, -1) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { }
                }
                i += 1
            }
            when stage1_xrt_gc_facade.handle_update(state.st_facade, live.o_handle, new_id) is {
                Result.ok(value: _) => {
                    let old_id = live.o_gc_id
                    state.st_objs[h].o_gc_id = new_id
                    state.st_objs[h].o_edge_cap = new_cap
                    // Old cell is no longer referenced by the handle; leave it
                    // to the collector (explicit free works for marksweep).
                    let ignored = stage1_xrt_gc_facade.free(state.st_facade, old_id)
                    if stage1_interp_heap_internal_is_datas(state) then {
                        // The new cell must be rooted for datas until the next
                        // root sync.
                        when stage1_xrt_gc_facade.root_add(state.st_facade, new_id) is {
                            Result.ok(value: _) => { }
                            Result.error(problem: _) => { }
                        }
                    }
                    return Result.ok(value: ())
                }
                Result.error(problem: e) => {
                    return Result.error(problem: "interpreter: handle_update failed: " + e.message)
                }
            }
            return Result.error(problem: "interpreter: handle_update failed")
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: "interpreter: edge growth failed")
}

// Allocates a new interpreter object of the given kind.  Returns its
// interpreter object index (reusing a recycled index when available).
function stage1_interp_heap_alloc_obj(mutable state: Stage1XrtInterpState, kind: integer, cap: integer) -> Result<integer, string> {
    let mutable c = cap
    if c < 1 then {
        c = 1
    }
    when stage1_interp_heap_internal_alloc_cell(state, c) is {
        Result.ok(value: gc_id) => {
            when stage1_xrt_gc_facade.handle_create(state.st_facade, gc_id) is {
                Result.ok(value: handle) => {
                    let mutable oid = -1
                    if state.st_free_oids.length() > 0 then {
                        oid = state.st_free_oids.pop() as integer
                    } else {
                        oid = state.st_objs.length()
                        state.st_objs.push(InterpObj(
                            o_id: oid,
                            o_ref: InterpRef(h: oid),
                            o_handle: -1,
                            o_kind: kind,
                            o_gc_id: -1,
                            o_fields: [],
                            o_name: "",
                            o_aux: 0,
                            o_aux2: 0,
                            o_any: none,
                            o_live: false,
                            o_edge_cap: 0))
                    }
                    let obj = InterpObj(
                        o_id: oid,
                        o_ref: InterpRef(h: oid),
                        o_handle: handle,
                        o_kind: kind,
                        o_gc_id: gc_id,
                        o_fields: [],
                        o_name: "",
                        o_aux: 0,
                        o_aux2: 0,
                        o_any: none,
                        o_live: true,
                        o_edge_cap: c)
                    state.st_objs[oid] = obj
                    state.st_temps.push(oid)
                    state.st_alloc_since_gc += 1
                    return Result.ok(value: oid)
                }
                Result.error(problem: e) => {
                    return Result.error(problem: "interpreter: handle_create failed: " + e.message)
                }
            }
        }
        Result.error(problem: msg) => {
            state.st_alloc_failed = true
            state.st_alloc_failed_message = msg
            return Result.error(problem: msg)
        }
    }
    return Result.error(problem: "interpreter: allocation failed")
}

// Same as alloc_obj but uses the result as a reference value.  The newly
// allocated object is in st_temps (and mirrored with no edges).
function stage1_interp_heap_internal_ref_from_oid(state: Stage1XrtInterpState, oid: integer) -> InterpRef {
    return state.st_objs[oid].o_ref
}

// Allocates an interpreter object and fills its fields/edges from `items`.
function stage1_interp_heap_internal_new_with_fields(mutable state: Stage1XrtInterpState, kind: integer, items: [any]) -> Result<integer, string> {
    let mutable cap = items.length()
    if cap < 4 and (kind == STAGE1_INTERP_KIND_LIST or kind == STAGE1_INTERP_KIND_MAP) then {
        cap = 4
    }
    if cap < 1 then {
        cap = 1
    }
    when stage1_interp_heap_alloc_obj(state, kind, cap) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_fields = items
            stage1_interp_heap_internal_flush_edges(state, h)
            return Result.ok(value: h)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: allocation failed")
}

// ---------------------------------------------------------------- object constructors

function stage1_interp_heap_new_list(mutable state: Stage1XrtInterpState, items: [any]) -> Result<InterpRef, string> {
    when stage1_interp_heap_internal_new_with_fields(state, STAGE1_INTERP_KIND_LIST, items) is {
        Result.ok(value: h) => { return Result.ok(value: state.st_objs[h].o_ref) }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: list allocation failed")
}

function stage1_interp_heap_new_tuple(mutable state: Stage1XrtInterpState, items: [any]) -> Result<InterpRef, string> {
    when stage1_interp_heap_internal_new_with_fields(state, STAGE1_INTERP_KIND_TUPLE, items) is {
        Result.ok(value: h) => { return Result.ok(value: state.st_objs[h].o_ref) }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: tuple allocation failed")
}

function stage1_interp_heap_new_record(mutable state: Stage1XrtInterpState, record_id: integer, type_name: string, fields: [any]) -> Result<InterpRef, string> {
    when stage1_interp_heap_internal_new_with_fields(state, STAGE1_INTERP_KIND_RECORD, fields) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_aux = record_id
            state.st_objs[h].o_name = type_name
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: record allocation failed")
}

function stage1_interp_heap_new_choice(mutable state: Stage1XrtInterpState, choice_id: integer, variant_id: integer, type_name: string, variant_name: string, fields: [any]) -> Result<InterpRef, string> {
    when stage1_interp_heap_internal_new_with_fields(state, STAGE1_INTERP_KIND_CHOICE, fields) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_aux = choice_id
            state.st_objs[h].o_aux2 = variant_id
            state.st_objs[h].o_name = type_name
            state.st_objs[h].o_any = variant_name
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: choice allocation failed")
}

function stage1_interp_heap_new_box(mutable state: Stage1XrtInterpState, init: any) -> Result<InterpRef, string> {
    let mutable items: [any] = []
    items.push(init)
    when stage1_interp_heap_internal_new_with_fields(state, STAGE1_INTERP_KIND_BOX, items) is {
        Result.ok(value: h) => { return Result.ok(value: state.st_objs[h].o_ref) }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: box allocation failed")
}

function stage1_interp_heap_new_closure(mutable state: Stage1XrtInterpState, name: string, captures: [any]) -> Result<InterpRef, string> {
    when stage1_interp_heap_internal_new_with_fields(state, STAGE1_INTERP_KIND_CLOSURE, captures) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_name = name
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: closure allocation failed")
}

function stage1_interp_heap_new_range(mutable state: Stage1XrtInterpState, start: any, stop: any, inclusive: boolean) -> Result<InterpRef, string> {
    let mutable items: [any] = []
    items.push(start)
    items.push(stop)
    when stage1_interp_heap_internal_new_with_fields(state, STAGE1_INTERP_KIND_RANGE, items) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_aux = 0
            if inclusive then {
                state.st_objs[h].o_aux = 1
            }
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: range allocation failed")
}

function stage1_interp_heap_new_iter(mutable state: Stage1XrtInterpState, tag: string, src: any, start: any, stop: any, inclusive: boolean) -> Result<InterpRef, string> {
    let mutable items: [any] = []
    if tag == "range" then {
        items.push(start)
        items.push(stop)
    } else {
        items.push(src)
    }
    when stage1_interp_heap_internal_new_with_fields(state, STAGE1_INTERP_KIND_ITER, items) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_name = tag
            state.st_objs[h].o_aux = 0
            if tag == "range" and inclusive then {
                state.st_objs[h].o_aux = 1
            }
            state.st_objs[h].o_aux2 = 0
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: iterator allocation failed")
}

function stage1_interp_heap_new_builder(mutable state: Stage1XrtInterpState, sb: any) -> Result<InterpRef, string> {
    when stage1_interp_heap_alloc_obj(state, STAGE1_INTERP_KIND_BUILDER, 1) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_any = sb
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: builder allocation failed")
}

function stage1_interp_heap_new_bytes(mutable state: Stage1XrtInterpState, data: any) -> Result<InterpRef, string> {
    when stage1_interp_heap_alloc_obj(state, STAGE1_INTERP_KIND_BYTES, 1) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_any = data
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: bytes allocation failed")
}

function stage1_interp_heap_new_map(mutable state: Stage1XrtInterpState) -> Result<InterpRef, string> {
    when stage1_interp_heap_alloc_obj(state, STAGE1_INTERP_KIND_MAP, 2) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_fields = []
            state.st_objs[h].o_aux2 = 0
            let mutable m: {any: any} = {}
            state.st_objs[h].o_any = m
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: map allocation failed")
}

function stage1_interp_heap_new_channel(mutable state: Stage1XrtInterpState) -> Result<InterpRef, string> {
    when stage1_interp_heap_alloc_obj(state, STAGE1_INTERP_KIND_CHANNEL, 1) is {
        Result.ok(value: h) => {
            state.st_objs[h].o_aux = 0
            state.st_objs[h].o_fields = [none]
            state.st_objs[h].o_any = none
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: channel allocation failed")
}

function stage1_interp_heap_new_taskgroup(mutable state: Stage1XrtInterpState) -> Result<InterpRef, string> {
    when stage1_interp_heap_alloc_obj(state, STAGE1_INTERP_KIND_TASKGROUP, 1) is {
        Result.ok(value: h) => {
            return Result.ok(value: state.st_objs[h].o_ref)
        }
        Result.error(problem: msg) => { return Result.error(problem: msg) }
    }
    return Result.error(problem: "interpreter: task group allocation failed")
}

// ---------------------------------------------------------------- edge and field mutation helpers

// Updates an edge at a fixed index (record/choice/tuple/box/cell/list slot).
function stage1_interp_heap_edge_set(mutable state: Stage1XrtInterpState, h: integer, index: integer, value: any) {
    let obj = state.st_objs[h]
    if not obj.o_live then {
        return
    }
    if index < 0 then {
        return
    }
    if index >= obj.o_edge_cap then {
        when stage1_interp_heap_internal_ensure_edges(state, h, index + 1) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { return }
        }
    }
    let mutable xs = state.st_objs[h].o_fields
    while xs.length() <= index {
        xs.push(none)
    }
    xs[index] = value
    let mutable t = -1
    if value is InterpRef then {
        t = (value as InterpRef).h
    }
    stage1_interp_heap_internal_mirror_slot(state, h, index, t)
}

// Appends a new element to a list-like object's fields and returns the new
// index (growing the facade mirror when needed).
function stage1_interp_heap_edge_append(mutable state: Stage1XrtInterpState, h: integer, value: any) -> Result<integer, string> {
    let obj = state.st_objs[h]
    if not obj.o_live then {
        return Result.error(problem: "interpreter: append on dead object")
    }
    let idx = obj.o_fields.length()
    if idx >= obj.o_edge_cap then {
        when stage1_interp_heap_internal_ensure_edges(state, h, idx + 1) is {
            Result.ok(value: _) => { }
            Result.error(problem: msg) => { return Result.error(problem: msg) }
        }
    }
    let mutable xs = state.st_objs[h].o_fields
    xs.push(value)
    let mutable t = -1
    if value is InterpRef then {
        t = (value as InterpRef).h
    }
    stage1_interp_heap_internal_mirror_slot(state, h, idx, t)
    return Result.ok(value: idx)
}

function stage1_interp_heap_edge_clear_all(mutable state: Stage1XrtInterpState, h: integer) {
    let obj = state.st_objs[h]
    if not obj.o_live then {
        return
    }
    let mutable i = 0
    while i < obj.o_fields.length() and i < obj.o_edge_cap {
        stage1_interp_heap_internal_mirror_slot(state, h, i, -1)
        i += 1
    }
}

function stage1_interp_heap_edge_capacity(state: Stage1XrtInterpState, h: integer) -> integer {
    if h < 0 or h >= state.st_objs.length() then {
        return 0
    }
    return state.st_objs[h].o_edge_cap
}

function stage1_interp_heap_list_push(mutable state: Stage1XrtInterpState, h: integer, value: any) {
    let ignored = stage1_interp_heap_edge_append(state, h, value)
}

function stage1_interp_heap_list_pop(mutable state: Stage1XrtInterpState, h: integer) -> any {
    let obj = state.st_objs[h]
    if not obj.o_live then {
        stage1_interp_heap_panic("pop on an empty list")
    }
    let xs = obj.o_fields
    if xs.length() == 0 then {
        stage1_interp_heap_panic("pop on an empty list")
    }
    let idx = xs.length() - 1
    let v = xs[idx]
    let mutable ys = xs
    ys.pop()
    if idx < obj.o_edge_cap then {
        stage1_interp_heap_internal_mirror_slot(state, h, idx, -1)
    }
    return v
}

// ---------------------------------------------------------------- map helpers (alternating k,v payload + host index map)

function stage1_interp_heap_map_length(state: Stage1XrtInterpState, h: integer) -> integer {
    return state.st_objs[h].o_aux2
}

function stage1_interp_heap_map_key_index(state: Stage1XrtInterpState, h: integer, key: any) -> integer {
    let obj = state.st_objs[h]
    let mutable m: {any: any} = obj.o_any as {any: any}
    if key in m then {
        return (m[key] as integer) * 2
    }
    return -1
}

function stage1_interp_heap_map_load_opt(mutable state: Stage1XrtInterpState, h: integer, key: any) -> (boolean, any) {
    let obj = state.st_objs[h]
    if not obj.o_live or obj.o_kind != STAGE1_INTERP_KIND_MAP then {
        return (false, none)
    }
    let mutable m: {any: any} = state.st_objs[h].o_any as {any: any}
    let mutable found = false
    let mutable out: any = none
    if key in m then {
        let ki = m[key] as integer
        let xs = state.st_objs[h].o_fields
        if ki * 2 + 1 < xs.length() then {
            found = true
            out = xs[ki * 2 + 1]
        }
    }
    return (found, out)
}

function stage1_interp_heap_map_load(mutable state: Stage1XrtInterpState, h: integer, key: any) -> any {
    let r = stage1_interp_heap_map_load_opt(state, h, key)
    let (found, v) = r
    if found then {
        return v
    }
    stage1_interp_heap_panic("map has no such key")
    return none
}

function stage1_interp_heap_map_store(mutable state: Stage1XrtInterpState, h: integer, key: any, value: any) {
    let obj = state.st_objs[h]
    if not obj.o_live or obj.o_kind != STAGE1_INTERP_KIND_MAP then {
        stage1_interp_heap_panic("indexed assignment needs a list or map")
    }
    let mutable m: {any: any} = obj.o_any as {any: any}
    if key in m then {
        let ki = m[key] as integer
        let mutable xs = state.st_objs[h].o_fields
        xs[ki * 2 + 1] = value
        let mutable t = -1
        if value is InterpRef then {
            t = (value as InterpRef).h
        }
        stage1_interp_heap_internal_mirror_slot(state, h, ki * 2 + 1, t)
        return
    }
    let idx = (obj.o_aux2) * 2
    if idx + 1 >= obj.o_edge_cap then {
        when stage1_interp_heap_internal_ensure_edges(state, h, idx + 2) is {
            Result.ok(value: _) => { }
            Result.error(problem: _) => { stage1_interp_heap_panic("interpreter: map edge growth failed") }
        }
    }
    let mutable xs = state.st_objs[h].o_fields
    xs.push(key)
    xs.push(value)
    let mutable mk: {any: any} = state.st_objs[h].o_any as {any: any}
    mk[key] = obj.o_aux2
    state.st_objs[h].o_aux2 = obj.o_aux2 + 1
    let mutable tk = -1
    if key is InterpRef then {
        tk = (key as InterpRef).h
    }
    let mutable tv = -1
    if value is InterpRef then {
        tv = (value as InterpRef).h
    }
    stage1_interp_heap_internal_mirror_slot(state, h, idx, tk)
    stage1_interp_heap_internal_mirror_slot(state, h, idx + 1, tv)
}

function stage1_interp_heap_map_clear(mutable state: Stage1XrtInterpState, h: integer) {
    let obj = state.st_objs[h]
    if not obj.o_live or obj.o_kind != STAGE1_INTERP_KIND_MAP then {
        return
    }
    stage1_interp_heap_edge_clear_all(state, h)
    let mutable xs = state.st_objs[h].o_fields
    xs.clear()
    let mutable m: {any: any} = {}
    state.st_objs[h].o_any = m
    state.st_objs[h].o_aux2 = 0
}

function stage1_interp_heap_map_keys(mutable state: Stage1XrtInterpState, h: integer) -> Result<InterpRef, string> {
    let obj = state.st_objs[h]
    let mutable items: [any] = []
    let mutable i = 0
    while i < obj.o_fields.length() {
        items.push(obj.o_fields[i])
        i += 2
    }
    return stage1_interp_heap_new_list(state, items)
}

function stage1_interp_heap_map_values(mutable state: Stage1XrtInterpState, h: integer) -> Result<InterpRef, string> {
    let obj = state.st_objs[h]
    let mutable items: [any] = []
    let mutable i = 1
    while i < obj.o_fields.length() {
        items.push(obj.o_fields[i])
        i += 2
    }
    return stage1_interp_heap_new_list(state, items)
}

function stage1_interp_heap_builder_of(state: Stage1XrtInterpState, h: integer) -> any {
    return state.st_objs[h].o_any
}

// ---------------------------------------------------------------- refresh

// Re-resolves every live object's facade handle in one batch.  Objects whose
// handle no longer resolves were reclaimed by the collector: their side-table
// entry is marked dead, the handle is released and the oid is recycled.
function stage1_interp_heap_refresh(mutable state: Stage1XrtInterpState) {
    let mutable handles: [integer] = []
    let mutable oids: [integer] = []
    let mutable i = 0
    while i < state.st_objs.length() {
        if state.st_objs[i].o_live then {
            handles.push(state.st_objs[i].o_handle)
            oids.push(i)
        }
        i += 1
    }
    if handles.length() == 0 then {
        return
    }
    let ids = stage1_xrt_gc_facade.resolve_handles(state.st_facade, handles)
    i = 0
    while i < oids.length() {
        let oid = oids[i]
        let id = ids[i]
        if id >= 0 then {
            state.st_objs[oid].o_gc_id = id
        } else {
            let obj = state.st_objs[oid]
            let ignored = stage1_xrt_gc_facade.handle_release(state.st_facade, obj.o_handle)
            let dead = InterpObj(
                o_id: oid,
                o_ref: obj.o_ref,
                o_handle: -1,
                o_kind: 0,
                o_gc_id: -1,
                o_fields: [],
                o_name: "",
                o_aux: 0,
                o_aux2: 0,
                o_any: none,
                o_live: false,
                o_edge_cap: 0)
            state.st_objs[oid] = dead
            state.st_free_oids.push(oid)
        }
        i += 1
    }
}

// ---------------------------------------------------------------- reachability and roots

// Computes the interpreter oids reachable from the real roots: global slots,
// every active frame slot, the pending thrown value, and allocation temps.
// The traversal covers list/map/tuple/record/choice/closure/range/iterator/
// box/channel/taskgroup payloads and skips dead objects.  Map payloads are
// alternating key/value pairs in o_fields; all reference children are already
// in o_fields (and mirrored to the facade).
function stage1_interp_heap_internal_push_oid(mutable state: Stage1XrtInterpState, h: integer, total: integer) {
    if h >= 0 and h < total and not state.st_root_oid_seen[h] then {
        state.st_root_oid_seen[h] = true
        state.st_root_queue.push(h)
    }
}

function stage1_interp_heap_internal_mark_reachable(mutable state: Stage1XrtInterpState) -> [integer] {
    let total = state.st_objs.length()
    state.st_root_oid_seen.clear()
    let mutable i = 0
    while i < total {
        state.st_root_oid_seen.push(false)
        i += 1
    }
    state.st_root_queue.clear()
    i = 0
    while i < state.st_globals.length() {
        let gv = state.st_globals[i]
        if gv is InterpRef then {
            stage1_interp_heap_internal_push_oid(state, (gv as InterpRef).h, total)
        }
        i += 1
    }
    i = 0
    while i < state.st_temps.length() {
        stage1_interp_heap_internal_push_oid(state, state.st_temps[i], total)
        i += 1
    }
    if state.st_throw_active then {
        let tv = state.st_throw_value
        if tv is InterpRef then {
            stage1_interp_heap_internal_push_oid(state, (tv as InterpRef).h, total)
        }
    }
    let mutable fi = 0
    while fi < state.st_frame_stack.length() {
        let frame = state.st_frame_stack[fi]
        let mutable si = 0
        while si < frame.fr_slots.length() {
            let sv = frame.fr_slots[si]
            if sv is InterpRef then {
                stage1_interp_heap_internal_push_oid(state, (sv as InterpRef).h, total)
            }
            si += 1
        }
        fi += 1
    }
    let mutable qi = 0
    while qi < state.st_root_queue.length() {
        let oid = state.st_root_queue[qi]
        qi += 1
        let obj = state.st_objs[oid]
        if not obj.o_live then {
            continue
        }
        let xs = obj.o_fields
        let mutable j = 0
        while j < xs.length() {
            if xs[j] is InterpRef then {
                stage1_interp_heap_internal_push_oid(state, (xs[j] as InterpRef).h, total)
            }
            j += 1
        }
    }
    return state.st_root_queue
}

// Registers the interpreter's roots with the active collector using current
// backend ids: frame roots go through the stack-map scanning path
// (`root_frame` + `scan_roots`), the remaining reachable objects through
// `root_add`.
function stage1_interp_heap_root_sync(mutable state: Stage1XrtInterpState) {
    stage1_interp_heap_refresh(state)
    stage1_xrt_gc_facade.root_clear(state.st_facade)
    // 1. Frame roots through the stack-map root scanning path.
    let mutable fi = 0
    while fi < state.st_frame_stack.length() {
        let frame = state.st_frame_stack[fi]
        let n = frame.fr_slots.length()
        let mutable roots: [Stage1XrtStackRoot] = []
        if frame.fr_func >= 0 and frame.fr_func < state.st_stack_roots.length() then {
            roots = state.st_stack_roots[frame.fr_func]
        } else {
            roots = state.st_init_roots
        }
        if roots.length() > 0 then {
            let mutable ids: [integer] = []
            let mutable si = 0
            while si < n {
                let v = frame.fr_slots[si]
                if v is InterpRef then {
                    ids.push(stage1_interp_heap_ref_gc_id(state, (v as InterpRef).h))
                } else {
                    ids.push(-1)
                }
                si += 1
            }
            when stage1_xrt_gc_facade.root_frame(n, ids) is {
                Result.ok(value: rf) => {
                    when stage1_xrt_gc_facade.scan_roots(state.st_facade, roots, rf) is {
                        Result.ok(value: _scan) => { }
                        Result.error(problem: _) => { }
                    }
                }
                Result.error(problem: _) => { }
            }
        }
        fi += 1
    }
    // 2. Remaining reachable objects (globals, temps, pending throw, and all
    //    transitive children) through root_add.
    let reach = stage1_interp_heap_internal_mark_reachable(state)
    let mutable ri = 0
    while ri < reach.length() {
        let oid = reach[ri]
        let id = stage1_interp_heap_ref_gc_id(state, oid)
        if id >= 0 then {
            when stage1_xrt_gc_facade.root_add(state.st_facade, id) is {
                Result.ok(value: _) => { }
                Result.error(problem: _) => { }
            }
        }
        ri += 1
    }
}

function stage1_interp_heap_ref_gc_id(state: Stage1XrtInterpState, h: integer) -> integer {
    if h < 0 or h >= state.st_objs.length() then {
        return -1
    }
    if not state.st_objs[h].o_live then {
        return -1
    }
    return state.st_objs[h].o_gc_id
}

// Runs one real collection cycle: root sync, backend collect (policy or
// full), refresh of all handles, statistics update and adaptive period.
// Returns true when the backend reported success.
function stage1_interp_heap_collect(mutable state: Stage1XrtInterpState, full: boolean) -> boolean {
    if state.st_in_gc then {
        return false
    }
    state.st_in_gc = true
    stage1_interp_heap_root_sync(state)
    let mutable ok = false
    let mutable reclaimed = 0
    if full then {
        when stage1_xrt_gc_facade.collect_full(state.st_facade) is {
            Result.ok(value: col) => {
                ok = true
                reclaimed = col.col_reclaimed_objects
            }
            Result.error(problem: _) => { ok = false }
        }
    } else {
        when stage1_xrt_gc_facade.collect(state.st_facade) is {
            Result.ok(value: col) => {
                ok = true
                reclaimed = col.col_reclaimed_objects
            }
            Result.error(problem: _) => { ok = false }
        }
    }
    if ok then {
        state.st_gc_cycles += 1
        state.st_gc_reclaimed_objects += reclaimed
    }
    stage1_interp_heap_refresh(state)
    let st = stage1_xrt_gc_facade.stats(state.st_facade)
    state.st_gc_live_objects = st.fs_live_objects
    state.st_gc_live_bytes = st.fs_live_bytes
    state.st_gc_total_allocations = st.fs_allocations
    state.st_alloc_since_gc = 0
    let mutable period = st.fs_live_objects * 2
    if period < 512 then {
        period = 512
    }
    if state.st_gc_percent > 0 then {
        let scaled = (period * (100 + state.st_gc_percent)) / 100
        if scaled > period then {
            period = scaled
        }
    }
    state.st_gc_period = period
    state.st_in_gc = false
    return ok
}

function stage1_interp_heap_maybe_collect(mutable state: Stage1XrtInterpState) {
    if state.st_in_gc then {
        return
    }
    let mutable due = false
    if state.st_alloc_since_gc >= state.st_gc_period then {
        due = true
    }
    if state.st_gc_memory_limit > 0 then {
        let st = stage1_xrt_gc_facade.stats(state.st_facade)
        if st.fs_live_bytes + 1048576 > state.st_gc_memory_limit then {
            due = true
        }
    }
    if due then {
        // DATAS policy collects are gen0-only promotions; use a full cycle so
        // stale gen2 garbage accumulated between policy periods is reclaimed.
        let mutable full = false
        if stage1_xrt_gc_facade.active_name(state.st_facade) == "datas" then {
            full = true
        }
        let ignored = stage1_interp_heap_collect(state, full)
    }
}
