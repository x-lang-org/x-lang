// X stage1 pure-X compile-time AOT/LLVM four-GC runtime facade
// (module stage1_xrt_aot_runtime)
//
// WIRED (Round 4).  Flat ABI surface for future AOT native and LLVM backends
// so generated code can call the pure-X runtime GC without the C runtime.
// All operations delegate to the pure-X GC facade (`stage1_xrt_gc_facade.x`),
// which wires the four pure-X collectors (LXR default, ZGC, Green Tea, DATAS)
// and the stack-map root scanning layer.  There is no C dependency: every
// allocation, write barrier, root push/pop, safepoint and collection is a
// direct pure-X call.
//
// GC selection: `stage1_xrt_aot_runtime_xrt_aot_gc_init()` starts on the LXR default;
// `stage1_xrt_aot_runtime_xrt_aot_gc_select_name(name)` switches to "lxr", "zgc", "greentea" or
// "datas" (case-insensitive aliases accepted through stage1_xrt_gc).
// `stage1_xrt_aot_runtime_xrt_aot_gc_init()` also honors the `X_GC` environment variable when it
// names a valid collector, otherwise it keeps the LXR default.  Object and
// root handles are flat integers: object handles are indexes into the
// facade's handle table, and reference fields in `write_barrier`/`read_barrier`
// are flat handles too (0 is never a valid handle, so a null reference can be
// passed as 0 or -1).
//
// Public flat ABI (qualified as stage1_xrt_aot_runtime.<name>):
//   stage1_xrt_aot_runtime_xrt_aot_gc_init() -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_select_name(name) -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_default_name() -> string
//   stage1_xrt_aot_runtime_xrt_aot_gc_active_name() -> string
//   stage1_xrt_aot_runtime_xrt_aot_gc_alloc(ref_fields) -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_write_barrier(owner, field, target) -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_read_barrier(owner, field) -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_push_root(handle) -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_pop_roots(count) -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_safepoint() -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_collect() -> integer
//   stage1_xrt_aot_runtime_xrt_aot_gc_stats_summary() -> string
//   stage1_xrt_aot_runtime_xrt_aot_gc_last_error() -> string
//
// Status convention: 0 = success; nonzero = failure (5 = init/selection error,
// 4 = invalid argument, 11 = invalid/collected handle, 10 = allocation failed).
// `stage1_xrt_aot_runtime_xrt_aot_gc_last_error()` returns the message of the most recent failure.

module stage1_xrt_aot_runtime

import stage1_xrt
import stage1_xrt_gc
import stage1_xrt_gc_facade

// AOT facade state.  `af_ready` tracks a successful init; `af_facade` is the
// active facade (`Option.none` before the first successful init, so the
// module-level constant initialization never calls a throwing function).
record Stage1XrtAotState {
    af_ready: boolean,
    af_facade: Option<Stage1XrtGcFacade>,
    af_roots: [integer],
    af_last_error: string,
    af_collections: integer,
    af_reclaimed_objects: integer,
    af_reclaimed_bytes: integer,
}

constant STAGE1_XRT_AOT_STATE: [Stage1XrtAotState] = [
    Stage1XrtAotState(
        af_ready: false,
        af_facade: Option.none,
        af_roots: [],
        af_last_error: "",
        af_collections: 0,
        af_reclaimed_objects: 0,
        af_reclaimed_bytes: 0)
]

constant STAGE1_XRT_AOT_INIT_ERROR = 5
constant STAGE1_XRT_AOT_INVALID_ARG = 4
constant STAGE1_XRT_AOT_INVALID_HANDLE = 11
constant STAGE1_XRT_AOT_ALLOC_FAILED = 10

// ---------------------------------------------------------------- helpers

function stage1_xrt_aot_runtime_internal_state() -> Stage1XrtAotState {
    return STAGE1_XRT_AOT_STATE[0]
}

