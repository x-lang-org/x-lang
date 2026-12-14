// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/testing/testing_test.go
module testing_test

import bytes
import context
import errors
import fmt
import internal.race
import internal.testenv
import os
import os.exec
import path.filepath
import regexp
import runtime
import slices
import strings
import sync
import testing
import time

export function test_main(mutable m: &testing::M) {
    if os::getenv("GO_WANT_RACE_BEFORE_TESTS") == "1" {
        do_race()
    }
    m.run()
}

export function test_temp_dir_in_cleanup(mutable t: &testing::T) {
    let mutable dir: string = ""
    t.run("test", function(mutable t: &testing::T) {
        t.common.cleanup(function() {
            dir = t.common.temp_dir()
        })
        _ = t.common.temp_dir()
    })
    let (fi, err) = os::stat(dir)
    if fi != nil {
        t.common.fatalf("Directory %q from user Cleanup still exists", dir)
    }
    if not os::is_not_exist(err) {
        t.common.fatalf("Unexpected error: %v", err)
    }
}

export function test_temp_dir_in_benchmark(mutable t: &testing::T) {
    testing::benchmark(function(mutable b: &testing::B) {
        if not b.run("test", function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    _ = b.common.temp_dir()
                    i += 1
                }
            }
        }) {
            t.common.fatal("Sub test failure in a benchmark")
        }
    })
}

export function test_temp_dir(mutable t: &testing::T) {
    test_temp_dir_inner(t)
    t.run("InSubtest", test_temp_dir_inner)
    t.run("test/subtest", test_temp_dir_inner)
    t.run("test\\subtest", test_temp_dir_inner)
    t.run("test:subtest", test_temp_dir_inner)
    t.run("test/..", test_temp_dir_inner)
    t.run("../test", test_temp_dir_inner)
    t.run("test[]", test_temp_dir_inner)
    t.run("test*", test_temp_dir_inner)
    t.run("äöüéè", test_temp_dir_inner)
    t.run(strings::repeat("a", 300), test_temp_dir_inner)
}

function test_temp_dir_inner(mutable t: &testing::T) {
    let dir_ch = Channel<string>::new(1)
    t.common.cleanup(function() {
        wait race {
            let dir = dir_ch.receive() => {
                let (fi, err) = os::stat(dir)
                if os::is_not_exist(err) {
                    return
                }
                if err != nil {
                    t.common.fatal(err)
                }
                t.common.errorf("directory %q still exists: %v, isDir=%v", dir, fi, fi.is_dir())
            }
            _ => {
                if not t.common.failed() {
                    t.common.fatal("never received dir channel")
                }
            }
        }
    })
    let dir = t.common.temp_dir()
    if dir == "" {
        t.common.fatal("expected dir")
    }
    let dir2 = t.common.temp_dir()
    if dir == dir2 {
        t.common.fatal("subsequent calls to TempDir returned the same directory")
    }
    if filepath::dir(dir) != filepath::dir(dir2) {
        t.common.fatalf("calls to TempDir do not share a parent; got %q, %q", dir, dir2)
    }
    dir_ch.send(dir)
    let (fi, mutable err) = os::stat(dir)
    if err != nil {
        t.common.fatal(err)
    }
    if not fi.is_dir() {
        t.common.errorf("dir %q is not a dir", dir)
    }
    let mutable files: [os::DirEntry] = nil
    (files, err) = os::read_dir(dir)
    if err != nil {
        t.common.fatal(err)
    }
    if files.length() > 0 {
        t.common.errorf("unexpected %d files in TempDir: %v", files.length(), files)
    }
    let glob = filepath::join(dir, "*.txt")
    {
        let (_, err) = filepath::glob(glob)
        if err != nil {
            t.common.error(err)
        }
    }
}

