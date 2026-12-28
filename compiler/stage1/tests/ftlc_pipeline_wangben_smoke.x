// X stage1 self-hosting compiler: FTLC middle-end pipeline driver smoke test
// (module layout via X_STDLIB).
//
// Run from the repository root:
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/ftlc_pipeline_wangben_smoke.x
//
// Exercises the pure-X driver API in stage1_driver.x that wires the FTLC
// modules (stage1_hir, stage1_mir, stage1_mir_opt, stage1_mir_ssa,
// stage1_mir_ssa_opt, stage1_mir_lower, stage1_lir, stage1_opt,
// stage1_pipeline, stage1_cache):
//   - stage1_driver_pipeline_resolve
//   - stage1_driver_pipeline_compile (legacy/debug/release/mir/mir-opt/ssa/
//     hir/hir-release and pass lists)
//   - stage1_driver_compile_source_with_pipeline
//   - stage1_driver_facts_json
//   - stage1_driver_cache_compile (store then hit)
//   - stage1_driver_diff_opt_source / stage1_driver_diff_opt_run
//   - stage1_driver_parse_diff_opt_args

module ftlc_pipeline_wangben_smoke

import filesystem
import os
import path
import stage1_driver
import stage1_xir
import strings
import testing

function wb_resolve(spec: string) -> string {
    when stage1_driver.pipeline_resolve(spec) is {
        Result.ok(value: c) => { return c }
        Result.error(problem: e) => { return "error: " + e }
    }
    return "error: unreachable"
}

function wb_compile(label: string, source: string, pipeline: string, profile: string) -> Stage1DriverPipelineResult {
    when stage1_driver.pipeline_compile(source, [], pipeline, profile) is {
        Result.ok(value: r) => { return r }
        Result.error(problem: e) => {
            testing.fail(label + ": pipeline_compile failed: " + e.message)
        }
    }
    return Stage1DriverPipelineResult(
        xir: Stage1XirProgram(
            functions: [], globals: [], global_kinds: [], init_slots: 0,
            init_body: [], records: [], choices: [], global_asm: [], main_name: "main"),
        pipeline_name: "", profile: "", passes: [], optimized: false, notes: [],
        input_instructions: 0, output_instructions: 0)
}

function wb_compile_error(label: string, source: string, pipeline: string, profile: string) -> string {
    when stage1_driver.pipeline_compile(source, [], pipeline, profile) is {
        Result.ok(value: _) => { return "" }
        Result.error(problem: e) => { return e.message }
    }
    return ""
}