function stage1_xrt_aot_runtime_internal_error(message: string) {
    let mutable state = stage1_xrt_aot_runtime_internal_state()
    state.af_last_error = message
}

function stage1_xrt_aot_runtime_internal_ok() {
    let mutable state = stage1_xrt_aot_runtime_internal_state()
    state.af_last_error = ""
}

// Reads the X_GC environment variable without importing the stdlib `os`
// module (the runtime core stays free of stdlib dependencies).  Returns an
// empty string when unset or unavailable on the current backend.
function stage1_xrt_aot_runtime_internal_env_xgc() -> string {
    let r: any = _runtime_os_environment("X_GC")
    let (found, value) = r
    if found and value is string then {
        return value as string
    }
    return ""
}

// Rebuilds the backing facade with the collector named by `name`.  Keeps the
// flat root stack and resets the facade (all prior object handles become
// invalid; generated code re-initializes after selecting a collector).
function stage1_xrt_aot_runtime_internal_rebind(name: string) -> integer {
    when stage1_xrt_gc_facade.create_with_name(name) is {
        Result.ok(value: facade) => {
            let mutable state = stage1_xrt_aot_runtime_internal_state()
            state.af_facade = Option.some(value: facade)
            state.af_ready = true
            state.af_roots = []
            state.af_last_error = ""
            return 0
        }
        Result.error(problem: e) => {
            stage1_xrt_aot_runtime_internal_error(e.message)
            return STAGE1_XRT_AOT_INIT_ERROR
        }
    }
    return STAGE1_XRT_AOT_INIT_ERROR
}

// Returns the active facade when initialized; auto-initializes on first use
// when called before `stage1_xrt_aot_runtime_xrt_aot_gc_init()` (respecting X_GC).  Returns
// Option.none only if creation fails.
function stage1_xrt_aot_runtime_internal_ensure_facade() -> Option<Stage1XrtGcFacade> {
    let state = stage1_xrt_aot_runtime_internal_state()
    when state.af_facade is {
        Option.some(value: facade) => { return Option.some(value: facade) }
        Option.none => {
            let status = stage1_xrt_aot_runtime_xrt_aot_gc_init()
            if status == 0 then {
                let fresh = stage1_xrt_aot_runtime_internal_state()
                when fresh.af_facade is {
                    Option.some(value: facade2) => { return Option.some(value: facade2) }
                    Option.none => { return Option.none }
                }
            }
            return Option.none
        }
    }
    return Option.none
}

// Converts a flat ABI handle (1-based; 0/-1 mean null) to the facade handle
// index (0-based), returning -1 for null/invalid values.
function stage1_xrt_aot_runtime_internal_facade_handle(flat: integer) -> integer {
    if flat <= 0 then {
        return -1
    }
    return flat - 1
}

// ---------------------------------------------------------------- flat ABI

// Prepares the AOT runtime: selects the collector named by X_GC when it is a
// valid collector name, otherwise keeps the LXR default.  Returns 0 on
// success and nonzero on initialization/selection failure.
function stage1_xrt_aot_runtime_xrt_aot_gc_init() -> integer {
    let env_name = stage1_xrt_aot_runtime_internal_env_xgc()
    let mutable target = stage1_xrt_gc.default_kind()
    if env_name.length() > 0 then {
        when stage1_xrt_gc.kind_resolve(env_name) is {
            Result.ok(value: kind) => { target = kind }
            Result.error(problem: _) => {
                stage1_xrt_aot_runtime_internal_error("invalid X_GC value `" + env_name + "`; keeping default lxr")
            }
        }
    }
    let status = stage1_xrt_aot_runtime_internal_rebind(stage1_xrt_gc.kind_name(target))
    if status == 0 then {
        stage1_xrt_aot_runtime_internal_ok()
    }
    return status
}

// Selects the named collector for a fresh facade: "lxr", "zgc", "greentea" or
// "datas" (aliases accepted by stage1_xrt_gc).  Returns 0 on success, 5 when
// the name is unknown.
function stage1_xrt_aot_runtime_xrt_aot_gc_select_name(name: string) -> integer {
    return stage1_xrt_aot_runtime_internal_rebind(name)
}

