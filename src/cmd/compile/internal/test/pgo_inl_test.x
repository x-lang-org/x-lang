// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/test/pgo_inl_test.go
module test

import bufio
import bytes
import fmt
import internal.profile
import internal.testenv
import io
import os
import path.filepath
import regexp
import strings
import testing

const PROF_FILE = "inline_hot.pprof"

const PRE_PROF_FILE = "inline_hot.pprof.node_map"

function build_pgo_inlining_test(mutable t: &testing::T, dir: string, gcflag: string) -> [byte] {
    const PKG = "example.com/pgo/inline"
    let go_mod = fmt::sprintf("module %s\ngo 1.19\n", PKG)
    {
        let err = os::write_file(filepath::join(dir, "go.mod"), go_mod as [byte], 0o644)
        if err != nil {
            t.common.fatalf("error writing go.mod: %v", err)
        }
    }
    let exe = filepath::join(dir, "test.exe")
    let args = ["test", "-c", "-o", exe, "-gcflags=" + gcflag]
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), args...)
    cmd.dir = dir
    cmd = testenv::clean_cmd_env(cmd)
    t.common.log(cmd)
    let (out, err) = cmd.combined_output()
    if err != nil {
        t.common.fatalf("build failed: %v, output:\n%s", err, out)
    }
    return out
}

// test_pgo_intended_inlining_inner tests that specific functions are inlined.
function test_pgo_intended_inlining_inner(mutable t: &testing::T, dir: string, prof_file: string) {
    testenv::must_have_go_run(t)
    t.parallel()
    const PKG = "example.com/pgo/inline"
    let want = ["(*BS).NS"]
    let want_not = ["A", "benchmarkB"]
    let must = { "(*BS).NS": true }
    let mutable not_inlined_reason = ({string: string})::new()
    for fname in want {
        let full_name = PKG + "." + fname
        {
            let (_, ok) = not_inlined_reason[full_name]
            if ok {
                t.common.errorf("duplicate func: %s", full_name)
            }
        }
        not_inlined_reason[full_name] = "unknown reason"
    }
    let mutable expected_not_inlined_list = ({string: struct {}})::new()
    for fname in want_not {
        let full_name = PKG + "." + fname
        expected_not_inlined_list[full_name] = struct {}
    }
    let gcflag = fmt::sprintf("-m -m -pgoprofile=%s -d=pgoinlinebudget=160,pgoinlinecdfthreshold=90", prof_file)
    let out = build_pgo_inlining_test(t, dir, gcflag)
    let mutable scanner = bufio::new_scanner(bytes::new_reader(out))
    let mutable cur_pkg = ""
    let mutable can_inline = regexp::must_compile(": can inline ([^ ]*)")
    let mutable have_inlined = regexp::must_compile(": inlining call to ([^ ]*)")
    let mutable cannot_inline = regexp::must_compile(": cannot inline ([^ ]*): (.*)")
    while scanner.scan() {
        let line = scanner.text()
        t.common.logf("child: %s", line)
        if strings::has_prefix(line, "# ") {
            cur_pkg = line[2..]
            let splits = strings::split(cur_pkg, " ")
            cur_pkg = splits[0]
            continue
        }
        {
            let m = have_inlined.find_string_submatch(line)
            if m != nil {
                let fname = m[1]
                not_inlined_reason.remove(cur_pkg + "." + fname)
                continue
            }
        }
        {
            let m = can_inline.find_string_submatch(line)
            if m != nil {
                let fname = m[1]
                let fullname = cur_pkg + "." + fname
                {
                    let (_, ok) = must[fullname]
                    if not ok {
                        not_inlined_reason.remove(fullname)
                        continue
                    }
                }
            }
        }
        {
            let m = cannot_inline.find_string_submatch(line)
            if m != nil {
                let fname = m[1]
                let reason = m[2]
                let full_name = cur_pkg + "." + fname
                {
                    let (_, ok) = not_inlined_reason[full_name]
                    if ok {
                        not_inlined_reason[full_name] = reason
                    }
                }
                expected_not_inlined_list.remove(full_name)
                continue
            }
        }
    }
    {
        let err = scanner.err()
        if err != nil {
            t.common.fatalf("error reading output: %v", err)
        }
    }
    for (full_name, reason) in not_inlined_reason {
        t.common.errorf("%s was not inlined: %s", full_name, reason)
    }
    for full_name in expected_not_inlined_list.keys() {
        t.common.errorf("%s was expected not inlined", full_name)
    }
}

