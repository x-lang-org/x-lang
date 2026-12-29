// X stage1 runtime-core pure-X GC selection layer (module stage1_xrt_gc)
//
// WIRED (Round 3).  This module is the selectable/default-GC policy layer for
// the pure-X runtime GC implementations.  It does not implement a collector
// itself; it names the available collectors, exposes deterministic metadata
// for each one, and resolves a requested GC name against a configurable
// default selection.  It is the policy source consumed by
// `stage1_xrt_gc_facade.x` (which instantiates the selected collector and
// exposes allocation, root registration, barriers, collection and stats) and
// by the pure-X XIR interpreter (`stage1_interp.x`), whose default GC is
// `interp_default_gc_name()` == `kind_name(default_kind())`.  Earlier smoke
// coverage lives in `compiler/stage1/tests/xrt_gc_smoke.x`; the end-to-end
// default/switch/reclamation proof is
// `compiler/stage1/tests/xrt_gc_interp_selftest.x`.
//
// Available collectors (all pure-X prototypes under compiler/stage1/src):
//   gck_marksweep  stage1_xrt_alloc.x       simple stop-the-world mark-sweep baseline
//   gck_zgc        stage1_xrt_zgc.x         Java ZGC-style: regions, colored pointers,
//                                           load barriers, concurrent mark/relocate/remap,
//                                           generational minor/major
//   gck_greentea   stage1_xrt_greentea.x    Go Green Tea: 8 KiB single-size-class spans,
//                                           marks/scans bitsets, span queues, hybrid barrier
//   gck_lxr        stage1_xrt_lxr.x         LXR: Immix blocks/lines, coalescing reference
//                                           counting, lazy decrements, SATB backup trace,
//                                           remembered sets, opportunistic defragmentation
//   gck_datas      stage1_xrt_datas.x       .NET GC with DATAS: generations + LOH, card
//                                           table, background/compacting GC, LDS/BCD/TCP
//                                           adaptation, dynamic heap count
//
// Default policy:
//   `default_kind()` returns `gck_lxr` (LXR, the Round 3 red-line default:
//   Immix blocks/lines, coalescing reference counting, lazy decrements, SATB
//   backup trace, remembered sets, opportunistic defragmentation).  An absent
//   `--gc`, an empty name and the literal "default" all resolve here in
//   `resolve` / `selection_resolve`; an unknown name is rejected with an
//   error listing the available names.  The default can be overridden per
//   `Stage1XrtGcSelection` (`selection_set_default*`), never by an unknown
//   name.  Every other kind can be requested explicitly by name or by alias
//   (case-insensitive, spaces/hyphens/underscores/dots ignored).
//
// Public API (qualified as stage1_xrt_gc.<name>):
//   default_kind() -> Stage1XrtGcKind
//   available_kinds() -> [Stage1XrtGcKind]
//   kind_name(kind) -> string    // declared as stage1_xrt_gc_kind_name; qualified
//                                // calls still resolve via the loader prefix lookup
//                                // (avoids colliding with stage1_xrt_stackmaps.kind_name)
//   kind_code(kind) -> integer
//   kind_equal(a, b) -> boolean
//   kind_parse(name) -> Option<Stage1XrtGcKind>
//   kind_resolve(name) -> Result<Stage1XrtGcKind, Stage1XrtError>
//   describe(kind) -> Stage1XrtGcDescriptor
//   describe_name(name) -> Result<Stage1XrtGcDescriptor, Stage1XrtError>
//   describe_all() -> [Stage1XrtGcDescriptor]
//   selection_new() -> Stage1XrtGcSelection
//   selection_default(sel) -> Stage1XrtGcKind
//   selection_set_default(mutable sel, kind) -> Result<unit, Stage1XrtError>
//   selection_set_default_name(mutable sel, name) -> Result<Stage1XrtGcKind, Stage1XrtError>
//   selection_resolve(sel, name) -> Result<Stage1XrtGcKind, Stage1XrtError>
//
// Determinism: all functions are pure except the explicit `selection_*`
// mutator, perform no I/O, and never depend on locale or hash ordering.

module stage1_xrt_gc

import bytes
import stage1_xrt

// ---------------------------------------------------------------- types

choice Stage1XrtGcKind {
    gck_marksweep,
    gck_zgc,
    gck_greentea,
    gck_lxr,
    gck_datas,
}

record Stage1XrtGcDescriptor {
    gd_kind: Stage1XrtGcKind,
    gd_name: string,
    gd_family: string,
    gd_generational: boolean,
    gd_reference_counting: boolean,
    gd_concurrent: boolean,
    gd_compacting: boolean,
    gd_low_latency: boolean,
    gd_summary: string,
    gd_module: string,
}

record Stage1XrtGcSelection {
    gs_default: Stage1XrtGcKind,
}

// ---------------------------------------------------------------- internal helpers

