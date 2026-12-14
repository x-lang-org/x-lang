// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/check_test.go
module fipstest

import bytes
import crypto.internal.cryptotest
import crypto.internal.fips140.check as .
import crypto.internal.fips140.check.checktest
import fmt
import internal.abi
import internal.godebug
import internal.testenv
import os
import path.filepath
import runtime
import testing
import unicode
import unsafe

export function test_integrity_check(mutable t: &testing::T) {
    if verified {
        t.common.logf("verified")
        return
    }
    if godebug::new("fips140").value() == "on" {
        t.common.fatalf("GODEBUG=fips140=on but verification did not run")
    }
    cryptotest::rerun_with_fips140_enabled(t)
}

export function test_integrity_check_failure(mutable t: &testing::T) {
    module_status(t)
    cryptotest::must_support_fips140(t)
    let (mutable bin, mutable err) = os::read_file(testenv::executable(t))
    if err != nil {
        t.common.fatal(err)
    }
    bin = bytes::replace_all(bin, linkinfo.sum[..], bytes::repeat("X" as [byte], linkinfo.sum.length()))
    let bin_path = filepath::join(t.common.temp_dir(), "fips140test.exe")
    {
        let err = os::write_file(bin_path, bin, 0o755)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if runtime::GOOS == "darwin" {
        let mutable cmd = testenv::command(t, "codesign", "-s", "-", "-f", bin_path)
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("codesign failed: %v\n%s", err, out)
        }
    }
    t.common.logf("running modified binary...")
    let mutable cmd = testenv::command(t, bin_path, "-test.v", "-test.run=^TestIntegrityCheck$")
    cmd.env = cmd.environ().appending("GODEBUG=fips140=on")
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    t.common.logf("running with GODEBUG=fips140=on:\n%s", out)
    if err == nil {
        t.common.errorf("modified binary did not fail as expected")
    }
    if not bytes::contains(out, "fips140: verification mismatch" as [byte]) {
        t.common.errorf("modified binary did not fail with expected message")
    }
    if bytes::contains(out, "verified" as [byte]) {
        t.common.errorf("modified binary did not exit")
    }
}

export function test_integrity_check_info(mutable t: &testing::T) {
    cryptotest::must_support_fips140(t)
    if checktest::noptrdata != 1 {
        t.common.errorf("checktest.NOPTRDATA = %d, want 1", checktest::noptrdata)
    }
    if checktest::rodata != 2 {
        t.common.errorf("checktest.RODATA = %d, want 2", checktest::rodata)
    }
    if checktest::data.p != &checktest::noptrdata {
        t.common.errorf("checktest.DATA.P = %p, want &checktest.NOPTRDATA (%p)", checktest::data.p, &checktest::noptrdata)
    }
    if checktest::data.x != 3 {
        t.common.errorf("checktest.DATA.X = %d, want 3", checktest::data.x)
    }
    if checktest::noptrbss != 0 {
        t.common.errorf("checktest.NOPTRBSS = %d, want 0", checktest::noptrbss)
    }
    if checktest::bss != nil {
        t.common.errorf("checktest.BSS = %p, want nil", checktest::bss)
    }
    {
        let p = checktest::ptr_static_data()
        if p != nil and *p != 10 {
            t.common.errorf("*checktest.PtrStaticData() = %d, want 10", *p)
        }
    }
    let sect = function(i: integer, name: string, p: unsafe::Pointer) {
        let s = linkinfo.sects[i]
        if not (s.start as uintptr <= p as uintptr and p as uintptr < s.end as uintptr) {
            t.common.errorf("checktest.%s (%#x) not in section #%d (%#x..%#x)", name, p, i, s.start, s.end)
        }
    }
    sect(0, "TEXT", abi::func_pcabi_internal(checktest::text) as unsafe::Pointer)
    {
        let p = checktest::ptr_static_text()
        if p != nil {
            sect(0, "StaticText", p)
        }
    }
    sect(1, "RODATA", (&checktest::rodata) as unsafe::Pointer)
    sect(2, "NOPTRDATA", (&checktest::noptrdata) as unsafe::Pointer)
    {
        let p = checktest::ptr_static_data()
        if p != nil {
            sect(2, "StaticData", p as unsafe::Pointer)
        }
    }
    sect(3, "DATA", (&checktest::data) as unsafe::Pointer)
    let no = function(name: string, p: unsafe::Pointer, ix: [integer]...) {
        for i in ix {
            let s = linkinfo.sects[i]
            if s.start as uintptr <= p as uintptr and p as uintptr < s.end as uintptr {
                t.common.errorf("%s (%#x) unexpectedly in section #%d (%#x..%#x)", name, p, i, s.start, s.end)
            }
        }
    }
    no("checktest.TEXT", abi::func_pcabi_internal(checktest::text) as unsafe::Pointer, 1, 2, 3)
    no("checktest.RODATA", (&checktest::rodata) as unsafe::Pointer, 0, 2, 3)
    no("checktest.NOPTRDATA", (&checktest::noptrdata) as unsafe::Pointer, 0, 1, 3)
    no("checktest.DATA", (&checktest::data) as unsafe::Pointer, 0, 1, 2)
    no("fmt.Printf", abi::func_pcabi_internal(fmt::printf) as unsafe::Pointer, 0, 1, 2, 3)
    no("unicode.Categories", (&unicode::categories) as unsafe::Pointer, 0, 1, 2, 3)
    no("unicode.ASCII_Hex_Digit", (&unicode::ascii_hex_digit) as unsafe::Pointer, 0, 1, 2, 3)
    let mutable n = 0 as uintptr
    for s in linkinfo.sects {
        n += (s.end as uintptr) - (s.start as uintptr)
    }
    if n < 16 * 1024 {
        t.common.fatalf("fips sections not big enough: %d, want at least 16 kB", n)
    }
}
