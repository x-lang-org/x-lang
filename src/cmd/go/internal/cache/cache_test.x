// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/cache/cache_test.go
module cache

import bytes
import encoding.binary
import fmt
import internal.testenv
import os
import path.filepath
import testing
import time

function init() {
    verify = false
}

export function test_basic(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let (_, mutable err) = open(filepath::join(dir, "notexist"))
    if err == nil {
        t.common.fatal("Open(\"tmp/notexist\") succeeded, want failure")
    }
    let cdir = filepath::join(dir, "c1")
    {
        let err = os::mkdir(cdir, 0o777)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable c1: &DiskCache = nil
    (c1, err) = open(cdir)
    if err != nil {
        t.common.fatalf("Open(c1) (create): %v", err)
    }
    {
        let err = c1.put_index_entry(dummy_id(1), dummy_id(12), 13, true)
        if err != nil {
            t.common.fatalf("addIndexEntry: %v", err)
        }
    }
    {
        let err = c1.put_index_entry(dummy_id(1), dummy_id(2), 3, true)
        if err != nil {
            t.common.fatalf("addIndexEntry: %v", err)
        }
    }
    {
        let (entry, err) = c1.get(dummy_id(1))
        if err != nil or entry.output_id != dummy_id(2) or entry.size != 3 {
            t.common.fatalf("c1.Get(1) = %x, %v, %v, want %x, %v, nil", entry.output_id, entry.size, err, dummy_id(2), 3)
        }
    }
    let mutable c2: &DiskCache = nil
    (c2, err) = open(cdir)
    if err != nil {
        t.common.fatalf("Open(c2) (reuse): %v", err)
    }
    {
        let (entry, err) = c2.get(dummy_id(1))
        if err != nil or entry.output_id != dummy_id(2) or entry.size != 3 {
            t.common.fatalf("c2.Get(1) = %x, %v, %v, want %x, %v, nil", entry.output_id, entry.size, err, dummy_id(2), 3)
        }
    }
    {
        let err = c2.put_index_entry(dummy_id(2), dummy_id(3), 4, true)
        if err != nil {
            t.common.fatalf("addIndexEntry: %v", err)
        }
    }
    {
        let (entry, err) = c1.get(dummy_id(2))
        if err != nil or entry.output_id != dummy_id(3) or entry.size != 4 {
            t.common.fatalf("c1.Get(2) = %x, %v, %v, want %x, %v, nil", entry.output_id, entry.size, err, dummy_id(3), 4)
        }
    }
}

export function test_growth(mutable t: &testing::T) {
    let (mutable c, err) = open(t.common.temp_dir())
    if err != nil {
        t.common.fatalf("Open: %v", err)
    }
    let mutable n = 10000
    if testing::short() {
        n = 10
    }
    {
        let mutable i = 0
        while i < n {
            {
                let err = c.put_index_entry(dummy_id(i), dummy_id(i * 99), (i as int64) * 101, true)
                if err != nil {
                    t.common.fatalf("addIndexEntry: %v", err)
                }
            }
            let id = dummy_id(i) as ActionID
            let (entry, err) = c.get(id)
            if err != nil {
                t.common.fatalf("Get(%x): %v", id, err)
            }
            if entry.output_id != dummy_id(i * 99) or entry.size != (i as int64) * 101 {
                t.common.errorf("Get(%x) = %x, %d, want %x, %d", id, entry.output_id, entry.size, dummy_id(i * 99), (i as int64) * 101)
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i < n {
            let id = dummy_id(i) as ActionID
            let (entry, err) = c.get(id)
            if err != nil {
                t.common.fatalf("Get2(%x): %v", id, err)
            }
            if entry.output_id != dummy_id(i * 99) or entry.size != (i as int64) * 101 {
                t.common.errorf("Get2(%x) = %x, %d, want %x, %d", id, entry.output_id, entry.size, dummy_id(i * 99), (i as int64) * 101)
            }
            i += 1
        }
    }
}

export function test_verify_panic(mutable t: &testing::T) {
    os::setenv("GODEBUG", "gocacheverify=1")
    init_env()
    defer function() {
        os::unsetenv("GODEBUG")
        verify = false
    }()
    if not verify {
        t.common.fatal("initEnv did not set verify")
    }
    let (c, err) = open(t.common.temp_dir())
    if err != nil {
        t.common.fatalf("Open: %v", err)
    }
    let id = dummy_id(1) as ActionID
    {
        let err = put_bytes(c, id, "abc" as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
    defer function() {
        {
            let err = recover()
            if err != nil {
                t.common.log(err)
                return
            }
        }
    }()
    put_bytes(c, id, "def" as [byte])
    t.common.fatal("mismatched Put did not panic in verify mode")
}

function dummy_id(x: integer) -> [byte; 32] {
    let out: [byte; 32] = ([byte; 32])::zero()
    binary::little_endian.put_uint64(out[..], x as uint64)
    return out
}

export function test_cache_trim(mutable t: &testing::T) {
    let dir = t.common.temp_dir()
    let (mutable c, mutable err) = open(dir)
    if err != nil {
        t.common.fatalf("Open: %v", err)
    }
    const START = 1000000000
    let mutable now = START as int64
    c.now = function() -> time::Time {
        return time::unix(now, 0)
    }
    let check_time = function(name: string, mtime: int64) {
        t.common.helper()
        let file = filepath::join(c.dir, name[..<2], name)
        let (info, err) = os::stat(file)
        if err != nil {
            t.common.fatal(err)
        }
        if info.mod_time().unix() != mtime {
            t.common.fatalf("%s mtime = %d, want %d", name, info.mod_time().unix(), mtime)
        }
    }
    let id = dummy_id(1) as ActionID
    put_bytes(c, id, "abc" as [byte])
    let (entry, _) = c.get(id)
    put_bytes(c, dummy_id(2) as ActionID, "def" as [byte])
    let mtime = now
    check_time(fmt::sprintf("%x-a", id), mtime)
    check_time(fmt::sprintf("%x-d", entry.output_id), mtime)
    now = START + 10
    c.get(id)
    check_time(fmt::sprintf("%x-a", id), mtime)
    check_time(fmt::sprintf("%x-d", entry.output_id), mtime)
    now = START + 5000
    let mtime2 = now
    {
        let (_, err) = c.get(id)
        if err != nil {
            t.common.fatal(err)
        }
    }
    c.output_file(entry.output_id)
    check_time(fmt::sprintf("%x-a", id), mtime2)
    check_time(fmt::sprintf("%x-d", entry.output_id), mtime2)
    {
        let err = c.trim()
        if err != nil {
            if testenv::syscall_is_not_supported(err) {
                t.common.skipf("skipping: Trim is unsupported (%v)", err)
            }
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = c.get(id)
        if err != nil {
            t.common.fatal(err)
        }
    }
    c.output_file(entry.output_id)
    let mutable data: [byte] = nil
    (data, err) = os::read_file(filepath::join(dir, "trim.txt"))
    if err != nil {
        t.common.fatal(err)
    }
    check_time(fmt::sprintf("%x-a", dummy_id(2)), START)
    now = START + 80000
    {
        let err = c.trim()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = c.get(id)
        if err != nil {
            t.common.fatal(err)
        }
    }
    c.output_file(entry.output_id)
    let mutable data2: [byte] = nil
    (data2, err) = os::read_file(filepath::join(dir, "trim.txt"))
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(data, data2) {
        t.common.fatalf("second trim did work: %q -> %q", data, data2)
    }
    now += 5 * 86400
    check_time(fmt::sprintf("%x-a", dummy_id(2)), START)
    {
        let err = c.trim()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = c.get(id)
        if err != nil {
            t.common.fatal(err)
        }
    }
    c.output_file(entry.output_id)
    let mtime3 = now
    {
        let (_, err) = c.get(dummy_id(2))
        if err == nil {
            t.common.fatalf("Trim did not remove dummyID(2)")
        }
    }
    now += 5 * 86400
    {
        let err = c.trim()
        if err != nil {
            t.common.fatal(err)
        }
    }
    check_time(fmt::sprintf("%x-a", id), mtime3)
    check_time(fmt::sprintf("%x-d", entry.output_id), mtime3)
    now += 86400 / 2
    {
        let err = c.trim()
        if err != nil {
            t.common.fatal(err)
        }
    }
    check_time(fmt::sprintf("%x-a", id), mtime3)
    check_time(fmt::sprintf("%x-d", entry.output_id), mtime3)
    now += 86400 / 2 + 1
    {
        let err = c.trim()
        if err != nil {
            t.common.fatal(err)
        }
    }
    {
        let (_, err) = c.get(dummy_id(1))
        if err == nil {
            t.common.fatal("Trim did not remove dummyID(1)")
        }
    }
}
