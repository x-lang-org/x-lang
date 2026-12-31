// Selfhost acceptance fixture: hard check that the pure-X runtime GC selection
// layer defaults to LXR (the operation objective requires LXR as default,
// with Java ZGC, Go Green Tea and .NET DATAS selectable).
//
// Built in module mode with X_STDLIB=compiler/stage1/src so `stage1_xrt_gc`
// resolves from the stage1 sources.  The harness expects stdout exactly:
//   default_gc=lxr
// and that the four required collectors are listed as available.

import stage1_xrt_gc

function main() {
    let kind = stage1_xrt_gc.default_kind()
    print("default_gc=" + stage1_xrt_gc.kind_name(kind))
    let kinds = stage1_xrt_gc.available_kinds()
    let mutable names = ""
    for k in kinds {
        names = names + stage1_xrt_gc.kind_name(k) + ","
    }
    print("available=" + names)
    when stage1_xrt_gc.kind_resolve("default") is {
        Result.ok(value: resolved) => {
            print("resolve_default=" + stage1_xrt_gc.kind_name(resolved))
        }
        Result.error(problem: e) => {
            print("resolve_default_error=" + e.message)
        }
    }
    when stage1_xrt_gc.kind_resolve("lxr") is {
        Result.ok(value: resolved) => {
            print("resolve_lxr=" + stage1_xrt_gc.kind_name(resolved))
        }
        Result.error(problem: e) => {
            print("resolve_lxr_error=" + e.message)
        }
    }
    when stage1_xrt_gc.kind_resolve("zgc") is {
        Result.ok(value: resolved) => {
            print("resolve_zgc=" + stage1_xrt_gc.kind_name(resolved))
        }
        Result.error(problem: e) => {
            print("resolve_zgc_error=" + e.message)
        }
    }
    when stage1_xrt_gc.kind_resolve("greentea") is {
        Result.ok(value: resolved) => {
            print("resolve_greentea=" + stage1_xrt_gc.kind_name(resolved))
        }
        Result.error(problem: e) => {
            print("resolve_greentea_error=" + e.message)
        }
    }
    when stage1_xrt_gc.kind_resolve("datas") is {
        Result.ok(value: resolved) => {
            print("resolve_datas=" + stage1_xrt_gc.kind_name(resolved))
        }
        Result.error(problem: e) => {
            print("resolve_datas_error=" + e.message)
        }
    }
}