export function test_temp_dir_gotmpdir(mutable t: &testing::T) {
    let custom_tmp_dir = filepath::join(os::temp_dir(), "custom-gotmpdir-test")
    {
        let err = os::mkdir_all(custom_tmp_dir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer os::remove_all(custom_tmp_dir)
    t.setenv("GOTMPDIR", custom_tmp_dir)
    let dir = t.common.temp_dir()
    if dir == "" {
        t.common.fatal("expected dir")
    }
    if not strings::has_prefix(dir, custom_tmp_dir) {
        t.common.errorf("TempDir did not use GOTMPDIR: got %q, want prefix %q", dir, custom_tmp_dir)
    }
    let (fi, err) = os::stat(dir)
    if err != nil {
        t.common.fatal(err)
    }
    if not fi.is_dir() {
        t.common.errorf("dir %q is not a dir", dir)
    }
}

export function test_setenv(mutable t: &testing::T) {
    let tests: [struct { name: string, key: string, initial_value_exists: boolean, initial_value: string, new_value: string }] = [struct { name: string, key: string, initial_value_exists: boolean, initial_value: string, new_value: string } {
        name: "initial value exists",
        key: "GO_TEST_KEY_1",
        initial_value_exists: true,
        initial_value: "111",
        new_value: "222",
    }, struct { name: string, key: string, initial_value_exists: boolean, initial_value: string, new_value: string } {
        name: "initial value exists but empty",
        key: "GO_TEST_KEY_2",
        initial_value_exists: true,
        initial_value: "",
        new_value: "222",
    }, struct { name: string, key: string, initial_value_exists: boolean, initial_value: string, new_value: string } {
        name: "initial value is not exists",
        key: "GO_TEST_KEY_3",
        initial_value_exists: false,
        initial_value: "",
        new_value: "222",
    }]
    for test in tests {
        if test.initial_value_exists {
            {
                let err = os::setenv(test.key, test.initial_value)
                if err != nil {
                    t.common.fatalf("unable to set env: got %v", err)
                }
            }
        } else {
            os::unsetenv(test.key)
        }
        t.run(test.name, function(mutable t: &testing::T) {
            t.setenv(test.key, test.new_value)
            if os::getenv(test.key) != test.new_value {
                t.common.fatalf("unexpected value after t.Setenv: got %s, want %s", os::getenv(test.key), test.new_value)
            }
        })
        let (got, exists) = os::lookup_env(test.key)
        if got != test.initial_value {
            t.common.fatalf("unexpected value after t.Setenv cleanup: got %s, want %s", got, test.initial_value)
        }
        if exists != test.initial_value_exists {
            t.common.fatalf("unexpected value after t.Setenv cleanup: got %t, want %t", exists, test.initial_value_exists)
        }
    }
}

function expect_parallel_conflict(mutable t: &testing::T) {
    let want = testing::parallel_conflict
    {
        let got = recover()
        if got != want {
            t.common.fatalf("expected panic; got %#v want %q", got, want)
        }
    }
}

function test_with_parallel_after(mutable t: &testing::T, fn: (&testing::T) -> unit) {
    defer expect_parallel_conflict(t)
    fn(t)
    t.parallel()
}

function test_with_parallel_before(mutable t: &testing::T, fn: (&testing::T) -> unit) {
    defer expect_parallel_conflict(t)
    t.parallel()
    fn(t)
}

function test_with_parallel_parent_before(mutable t: &testing::T, fn: (&testing::T) -> unit) {
    t.parallel()
    t.run("child", function(t: &testing::T) {
        defer expect_parallel_conflict(t)
        fn(t)
    })
}

function test_with_parallel_grand_parent_before(mutable t: &testing::T, fn: (&testing::T) -> unit) {
    t.parallel()
    t.run("child", function(mutable t: &testing::T) {
        t.run("grand-child", function(t: &testing::T) {
            defer expect_parallel_conflict(t)
            fn(t)
        })
    })
}

function t_setenv(mutable t: &testing::T) {
    t.setenv("GO_TEST_KEY_1", "value")
}

export function test_setenv_with_parallel_after(t: &testing::T) {
    test_with_parallel_after(t, t_setenv)
}

export function test_setenv_with_parallel_before(t: &testing::T) {
    test_with_parallel_before(t, t_setenv)
}

export function test_setenv_with_parallel_parent_before(t: &testing::T) {
    test_with_parallel_parent_before(t, t_setenv)
}

export function test_setenv_with_parallel_grand_parent_before(t: &testing::T) {
    test_with_parallel_grand_parent_before(t, t_setenv)
}

function t_chdir(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
}

export function test_chdir_with_parallel_after(t: &testing::T) {
    test_with_parallel_after(t, t_chdir)
}

export function test_chdir_with_parallel_before(t: &testing::T) {
    test_with_parallel_before(t, t_chdir)
}

export function test_chdir_with_parallel_parent_before(t: &testing::T) {
    test_with_parallel_parent_before(t, t_chdir)
}

export function test_chdir_with_parallel_grand_parent_before(t: &testing::T) {
    test_with_parallel_grand_parent_before(t, t_chdir)
}

export function test_chdir(mutable t: &testing::T) {
    let (old_dir, mutable err) = os::getwd()
    if err != nil {
        t.common.fatal(err)
    }
    defer os::chdir(old_dir)
    let mutable tmp: string = ""
    (tmp, err) = filepath::eval_symlinks(t.common.temp_dir())
    if err != nil {
        t.common.fatal(err)
    }
    let mutable rel: string = ""
    (rel, err) = filepath::rel(old_dir, tmp)
    if err != nil {
        rel = "skip"
    }
    for tc in [struct { name: string, dir: string, pwd: string, extra_chdir: boolean } { name: "absolute", dir: tmp, pwd: tmp }, struct { name: string, dir: string, pwd: string, extra_chdir: boolean } { name: "relative", dir: rel, pwd: tmp }, struct { name: string, dir: string, pwd: string, extra_chdir: boolean } { name: "current (absolute)", dir: old_dir, pwd: old_dir }, struct { name: string, dir: string, pwd: string, extra_chdir: boolean } {
        name: "current (relative) with extra os.Chdir",
        dir: ".",
        pwd: old_dir,
        extra_chdir: true,
    }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            if tc.dir == "skip" {
                t.common.skipf("skipping test because there is no relative path between %s and %s", old_dir, tmp)
            }
            if not filepath::is_abs(tc.pwd) {
                t.common.fatalf("Bad tc.pwd: %q (must be absolute)", tc.pwd)
            }
            t.chdir(tc.dir)
            let (new_dir, err) = os::getwd()
            if err != nil {
                t.common.fatal(err)
            }
            if new_dir != tc.pwd {
                t.common.fatalf("failed to chdir to %q: getwd: got %q, want %q", tc.dir, new_dir, tc.pwd)
            }
            when runtime::GOOS is {
                "windows" | "plan9" => {
                }
                _ => {
                    {
                        let pwd = os::getenv("PWD")
                        if pwd != tc.pwd {
                            t.common.fatalf("PWD: got %q, want %q", pwd, tc.pwd)
                        }
                    }
                }
            }
            if tc.extra_chdir {
                os::chdir("..")
            }
        })
        let (new_dir, err) = os::getwd()
        if err != nil {
            t.common.fatal(err)
        }
        if new_dir != old_dir {
            t.common.fatalf("failed to restore wd to %s: getwd: %s", old_dir, new_dir)
        }
    }
}