// Name of the default collector ("lxr").
function stage1_xrt_aot_runtime_xrt_aot_gc_default_name() -> string {
    return stage1_xrt_gc.kind_name(stage1_xrt_gc.default_kind())
}

// Name of the collector currently active on the AOT facade.
function stage1_xrt_aot_runtime_xrt_aot_gc_active_name() -> string {
    when stage1_xrt_aot_runtime_internal_ensure_facade() is {
        Option.some(value: facade) => {
            return stage1_xrt_gc_facade.active_name(facade)
        }
        Option.none => { return "" }
    }
    return ""
}

// Allocates an object with `ref_fields` reference slots; returns its flat
// handle (> 0) or a negative error code (-10).
function stage1_xrt_aot_runtime_xrt_aot_gc_alloc(ref_fields: integer) -> integer {
    if ref_fields < 0 then {
        stage1_xrt_aot_runtime_internal_error("xrt_aot_gc_alloc: ref_fields must be non-negative")
        return -STAGE1_XRT_AOT_INVALID_ARG
    }
    when stage1_xrt_aot_runtime_internal_ensure_facade() is {
        Option.some(value: facade0) => {
            let mutable facade = facade0
            let mutable handle = -STAGE1_XRT_AOT_ALLOC_FAILED
            when stage1_xrt_gc_facade.alloc_refs(facade, ref_fields) is {
                Result.ok(value: id) => {
                    when stage1_xrt_gc_facade.handle_create(facade, id) is {
                        Result.ok(value: h) => {
                            handle = h + 1
                            // DATAS can trigger a hidden budget collection
                            // inside the next alloc; root the fresh object
                            // immediately so it survives until an explicit
                            // collect() syncs the flat root stack.
                            if stage1_xrt_gc_facade.active_name(facade) == "datas" then {
                                when stage1_xrt_gc_facade.root_add(facade, id) is {
                                    Result.ok(value: _) => { }
                                    Result.error(problem: _) => { }
                                }
                            }
                            let mutable state = stage1_xrt_aot_runtime_internal_state()
                            state.af_facade = Option.some(value: facade)
                            stage1_xrt_aot_runtime_internal_ok()
                        }
                        Result.error(problem: e) => {
                            stage1_xrt_aot_runtime_internal_error(e.message)
                        }
                    }
                }
                Result.error(problem: e) => {
                    stage1_xrt_aot_runtime_internal_error(e.message)
                }
            }
            return handle
        }
        Option.none => {
            return -STAGE1_XRT_AOT_INIT_ERROR
        }
    }
    return -STAGE1_XRT_AOT_INIT_ERROR
}

// Records an edge owner -> target (both flat handles; target <= 0 clears the
// slot) and runs the collector's store barrier on the write.
function stage1_xrt_aot_runtime_xrt_aot_gc_write_barrier(owner: integer, field: integer, target: integer) -> integer {
    when stage1_xrt_aot_runtime_internal_ensure_facade() is {
        Option.some(value: facade0) => {
            let mutable facade = facade0
            if owner <= 0 then {
                stage1_xrt_aot_runtime_internal_error("xrt_aot_gc_write_barrier: owner handle must be positive")
                return STAGE1_XRT_AOT_INVALID_ARG
            }
            let owner_id = stage1_xrt_gc_facade.handle_id(facade, stage1_xrt_aot_runtime_internal_facade_handle(owner))
            if owner_id < 0 then {
                stage1_xrt_aot_runtime_internal_error("xrt_aot_gc_write_barrier: owner handle is not live")
                return STAGE1_XRT_AOT_INVALID_HANDLE
            }
            let mutable target_id = -1
            if target > 0 then {
                target_id = stage1_xrt_gc_facade.handle_id(facade, stage1_xrt_aot_runtime_internal_facade_handle(target))
                if target_id < 0 then {
                    stage1_xrt_aot_runtime_internal_error("xrt_aot_gc_write_barrier: target handle is not live")
                    return STAGE1_XRT_AOT_INVALID_HANDLE
                }
            }
            let mutable status = 0
            when stage1_xrt_gc_facade.set_ref(facade, owner_id, field, target_id) is {
                Result.ok(value: _) => {
                    let mutable state = stage1_xrt_aot_runtime_internal_state()
                    state.af_facade = Option.some(value: facade)
                    stage1_xrt_aot_runtime_internal_ok()
                }
                Result.error(problem: e) => {
                    stage1_xrt_aot_runtime_internal_error(e.message)
                    status = STAGE1_XRT_AOT_INVALID_ARG
                }
            }
            return status
        }
        Option.none => { return STAGE1_XRT_AOT_INIT_ERROR }
    }
    return STAGE1_XRT_AOT_INIT_ERROR
}