// test_pgo_intended_inlining tests that specific functions are inlined when PGO
// is applied to the exact source that was profiled.
export function test_pgo_intended_inlining(mutable t: &testing::T) {
    let (wd, err) = os::getwd()
    if err != nil {
        t.common.fatalf("error getting wd: %v", err)
    }
    let src_dir = filepath::join(wd, "testdata/pgo/inline")
    let dir = t.common.temp_dir()
    for file in ["inline_hot.go", "inline_hot_test.go", PROF_FILE] {
        {
            let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
            if err != nil {
                t.common.fatalf("error copying %s: %v", file, err)
            }
        }
    }
    test_pgo_intended_inlining_inner(t, dir, PROF_FILE)
}

// test_pgo_preprocess_inlining tests that specific functions are inlined when PGO
// is applied to the exact source that was profiled.
export function test_pgo_preprocess_inlining(mutable t: &testing::T) {
    let (wd, err) = os::getwd()
    if err != nil {
        t.common.fatalf("error getting wd: %v", err)
    }
    let src_dir = filepath::join(wd, "testdata/pgo/inline")
    let dir = t.common.temp_dir()
    for file in ["inline_hot.go", "inline_hot_test.go", PRE_PROF_FILE] {
        {
            let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
            if err != nil {
                t.common.fatalf("error copying %s: %v", file, err)
            }
        }
    }
    test_pgo_intended_inlining_inner(t, dir, PRE_PROF_FILE)
}

// test_pgo_intended_inlining_shifted_lines tests that specific functions are inlined when PGO
// is applied to the modified source.
export function test_pgo_intended_inlining_shifted_lines(mutable t: &testing::T) {
    let (wd, mutable err) = os::getwd()
    if err != nil {
        t.common.fatalf("error getting wd: %v", err)
    }
    let src_dir = filepath::join(wd, "testdata/pgo/inline")
    let dir = t.common.temp_dir()
    for file in ["inline_hot_test.go", PROF_FILE] {
        {
            let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
            if err != nil {
                t.common.fatalf("error copying %s : %v", file, err)
            }
        }
    }
    let mutable src: &os::File = nil
    (src, err) = os::open(filepath::join(src_dir, "inline_hot.go"))
    if err != nil {
        t.common.fatalf("error opening src inline_hot.go: %v", err)
    }
    defer src.close()
    let mutable dst: &os::File = nil
    (dst, err) = os::create(filepath::join(dir, "inline_hot.go"))
    if err != nil {
        t.common.fatalf("error creating dst inline_hot.go: %v", err)
    }
    defer dst.close()
    {
        let (_, err) = io::write_string(dst, "// Autogenerated\n// Lines\n")
        if err != nil {
            t.common.fatalf("error writing comments to dst: %v", err)
        }
    }
    {
        let (_, err) = io::copy(dst, src)
        if err != nil {
            t.common.fatalf("error copying inline_hot.go: %v", err)
        }
    }
    dst.close()
    test_pgo_intended_inlining_inner(t, dir, PROF_FILE)
}

// test_pgo_single_index tests that the sample index can not be 1 and compilation
// will not fail. All it should care about is that the sample type is either
// CPU nanoseconds or samples count, whichever it finds first.
export function test_pgo_single_index(mutable t: &testing::T) {
    for tc in [struct { original_index: integer } { original_index: 0 }, struct { original_index: integer } { original_index: 1 }] {
        t.run(fmt::sprintf("originalIndex=%d", tc.original_index), function(mutable t: &testing::T) {
            let (wd, mutable err) = os::getwd()
            if err != nil {
                t.common.fatalf("error getting wd: %v", err)
            }
            let src_dir = filepath::join(wd, "testdata/pgo/inline")
            let dir = t.common.temp_dir()
            let mutable original_pprof_file: &os::File = nil
            (original_pprof_file, err) = os::open(filepath::join(src_dir, PROF_FILE))
            if err != nil {
                t.common.fatalf("error opening %v: %v", PROF_FILE, err)
            }
            defer original_pprof_file.close()
            let mutable p: &profile::Profile = nil
            (p, err) = profile::parse(original_pprof_file)
            if err != nil {
                t.common.fatalf("error parsing %v: %v", PROF_FILE, err)
            }
            p.sample_type = [p.sample_type[tc.original_index]]
            for s in p.sample {
                s.value = [s.value[tc.original_index]]
            }
            let mutable modified_pprof_file: &os::File = nil
            (modified_pprof_file, err) = os::create(filepath::join(dir, PROF_FILE))
            if err != nil {
                t.common.fatalf("error creating %v: %v", PROF_FILE, err)
            }
            defer modified_pprof_file.close()
            {
                let err = p.write(modified_pprof_file)
                if err != nil {
                    t.common.fatalf("error writing %v: %v", PROF_FILE, err)
                }
            }
            for file in ["inline_hot.go", "inline_hot_test.go"] {
                {
                    let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
                    if err != nil {
                        t.common.fatalf("error copying %s: %v", file, err)
                    }
                }
            }
            test_pgo_intended_inlining_inner(t, dir, PROF_FILE)
        })
    }
}