// testing_true_in_init is part of TestTesting.
let mutable testing_true_in_init = false

// testing_true_in_package_var_init is part of TestTesting.
let testing_true_in_package_var_init = testing::testing()

// init is part of TestTesting.
function init() {
    if testing::testing() {
        testing_true_in_init = true
    }
}

let testing_prog = "\npackage main\n\nimport (\n\t\"fmt\"\n\t\"testing\"\n)\n\nfunc main() {\n\tfmt.Println(testing.Testing())\n}\n"

export function test_testing(mutable t: &testing::T) {
    if not testing::testing() {
        t.common.errorf("testing.Testing() == %t, want %t", testing::testing(), true)
    }
    if not testing_true_in_init {
        t.common.errorf("testing.Testing() called by init function == %t, want %t", testing_true_in_init, true)
    }
    if not testing_true_in_package_var_init {
        t.common.errorf("testing.Testing() variable initialized as %t, want %t", testing_true_in_package_var_init, true)
    }
    if testing::short() {
        t.common.skip("skipping building a binary in short mode")
    }
    testenv::must_have_go_run(t)
    let fn = filepath::join(t.common.temp_dir(), "x.go")
    {
        let err = os::write_file(fn, testing_prog as [byte], 0o644)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "run", fn)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%v failed: %v\n%s", cmd, err, out)
    }
    let s = bytes::trim_space(out) as string
    if s != "false" {
        t.common.errorf("in non-test testing.Test() returned %q, want %q", s, "false")
    }
}

// run_test runs a helper test with -test.v, ignoring its exit status.
// runTest both logs and returns the test output.
function run_test(mutable t: &testing::T, test: string, args: [string]...) -> [byte] {
    t.common.helper()
    testenv::must_have_exec(t)
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^" + test + "$", "-test.bench=" + test, "-test.v", "-test.parallel=2", "-test.benchtime=2x")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_HELPER_PROCESS=1")
    cmd.args = cmd.args.extend(args)
    let (out, err) = cmd.combined_output()
    t.common.logf("%v: %v\n%s", cmd, err, out)
    return out
}

// do_race provokes a data race that generates a race detector report if run
// under the race detector and is otherwise benign.
function do_race() {
    let mutable x: integer = 0
    let c1 = Channel<boolean>::new()
    concurrently { function() {
        x = 1
        c1.send(true)
    }() }
    _ = x
    c1.receive()
}

export function test_race_reports(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        t.run("Sub", function(t: &testing::T) {
            do_race()
        })
        return
    }
    let out = run_test(t, "TestRaceReports")
    let c = bytes::count(out, "race detected" as [byte])
    let mutable want = 0
    if race::ENABLED {
        want = 1
    }
    if c != want {
        t.common.errorf("got %d race reports, want %d", c, want)
    }
}

// Issue #60083. This used to fail on the race builder.
export function test_race_name(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        do_race()
        return
    }
    let out = run_test(t, "TestRaceName")
    if regexp::must_compile("=== NAME\\s*$").match(out) {
        t.common.errorf("incorrectly reported test with no name")
    }
}