function stage1_xrt_gc_internal_error(message: string) -> Stage1XrtError {
    return Stage1XrtError(message: "stage1_xrt_gc: " + message)
}

// Normalizes a GC name for alias matching: ASCII lowercase and removal of
// spaces, tabs, hyphens, underscores and dots.  Non-ASCII bytes are preserved.
function stage1_xrt_gc_internal_normalize(name: string) -> string {
    let data = stage1_xrt.string_to_bytes(name)
    let count = bytes.length(data)
    let mutable buf = stage1_xrt.buf_new(count)
    let mutable i = 0
    while i < count {
        let b = stage1_xrt.byte_at(data, i)
        if b != 32 and b != 9 and b != 45 and b != 95 and b != 46 then {
            stage1_xrt.buf_append_byte(buf, stage1_xrt.ascii_to_lower(b))
        }
        i += 1
    }
    when stage1_xrt.buf_to_string(buf) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: _) => { return "" }
    }
    return ""
}

// ---------------------------------------------------------------- kinds

function default_kind() -> Stage1XrtGcKind {
    return Stage1XrtGcKind.gck_lxr
}

function available_kinds() -> [Stage1XrtGcKind] {
    let mutable out: [Stage1XrtGcKind] = []
    out.push(Stage1XrtGcKind.gck_marksweep)
    out.push(Stage1XrtGcKind.gck_zgc)
    out.push(Stage1XrtGcKind.gck_greentea)
    out.push(Stage1XrtGcKind.gck_lxr)
    out.push(Stage1XrtGcKind.gck_datas)
    return out
}

// `kind_name` is declared with the module-prefixed symbol name
// `stage1_xrt_gc_kind_name` so programs that import both this module and
// `stage1_xrt_stackmaps` (which also defines a `kind_name`) do not collide in
// the module loader's flattened declaration namespace.  Qualified calls
// `stage1_xrt_gc.kind_name(...)` resolve to this prefixed symbol.
function stage1_xrt_gc_kind_name(kind: Stage1XrtGcKind) -> string {
    when kind is {
        Stage1XrtGcKind.gck_marksweep => { return "mark-sweep" }
        Stage1XrtGcKind.gck_zgc => { return "zgc" }
        Stage1XrtGcKind.gck_greentea => { return "greentea" }
        Stage1XrtGcKind.gck_lxr => { return "lxr" }
        Stage1XrtGcKind.gck_datas => { return "datas" }
    }
    return "?"
}

function kind_code(kind: Stage1XrtGcKind) -> integer {
    when kind is {
        Stage1XrtGcKind.gck_marksweep => { return 0 }
        Stage1XrtGcKind.gck_zgc => { return 1 }
        Stage1XrtGcKind.gck_greentea => { return 2 }
        Stage1XrtGcKind.gck_lxr => { return 3 }
        Stage1XrtGcKind.gck_datas => { return 4 }
    }
    return -1
}

function kind_equal(a: Stage1XrtGcKind, b: Stage1XrtGcKind) -> boolean {
    return kind_code(a) == kind_code(b)
}

function kind_parse(name: string) -> Option<Stage1XrtGcKind> {
    let key = stage1_xrt_gc_internal_normalize(name)
    if key == "marksweep" or key == "baseline" or key == "stw" or key == "stoptheworld" then {
        return Option.some(value: Stage1XrtGcKind.gck_marksweep)
    }
    if key == "zgc" or key == "javazgc" then {
        return Option.some(value: Stage1XrtGcKind.gck_zgc)
    }
    if key == "greentea" or key == "gogreentea" then {
        return Option.some(value: Stage1XrtGcKind.gck_greentea)
    }
    if key == "lxr" or key == "immixlxr" then {
        return Option.some(value: Stage1XrtGcKind.gck_lxr)
    }
    if key == "datas" or key == "dotnetdatas" or key == "netdatas" or key == "dynamicadaptation" then {
        return Option.some(value: Stage1XrtGcKind.gck_datas)
    }
    return Option.none
}

function kind_resolve(name: string) -> Result<Stage1XrtGcKind, Stage1XrtError> {
    let key = stage1_xrt_gc_internal_normalize(name)
    if key == "" or key == "default" then {
        return Result.ok(value: default_kind())
    }
    when kind_parse(name) is {
        Option.some(value: kind) => { return Result.ok(value: kind) }
        Option.none => {
            return Result.error(problem: stage1_xrt_gc_internal_error(
                "unknown GC kind `" + name + "` (available: mark-sweep, zgc, greentea, lxr, datas)"))
        }
    }
    return Result.error(problem: stage1_xrt_gc_internal_error("unreachable"))
}

// ---------------------------------------------------------------- descriptors