function copy_file(dst: string, src: string) -> Error {
    let (mutable s, mutable err) = os::open(src)
    if err != nil {
        return err
    }
    defer s.close()
    let mutable d: &os::File = nil
    (d, err) = os::create(dst)
    if err != nil {
        return err
    }
    defer d.close()
    (_, err) = io::copy(d, s)
    return err
}

// test_pgo_hash tests that PGO optimization decisions can be selected by pgohash.
export function test_pgo_hash(mutable t: &testing::T) {
    testenv::must_have_go_run(t)
    t.parallel()
    const PKG = "example.com/pgo/inline"
    let (wd, err) = os::getwd()
    if err != nil {
        t.common.fatalf("error getting wd: %v", err)
    }
    let src_dir = filepath::join(wd, "testdata/pgo/inline")
    let dir = t.common.temp_dir()
    for file in ["inline_hot.go", "inline_hot_test.go", PROF_FILE] {
        {
            let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
            if err != nil {
                t.common.fatalf("error copying %s: %v", file, err)
            }
        }
    }
    let pprof = filepath::join(dir, PROF_FILE)
    let gcflag0 = fmt::sprintf("-pgoprofile=%s -trimpath %s=>%s -d=pgoinlinebudget=160,pgoinlinecdfthreshold=90,pgodebug=1", pprof, dir, PKG)
    // Check that a hash match allows PGO inlining.
    const SRC_POS = "example.com/pgo/inline/inline_hot.go:81:19"
    const HASH_MATCH = "pgohash triggered " + SRC_POS + " (inline)"
    let mutable pgo_debug_re = regexp::must_compile("hot-budget check allows inlining for call .* at " + strings::replace_all(SRC_POS, ".", "\\."))
    let mutable hash = "v1"
    let mutable gcflag = gcflag0 + ",pgohash=" + hash
    let mutable out = build_pgo_inlining_test(t, dir, gcflag)
    if not bytes::contains(out, HASH_MATCH as [byte]) or not pgo_debug_re.match(out) {
        t.common.errorf("output does not contain expected source line, out:\n%s", out)
    }
    hash = "v0"
    gcflag = gcflag0 + ",pgohash=" + hash
    out = build_pgo_inlining_test(t, dir, gcflag)
    if bytes::contains(out, HASH_MATCH as [byte]) or pgo_debug_re.match(out) {
        t.common.errorf("output contains unexpected source line, out:\n%s", out)
    }
}

// test_pgo_zero_values tests that a profile with all sample values scaled to zero
// is treated as empty, ensuring the build succeeds without error.
export function test_pgo_zero_values(mutable t: &testing::T) {
    let (wd, mutable err) = os::getwd()
    if err != nil {
        t.common.fatalf("error getting wd: %v", err)
    }
    let src_dir = filepath::join(wd, "testdata/pgo/inline")
    let dir = t.common.temp_dir()
    let mutable original_pprof_file: &os::File = nil
    (original_pprof_file, err) = os::open(filepath::join(src_dir, PROF_FILE))
    if err != nil {
        t.common.fatalf("error opening %v: %v", PROF_FILE, err)
    }
    defer original_pprof_file.close()
    let mutable p: &profile::Profile = nil
    (p, err) = profile::parse(original_pprof_file)
    if err != nil {
        t.common.fatalf("error parsing %v: %v", PROF_FILE, err)
    }
    for s in p.sample {
        for i in 0..<s.value.length() {
            s.value[i] = 0
        }
    }
    let mutable empty_prof: &os::File = nil
    (empty_prof, err) = os::create(filepath::join(dir, PROF_FILE))
    if err != nil {
        t.common.fatalf("error creating %v: %v", PROF_FILE, err)
    }
    defer empty_prof.close()
    {
        let err = p.write(empty_prof)
        if err != nil {
            t.common.fatalf("error writing %v: %v", PROF_FILE, err)
        }
    }
    for file in ["inline_hot.go", "inline_hot_test.go"] {
        {
            let err = copy_file(filepath::join(dir, file), filepath::join(src_dir, file))
            if err != nil {
                t.common.fatalf("error copying %s: %v", file, err)
            }
        }
    }
    let gcflag = fmt::sprintf("-pgoprofile=%s", PROF_FILE)
    build_pgo_inlining_test(t, dir, gcflag)
}