export function test_race_sub_reports(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        t.parallel()
        let c1 = Channel<boolean>::new(1)
        t.run("sub", function(mutable t: &testing::T) {
            t.run("subsub1", function(mutable t: &testing::T) {
                t.parallel()
                do_race()
                c1.send(true)
            })
            t.run("subsub2", function(mutable t: &testing::T) {
                t.parallel()
                do_race()
                c1.receive()
            })
        })
        do_race()
        return
    }
    let out = run_test(t, "TestRaceSubReports")
    let c_report = bytes::count(out, "race detected during execution of test" as [byte])
    let mutable want_report = 0
    if race::ENABLED {
        want_report = 3
    }
    if c_report != want_report {
        t.common.errorf("got %d race reports, want %d", c_report, want_report)
    }
    let c_fail = bytes::count(out, "--- FAIL:" as [byte])
    let mutable want_fail = 0
    if race::ENABLED {
        want_fail = 4
    }
    if c_fail != want_fail {
        t.common.errorf("got %d \"--- FAIL:\" lines, want %d", c_report, want_report)
    }
}

export function test_race_in_cleanup(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        t.common.cleanup(do_race)
        t.parallel()
        t.run("sub", function(mutable t: &testing::T) {
            t.parallel()
        })
        return
    }
    let out = run_test(t, "TestRaceInCleanup")
    let c_report = bytes::count(out, "race detected during execution of test" as [byte])
    let mutable want_report = 0
    if race::ENABLED {
        want_report = 1
    }
    if c_report != want_report {
        t.common.errorf("got %d race reports, want %d", c_report, want_report)
    }
    let c_fail = bytes::count(out, "--- FAIL:" as [byte])
    let mutable want_fail = 0
    if race::ENABLED {
        want_fail = 1
    }
    if c_fail != want_fail {
        t.common.errorf("got %d \"--- FAIL:\" lines, want %d", c_report, want_report)
    }
}

export function test_deep_subtest_race(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        t.run("sub", function(mutable t: &testing::T) {
            t.run("subsub", function(mutable t: &testing::T) {
                t.run("subsubsub", function(t: &testing::T) {
                    do_race()
                })
            })
            do_race()
        })
        return
    }
    let out = run_test(t, "TestDeepSubtestRace")
    let c = bytes::count(out, "race detected during execution of test" as [byte])
    let mutable want = 0
    if race::ENABLED {
        want = 2
    }
    if c != want {
        t.common.errorf("got %d race reports, want %d", c, want)
    }
}

export function test_race_during_parallel_fails_all_subtests(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        let mutable ready = sync::WaitGroup {}
        ready.add(2)
        let done = Channel<struct {}>::new()
        concurrently { function() {
            ready.wait()
            do_race()
            done.close()
        }() }
        t.run("sub", function(mutable t: &testing::T) {
            t.run("subsub1", function(mutable t: &testing::T) {
                t.parallel()
                ready.done()
                done.receive()
            })
            t.run("subsub2", function(mutable t: &testing::T) {
                t.parallel()
                ready.done()
                done.receive()
            })
        })
        return
    }
    let out = run_test(t, "TestRaceDuringParallelFailsAllSubtests")
    let c = bytes::count(out, "race detected during execution of test" as [byte])
    let mutable want = 0
    if race::ENABLED {
        want = 2
    }
    if c != want {
        t.common.errorf("got %d race reports, want %d", c, want)
    }
}

export function test_race_before_parallel(mutable t: &testing::T) {
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        t.run("sub", function(mutable t: &testing::T) {
            do_race()
            t.parallel()
        })
        return
    }
    let out = run_test(t, "TestRaceBeforeParallel")
    let c = bytes::count(out, "race detected during execution of test" as [byte])
    let mutable want = 0
    if race::ENABLED {
        want = 1
    }
    if c != want {
        t.common.errorf("got %d race reports, want %d", c, want)
    }
}

export function test_race_before_tests(mutable t: &testing::T) {
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^$")
    cmd = testenv::clean_cmd_env(cmd)
    cmd.env = cmd.env.appending("GO_WANT_RACE_BEFORE_TESTS=1")
    let (out, _) = cmd.combined_output()
    t.common.logf("%s", out)
    let c = bytes::count(out, "race detected outside of test execution" as [byte])
    let mutable want = 0
    if race::ENABLED {
        want = 1
    }
    if c != want {
        t.common.errorf("got %d race reports; want %d", c, want)
    }
}

export function test_benchmark_race(mutable t: &testing::T) {
    let out = run_test(t, "BenchmarkRacy")
    let c = bytes::count(out, "race detected during execution of test" as [byte])
    let mutable want = 0
    if race::ENABLED {
        want = 1
    }
    if c != want {
        t.common.errorf("got %d race reports; want %d", c, want)
    }
}

export function test_benchmark_race_b_loop(mutable t: &testing::T) {
    let out = run_test(t, "BenchmarkBLoopRacy")
    let c = bytes::count(out, "race detected during execution of test" as [byte])
    let mutable want = 0
    if race::ENABLED {
        want = 1
    }
    if c != want {
        t.common.errorf("got %d race reports; want %d", c, want)
    }
}