// Reads a reference slot through the collector's load barrier; returns the
// target object's flat handle, or 0 for a null slot, or -11 when the owner is
// invalid/collected.
function stage1_xrt_aot_runtime_xrt_aot_gc_read_barrier(owner: integer, field: integer) -> integer {
    when stage1_xrt_aot_runtime_internal_ensure_facade() is {
        Option.some(value: facade0) => {
            let mutable facade = facade0
            if owner <= 0 then {
                stage1_xrt_aot_runtime_internal_error("xrt_aot_gc_read_barrier: owner handle must be positive")
                return -STAGE1_XRT_AOT_INVALID_HANDLE
            }
            let owner_id = stage1_xrt_gc_facade.handle_id(facade, stage1_xrt_aot_runtime_internal_facade_handle(owner))
            if owner_id < 0 then {
                stage1_xrt_aot_runtime_internal_error("xrt_aot_gc_read_barrier: owner handle is not live")
                return -STAGE1_XRT_AOT_INVALID_HANDLE
            }
            let mutable result = 0
            when stage1_xrt_gc_facade.get_ref(facade, owner_id, field) is {
                Result.ok(value: target_id) => {
                    let mutable state = stage1_xrt_aot_runtime_internal_state()
                    state.af_facade = Option.some(value: facade)
                    if target_id < 0 then {
                        result = 0
                    } else {
                        // Resolve the current id to the flat handle whose referent it is.
                        let mutable found = 0
                        let mutable i = 0
                        while i < facade.gf_handles.length() and found == 0 {
                            let entry = facade.gf_handles[i]
                            if entry.h_used and entry.h_live then {
                                let rid = stage1_xrt_gc_facade.handle_id(facade, i)
                                if rid == target_id then { found = i + 1 }
                            }
                            i += 1
                        }
                        result = found
                    }
                    stage1_xrt_aot_runtime_internal_ok()
                }
                Result.error(problem: e) => {
                    stage1_xrt_aot_runtime_internal_error(e.message)
                    result = -STAGE1_XRT_AOT_INVALID_HANDLE
                }
            }
            return result
        }
        Option.none => { return -STAGE1_XRT_AOT_INIT_ERROR }
    }
    return -STAGE1_XRT_AOT_INIT_ERROR
}

// Pushes a flat object handle onto the runtime root stack (keeps it alive
// across collections).  Returns 0 on success.
function stage1_xrt_aot_runtime_xrt_aot_gc_push_root(handle: integer) -> integer {
    let mutable state = stage1_xrt_aot_runtime_internal_state()
    let mutable roots = state.af_roots
    roots.push(handle)
    state.af_roots = roots
    when state.af_facade is {
        Option.some(value: facade0) => {
            let mutable facade = facade0
            let id = stage1_xrt_gc_facade.handle_id(facade, stage1_xrt_aot_runtime_internal_facade_handle(handle))
            if id >= 0 then {
                when stage1_xrt_gc_facade.root_add(facade, id) is {
                    Result.ok(value: _) => { }
                    Result.error(problem: _) => { }
                }
                state.af_facade = Option.some(value: facade)
            }
        }
        Option.none => { }
    }
    return 0
}