function describe(kind: Stage1XrtGcKind) -> Stage1XrtGcDescriptor {
    when kind is {
        Stage1XrtGcKind.gck_marksweep => {
            return Stage1XrtGcDescriptor(
                gd_kind: kind,
                gd_name: "mark-sweep",
                gd_family: "mark-sweep",
                gd_generational: false,
                gd_reference_counting: false,
                gd_concurrent: false,
                gd_compacting: false,
                gd_low_latency: false,
                gd_summary: "simple deterministic stop-the-world mark-sweep baseline with free-list reuse",
                gd_module: "stage1_xrt_alloc")
        }
        Stage1XrtGcKind.gck_zgc => {
            return Stage1XrtGcDescriptor(
                gd_kind: kind,
                gd_name: "zgc",
                gd_family: "region-colored-pointer",
                gd_generational: true,
                gd_reference_counting: false,
                gd_concurrent: true,
                gd_compacting: true,
                gd_low_latency: true,
                gd_summary: "Java ZGC-style regions, colored pointers, load barriers, concurrent mark/relocate/remap, generational minor/major",
                gd_module: "stage1_xrt_zgc")
        }
        Stage1XrtGcKind.gck_greentea => {
            return Stage1XrtGcDescriptor(
                gd_kind: kind,
                gd_name: "greentea",
                gd_family: "span-marking",
                gd_generational: false,
                gd_reference_counting: false,
                gd_concurrent: true,
                gd_compacting: false,
                gd_low_latency: true,
                gd_summary: "Go Green Tea-style 8 KiB single-size-class spans, marks/scans bitsets, FIFO span queues, hybrid write barrier",
                gd_module: "stage1_xrt_greentea")
        }
        Stage1XrtGcKind.gck_lxr => {
            return Stage1XrtGcDescriptor(
                gd_kind: kind,
                gd_name: "lxr",
                gd_family: "immix-reference-counting",
                gd_generational: false,
                gd_reference_counting: true,
                gd_concurrent: true,
                gd_compacting: true,
                gd_low_latency: true,
                gd_summary: "LXR-style Immix blocks/lines, coalescing reference counting, lazy decrements, SATB backup trace, opportunistic defragmentation",
                gd_module: "stage1_xrt_lxr")
        }
        Stage1XrtGcKind.gck_datas => {
            return Stage1XrtGcDescriptor(
                gd_kind: kind,
                gd_name: "datas",
                gd_family: "generational-adaptive",
                gd_generational: true,
                gd_reference_counting: false,
                gd_concurrent: true,
                gd_compacting: true,
                gd_low_latency: true,
                gd_summary: ".NET GC with DATAS-style generations/LOH, card table, background/compacting GC, LDS/BCD/TCP adaptation and dynamic heap count",
                gd_module: "stage1_xrt_datas")
        }
    }
    return describe(Stage1XrtGcKind.gck_marksweep)
}

function describe_name(name: string) -> Result<Stage1XrtGcDescriptor, Stage1XrtError> {
    when kind_resolve(name) is {
        Result.ok(value: kind) => { return Result.ok(value: describe(kind)) }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.error(problem: stage1_xrt_gc_internal_error("unreachable"))
}

function describe_all() -> [Stage1XrtGcDescriptor] {
    let mutable out: [Stage1XrtGcDescriptor] = []
    let kinds = available_kinds()
    let mutable i = 0
    while i < kinds.length() {
        out.push(describe(kinds[i]))
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- selection

function selection_new() -> Stage1XrtGcSelection {
    return Stage1XrtGcSelection(gs_default: default_kind())
}

function selection_default(sel: Stage1XrtGcSelection) -> Stage1XrtGcKind {
    return sel.gs_default
}

function selection_set_default(mutable sel: Stage1XrtGcSelection, kind: Stage1XrtGcKind) -> Result<unit, Stage1XrtError> {
    // Every kind in Stage1XrtGcKind is available; reject an unknown code only
    // if a future variant is added without a descriptor.
    let code = kind_code(kind)
    if code < 0 then {
        return Result.error(problem: stage1_xrt_gc_internal_error("cannot select unknown GC kind"))
    }
    sel.gs_default = kind
    return Result.ok(value: ())
}

function selection_set_default_name(mutable sel: Stage1XrtGcSelection, name: string) -> Result<Stage1XrtGcKind, Stage1XrtError> {
    when kind_resolve(name) is {
        Result.ok(value: kind) => {
            when selection_set_default(sel, kind) is {
                Result.ok(value: _) => { return Result.ok(value: kind) }
                Result.error(problem: problem) => { return Result.error(problem: problem) }
            }
        }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.error(problem: stage1_xrt_gc_internal_error("unreachable"))
}

function selection_resolve(sel: Stage1XrtGcSelection, name: string) -> Result<Stage1XrtGcKind, Stage1XrtError> {
    let key = stage1_xrt_gc_internal_normalize(name)
    if key == "" or key == "default" then {
        return Result.ok(value: sel.gs_default)
    }
    return kind_resolve(name)
}