export function benchmark_racy(mutable b: &testing::B) {
    if os::getenv("GO_WANT_HELPER_PROCESS") != "1" {
        b.common.skipf("skipping intentionally-racy benchmark")
    }
    {
        let mutable i = 0
        while i < b.n {
            do_race()
            i += 1
        }
    }
}

export function benchmark_b_loop_racy(mutable b: &testing::B) {
    if os::getenv("GO_WANT_HELPER_PROCESS") != "1" {
        b.common.skipf("skipping intentionally-racy benchmark")
    }
    while b.loop() {
        do_race()
    }
}

export function test_benchmark_sub_race(mutable t: &testing::T) {
    let out = run_test(t, "BenchmarkSubRacy")
    let c = bytes::count(out, "race detected during execution of test" as [byte])
    let mutable want = 0
    if race::ENABLED {
        want = 3
    }
    if c != want {
        t.common.errorf("got %d race reports; want %d", c, want)
    }
}

export function benchmark_sub_racy(mutable b: &testing::B) {
    if os::getenv("GO_WANT_HELPER_PROCESS") != "1" {
        b.common.skipf("skipping intentionally-racy benchmark")
    }
    b.run("non-racy", function(b: &testing::B) {
        let mutable tot = 0
        {
            let mutable i = 0
            while i < b.n {
                tot += 1
                i += 1
            }
        }
        _ = tot
    })
    b.run("racy", function(b: &testing::B) {
        {
            let mutable i = 0
            while i < b.n {
                do_race()
                i += 1
            }
        }
    })
    b.run("racy-bLoop", function(mutable b: &testing::B) {
        while b.loop() {
            do_race()
        }
    })
    do_race()
}

export function test_running_tests(mutable t: &testing::T) {
    t.parallel()
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        {
            let mutable i = 0
            while i < 2 {
                t.run(fmt::sprintf("outer%d", i), function(mutable t: &testing::T) {
                    t.parallel()
                    {
                        let mutable j = 0
                        while j < 2 {
                            t.run(fmt::sprintf("inner%d", j), function(mutable t: &testing::T) {
                                t.parallel()
                                loop {
                                    time::sleep(1 * time::MILLISECOND)
                                }
                            })
                            j += 1
                        }
                    }
                })
                i += 1
            }
        }
    }
    let mutable timeout = 10 * time::MILLISECOND
    loop {
        let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^" + t.common.name() + "$", "-test.timeout=" + timeout.string(), "-test.parallel=4")
        cmd.env = cmd.environ().appending("GO_WANT_HELPER_PROCESS=1")
        let (out, err) = cmd.combined_output()
        t.common.logf("%v:\n%s", cmd, out)
        {
            let (_, ok) = try_as<&exec::ExitError>(err)
            if not ok {
                t.common.fatal(err)
            }
        }
        let want = ["TestRunningTests/outer0/inner0", "TestRunningTests/outer0/inner1", "TestRunningTests/outer1/inner0", "TestRunningTests/outer1/inner1"]
        let (got, ok) = parse_running_tests(out)
        if slices::equal(got, want) {
            break
        }
        if ok {
            t.common.logf("found running tests:\n%s\nwant:\n%s", strings::join(got, "\n"), strings::join(want, "\n"))
        } else {
            t.common.logf("no running tests found")
        }
        t.common.logf("retrying with longer timeout")
        timeout *= 2
    }
}

export function test_running_tests_in_cleanup(mutable t: &testing::T) {
    t.parallel()
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        {
            let mutable i = 0
            while i < 2 {
                t.run(fmt::sprintf("outer%d", i), function(mutable t: &testing::T) {
                    t.common.cleanup(function() {
                        loop {
                            time::sleep(1 * time::MILLISECOND)
                        }
                    })
                    {
                        let mutable j = 0
                        while j < 2 {
                            t.run(fmt::sprintf("inner%d", j), function(mutable t: &testing::T) {
                                t.parallel()
                            })
                            j += 1
                        }
                    }
                })
                i += 1
            }
        }
    }
    let mutable timeout = 10 * time::MILLISECOND
    loop {
        let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^" + t.common.name() + "$", "-test.timeout=" + timeout.string())
        cmd.env = cmd.environ().appending("GO_WANT_HELPER_PROCESS=1")
        let (out, err) = cmd.combined_output()
        t.common.logf("%v:\n%s", cmd, out)
        {
            let (_, ok) = try_as<&exec::ExitError>(err)
            if not ok {
                t.common.fatal(err)
            }
        }
        let want = ["TestRunningTestsInCleanup", "TestRunningTestsInCleanup/outer0"]
        let (got, ok) = parse_running_tests(out)
        if slices::equal(got, want) {
            break
        }
        if ok {
            t.common.logf("found running tests:\n%s\nwant:\n%s", strings::join(got, "\n"), strings::join(want, "\n"))
        } else {
            t.common.logf("no running tests found")
        }
        t.common.logf("retrying with longer timeout")
        timeout *= 2
    }
}