// Pops `count` entries from the runtime root stack; returns the number of
// roots remaining, or -4 on a negative count.
function stage1_xrt_aot_runtime_xrt_aot_gc_pop_roots(count: integer) -> integer {
    if count < 0 then {
        stage1_xrt_aot_runtime_internal_error("xrt_aot_gc_pop_roots: count must be non-negative")
        return -STAGE1_XRT_AOT_INVALID_ARG
    }
    let mutable state = stage1_xrt_aot_runtime_internal_state()
    let mutable roots = state.af_roots
    let mutable popped = 0
    while popped < count and roots.length() > 0 {
        let popped_h: integer = roots.pop() as integer
        if popped_h > 0 then {
            when state.af_facade is {
                Option.some(value: facade0) => {
                    let mutable facade = facade0
                    let id = stage1_xrt_gc_facade.handle_id(facade, stage1_xrt_aot_runtime_internal_facade_handle(popped_h))
                    if id >= 0 then {
                        let ignored_removed = stage1_xrt_gc_facade.root_remove(facade, id)
                        state.af_facade = Option.some(value: facade)
                    }
                }
                Option.none => { }
            }
        }
        popped += 1
    }
    state.af_roots = roots
    return roots.length()
}

// Collects garbage: syncs the root stack into the facade, runs a full
// collection cycle, refreshes handles and records the collection statistics.
function stage1_xrt_aot_runtime_xrt_aot_gc_collect() -> integer {
    when stage1_xrt_aot_runtime_internal_ensure_facade() is {
        Option.some(value: facade0) => {
            let mutable facade = facade0
            // Clear previous roots, then resolve each flat root handle to its
            // current object id and register it.
            stage1_xrt_gc_facade.root_clear(facade)
            let mutable state = stage1_xrt_aot_runtime_internal_state()
            let mutable roots = state.af_roots
            let mutable i = 0
            let mutable all_ok = true
            while i < roots.length() {
                let h = roots[i]
                if h > 0 then {
                    let id = stage1_xrt_gc_facade.handle_id(facade, stage1_xrt_aot_runtime_internal_facade_handle(h))
                    if id >= 0 then {
                        when stage1_xrt_gc_facade.root_add(facade, id) is {
                            Result.ok(value: _) => { }
                            Result.error(problem: e) => {
                                all_ok = false
                                stage1_xrt_aot_runtime_internal_error(e.message)
                            }
                        }
                    }
                }
                i += 1
            }
            // Resolve/refresh all handles so receivers of the root stack and
            // edge tables see the post-collection state.
            let resolved = stage1_xrt_gc_facade.handle_resolve_all(facade)
            state.af_facade = Option.some(value: facade)
            state.af_roots = roots
            if not all_ok then {
                return STAGE1_XRT_AOT_INVALID_HANDLE
            }
            let mutable status = 0
            when stage1_xrt_gc_facade.collect_full(facade) is {
                Result.ok(value: col) => {
                    let mutable after = stage1_xrt_aot_runtime_internal_state()
                    after.af_collections = after.af_collections + 1
                    after.af_reclaimed_objects = after.af_reclaimed_objects + col.col_reclaimed_objects
                    after.af_reclaimed_bytes = after.af_reclaimed_bytes + col.col_reclaimed_bytes
                    after.af_facade = Option.some(value: facade)
                    // Refresh handles after relocation so later reads resolve.
                    let ignored = stage1_xrt_gc_facade.handle_resolve_all(facade)
                    stage1_xrt_aot_runtime_internal_ok()
                }
                Result.error(problem: e) => {
                    stage1_xrt_aot_runtime_internal_error(e.message)
                    status = STAGE1_XRT_AOT_INVALID_HANDLE
                }
            }
            return status
        }
        Option.none => { return STAGE1_XRT_AOT_INIT_ERROR }
    }
    return STAGE1_XRT_AOT_INIT_ERROR
}

