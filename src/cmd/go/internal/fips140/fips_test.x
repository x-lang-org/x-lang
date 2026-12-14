// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/fips140/fips_test.go
module fips140

import crypto.sha256
import flag
import fmt
import internal.testenv
import maps
import os
import path.filepath
import slices
import strings
import testing
import "golang.org/x/mod/sumdb/dirhash"

let update = flag::bool("update", false, "update GOROOT/lib/fips140/fips140.sum")

export function test_sums(mutable t: &testing::T) {
    let lib = filepath::join(testenv::goroot(t), "lib/fips140")
    let file = filepath::join(lib, "fips140.sum")
    let (sums, mutable err) = os::read_file(file)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable lines = strings::split_after(sums as string, "\n")
    let mutable zips: [string] = nil
    (zips, err) = filepath::glob(filepath::join(lib, "*.zip"))
    if err != nil {
        t.common.fatal(err)
    }
    let format = function(name: string, sum: [byte; 32], ziphash: string) -> string {
        return fmt::sprintf("%s %x %s\n", name, sum[..], ziphash)
    }
    let mutable want = ({string: string})::new()
    for zip in zips {
        let (data, mutable err) = os::read_file(zip)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable ziphash: string = ""
        (ziphash, err) = dirhash::hash_zip(zip, dirhash::default_hash)
        if err != nil {
            t.common.fatal(err)
        }
        let name = filepath::base(zip)
        want[name] = format(name, sha256::sum256(data), ziphash)
    }
    let mutable diff: [string] = nil
    let mutable have = ({string: boolean})::new()
    for (i, line) in lines {
        if line == "" {
            continue
        }
        if strings::has_prefix(line, "#") or line == "\n" {
            diff = diff.appending(" " + line)
            continue
        }
        let (name, _, _) = strings::cut(line, " ")
        if want[name] == "" {
            lines[i] = ""
            diff = diff.appending("-" + line)
            continue
        }
        have[name] = true
        let fixed = want[name]
        want.remove(name)
        if line == fixed {
            diff = diff.appending(" " + line)
        } else {
            t.common.errorf("policy violation: zip file hash is changing:\n-%s+%s", line, fixed)
            lines[i] = fixed
            diff = diff.appending_all(["-" + line, "+" + fixed])
        }
    }
    for name in slices::sorted(maps::keys(want)) {
        let line = want[name]
        lines = lines.appending(line)
        diff = diff.appending("+" + line)
    }
    let fixed = strings::join(lines, "")
    if fixed != sums as string {
        if *update and not t.common.failed() {
            t.common.logf("updating GOROOT/lib/fips140/fips140.sum:\n%s", strings::join(diff, ""))
            {
                let err = os::write_file(file, fixed as [byte], 0o666)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            return
        }
        t.common.errorf("GOROOT/lib/fips140/fips140.sum out of date. changes needed:\n%s", strings::join(diff, ""))
    }
}

export function test_verify_zip_sum(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let zipfile = filepath::join(dir, "v1.2.3.zip")
    let data = "not really a zip, but it does not matter here" as [byte]
    {
        let err = os::write_file(zipfile, data, 0o666)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let sum = sha256::sum256(data)
    let sumfile = filepath::join(dir, "fips140.sum")
    let write = function(contents: string) {
        {
            let err = os::write_file(sumfile, contents as [byte], 0o666)
            if err != nil {
                t.common.fatal(err)
            }
        }
    }
    const ZERO_SUM = "0000000000000000000000000000000000000000000000000000000000000000"
    const ZIPHASH = "h1:AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
    write(fmt::sprintf("# comment\n\nv1.2.3.zip %x %s\nother.zip %s h1:other=\n", sum[..], ZIPHASH, ZERO_SUM))
    {
        let err = verify_zip_sum(zipfile, sumfile)
        if err != nil {
            t.common.errorf("unexpected error: %v", err)
        }
    }
    write("# only comments\n")
    {
        let err = verify_zip_sum(zipfile, sumfile)
        if err == nil {
            t.common.errorf("expected error when hash entry is missing")
        }
    }
    write(fmt::sprintf("v1.2.3.zip %s %s\n", ZERO_SUM, ZIPHASH))
    {
        let err = verify_zip_sum(zipfile, sumfile)
        if err == nil {
            t.common.errorf("expected error when hash does not match")
        }
    }
    {
        let err = verify_zip_sum(zipfile, filepath::join(dir, "does-not-exist.sum"))
        if err == nil {
            t.common.errorf("expected error when sum file is missing")
        }
    }
}