function parse_running_tests(out: [byte]) -> ([string], boolean) {
    let mutable running_tests: [string] = nil
    let mutable in_running_tests = false
    for line in strings::split_seq(out as string, "\n") {
        if in_running_tests {
            {
                let (trimmed, ok) = strings::cut_prefix(line, "\t\t")
                if ok {
                    {
                        let (name, _, ok) = strings::cut(trimmed, " ")
                        if ok {
                            running_tests = running_tests.appending(name)
                            continue
                        }
                    }
                }
            }
            return (running_tests, true)
        }
        if strings::trim_space(line) == "running tests:" {
            in_running_tests = true
        }
    }
    return (nil, false)
}

export function test_concurrent_run(mutable t: &testing::T) {
    let block = Channel<struct {}>::new()
    let mutable ready = sync::WaitGroup {}
    let mutable done = sync::WaitGroup {}
    {
        let mutable i = 0
        while i < 2 {
            ready.add(1)
            done.add(1)
            concurrently { t.run("", function(_: &testing::T) {
                ready.done()
                block.receive()
                done.done()
            }) }
            i += 1
        }
    }
    ready.wait()
    block.close()
    done.wait()
}

export function test_parent_run(mutable t1: &testing::T) {
    t1.run("outer", function(mutable t2: &testing::T) {
        t2.common.log("Hello outer!")
        t1.run("not_inner", function(mutable t3: &testing::T) {
            t3.common.log("Hello inner!")
        })
    })
}

export function test_context(mutable t: &testing::T) {
    let ctx = t.common.context()
    {
        let err = ctx.err()
        if err != nil {
            t.common.fatalf("expected non-canceled context, got %v", err)
        }
    }
    let mutable inner_ctx: context::Context = nil
    t.run("inner", function(mutable t: &testing::T) {
        inner_ctx = t.common.context()
        {
            let err = inner_ctx.err()
            if err != nil {
                t.common.fatalf("expected inner test to not inherit canceled context, got %v", err)
            }
        }
    })
    t.run("inner2", function(mutable t: &testing::T) {
        if not errors::is(inner_ctx.err(), context::canceled) {
            t.common.fatal("expected context of sibling test to be canceled after its test function finished")
        }
    })
    t.common.cleanup(function() {
        if not errors::is(ctx.err(), context::canceled) {
            t.common.fatal("expected context canceled before cleanup")
        }
    })
}

// test_attr_example is used by TestAttrSet,
// and also serves as a convenient test to run that sets an attribute.
export function test_attr_example(mutable t: &testing::T) {
    t.common.attr("key", "value")
}

export function test_attr_set(mutable t: &testing::T) {
    let out = run_test(t, "TestAttrExample") as string
    let want = "=== ATTR  TestAttrExample key value\n"
    if not strings::contains(out, want) {
        t.common.errorf("expected output containing %q, got:\n%q", want, out)
    }
}

export function test_attr_invalid(mutable t: &testing::T) {
    let tests: [struct { key: string, value: string }] = [
        struct { key: string, value: string } { key: "k ey", value: "value" },
        struct { key: string, value: string } { key: "k\tey", value: "value" },
        struct { key: string, value: string } { key: "k\rey", value: "value" },
        struct { key: string, value: string } { key: "k\ney", value: "value" },
        struct { key: string, value: string } { key: "key", value: "val\rue" },
        struct { key: string, value: string } { key: "key", value: "val\nue" }
    ]
    if os::getenv("GO_WANT_HELPER_PROCESS") == "1" {
        for (i, test) in tests {
            t.run(fmt::sprint(i), function(mutable t: &testing::T) {
                t.common.attr(test.key, test.value)
            })
        }
        return
    }
    let out = run_test(t, "TestAttrInvalid") as string
    for i in 0..<tests.length() {
        let want = fmt::sprintf("--- FAIL: TestAttrInvalid/%v ", i)
        if not strings::contains(out, want) {
            t.common.errorf("expected output containing %q, got:\n%q", want, out)
        }
    }
}

const ARTIFACT_CONTENT = "It belongs in a museum.\n"

export function test_artifact_dir_example(mutable t: &testing::T) {
    os::write_file(filepath::join(t.common.artifact_dir(), "artifact"), ARTIFACT_CONTENT as [byte], 0o666)
}

export function test_artifact_dir_default(mutable t: &testing::T) {
    let temp_dir = t.common.temp_dir()
    t.chdir(temp_dir)
    let out = run_test(t, "TestArtifactDirExample", "-test.artifacts")
    check_artifact_dir(t, out, "TestArtifactDirExample", temp_dir)
}

