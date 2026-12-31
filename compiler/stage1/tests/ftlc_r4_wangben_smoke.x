// X stage1 self-hosting compiler: Round 4 FTLC deep-alignment smoke test
// (module layout via X_STDLIB).
//
// Run from the repository root:
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/ftlc_r4_wangben_smoke.x
//
// Covers:
//   1. stage1_lower.x native `__x_*` intrinsics (69-entry table mirroring
//      compiler/lib/lower.ml; XIR builtin lowering and slot kind inference).
//   2. stage1_mir_opt.x: strength reduction (x / 4, x % 4, x * 2), LICM
//      (invariant bitand hoisted into the preheader), small-function inlining
//      and evaluation equivalence via stage1_mir_ssa.eval_mir.
//   3. stage1_mir_ssa.x: SSA construction + strengthened dominance/phi
//      verifier (valid program passes; malformed phi/dominance programs are
//      rejected with the expected diagnostics).
//   4. stage1_parallel.x: pure-X parallel scheduler mirroring xparallel.ml
//      (plan thresholds, largest-first order, map_ordered, DAG topological
//      order / critical path / waves / cycle detection).
//   5. stage1_cache.x: content-addressed incremental cache hit/miss, input.meta
//      persistence, corruption detection/purge, dependency invalidation,
//      invalidate and purge.
//   6. stage1_opt.x: XIR strength reduction and small-function inlining in
//      release, debug unchanged, and semantic evaluation of the optimized XIR.
//   7. stage1_pipeline.x: x-stage0-facts-v1 compatible facts JSON renderer.

module ftlc_r4_wangben_smoke

import filesystem
import os
import path
import stage1_cache
import stage1_lower
import stage1_mir
import stage1_mir_opt
import stage1_mir_ssa
import stage1_opt
import stage1_parallel
import stage1_parser
import stage1_pipeline
import stage1_xir
import strings
import testing

function r4_eval_mir(prog: Stage1MirProgram, name: string, args: [integer]) -> integer {
    when stage1_mir_ssa.eval_mir(prog, name, args) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => {
            testing.fail("eval_mir " + name + ": " + stage1_mir_ssa.error_text(e))
        }
    }
    return 0
}

function r4_eval_ssa(prog: Stage1MirSsaProgram, name: string, args: [integer]) -> integer {
    when stage1_mir_ssa.eval(prog, name, args) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => {
            testing.fail("eval_ssa " + name + ": " + stage1_mir_ssa.error_text(e))
        }
    }
    return 0
}

function r4_verify_ssa_error(prog: Stage1MirSsaProgram) -> string {
    when stage1_mir_ssa.verify_program(prog) is {
        Result.ok(value: _) => { return "" }
        Result.error(problem: e) => { return stage1_mir_ssa.error_text(e) }
    }
    return ""
}

