// X stage1 Round 4 acceptance selftest: pure-X AOT/LLVM four-GC runtime facade
//
// Built with the in-process native backend (no C code generation):
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe build \
//       compiler/stage1/tests/xrt_aot_gc_selftest.x --native \
//       -I compiler/stage1/src -o tmp_r4/xrt_aot_gc_selftest.exe
//
// Run with no environment to verify the LXR default, or with
//   X_GC=lxr|zgc|greentea|datas ./xrt_aot_gc_selftest.exe
// to verify environment-variable selection.  The test then exercises all four
// collectors through the flat ABI (select_name, alloc, write_barrier,
// read_barrier, push_root, pop_roots, safepoint, collect, stats_summary):
// 200-node reference ring, 4 rooted cycle survivors, 196 garbage nodes
// reclaimed, and post-collection read barrier through refreshed handles.
//
// Exit code 0 and "AOT_GC_SELFTEST_OK <n> checks" on success; exit 1 on failure.

import stage1_xrt_runtime
import stage1_xrt_aot_runtime

record AotTally {
    t_total: integer,
    t_failed: integer,
}

function expect(mutable tally: AotTally, cond: boolean, label: string) {
    tally.t_total += 1
    if not cond then {
        tally.t_failed += 1
        print("AOT_CHECK_FAIL " + label)
    }
}

function env_xgc() -> string {
    let r: any = _runtime_os_environment("X_GC")
    let (found, value) = r
    if found and value is string then {
        return value as string
    }
    return ""
}

function run_gc_cycle(mutable tally: AotTally, name: string) {
    let sel = stage1_xrt_runtime.xrt_aot_gc_select_name(name)
    expect(tally, sel == 0, name + ": select status " + string(sel))
    expect(tally, stage1_xrt_runtime.xrt_aot_gc_active_name() == name, name + ": active name")
    let nodes = 200
    let mutable handles: [integer] = []
    let mutable i = 0
    while i < nodes {
        let h = stage1_xrt_runtime.xrt_aot_gc_alloc(2)
        handles.push(h)
        i += 1
    }
    let mutable alloc_ok = handles.length() == nodes
    if alloc_ok then {
        if handles[0] != 1 or handles[nodes - 1] != nodes then {
            alloc_ok = false
        }
    }
    expect(tally, alloc_ok, name + ": alloc flat handles 1.." + string(nodes))
    let mutable link_ok = true
    i = 0
    while i < nodes {
        let next = (i + 1) % nodes
        let w = stage1_xrt_runtime.xrt_aot_gc_write_barrier(handles[i], 0, handles[next])
        if w != 0 then {
            link_ok = false
        }
        i += 1
    }
    expect(tally, link_ok, name + ": write barriers")
    let rb = stage1_xrt_runtime.xrt_aot_gc_read_barrier(handles[0], 0)
    expect(tally, rb == handles[1], name + ": read barrier edge (" + string(rb) + ")")
    let mutable roots_ok = true
    i = 0
    while i < 4 {
        let pr = stage1_xrt_runtime.xrt_aot_gc_push_root(handles[i])
        if pr != 0 then {
            roots_ok = false
        }
        i += 1
    }
    expect(tally, roots_ok, name + ": push roots")
    expect(tally, stage1_xrt_runtime.xrt_aot_gc_root_stack() == 4, name + ": root stack 4")
    let c1 = stage1_xrt_runtime.xrt_aot_gc_write_barrier(handles[3], 0, handles[0])
    let c2 = stage1_xrt_runtime.xrt_aot_gc_write_barrier(handles[3], 1, 0)
    expect(tally, c1 == 0 and c2 == 0, name + ": cut garbage tail edge")
    expect(tally, stage1_xrt_runtime.xrt_aot_gc_safepoint() == 0, name + ": safepoint")
    let col = stage1_xrt_runtime.xrt_aot_gc_collect()
    expect(tally, col == 0, name + ": collect status " + string(col))
    let live = stage1_xrt_runtime.xrt_aot_gc_live_objects()
    let reclaimed = stage1_xrt_runtime.xrt_aot_gc_reclaimed_objects()
    expect(tally, live == 4, name + ": live objects 4 (got " + string(live) + ")")
    expect(tally, reclaimed >= 196, name + ": reclaimed >= 196 (got " + string(reclaimed) + ")")
    let rb2 = stage1_xrt_runtime.xrt_aot_gc_read_barrier(handles[0], 0)
    expect(tally, rb2 == handles[1], name + ": post-collect read barrier (" + string(rb2) + ")")
    let rem = stage1_xrt_runtime.xrt_aot_gc_pop_roots(4)
    expect(tally, rem == 0, name + ": pop roots remaining " + string(rem))
    print("AOT_GC " + name + " nodes=" + string(nodes) + " live=" + string(live) + " reclaimed=" + string(reclaimed) + " collections=" + string(stage1_xrt_runtime.xrt_aot_gc_collection_count()))
    print("AOT_STATS " + stage1_xrt_runtime.xrt_aot_gc_stats_summary())
}

function main() {
    let mutable tally = AotTally(t_total: 0, t_failed: 0)
    let def = stage1_xrt_runtime.xrt_aot_gc_default_name()
    expect(tally, def == "lxr", "default GC name is lxr (got " + def + ")")
    let init_status = stage1_xrt_runtime.xrt_aot_gc_init()
    expect(tally, init_status == 0, "xrt_aot_gc_init status 0 (got " + string(init_status) + ")")
    let env_name = env_xgc()
    let mutable expected = "lxr"
    if env_name.length() > 0 then {
        expected = env_name
    }
    let active = stage1_xrt_runtime.xrt_aot_gc_active_name()
    expect(tally, active == expected, "X_GC selection active=" + active + " expected=" + expected)
    print("AOT_GC_INIT default=" + def + " env=[" + env_name + "] active=" + active)
    run_gc_cycle(tally, "lxr")
    run_gc_cycle(tally, "zgc")
    run_gc_cycle(tally, "greentea")
    run_gc_cycle(tally, "datas")
    let bad = stage1_xrt_runtime.xrt_aot_gc_select_name("not-a-gc")
    expect(tally, bad != 0, "invalid GC name rejected")
    if tally.t_failed == 0 then {
        print("AOT_GC_SELFTEST_OK " + string(tally.t_total) + " checks")
    } else {
        print("AOT_GC_SELFTEST_FAIL " + string(tally.t_failed) + "/" + string(tally.t_total))
        exit_program(1)
    }
}