export function test_artifact_dir_specified(mutable t: &testing::T) {
    let temp_dir = t.common.temp_dir()
    let out = run_test(t, "TestArtifactDirExample", "-test.artifacts", "-test.outputdir=" + temp_dir)
    check_artifact_dir(t, out, "TestArtifactDirExample", temp_dir)
}

export function test_artifact_dir_no_artifacts(mutable t: &testing::T) {
    t.chdir(t.common.temp_dir())
    let out = run_test(t, "TestArtifactDirExample") as string
    if strings::contains(out, "=== ARTIFACTS") {
        t.common.errorf("expected output with no === ARTIFACTS, got\n%q", out)
    }
    let (ents, err) = os::read_dir(".")
    if err != nil {
        t.common.fatal(err)
    }
    for e in ents {
        t.common.errorf("unexpected file in current directory after test: %v", e.name())
    }
}

export function test_artifact_dir_subtest_example(mutable t: &testing::T) {
    t.run("Subtest", function(mutable t: &testing::T) {
        os::write_file(filepath::join(t.common.artifact_dir(), "artifact"), ARTIFACT_CONTENT as [byte], 0o666)
    })
}

export function test_artifact_dir_in_subtest(mutable t: &testing::T) {
    let temp_dir = t.common.temp_dir()
    let out = run_test(t, "TestArtifactDirSubtestExample/Subtest", "-test.artifacts", "-test.outputdir=" + temp_dir)
    check_artifact_dir(t, out, "TestArtifactDirSubtestExample/Subtest", temp_dir)
}

export function test_artifact_dir_long_test_name_example(mutable t: &testing::T) {
    let name = strings::repeat("x", 256)
    t.run(name, function(mutable t: &testing::T) {
        os::write_file(filepath::join(t.common.artifact_dir(), "artifact"), ARTIFACT_CONTENT as [byte], 0o666)
    })
}

export function test_artifact_dir_with_long_test_name(mutable t: &testing::T) {
    let temp_dir = t.common.temp_dir()
    let out = run_test(t, "TestArtifactDirLongTestNameExample", "-test.artifacts", "-test.outputdir=" + temp_dir)
    check_artifact_dir(t, out, "TestArtifactDirLongTestNameExample/\\w+", temp_dir)
}

export function test_artifact_dir_consistent(mutable t: &testing::T) {
    let a = t.common.artifact_dir()
    let b = t.common.artifact_dir()
    if a != b {
        t.common.errorf("t.ArtifactDir is not consistent between calls: %q, %q", a, b)
    }
}