function r4_check_lower_native() {
    let src = `function main() {
    let a = __x_alloc(16)
    __x_store_s64(a, 0, 42)
    let v = __x_load_s64(a, 0)
    let b = __x_bits_eq(v, 42)
    let h = __x_win_GetStdHandle(-11)
    let s = __x_linux_syscall(1, 2, 3, 4, 5, 6, 7)
    let f = __x_sqrt_raw(v)
    let p = __x_ptr_of(a)
    print(v)
}
`
    when stage1_lower.native_intrinsic_lookup("__x_linux_syscall") is {
        Option.some(value: entry) => {
            let (arity, ret) = entry
            testing.equal(arity, 7, "linux syscall arity")
            testing.equal(ret, "integer", "linux syscall return type")
        }
        Option.none => { testing.fail("__x_linux_syscall missing from native intrinsic table") }
    }
    when stage1_lower.native_intrinsic_lookup("__x_win_GetStdHandle") is {
        Option.some(value: entry) => {
            let (arity, ret) = entry
            testing.equal(arity, 1, "GetStdHandle arity")
            testing.equal(ret, "integer", "GetStdHandle return type")
        }
        Option.none => { testing.fail("__x_win_GetStdHandle missing from native intrinsic table") }
    }
    when stage1_lower.native_intrinsic_lookup("__x_bits_eq") is {
        Option.some(value: entry) => {
            let (arity, ret) = entry
            testing.equal(arity, 2, "bits_eq arity")
            testing.equal(ret, "boolean", "bits_eq return type")
        }
        Option.none => { testing.fail("__x_bits_eq missing from native intrinsic table") }
    }
    when stage1_lower.native_intrinsic_lookup("__x_definitely_not_intrinsic") is {
        Option.some(value: _) => { testing.fail("bogus intrinsic accepted") }
        Option.none => { }
    }
    when stage1_parser.parse(src) is {
        Result.ok(value: prog) => {
            when stage1_lower.lower_program_result(prog) is {
                Result.ok(value: xir) => {
                    let dump = stage1_xir.dump_program(xir)
                    testing.is_true(strings.contains(dump, "builtin __x_alloc(t0)"), "alloc lowered")
                    testing.is_true(strings.contains(dump, "builtin __x_store_s64(t2, t3, t4)"), "store lowered")
                    testing.is_true(strings.contains(dump, "builtin __x_bits_eq(t8, t9)"), "bits_eq lowered")
                    testing.is_true(strings.contains(dump, "builtin __x_win_GetStdHandle(t13)"), "win builtin lowered")
                    testing.is_true(strings.contains(dump, "builtin __x_linux_syscall(t16, t17, t18, t19, t20, t21, t22)"), "linux syscall lowered")
                    testing.is_true(strings.contains(dump, "builtin __x_sqrt_raw(t8)"), "sqrt_raw lowered")
                    testing.is_true(strings.contains(dump, "builtin __x_ptr_of(t2)"), "ptr_of lowered")
                }
                Result.error(problem: e) => { testing.fail("native lower failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("native parse failed: " + e.message) }
    }
}

function r4_check_mir_opt() {
    let src = `function div4(x: integer) -> integer {
    return x / 4
}
function rem4(x: integer) -> integer {
    return x % 4
}
function mul2(x: integer) -> integer {
    return x * 2
}
function ndiv4(x: integer) -> integer {
    return x / -4
}
function nrem4(x: integer) -> integer {
    return x % -4
}
function add(a: integer, b: integer) -> integer {
    return a + b
}
function loop_inv(n: integer, a: integer, b: integer) -> integer {
    let mutable i = 0
    let mutable s = 0
    while i < n {
        let c = a & b
        s = s + c
        i += 1
    }
    return s
}
function main() -> integer {
    return add(div4(10), mul2(3))
}
`
    when stage1_parser.parse(src) is {
        Result.ok(value: ast) => {
            when stage1_lower.lower_program_result(ast) is {
                Result.ok(value: xir) => {
                    when stage1_mir.from_xir_subset(xir) is {
                        Result.ok(value: mir) => {
                            let before = stage1_mir.dump_program(mir)
                            when stage1_mir_opt.optimize_program(mir) is {
                                Result.ok(value: opt) => {
                                    let after = stage1_mir.dump_program(opt)
                                    testing.is_true(not strings.contains(before, "shr"), "mir before has no shr")
                                    testing.is_true(strings.contains(after, "shr"), "mir strength reduce shr")
                                    testing.is_true(strings.contains(after, "bitand"), "mir strength reduce bitand")
                                    testing.is_true(not strings.contains(after, "div "), "mir no div after")
                                    testing.is_true(not strings.contains(after, "rem "), "mir no rem after")
                                    testing.is_true(not strings.contains(after, "mul "), "mir no mul after")
                                    testing.is_true(not strings.contains(after, "call "), "mir inline removes calls")
                                    testing.is_true(strings.contains(after, "block L2:\n    v4 = const_int 0\n    v6 = const_int 0\n    v8 = binary bitand v1, v2"), "mir licm hoists bitand to preheader")
                                    testing.equal(r4_eval_mir(opt, "div4", [10]), 2, "mir div4 10")
                                    testing.equal(r4_eval_mir(opt, "div4", [-10]), -2, "mir div4 -10")
                                    testing.equal(r4_eval_mir(opt, "div4", [7]), 1, "mir div4 7")
                                    testing.equal(r4_eval_mir(opt, "div4", [-7]), -1, "mir div4 -7")
                                    testing.equal(r4_eval_mir(opt, "rem4", [10]), 2, "mir rem4 10")
                                    testing.equal(r4_eval_mir(opt, "rem4", [-10]), -2, "mir rem4 -10")
                                    testing.equal(r4_eval_mir(opt, "rem4", [-7]), -3, "mir rem4 -7")
                                    testing.equal(r4_eval_mir(opt, "mul2", [21]), 42, "mir mul2 21")
                                    testing.equal(r4_eval_mir(opt, "mul2", [-21]), -42, "mir mul2 -21")
                                    testing.equal(r4_eval_mir(opt, "ndiv4", [10]), -2, "mir ndiv4 10")
                                    testing.equal(r4_eval_mir(opt, "ndiv4", [-10]), 2, "mir ndiv4 -10")
                                    testing.equal(r4_eval_mir(opt, "nrem4", [-7]), -3, "mir nrem4 -7")
                                    testing.equal(r4_eval_mir(opt, "nrem4", [7]), 3, "mir nrem4 7")
                                    testing.equal(r4_eval_mir(opt, "loop_inv", [5, 12, 10]), 40, "mir loop_inv")
                                    testing.equal(r4_eval_mir(opt, "main", []), 8, "mir main")
                                }
                                Result.error(problem: e) => { testing.fail("mir opt failed: " + stage1_mir.error_text(e)) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail("mir from_xir failed: " + stage1_mir.error_text(e)) }
                    }
                }
                Result.error(problem: e) => { testing.fail("mir lower failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("mir parse failed: " + e.message) }
    }
}

function r4_check_ssa_verify() {
    let src = `function sum(n: integer) -> integer {
    let mutable i = 0
    let mutable s = 0
    while i < n {
        s = s + i
        i += 1
    }
    return s
}
function main() -> integer {
    return sum(5)
}
`
    when stage1_parser.parse(src) is {
        Result.ok(value: ast) => {
            when stage1_lower.lower_program_result(ast) is {
                Result.ok(value: xir) => {
                    when stage1_mir.from_xir_subset(xir) is {
                        Result.ok(value: mir) => {
                            when stage1_mir_ssa.from_mir(mir) is {
                                Result.ok(value: ssa) => {
                                    testing.equal(r4_verify_ssa_error(ssa), "", "valid SSA verifies")
                                    testing.equal(r4_eval_ssa(ssa, "sum", [5]), 10, "ssa sum 5")
                                    testing.equal(r4_eval_ssa(ssa, "main", []), 10, "ssa main")
                                }
                                Result.error(problem: e) => { testing.fail("from_mir failed: " + stage1_mir_ssa.error_text(e)) }
                            }
                        }
                        Result.error(problem: e) => { testing.fail("ssa from_xir failed: " + stage1_mir.error_text(e)) }
                    }
                }
                Result.error(problem: e) => { testing.fail("ssa lower failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("ssa parse failed: " + e.message) }
    }
    // Malformed SSA 1: phi references a non-predecessor label.
    let bad_phi = Stage1MirSsaPhi(sp_dst: 2, sp_incoming: [Stage1MirSsaPhiArg(spa_pred: 99, spa_value: 1)])
    let bad_func = Stage1MirSsaFunc(
        sf_name: "bad_phi",
        sf_params: [],
        sf_values: [
            Stage1MirSsaValue(sv_id: 0, sv_kind: Stage1MirKind.mk_bool, sv_slot: 0),
            Stage1MirSsaValue(sv_id: 1, sv_kind: Stage1MirKind.mk_int, sv_slot: 1),
            Stage1MirSsaValue(sv_id: 2, sv_kind: Stage1MirKind.mk_int, sv_slot: 2)
        ],
        sf_blocks: [
            Stage1MirSsaBlock(
                sb_label: 0,
                sb_phis: [],
                sb_instrs: [
                    Stage1MirSsaInstr.si_const_bool(dst: 0, value: true),
                    Stage1MirSsaInstr.si_const_int(dst: 1, value: 7)
                ],
                sb_term: Option.some(value: Stage1MirSsaTerm.st_jump_if_true(cond: 0, target: 1, fallthrough: 1))),
            Stage1MirSsaBlock(
                sb_label: 1,
                sb_phis: [bad_phi],
                sb_instrs: [],
                sb_term: Option.some(value: Stage1MirSsaTerm.st_return(value: Option.some(value: 2))))
        ],
        sf_ret_kind: Stage1MirKind.mk_int)
    let bad_prog = Stage1MirSsaProgram(ssa_functions: [bad_func], ssa_main: "bad_phi")
    let err1 = r4_verify_ssa_error(bad_prog)
    testing.is_true(strings.contains(err1, "non-predecessor"), "bad phi pred rejected: " + err1)

    // Malformed SSA 2: empty phi incoming list.
    let empty_phi = Stage1MirSsaPhi(sp_dst: 2, sp_incoming: [])
    let empty_func = Stage1MirSsaFunc(
        sf_name: "empty_phi",
        sf_params: [],
        sf_values: [
            Stage1MirSsaValue(sv_id: 0, sv_kind: Stage1MirKind.mk_bool, sv_slot: 0),
            Stage1MirSsaValue(sv_id: 1, sv_kind: Stage1MirKind.mk_int, sv_slot: 1),
            Stage1MirSsaValue(sv_id: 2, sv_kind: Stage1MirKind.mk_int, sv_slot: 2)
        ],
        sf_blocks: [
            Stage1MirSsaBlock(
                sb_label: 0,
                sb_phis: [],
                sb_instrs: [
                    Stage1MirSsaInstr.si_const_bool(dst: 0, value: true),
                    Stage1MirSsaInstr.si_const_int(dst: 1, value: 7)
                ],
                sb_term: Option.some(value: Stage1MirSsaTerm.st_jump_if_true(cond: 0, target: 1, fallthrough: 1))),
            Stage1MirSsaBlock(
                sb_label: 1,
                sb_phis: [empty_phi],
                sb_instrs: [],
                sb_term: Option.some(value: Stage1MirSsaTerm.st_return(value: Option.some(value: 2))))
        ],
        sf_ret_kind: Stage1MirKind.mk_int)
    let empty_prog = Stage1MirSsaProgram(ssa_functions: [empty_func], ssa_main: "empty_phi")
    let err2 = r4_verify_ssa_error(empty_prog)
    testing.is_true(strings.contains(err2, "no incoming entries"), "empty phi rejected: " + err2)

    // Malformed SSA 3: use not dominated by its definition.
    let nondom_func = Stage1MirSsaFunc(
        sf_name: "nondom",
        sf_params: [],
        sf_values: [
            Stage1MirSsaValue(sv_id: 0, sv_kind: Stage1MirKind.mk_bool, sv_slot: 0),
            Stage1MirSsaValue(sv_id: 1, sv_kind: Stage1MirKind.mk_int, sv_slot: 1),
            Stage1MirSsaValue(sv_id: 2, sv_kind: Stage1MirKind.mk_int, sv_slot: 2)
        ],
        sf_blocks: [
            Stage1MirSsaBlock(
                sb_label: 0,
                sb_phis: [],
                sb_instrs: [Stage1MirSsaInstr.si_const_bool(dst: 0, value: true)],
                sb_term: Option.some(value: Stage1MirSsaTerm.st_jump_if_true(cond: 0, target: 1, fallthrough: 2))),
            Stage1MirSsaBlock(
                sb_label: 1,
                sb_phis: [],
                sb_instrs: [Stage1MirSsaInstr.si_const_int(dst: 1, value: 5)],
                sb_term: Option.some(value: Stage1MirSsaTerm.st_jump(target: 2))),
            Stage1MirSsaBlock(
                sb_label: 2,
                sb_phis: [],
                sb_instrs: [Stage1MirSsaInstr.si_const_int(dst: 2, value: 3)],
                sb_term: Option.some(value: Stage1MirSsaTerm.st_return(value: Option.some(value: 1))))
        ],
        sf_ret_kind: Stage1MirKind.mk_int)
    let nondom_prog = Stage1MirSsaProgram(ssa_functions: [nondom_func], ssa_main: "nondom")
    let err3 = r4_verify_ssa_error(nondom_prog)
    testing.is_true(strings.contains(err3, "does not dominate the use"), "non-dominated use rejected: " + err3)
}

function r4_check_parallel() {
    let p = stage1_parallel.default_policy_with_workers(4)
    testing.equal(p.max_workers, 4, "parallel max workers")
    testing.equal(p.parallel_quantum, 128, "parallel quantum")
    testing.equal(p.thread_cutoff, 4, "parallel thread cutoff")
    testing.equal(p.small_program_work, 2048, "parallel small program work")
    let s = stage1_parallel.plan(p, [10, 20, 30])
    testing.equal(s.workers, 1, "small plan single worker")
    testing.equal(s.total_work, 60, "small plan total work")
    testing.equal(s.largest_first_order.length(), 3, "small plan order len")
    testing.equal(s.largest_first_order[0], 2, "small plan largest first")
    testing.equal(s.largest_first_order[1], 1, "small plan second")
    testing.equal(s.largest_first_order[2], 0, "small plan third")
    testing.is_true(not s.parallel, "small plan not parallel")
    let big = stage1_parallel.plan(p, [1000, 1000, 1000, 1000, 1000, 1000])
    testing.equal(big.workers, 4, "big plan workers")
    testing.is_true(big.parallel, "big plan parallel")
    let (res, sched) = stage1_parallel.map_ordered(p, [10, 30, 20], function(x: integer) -> integer { return x * 2 }, [1, 2, 3])
    testing.equal(res.length(), 3, "map len")
    testing.equal(res[0], 2, "map order 0")
    testing.equal(res[1], 4, "map order 1")
    testing.equal(res[2], 6, "map order 2")
    testing.equal(sched.largest_first_order[0], 1, "map largest-first index")
    when stage1_parallel.parse_positive_int("12") is {
        Option.some(value: n) => { testing.equal(n, 12, "parse positive 12") }
        Option.none => { testing.fail("parse_positive_int 12 failed") }
    }
    when stage1_parallel.parse_positive_int("0") is {
        Option.some(value: _) => { testing.fail("parse_positive_int accepted 0") }
        Option.none => { }
    }
    let tasks = [
        Stage1ParallelTask(pt_name: "a", pt_work: 10, pt_deps: []),
        Stage1ParallelTask(pt_name: "b", pt_work: 20, pt_deps: ["a"]),
        Stage1ParallelTask(pt_name: "c", pt_work: 5, pt_deps: ["a"]),
        Stage1ParallelTask(pt_name: "d", pt_work: 7, pt_deps: ["b", "c"])
    ]
    testing.equal(stage1_parallel.validate_tasks(tasks), "", "dag tasks valid")
    when stage1_parallel.plan_dag(p, tasks) is {
        Result.ok(value: plan) => {
            testing.equal(plan.dp_order.length(), 4, "dag order len")
            testing.equal(plan.dp_order[0], "a", "dag order 0")
            testing.equal(plan.dp_order[1], "b", "dag order 1")
            testing.equal(plan.dp_order[2], "c", "dag order 2")
            testing.equal(plan.dp_order[3], "d", "dag order 3")
            testing.equal(plan.dp_critical_path, 37, "dag critical path")
            testing.equal(plan.dp_waves.length(), 3, "dag waves")
            testing.is_true(plan.dp_makespan >= plan.dp_critical_path, "dag makespan >= critical path")
            testing.is_true(strings.contains(stage1_parallel.dag_plan_text(plan), "critical_path=37"), "dag plan text")
        }
        Result.error(problem: e) => { testing.fail("dag plan failed: " + e) }
    }
    let cyc = [
        Stage1ParallelTask(pt_name: "x", pt_work: 1, pt_deps: ["y"]),
        Stage1ParallelTask(pt_name: "y", pt_work: 1, pt_deps: ["x"])
    ]
    when stage1_parallel.plan_dag(p, cyc) is {
        Result.ok(value: _) => { testing.fail("cycle accepted") }
        Result.error(problem: e) => { testing.is_true(strings.contains(e, "cycle"), "dag cycle message: " + e) }
    }
    let bad_dep = [Stage1ParallelTask(pt_name: "x", pt_work: 1, pt_deps: ["missing"])]
    testing.is_true(strings.contains(stage1_parallel.validate_tasks(bad_dep), "unknown"), "dag unknown dep rejected")
}

function r4_check_cache() {
    let mutable base = "."
    when os.temporary_directory() is {
        Result.ok(value: d) => { base = d }
        Result.error(problem: _) => { }
    }
    let root = path.join([base, "x-wb-r4-cache"])
    when filesystem.remove_all(root) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
    let src_hash = stage1_cache.hash_string("source text")
    let input = Stage1IncrementalKeyInput(
        compiler_build_id: "stage1-test",
        source_hash: src_hash,
        profile: "release",
        target: "x86_64-windows-gnu",
        flags: ["pipeline=release", "profile=release"])
    let mutable cache = Stage1IncrementalCache(root: root, kind: "stage1-c", hits: 0, misses: 0, corruptions: 0, writes: 0)
    when stage1_cache.incremental_cache_new(root, "stage1-c") is {
        Result.ok(value: h) => { cache = h }
        Result.error(problem: e) => { testing.fail("cache_new: " + e.message) }
    }
    when stage1_cache.incremental_load_text(cache, input) is {
        Result.ok(value: r) => {
            testing.equal(stage1_cache.incremental_status_text(r.diagnostic.status), "miss", "cache first miss")
        }
        Result.error(problem: e) => { testing.fail("cache load miss: " + e.message) }
    }
    when stage1_cache.incremental_store_text(cache, input, "cached text") is {
        Result.ok(value: r) => {
            testing.equal(r.key.length(), 64, "cache key len")
        }
        Result.error(problem: e) => { testing.fail("cache store: " + e.message) }
    }
    when stage1_cache.incremental_load_text(cache, input) is {
        Result.ok(value: r) => {
            testing.equal(stage1_cache.incremental_status_text(r.diagnostic.status), "hit", "cache hit")
            when r.payload is {
                Option.some(value: t) => { testing.equal(t, "cached text", "cache payload") }
                Option.none => { testing.fail("cache hit missing payload") }
            }
        }
        Result.error(problem: e) => { testing.fail("cache load hit: " + e.message) }
    }
    let mutable dir = ""
    when stage1_cache.incremental_entry_dir(cache, input) is {
        Result.ok(value: d) => { dir = d }
        Result.error(problem: e) => { testing.fail("cache entry dir: " + e.message) }
    }
    testing.is_true(filesystem.exists(path.join([dir, "input.meta"])), "cache input.meta persisted")
    when stage1_cache.incremental_read_input_meta(cache, input) is {
        Result.ok(value: meta) => {
            testing.equal(meta.im_key.length(), 64, "cache meta key")
            testing.equal(meta.im_build_id, "stage1-test", "cache meta build")
            testing.equal(meta.im_profile, "release", "cache meta profile")
            testing.equal(meta.im_flags.length(), 2, "cache meta flags")
            testing.equal(meta.im_deps.length(), 0, "cache meta deps")
        }
        Result.error(problem: e) => { testing.fail("cache read meta: " + e.message) }
    }
    when stage1_cache.incremental_has_entry(cache, input) is {
        Result.ok(value: present) => { testing.is_true(present, "cache has entry") }
        Result.error(problem: e) => { testing.fail("cache has entry: " + e.message) }
    }
    let input2 = Stage1IncrementalKeyInput(
        compiler_build_id: "stage1-test",
        source_hash: stage1_cache.hash_string("other source"),
        profile: "release",
        target: "x86_64-windows-gnu",
        flags: ["pipeline=release", "profile=release"])
    when stage1_cache.incremental_load_text(cache, input2) is {
        Result.ok(value: r) => {
            testing.equal(stage1_cache.incremental_status_text(r.diagnostic.status), "miss", "cache changed source miss")
        }
        Result.error(problem: e) => { testing.fail("cache load input2: " + e.message) }
    }
    // Corrupt content is detected and purged.
    when filesystem.write_text(path.join([dir, "content.bin"]), "tampered") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cache tamper: " + e.message) }
    }
    when stage1_cache.incremental_load_text(cache, input) is {
        Result.ok(value: r) => {
            testing.equal(stage1_cache.incremental_status_text(r.diagnostic.status), "corrupt", "cache corrupt detected")
        }
        Result.error(problem: e) => { testing.fail("cache load corrupt: " + e.message) }
    }
    testing.is_true(not filesystem.exists(dir), "cache corrupt entry purged")
    when stage1_cache.incremental_store_text(cache, input, "cached text") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cache restore: " + e.message) }
    }
    when stage1_cache.incremental_invalidate(cache, input) is {
        Result.ok(value: removed) => { testing.is_true(removed, "cache invalidate removed") }
        Result.error(problem: e) => { testing.fail("cache invalidate: " + e.message) }
    }
    when stage1_cache.incremental_invalidate(cache, input) is {
        Result.ok(value: removed) => { testing.is_true(not removed, "cache invalidate second false") }
        Result.error(problem: e) => { testing.fail("cache invalidate second: " + e.message) }
    }
    // Dependency-aware entry is invalidated when the dependency file changes.
    let dep_path = path.join([base, "x-wb-r4-cache-dep.txt"])
    when filesystem.write_text(dep_path, "dep v1") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cache dep write: " + e.message) }
    }
    let mutable dep_hash = ""
    when stage1_cache.hash_file(dep_path) is {
        Result.ok(value: h) => { dep_hash = h }
        Result.error(problem: e) => { testing.fail("cache hash dep: " + e.message) }
    }
    let deps = [Stage1IncrementalDependency(dep_name: dep_path, dep_hash: dep_hash)]
    when stage1_cache.incremental_store_text_with_deps(cache, input, deps, "dep cached") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cache store deps: " + e.message) }
    }
    when stage1_cache.incremental_load_text_with_deps(cache, input, deps) is {
        Result.ok(value: r) => {
            testing.equal(stage1_cache.incremental_status_text(r.diagnostic.status), "hit", "cache deps hit")
        }
        Result.error(problem: e) => { testing.fail("cache load deps: " + e.message) }
    }
    when filesystem.write_text(dep_path, "dep v2") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cache dep modify: " + e.message) }
    }
    when stage1_cache.incremental_load_text_with_deps(cache, input, deps) is {
        Result.ok(value: r) => {
            testing.equal(stage1_cache.incremental_status_text(r.diagnostic.status), "invalidated", "cache deps invalidated")
        }
        Result.error(problem: e) => { testing.fail("cache load deps stale: " + e.message) }
    }
    when stage1_cache.incremental_store_text(cache, input, "again") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("cache store purge: " + e.message) }
    }
    when stage1_cache.incremental_purge(cache) is {
        Result.ok(value: n) => { testing.is_true(n >= 1, "cache purge count " + string(n)) }
        Result.error(problem: e) => { testing.fail("cache purge: " + e.message) }
    }
    when filesystem.remove_all(root) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
    when filesystem.remove_file(dep_path) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
}

function r4_check_xir_opt() {
    let src = `function half(x: integer) -> integer {
    return x / 4
}
function twice(x: integer) -> integer {
    return x * 2
}
function use(x: integer) -> integer {
    let a = half(x)
    let b = twice(a)
    return b + (x % 4)
}
function main() -> integer {
    return use(9)
}
`
    when stage1_parser.parse(src) is {
        Result.ok(value: ast) => {
            when stage1_lower.lower_program_result(ast) is {
                Result.ok(value: xir) => {
                    let before = stage1_xir.dump_program(xir)
                    let dbg = stage1_opt.optimize_program(xir, "debug")
                    let dbg_dump = stage1_xir.dump_program(dbg)
                    testing.is_true(dbg_dump == before, "xir debug unchanged")
                    testing.is_true(strings.contains(stage1_opt.pass_names_text(), "strength_reduce"), "pass list has strength_reduce")
                    testing.is_true(strings.contains(stage1_opt.pass_names_text(), "inline"), "pass list has inline")
                    let opt = stage1_opt.optimize_program(xir, "release")
                    let after = stage1_xir.dump_program(opt)
                    testing.is_true(strings.contains(after, ">>"), "xir strength reduce uses shift")
                    testing.is_true(not strings.contains(after, " / "), "xir no div after strength reduce")
                    testing.is_true(not strings.contains(after, " % "), "xir no rem after strength reduce")
                    testing.is_true(not strings.contains(after, "call half"), "xir half inlined")
                    testing.is_true(not strings.contains(after, "call twice"), "xir twice inlined")
                    testing.is_true(strings.contains(after, " + "), "xir mul2 becomes add")
                    // Evaluate the optimized XIR by round-tripping through the
                    // scalar MIR evaluator.
                    when stage1_mir.from_xir_subset(opt) is {
                        Result.ok(value: mir) => {
                            testing.equal(r4_eval_mir(mir, "main", []), 5, "xir opt main eval")
                            testing.equal(r4_eval_mir(mir, "half", [9]), 2, "xir opt half eval")
                            testing.equal(r4_eval_mir(mir, "twice", [5]), 10, "xir opt twice eval")
                            testing.equal(r4_eval_mir(mir, "use", [9]), 5, "xir opt use eval")
                        }
                        Result.error(problem: e) => { testing.fail("xir opt roundtrip failed: " + stage1_mir.error_text(e)) }
                    }
                }
                Result.error(problem: e) => { testing.fail("xir lower failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("xir parse failed: " + e.message) }
    }
}

function r4_check_facts() {
    let src = `function add(a: integer, b: integer) -> integer {
    return a + b
}
function main() {
    let x = add(2, 3)
    print(x)
}
`
    when stage1_parser.parse(src) is {
        Result.ok(value: prog) => {
            when stage1_lower.lower_program_result(prog) is {
                Result.ok(value: input) => {
                    let output = stage1_opt.optimize_program(input, "release")
                    let passes = stage1_opt.pass_names()
                    let facts = stage1_pipeline.facts_json_auto("test.x", "0.1.0", "stage1", "release", passes, input, output)
                    testing.equal(stage1_pipeline.facts_schema(), "x-stage0-facts-v1", "facts schema fn")
                    testing.is_true(strings.contains(facts, "\"schema\": \"x-stage0-facts-v1\""), "facts schema field")
                    testing.is_true(strings.contains(facts, "\"x_stage0_facts\": 1"), "facts x_stage0_facts")
                    testing.is_true(strings.contains(facts, "\"compiler\": {{\"name\": \"x\", \"version\": \"0.1.0\", \"stage\": 1, \"build_id\": \"stage1\"}}"), "facts compiler")
                    testing.is_true(strings.contains(facts, "\"source\": \"test.x\""), "facts source")
                    testing.is_true(strings.contains(facts, "\"pipeline\": {{\"name\": \"release\", \"passes\": ["), "facts pipeline")
                    testing.is_true(strings.contains(facts, "\"scheduler\""), "facts scheduler")
                    testing.is_true(strings.contains(facts, "\"workers\""), "facts workers")
                    testing.is_true(strings.contains(facts, "\"total_work\""), "facts total work")
                    testing.is_true(strings.contains(facts, "\"largest_first_order\""), "facts order")
                    testing.is_true(strings.contains(facts, "\"program\""), "facts program")
                    testing.is_true(strings.contains(facts, "\"global_init_instructions_before\""), "facts init before")
                    testing.is_true(strings.contains(facts, "\"name\": \"add\""), "facts add")
                    testing.is_true(strings.contains(facts, "\"name\": \"main\""), "facts main")
                    testing.is_true(strings.contains(facts, "\"at\": \"test.x:"), "facts at")
                    testing.is_true(strings.contains(facts, "\"features_before\""), "facts features")
                    testing.is_true(strings.contains(facts, "\"ir_instructions_before\""), "facts ir instr")
                    testing.is_true(strings.contains(facts, "\"ir_bytes_before\""), "facts ir bytes")
                    testing.is_true(strings.contains(facts, "\"code_bytes\": null"), "facts code bytes")
                    testing.is_true(strings.contains(facts, "\"may_throw\""), "facts may_throw")
                    testing.is_true(strings.contains(facts, "\"allocates\""), "facts allocates")
                    testing.is_true(strings.contains(facts, "\"syscall\""), "facts syscall")
                    testing.is_true(strings.contains(facts, "\"passes\": ["), "facts passes")
                    testing.is_true(strings.contains(facts, "\"before_sha256\""), "facts before hash")
                    testing.is_true(strings.contains(facts, "\"after_sha256\""), "facts after hash")
                    testing.is_true(strings.contains(facts, "\"global_init\""), "facts global_init")
                    testing.is_true(strings.contains(facts, "\"status\":\"ran\""), "facts pass status")
                    testing.is_true(strings.contains(facts, "\"required_change\":false"), "facts required_change")
                }
                Result.error(problem: e) => { testing.fail("facts lower: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("facts parse: " + e.message) }
    }
}

function main() {
    r4_check_lower_native()
    r4_check_mir_opt()
    r4_check_ssa_verify()
    r4_check_parallel()
    r4_check_cache()
    r4_check_xir_opt()
    r4_check_facts()
    print("ftlc r4 wangben smoke: all checks passed")
}
