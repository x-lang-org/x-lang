// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package zip_sum_test tests that the module zip files produced by modfetch
// have consistent content sums. Ideally the zip files themselves are also
// stable over time, though this is not strictly necessary.
//
// This test loads a table from testdata/zip_sums.csv. The table has columns
// for module path, version, content sum, and zip file hash. The table
// includes a large number of real modules. The test downloads these modules
// in direct mode and verifies the zip files.
//
// This test is very slow, and it depends on outside modules that change
// frequently, so this is a manual test. To enable it, pass the -zipsum flag.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/zip_sum_test/zip_sum_test.go
module zip_sum_test

import context
import crypto.sha256
import encoding.csv
import encoding.hex
import flag
import fmt
import internal.testenv
import io
import os
import path.filepath
import strings
import testing
import cmd.go.internal.cfg
import cmd.go.internal.modfetch
import "golang.org/x/mod/module" as module_val

let update_test_data = flag::bool("u", false, "when set, tests may update files in testdata instead of failing")

let enable_zip_sum = flag::bool("zipsum", false, "enable TestZipSums")

let debug_zip_sum = flag::bool("testwork", false, "when set, TestZipSums will preserve its test directory")

let mod_cache_dir = flag::string("zipsumcache", "", "module cache to use instead of temp directory")

let shard_count = flag::int("zipsumshardcount", 1, "number of shards to divide TestZipSums into")

let shard_index = flag::int("zipsumshard", 0, "index of TestZipSums shard to test (0 <= zipsumshard < zipsumshardcount)")

const ZIP_SUMS_PATH = "testdata/zip_sums.csv"

struct ZipSumTest {
    m: module_val::Version,
    want_sum: string,
    want_file_hash: string,
}

export function test_zip_sums(mutable t: &testing::T) {
    if not (*enable_zip_sum) {
        t.common.skip("TestZipSum not enabled with -zipsum")
    }
    if *shard_count < 1 {
        t.common.fatal("-zipsumshardcount must be a positive integer")
    }
    if *shard_index < 0 or *shard_count <= *shard_index {
        t.common.fatal("-zipsumshard must be between 0 and -zipsumshardcount")
    }
    testenv::must_have_go_build(t)
    testenv::must_have_external_network(t)
    testenv::must_have_exec_path(t, "git")
    let (mutable tests, err) = read_zip_sum_tests()
    if err != nil {
        t.common.fatal(err)
    }
    if *mod_cache_dir != "" {
        cfg::build_context.gopath = *mod_cache_dir
    } else {
        let (tmp_dir, err) = os::mkdir_temp("", "TestZipSums")
        if err != nil {
            t.common.fatal(err)
        }
        if *debug_zip_sum {
            fmt::fprintf(os::stderr, "TestZipSums: modCacheDir: %s\n", tmp_dir)
        } else {
            defer os::remove_all(tmp_dir)
        }
        cfg::build_context.gopath = tmp_dir
    }
    cfg::goproxy = "direct"
    cfg::gosumdb = "off"
    if *shard_count > 1 {
        let mutable r = *shard_index
        let mutable w = 0
        while r < tests.length() {
            tests[w] = tests[r]
            w += 1
            r += *shard_count
        }
        tests = tests[..<w]
    }
    let mutable need_update = false
    let mutable fetcher = modfetch::new_fetcher()
    for i in 0..<tests.length() {
        let mutable test = &tests[i]
        let name = fmt::sprintf("%s@%s", strings::replace_all(test.m.path, "/", "_"), test.m.version)
        t.run(name, function(mutable t: &testing::T) {
            t.parallel()
            let ctx = context::background()
            let (zip_path, mutable err) = fetcher.download_zip(ctx, test.m)
            if err != nil {
                if *update_test_data {
                    t.common.logf("%s: could not download module: %s (will remove from testdata)", test.m, err)
                    test.m.path = ""
                    need_update = true
                } else {
                    t.common.errorf("%s: could not download module: %s", test.m, err)
                }
                return
            }
            let sum = modfetch::sum(ctx, test.m)
            if sum != test.want_sum {
                if *update_test_data {
                    t.common.logf("%s: updating content sum to %s", test.m, sum)
                    test.want_sum = sum
                    need_update = true
                } else {
                    t.common.errorf("%s: got content sum %s; want sum %s", test.m, sum, test.want_sum)
                    return
                }
            }
            let h = sha256::new()
            let mutable f: &os::File = nil
            (f, err) = os::open(zip_path)
            if err != nil {
                t.common.errorf("%s: %v", test.m, err)
            }
            defer f.close()
            {
                let (_, err) = io::copy(h, f)
                if err != nil {
                    t.common.errorf("%s: %v", test.m, err)
                }
            }
            let zip_hash = hex::encode_to_string(h.sum(nil))
            if zip_hash != test.want_file_hash {
                if *update_test_data {
                    t.common.logf("%s: updating zip file hash to %s", test.m, zip_hash)
                    test.want_file_hash = zip_hash
                    need_update = true
                } else {
                    t.common.errorf("%s: got zip file hash %s; want hash %s (but content sum matches)", test.m, zip_hash, test.want_file_hash)
                }
            }
        })
    }
    if need_update {
        let mutable r = 0
        let mutable w = 0
        while r < tests.length() {
            if tests[r].m.path != "" {
                tests[w] = tests[r]
                w += 1
            }
            r += 1
        }
        tests = tests[..<w]
        {
            let err = write_zip_sum_tests(tests)
            if err != nil {
                t.common.error(err)
            }
        }
    }
}

function read_zip_sum_tests() -> ([ZipSumTest], Error) {
    let (mutable f, err) = os::open(filepath::from_slash(ZIP_SUMS_PATH))
    if err != nil {
        return (nil, err)
    }
    defer f.close()
    let mutable r = csv::new_reader(f)
    let mutable tests: [ZipSumTest] = nil
    loop {
        let (line, err) = r.read()
        if err == io::eof {
            break
        } else if err != nil {
            return (nil, err)
        } else if line.length() != 4 {
            return (nil, fmt::errorf("%s:%d: malformed line", f.name(), tests.length() + 1))
        }
        let test = ZipSumTest { m: module_val::Version { path: line[0], version: line[1] }, want_sum: line[2], want_file_hash: line[3] }
        tests = tests.appending(test)
    }
    return (tests, nil)
}

function write_zip_sum_tests(tests: [ZipSumTest]) -> Error {
    let mutable err: Error = nil
    let mutable f: &os::File = nil
    (f, err) = os::create(filepath::from_slash(ZIP_SUMS_PATH))
    if err != nil {
        return err
    }
    defer function() {
        {
            let cerr = f.close()
            if err == nil and cerr != nil {
                err = cerr
            }
        }
    }()
    let mutable w = csv::new_writer(f)
    let mutable line = ([string])::with_capacity(4)
    for test in tests {
        line = line[..<0].appending_all([test.m.path, test.m.version, test.want_sum, test.want_file_hash])
        {
            let err = w.write(line)
            if err != nil {
                return err
            }
        }
    }
    w.flush()
    return nil
}