export function test_artifact_directory_paths(mutable t: &testing::T) {
    testenv::must_have_exec(t)
    t.parallel()
    let temp_dir = t.common.temp_dir()
    {
        let err = os::write_file(filepath::join(temp_dir, "go.mod"), "module example.com/testmod\n" as [byte], 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let write_tmpl = function(pkg_dir: string, content: string) {
        let full_dir = filepath::join(temp_dir, pkg_dir)
        {
            let err = os::mkdir_all(full_dir, 0o777)
            if err != nil {
                t.common.fatal(err)
            }
        }
        {
            let err = os::write_file(filepath::join(full_dir, "a_test.go"), content as [byte], 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    write_tmpl(".", "package root_test\nimport \"testing\"\nfunc TestRootNiceName(t *testing.T) { t.ArtifactDir() }\n")
    write_tmpl("subpkg", "package subpkg_test\nimport \"testing\"\nfunc TestSubNiceName(t *testing.T) { t.ArtifactDir() }\n")
    write_tmpl("deep/nested/pkg", "package pkg_test\nimport \"testing\"\nfunc TestNiceName(t *testing.T) { t.ArtifactDir() }\nfunc TestParent(t *testing.T) {\n\tt.Run(\"SubTest\", func(t *testing.T) { t.ArtifactDir() })\n}\nfunc TestVeryLongNameThatExceedsSixtyFourCharactersAndThereforeMustBeTruncatedAndHashed(t *testing.T) { t.ArtifactDir() }\nfunc TestInvalid_Chars_In_Name(t *testing.T) { t.ArtifactDir() }\n")
    write_tmpl("deep/nested/pkg2", "package pkg2_test\nimport \"testing\"\nfunc TestInvalid_Chars_In_Name(t *testing.T) {\n\tt.Run(\"SubTest:with*stars\", func(t *testing.T) { t.ArtifactDir() })\n}\n")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "test", "-v", "-artifacts", "./...")
    cmd.dir = temp_dir
    cmd = testenv::clean_cmd_env(cmd)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("%v failed: %v\n%s", cmd, err, out)
    }
    let tests: [struct { name: string, want_prefix: string }] = [
        struct { name: string, want_prefix: string } { name: "TestRootNiceName", want_prefix: "TestRootNiceName" },
        struct { name: string, want_prefix: string } { name: "TestSubNiceName", want_prefix: "subpkg/TestSubNiceName" },
        struct { name: string, want_prefix: string } { name: "TestNiceName", want_prefix: "deep/nested/pkg/TestNiceName" },
        struct { name: string, want_prefix: string } { name: "TestParent/SubTest", want_prefix: "deep/nested/pkg/TestParent__SubTest" },
        struct { name: string, want_prefix: string } { name: "TestVeryLongNameThatExceedsSixtyFourCharactersAndThereforeMustBeTruncatedAndHashed", want_prefix: "deep/nested/pkg/TestVeryLongNameThatExceedsSixtyFourCharactersAn[0-9a-f]+" },
        struct { name: string, want_prefix: string } { name: "TestInvalid_Chars_In_Name/SubTest:with\\*stars", want_prefix: "deep/nested/pkg2/TestInvalid_Chars_In_Name__SubTestwithstars" }
    ]
    for tt in tests {
        let mutable re = regexp::must_compile("=== ARTIFACTS " + tt.name + " ([^\\n]+)")
        let match = re.find_submatch(out)
        if match == nil {
            t.common.errorf("expected output matching %q, got\n%q", re, out)
            continue
        }
        let artifact_dir = match[1] as string
        let slash_dir = filepath::to_slash(artifact_dir)
        let want_suffix_pattern = "_artifacts/" + tt.want_prefix + "/[^/]+$"
        let mutable want_regex = regexp::must_compile(want_suffix_pattern)
        if not want_regex.match_string(slash_dir) {
            t.common.errorf("artifact directory for %s: got %s, want suffix matching %s", tt.name, slash_dir, want_suffix_pattern)
        }
    }
}

function check_artifact_dir(mutable t: &testing::T, out: [byte], test_name: string, output_dir: string) {
    t.common.helper()
    let mutable re = regexp::must_compile("=== ARTIFACTS " + test_name + " ([^\\n]+)")
    let match = re.find_submatch(out)
    if match == nil {
        t.common.fatalf("expected output matching %q, got\n%q", re, out)
    }
    let artifact_dir = match[1] as string
    let (rel_dir, mutable err) = filepath::rel(output_dir, artifact_dir)
    if err != nil {
        t.common.fatal(err)
    }
    if not filepath::is_local(rel_dir) {
        t.common.fatalf("want artifact directory contained in %q, got %q", output_dir, artifact_dir)
    }
    for part in strings::split(rel_dir, os::PATH_SEPARATOR as string) {
        const MAX_SIZE = 64
        if part.length() > MAX_SIZE {
            t.common.errorf("artifact directory %q contains component >%v characters long: %q", rel_dir, MAX_SIZE, part)
        }
    }
    let mutable got: [byte] = nil
    (got, err) = os::read_file(filepath::join(artifact_dir, "artifact"))
    if err != nil or got as string != ARTIFACT_CONTENT {
        t.common.errorf("reading artifact in %q: got %q, %v; want %q", artifact_dir, got, err, ARTIFACT_CONTENT)
    }
}

export function test_benchmark_b_loop_iteration_correct(mutable t: &testing::T) {
    let out = run_test(t, "BenchmarkBLoopPrint")
    let mutable c = bytes::count(out, "Printing from BenchmarkBLoopPrint" as [byte])
    let mutable want = 2
    if c != want {
        t.common.errorf("got %d loop iterations; want %d", c, want)
    }
    c = bytes::count(out, "Ramping up from BenchmarkBLoopPrint" as [byte])
    want = 1
    if c != want {
        t.common.errorf("got %d loop rampup; want %d", c, want)
    }
    let mutable re = regexp::must_compile("BenchmarkBLoopPrint(-[0-9]+)?\\s+2\\s+[0-9]+\\s+ns/op")
    if not re.match(out) {
        t.common.error("missing benchmark output")
    }
}

export function test_benchmark_bn_iteration_correct(mutable t: &testing::T) {
    let out = run_test(t, "BenchmarkBNPrint")
    let mutable c = bytes::count(out, "Printing from BenchmarkBNPrint" as [byte])
    let mutable want = 3
    if c != want {
        t.common.errorf("got %d loop iterations; want %d", c, want)
    }
    c = bytes::count(out, "Ramping up from BenchmarkBNPrint" as [byte])
    want = 2
    if c != want {
        t.common.errorf("got %d loop rampup; want %d", c, want)
    }
}

export function benchmark_b_loop_print(mutable b: &testing::B) {
    b.common.logf("Ramping up from BenchmarkBLoopPrint")
    while b.loop() {
        b.common.logf("Printing from BenchmarkBLoopPrint")
    }
}

export function benchmark_bn_print(mutable b: &testing::B) {
    b.common.logf("Ramping up from BenchmarkBNPrint")
    {
        let mutable i = 0
        while i < b.n {
            b.common.logf("Printing from BenchmarkBNPrint")
            i += 1
        }
    }
}

export function test_artifact_dir(mutable t: &testing::T) {
    t.common.log(t.common.artifact_dir())
}
