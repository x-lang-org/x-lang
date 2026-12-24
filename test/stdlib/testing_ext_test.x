import errors
import os
import strings
import testing
import testing_ext

function main() {
    let mutable state = testing_ext.new("sample")
    testing.equal(testing_ext.name(state), "sample")
    testing_ext.log(state, "started")
    testing_ext.error(state, "oops")
    testing.is_true(testing_ext.failed(state))
    testing.is_true(strings.contains(testing_ext.output(state), "oops"))
    testing.equal(testing_ext.logs(state).length(), 2)

    let mutable skip_state = testing_ext.new("skip")
    testing_ext.skip(skip_state, "not applicable")
    testing.is_true(testing_ext.skipped(skip_state))
    testing_ext.attr(skip_state, "tag", "unit")
    testing_ext.helper(skip_state)
    testing_ext.parallel(skip_state)

    // Cleanup callbacks run in reverse order.
    let mutable order = ""
    let mutable cleanup_state = testing_ext.new("cleanup")
    testing_ext.cleanup(cleanup_state, function () -> unit { order = order + "a" })
    testing_ext.cleanup(cleanup_state, function () -> unit { order = order + "b" })
    testing_ext.run_cleanups(cleanup_state)
    testing.equal(order, "ba")

    // Temp dir, Setenv and Chdir helpers restore state.
    let mutable work = testing_ext.new("io")
    when testing_ext.setenv(work, "TESTING_EXT_FLAG", "on") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when os.environment("TESTING_EXT_FLAG") is {
        Option.some(value: value) => { testing.equal(value, "on") }
        Option.none => { testing.fail("setenv did not set value") }
    }
    let created = testing_ext.temp_dir(work)
    when created is {
        Result.ok(value: directory) => { testing.is_true(directory.length() > 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing_ext.run_cleanups(work)
    when os.environment("TESTING_EXT_FLAG") is {
        Option.some(value: ignored) => { testing.fail("setenv was not restored") }
        Option.none => { }
    }

    // Subtests propagate failure and run cleanups.
    let mutable parent = testing_ext.new("parent")
    let passed = testing_ext.run(parent, "child", function (child: TestState) -> unit {
        testing_ext.log(child, "inside")
        testing_ext.fail(child)
    })
    testing.is_false(passed)
    testing.is_true(testing_ext.failed(parent))
    testing.is_true(testing_ext.run(parent, "ok", function (child: TestState) -> unit {
        testing_ext.log(child, "ok")
    }))

    // Benchmark loop and timing.
    let mutable bench = testing_ext.new_benchmark("bench", 3)
    let mutable count = 0
    testing_ext.reset_timer(bench)
    while testing_ext.benchmark_next(bench) {
        count += 1
    }
    testing_ext.stop_timer(bench)
    testing.equal(count, 3)
    testing_ext.set_bytes(bench, 64)
    testing_ext.report_metric(bench, "ops", 1.0)
    let result = testing_ext.result(bench)
    testing.equal(result.n, 3)
    testing.equal(result.bytes_per_op, 64)
    testing.is_true(testing_ext.elapsed(bench).nanoseconds >= 0)
    let bench2 = testing_ext.benchmark(function (state: TestState) -> unit {
        let mutable i = 0
        while i < 4 {
            i += 1
        }
        testing_ext.log(state, "done")
    }, 2)
    testing.equal(bench2.n, 2)
    let mutable pb = testing_ext.new_pb(2)
    testing.is_true(testing_ext.pb_next(pb))
    testing.is_true(testing_ext.pb_next(pb))
    testing.is_false(testing_ext.pb_next(pb))
    let it = testing_ext.internal_test("t", function (state: TestState) -> unit { })
    testing.equal(it.name, "t")
    testing.is_false(testing_ext.short())
    testing.is_false(testing_ext.verbose())
    testing.is_false(testing_ext.testing())
    testing_ext.set_short(true)
    testing.is_true(testing_ext.short())
    testing_ext.set_short(false)
    let mutable parallel_state = testing_ext.new_benchmark("parallel", 8)
    testing_ext.set_parallelism(parallel_state, 2)
    testing.equal(testing_ext.parallelism(parallel_state), 2)
    let mutable parallel_count = 0
    testing_ext.run_parallel(parallel_state, function (pb: PB) -> unit {
        parallel_count += 1
    })
    testing.equal(parallel_count, 8)
    testing.equal(parallel_state.loop_count, 8)
    testing_ext.reset_cover_state()
    let mutable cover = TestingCover(mode: "set", counters: {}, blocks: {}, covered_packages: [], active: false)
    let blocks = [TestingCoverBlock(line0: 1, col0: 1, line1: 2, col1: 1, stmts: 2), TestingCoverBlock(line0: 3, col0: 1, line1: 4, col1: 1, stmts: 2)]
    testing_ext.cover_register(cover, "pkg/a", blocks, [1, 0])
    testing_ext.register_cover(cover)
    testing.equal(testing_ext.cover_mode(), "set")
    testing.equal(testing_ext.cover_covered_packages().length(), 1)
    testing.equal(testing_ext.cover_blocks("pkg/a").length(), 2)
    testing.equal(testing_ext.cover_counters("pkg/a")[0], 1)
    testing.is_true(testing_ext.coverage() > 0.49 and testing_ext.coverage() < 0.51)
    testing_ext.cover_reset()
    testing.equal(testing_ext.coverage(), 0.0)
    testing_ext.discard_cover()
    testing.equal(testing_ext.cover_covered_packages().length(), 0)
    let allocs = testing_ext.allocs_per_run(function () {
        let values = [1, 2, 3, 4]
        let _ = values.length()
    }, 2)
    testing.is_true(allocs >= 0.0)
    let test_item = testing_ext.internal_test("case", function (state: TestState) { testing.is_true(true) })
    let bench_item = testing_ext.internal_benchmark("bench", function (state: TestState) { })
    let example_item = testing_ext.internal_example("ex", function () { })
    let mutable m = testing_ext.main_start([test_item], [bench_item], [example_item], [])
    testing.equal(testing_ext.m_run(m), 0)
    testing.is_false(m.failed)
    testing.equal(testing_ext.main([test_item], [bench_item], [example_item], []), 0)
    testing.is_true(testing_ext.run_benchmarks([bench_item]))
    testing.is_true(testing_ext.run_examples([example_item]))
    testing_ext.init()
    let mutable fuzz = TestingF(state: testing_ext.new("fuzz"), seeds: [], fuzz_func: Option.none)
    testing_ext.f_add(fuzz, [1, 2])
    testing.equal(fuzz.seeds.length(), 1)
    testing.is_false(testing_ext.f_has_fuzz_target(fuzz))
    testing_ext.f_fuzz(fuzz, function (f: TestingF) { })
    testing.is_true(testing_ext.f_has_fuzz_target(fuzz))
    testing.is_true(testing_ext.fuzz_run(fuzz, [3]))
    print("testing_ext ok")
}