// Cooperative safepoint: currently a no-op that reports pending collection
// pressure as 0 (no asynchronous bias); returns 0.
function stage1_xrt_aot_runtime_xrt_aot_gc_safepoint() -> integer {
    return 0
}

// Human-readable one-line summary of the AOT GC state and cumulative stats.
function stage1_xrt_aot_runtime_xrt_aot_gc_stats_summary() -> string {
    let state = stage1_xrt_aot_runtime_internal_state()
    when state.af_facade is {
        Option.some(value: facade) => {
            let stats = stage1_xrt_gc_facade.stats(facade)
            return "gc=" + stage1_xrt_gc_facade.active_name(facade) + " ready=" + string(state.af_ready) + " allocations=" + string(stats.fs_allocations) + " collections=" + string(stats.fs_collections) + " reclaimed_objects=" + string(stats.fs_reclaimed_objects) + " live_objects=" + string(stats.fs_live_objects) + " live_bytes=" + string(stats.fs_live_bytes) + " roots=" + string(stats.fs_roots) + " handles=" + string(stats.fs_handles) + " aot_collections=" + string(state.af_collections) + " aot_reclaimed_bytes=" + string(state.af_reclaimed_bytes)
        }
        Option.none => {
            return "gc=uninitialized ready=false allocations=0 collections=0 reclaimed_objects=0 live_objects=0 live_bytes=0 roots=0 handles=0 aot_collections=0 aot_reclaimed_bytes=0"
        }
    }
    return ""
}

// Message from the most recent failed AOT runtime call ("" after success).
function stage1_xrt_aot_runtime_xrt_aot_gc_last_error() -> string {
    let state = stage1_xrt_aot_runtime_internal_state()
    return state.af_last_error
}

// Numeric stats accessors for flat-ABI callers/tests (0 when uninitialized).
function stage1_xrt_aot_runtime_xrt_aot_gc_live_objects() -> integer {
    let state = stage1_xrt_aot_runtime_internal_state()
    when state.af_facade is {
        Option.some(value: facade) => {
            return stage1_xrt_gc_facade.stats(facade).fs_live_objects
        }
        Option.none => { return 0 }
    }
    return 0
}

function stage1_xrt_aot_runtime_xrt_aot_gc_reclaimed_objects() -> integer {
    let state = stage1_xrt_aot_runtime_internal_state()
    when state.af_facade is {
        Option.some(value: facade) => {
            return stage1_xrt_gc_facade.stats(facade).fs_reclaimed_objects
        }
        Option.none => { return 0 }
    }
    return 0
}

function stage1_xrt_aot_runtime_xrt_aot_gc_allocations() -> integer {
    let state = stage1_xrt_aot_runtime_internal_state()
    when state.af_facade is {
        Option.some(value: facade) => {
            return stage1_xrt_gc_facade.stats(facade).fs_allocations
        }
        Option.none => { return 0 }
    }
    return 0
}

function stage1_xrt_aot_runtime_xrt_aot_gc_collection_count() -> integer {
    let state = stage1_xrt_aot_runtime_internal_state()
    when state.af_facade is {
        Option.some(value: facade) => {
            return stage1_xrt_gc_facade.stats(facade).fs_collections
        }
        Option.none => { return 0 }
    }
    return 0
}

function stage1_xrt_aot_runtime_xrt_aot_gc_roots() -> integer {
    let state = stage1_xrt_aot_runtime_internal_state()
    when state.af_facade is {
        Option.some(value: facade) => {
            return stage1_xrt_gc_facade.stats(facade).fs_roots
        }
        Option.none => { return 0 }
    }
    return 0
}

function stage1_xrt_aot_runtime_xrt_aot_gc_root_stack() -> integer {
    let state = stage1_xrt_aot_runtime_internal_state()
    return state.af_roots.length()
}
