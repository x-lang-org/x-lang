// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !ios

// Translated from go1.27.5 src/runtime/pprof/vminfo_darwin_test.go
module pprof

import bufio
import bytes
import fmt
import internal.abi
import internal.testenv
import os
import os.exec
import strconv
import strings
import testing
import time
import unsafe as _

//go:linkname test_vm_info runtime/pprof.TestVMInfo
export function test_vm_info(mutable t: &testing::T) {
    let mutable begin: uint64 = 0
    let mutable end: uint64 = 0
    let mutable offset: uint64 = 0
    let mutable filename: string = ""
    let mutable first = true
    mach_vm_info(function(lo: uint64, hi: uint64, off: uint64, file: string, build_id: string) {
        if first {
            begin = lo
            end = hi
            offset = off
            filename = file
        }
        first = false
    })
    let (lo, hi, err) = use_vm_map_with_retry(t)
    if err != nil {
        t.fatal(err)
    }
    {
        let got = begin
        let want = lo
        if got != want {
            t.errorf("got %x, want %x", got, want)
        }
    }
    {
        let got = end
        let want = hi
        if got != want {
            t.errorf("got %x, want %x", got, want)
        }
    }
    {
        let got = offset
        let want = 0 as uint64
        if got != want {
            t.errorf("got %x, want %x", got, want)
        }
    }
    if not strings::has_suffix(filename, "pprof.test") {
        t.errorf("got %s, want pprof.test", filename)
    }
    let addr = abi::func_pcabi_internal(test_vm_info) as uint64
    if addr < lo or addr > hi {
        t.errorf("%x..%x does not contain function %p (%x)", lo, hi, test_vm_info, addr)
    }
}

struct Mapping {
    hi: uint64,
    lo: uint64,
    err: Error,
}

//go:linkname use_vm_map_with_retry runtime/pprof.useVMMapWithRetry
function use_vm_map_with_retry(mutable t: &testing::T) -> (uint64, uint64, Error) {
    let mutable hi: uint64 = 0
    let mutable lo: uint64 = 0
    let mutable err: Error = nil
    let mutable retryable: boolean = false
    let ch = Channel<Mapping>::new()
    concurrently { function() {
        loop {
            (hi, lo, retryable, err) = use_vm_map(t)
            if err == nil {
                ch.send(Mapping { hi: hi, lo: lo, err: nil })
                return
            }
            if not retryable {
                ch.send(Mapping { hi: 0, lo: 0, err: err })
                return
            }
            t.logf("retrying vmmap after error: %v", err)
        }
    }() }
    wait race {
        let m = ch.receive() => {
            return (m.hi, m.lo, m.err)
        }
        time::after(time::MINUTE).receive() => {
            t.skip("vmmap taking too long")
        }
    }
    return (0, 0, fmt::errorf("unreachable"))
}

//go:linkname use_vm_map runtime/pprof.useVMMap
function use_vm_map(mutable t: &testing::T) -> (uint64, uint64, boolean, Error) {
    let mutable hi: uint64 = 0
    let mutable lo: uint64 = 0
    let mutable retryable: boolean = false
    let mutable err: Error = nil
    let pid = strconv::itoa(os::getpid())
    testenv::must_have_exec_path(t, "vmmap")
    let mutable cmd = testenv::command(t, "vmmap", pid)
    let (out, cmd_err) = cmd.output()
    if cmd_err != nil {
        t.logf("vmmap output: %s", out)
        {
            let (ee, ok) = try_as<&exec::ExitError>(cmd_err)
            if ok and ee.stderr.length() > 0 {
                t.logf("%v: %v\n%s", cmd, cmd_err, ee.stderr)
                if testing::short() and (strings::contains(ee.stderr as string, "No process corpse slots currently available, waiting to get one") or strings::contains(ee.stderr as string, "Failed to generate corpse from the process")) {
                    t.skipf("Skipping knwn flake in short test mode")
                }
                retryable = bytes::contains(ee.stderr, "resource shortage" as [byte])
            }
        }
        t.logf("%v: %v\n", cmd, cmd_err)
        if retryable {
            return (0, 0, true, cmd_err)
        }
    }
    (hi, lo, err) = parse_vmmap(out)
    if err != nil {
        if cmd_err != nil {
            return (0, 0, false, fmt::errorf("failed to parse vmmap output, vmmap reported an error: %v", err))
        }
        t.logf("vmmap output: %s", out)
        return (0, 0, false, fmt::errorf("failed to parse vmmap output, vmmap did not report an error: %v", err))
    }
    return (hi, lo, false, nil)
}

//go:linkname parse_vmmap runtime/pprof.parseVmmap
// parse_vmmap parses the output of vmmap and calls addMapping for the first r-x TEXT segment in the output.
function parse_vmmap(data: [byte]) -> (uint64, uint64, Error) {
    let banner = "==== Non-writable regions for process"
    let mutable grabbing = false
    let mutable sc = bufio::new_scanner(bytes::new_reader(data))
    while sc.scan() {
        let l = sc.text()
        if grabbing {
            let p = strings::fields(l)
            if p.length() > 7 and p[0] == "__TEXT" and p[7] == "r-x/rwx" {
                let locs = strings::split(p[1], "-")
                let (start, _) = strconv::parse_uint(locs[0], 16, 64)
                let (end, _) = strconv::parse_uint(locs[1], 16, 64)
                return (start, end, nil)
            }
        }
        if strings::has_prefix(l, banner) {
            grabbing = true
        }
    }
    return (0, 0, fmt::errorf("vmmap no text segment found"))
}