function main() {
    // ---- pipeline spec resolution ----
    testing.equal(wb_resolve(""), "legacy", "resolve empty -> legacy")
    testing.equal(wb_resolve("legacy"), "legacy", "resolve legacy")
    testing.equal(wb_resolve("none"), "legacy", "resolve none -> legacy")
    testing.equal(wb_resolve("debug"), "debug", "resolve debug")
    testing.equal(wb_resolve("release"), "release", "resolve release")
    testing.equal(wb_resolve("xir-opt"), "release", "resolve xir-opt -> release")
    testing.equal(wb_resolve("mir"), "mir", "resolve mir")
    testing.equal(wb_resolve("mir-opt"), "mir-opt", "resolve mir-opt")
    testing.equal(wb_resolve("ssa"), "ssa", "resolve ssa")
    testing.equal(wb_resolve("hir"), "hir", "resolve hir")
    testing.equal(wb_resolve("hir-release"), "hir-release", "resolve hir-release")
    testing.equal(wb_resolve("copy_prop,cse"), "passes:copy_prop,cse", "resolve pass list")
    testing.equal(wb_resolve("local_const_fold,dead_pure"), "passes:const_fold,dce", "resolve stage0 pass aliases")
    testing.is_true(strings.starts_with(wb_resolve("bogus"), "error: unknown pipeline pass `bogus`"), "resolve rejects unknown pass")

    // ---- scalar program: debug keeps XIR, release optimizes ----
    let scalar = `function add(a: integer, b: integer) -> integer {
    return a + b
}
function mul(a: integer, b: integer) -> integer {
    let x = a * b
    let y = x + 0
    return y
}
function main() {
    let r = add(mul(2, 3), 4)
    let s = r
}
`
    let dbg = wb_compile("debug", scalar, "release", "debug")
    testing.equal(dbg.profile, "debug", "debug profile reported")
    testing.is_true(not dbg.optimized, "debug profile not optimized")
    testing.equal(dbg.input_instructions, dbg.output_instructions, "debug profile leaves XIR unchanged")

    let rel = wb_compile("release", scalar, "release", "")
    testing.equal(rel.profile, "release", "release profile reported")
    testing.is_true(rel.optimized, "release profile optimized")
    testing.is_true(rel.output_instructions < rel.input_instructions, "release reduces instruction count")
    testing.is_true(rel.passes.length() > 0, "release reports passes")

    let legacy = wb_compile("legacy", scalar, "legacy", "")
    testing.equal(legacy.pipeline_name, "legacy", "legacy pipeline name")
    testing.is_true(not legacy.optimized, "legacy not optimized")
    testing.equal(legacy.input_instructions, legacy.output_instructions, "legacy leaves XIR unchanged")

    // ---- layered pipelines on the scalar subset ----
    let mir = wb_compile("mir", scalar, "mir", "")
    testing.equal(mir.pipeline_name, "mir", "mir pipeline name")
    testing.is_true(not mir.optimized, "mir pipeline not optimized")
    testing.equal(mir.xir.functions.length(), 3, "mir pipeline keeps functions")

    let mir_opt = wb_compile("mir-opt", scalar, "mir-opt", "")
    testing.equal(mir_opt.pipeline_name, "mir-opt", "mir-opt pipeline name")
    testing.is_true(mir_opt.optimized, "mir-opt optimized")
    testing.is_true(mir_opt.output_instructions < mir_opt.input_instructions, "mir-opt reduces instructions")

    let ssa = wb_compile("ssa", scalar, "ssa", "")
    testing.equal(ssa.pipeline_name, "ssa", "ssa pipeline name")
    testing.is_true(ssa.optimized, "ssa optimized")

    let hir = wb_compile("hir", scalar, "hir", "")
    testing.equal(hir.pipeline_name, "hir", "hir pipeline name")
    testing.is_true(not hir.optimized, "hir pipeline not optimized")
    testing.equal(hir.xir.functions.length(), 3, "hir pipeline keeps functions")

    let hir_rel = wb_compile("hir-release", scalar, "hir-release", "")
    testing.equal(hir_rel.pipeline_name, "hir-release", "hir-release pipeline name")
    testing.is_true(hir_rel.optimized, "hir-release optimized")
    testing.is_true(hir_rel.output_instructions < hir_rel.input_instructions, "hir-release reduces instructions")

    // ---- pass list selection ----
    let only_cse = wb_compile("passes", scalar, "copy_prop,cse", "")
    testing.equal(only_cse.pipeline_name, "passes:copy_prop,cse", "pass list pipeline name")
    testing.equal(only_cse.passes.length(), 2, "pass list reports two passes")

    // ---- programs outside the scalar MIR subset ----
    let with_print = `function main() {
    print("hi")
}
`
    let print_err = wb_compile_error("print-mir", with_print, "mir", "")
    testing.is_true(strings.contains(print_err, "unsupported by the MIR subset"), "mir pipeline rejects print builtin: " + print_err)
    let print_rel = wb_compile("print-release", with_print, "release", "")
    testing.is_true(print_rel.optimized, "release pipeline handles print builtin")
    testing.equal(print_rel.xir.functions.length(), 1, "release keeps main")

    // ---- byte loop: LICM hoists the string length in release ----
    let byte_loop = `function count_bytes(s: string) -> integer {
    let mutable i = 0
    let mutable n = 0
    while i < s.length() {
        let c = s[i]
        if c == 'a' then { n += 1 }
        i += 1
    }
    return n
}
function main() { print(count_bytes("banana")) }
`
    let loop_dbg = wb_compile("loop-debug", byte_loop, "release", "debug")
    let loop_rel = wb_compile("loop-release", byte_loop, "release", "release")
    let dbg_dump = stage1_xir.dump_program(loop_dbg.xir)
    let rel_dump = stage1_xir.dump_program(loop_rel.xir)
    testing.is_true(strings.contains(dbg_dump, "L0:\n  t5 = t0.length()"), "debug keeps length inside loop")
    testing.is_true(strings.contains(rel_dump, "t5 = t0.length()\nL0:"), "release hoists length before loop header")
    testing.is_true(loop_rel.output_instructions < loop_dbg.output_instructions, "release shrinks byte loop")

    // ---- compile_source_with_pipeline ----
    when stage1_driver.compile_source_with_pipeline(scalar, [], "release", "") is {
        Result.ok(value: c) => {
            testing.is_true(strings.contains(c, "x_fn_"), "compile_source_with_pipeline emits C")
        }
        Result.error(problem: e) => {
            testing.fail("compile_source_with_pipeline failed: " + e.message)
        }
    }

    // ---- facts JSON ----
    when stage1_driver.facts_json(scalar, "scalar.x", [], "release", "") is {
        Result.ok(value: facts) => {
            testing.is_true(strings.contains(facts, "\"schema\": \"x-stage1-facts-v1\""), "facts schema")
            testing.is_true(strings.contains(facts, "\"name\": \"add\""), "facts lists add")
            testing.is_true(strings.contains(facts, "\"optimized\": true"), "facts reports optimized")
            testing.is_true(strings.contains(facts, "\"instructions_before\""), "facts has instruction counts")
        }
        Result.error(problem: e) => {
            testing.fail("facts_json failed: " + e.message)
        }
    }

    // ---- content-addressed cache: store then hit ----
    let mutable base = "."
    when os.temporary_directory() is {
        Result.ok(value: d) => { base = d }
        Result.error(problem: _) => { }
    }
    let cache_root = path.join([base, "x-wb-ftlc-cache"])
    when stage1_driver.cache_compile(scalar, [], "release", "", cache_root, "stage1-c", true) is {
        Result.ok(value: r1) => {
            testing.equal(r1.status, "stored", "cache first compile stores")
            testing.equal(r1.key.length(), 64, "cache key is 64 hex chars")
            when stage1_driver.cache_compile(scalar, [], "release", "", cache_root, "stage1-c", true) is {
                Result.ok(value: r2) => {
                    testing.equal(r2.status, "hit", "cache second compile hits")
                    testing.equal(r2.key, r1.key, "cache key stable")
                    testing.is_true(r2.c_text == r1.c_text, "cache hit returns identical C")
                }
                Result.error(problem: e) => {
                    testing.fail("cache second compile failed: " + e.message)
                }
            }
        }
        Result.error(problem: e) => {
            testing.fail("cache first compile failed: " + e.message)
        }
    }
    when filesystem.remove_all(cache_root) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }
    when stage1_driver.cache_compile(scalar, [], "release", "", cache_root, "stage1-c", false) is {
        Result.ok(value: r3) => {
            testing.equal(r3.status, "disabled", "cache disabled bypasses cache")
        }
        Result.error(problem: e) => {
            testing.fail("cache disabled compile failed: " + e.message)
        }
    }

    // ---- diff-opt argument parsing ----
    let ddef = stage1_driver.parse_diff_opt_args(["in.x"])
    testing.equal(ddef.error, "", "diff-opt default error")
    testing.equal(ddef.input, "in.x", "diff-opt input")
    testing.equal(ddef.pipeline, "release", "diff-opt default pipeline")
    let dfull = stage1_driver.parse_diff_opt_args(["in.x", "--json", "--pipeline", "mir-opt", "--", "a", "-b"])
    testing.equal(dfull.error, "", "diff-opt full error")
    testing.is_true(dfull.json, "diff-opt json flag")
    testing.equal(dfull.pipeline, "mir-opt", "diff-opt pipeline option")
    testing.equal(dfull.prog_args.length(), 2, "diff-opt program args")
    testing.equal(stage1_driver.parse_diff_opt_args(["in.x", "--bogus"]).error, "unknown option `--bogus`", "diff-opt unknown option")
    let bad_pipe = stage1_driver.parse_diff_opt_args(["--pipeline", "bogus"]).error
    testing.is_true(strings.starts_with(bad_pipe, "unknown pipeline pass `bogus` (known: "), "diff-opt bad pipeline: " + bad_pipe)

    // ---- diff-opt end-to-end on a small program ----
    let diff_src = `function count_bytes(s: string) -> integer {
    let mutable i = 0
    let mutable n = 0
    while i < s.length() {
        let c = s[i]
        if c == 'a' then { n += 1 }
        i += 1
    }
    return n
}
function main() {
    print(count_bytes("banana"))
}
`
    let mutable temp_dir = ""
    when filesystem.temporary_directory() is {
        Result.ok(value: d) => { temp_dir = d }
        Result.error(problem: _) => { }
    }
    let src_path = path.join([temp_dir, "diffopt_src.x"])
    when filesystem.write_text(src_path, diff_src) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            testing.fail("diff-opt write failed: " + e.message)
        }
    }
    when stage1_driver.diff_opt_source(diff_src, src_path, [], "release", stage1_driver.env_cc(), "", Option.none, []) is {
        Result.ok(value: result) => {
            testing.is_true(result.ok, "diff-opt debug vs release MATCH: " + result.message)
            testing.is_true(result.match_exit, "diff-opt exit codes match")
            testing.is_true(result.match_stdout, "diff-opt stdout matches")
            testing.is_true(result.match_stderr, "diff-opt stderr matches")
            testing.equal(result.debug_stdout, "3\n", "diff-opt debug stdout")
            testing.equal(result.release_stdout, "3\n", "diff-opt release stdout")
            testing.is_true(result.debug_c_bytes > 0, "diff-opt debug C emitted")
            testing.is_true(result.release_c_bytes > 0, "diff-opt release C emitted")
            testing.is_true(strings.contains(stage1_driver.diff_opt_render_human(result), "MATCH"), "diff-opt human render")
            testing.is_true(strings.contains(stage1_driver.diff_opt_render_json(result), "\"ok\":true"), "diff-opt json render")
        }
        Result.error(problem: e) => {
            testing.fail("diff_opt_source failed: " + e.message)
        }
    }
    when filesystem.remove_all(temp_dir) is {
        Result.ok(value: _) => { }
        Result.error(problem: _) => { }
    }

    print("stage1 ftlc pipeline smoke: all checks passed")
}
