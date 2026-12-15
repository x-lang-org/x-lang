// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/os/read_test.x
module os_test

import bytes
import errors
import os as .
import path.filepath
import runtime
import syscall
import testing

function check_named_size(mutable t: &testing::T, path: string, size: int64) {
    let (dir, err) = stat(path)
    if err != nil {
        t.fatalf("Stat %q (looking for size %d): %s", path, size, err)
    }
    if dir.size() != size {
        t.errorf("Stat %q: size %d want %d", path, dir.size(), size)
    }
}

export function test_read_file(mutable t: &testing::T) {
    t.parallel()
    let mutable filename = "rumpelstilzchen"
    let (mutable contents, mutable err) = read_file(filename)
    if err == nil {
        t.fatalf("ReadFile %s: error expected, none found", filename)
    }
    filename = "read_test.x"
    (contents, err) = read_file(filename)
    if err != nil {
        t.fatalf("ReadFile %s: %v", filename, err)
    }
    check_named_size(t, filename, contents.length() as int64)
}

export function test_write_file(mutable t: &testing::T) {
    t.parallel()
    let (mutable f, mutable err) = create_temp("", "os-test")
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    defer remove(f.name())
    let msg = "Programming today is a race between software engineers striving to " + "build bigger and better idiot-proof programs, and the Universe trying " + "to produce bigger and better idiots. So far, the Universe is winning."
    {
        let err = write_file(f.name(), msg as [byte], 0o644)
        if err != nil {
            t.fatalf("WriteFile %s: %v", f.name(), err)
        }
    }
    let (data, _re_0_1) = read_file(f.name())
    err = _re_0_1
    if err != nil {
        t.fatalf("ReadFile %s: %v", f.name(), err)
    }
    if data as string != msg {
        t.fatalf("ReadFile: wrong data:\nhave %q\nwant %q", data as string, msg)
    }
}

export function test_read_only_write_file(mutable t: &testing::T) {
    if getuid() == 0 {
        t.skipf("Root can write to read-only files anyway, so skip the read-only test.")
    }
    if runtime::GOOS == "wasip1" {
        t.skip("no support for file permissions on " + runtime::GOOS)
    }
    t.parallel()
    let filename = filepath::join(t.temp_dir(), "blurp.txt")
    let shmorp = "shmorp" as [byte]
    let florp = "florp" as [byte]
    let mutable err = write_file(filename, shmorp, 0o444)
    if err != nil {
        t.fatalf("WriteFile %s: %v", filename, err)
    }
    err = write_file(filename, florp, 0o444)
    if err == nil {
        t.fatalf("Expected an error when writing to read-only file %s", filename)
    }
    let (got, _re_1_1) = read_file(filename)
    err = _re_1_1
    if err != nil {
        t.fatalf("ReadFile %s: %v", filename, err)
    }
    if not bytes::equal(got, shmorp) {
        t.fatalf("want %s, got %s", shmorp, got)
    }
}

export function test_read_dir(mutable t: &testing::T) {
    t.parallel()
    let mutable dirname = "rumpelstilzchen"
    {
        let (_, err) = read_dir(dirname)
        if err == nil {
            t.fatalf("ReadDir %s: error expected, none found", dirname)
        }
    }
    let filename = filepath::join(t.temp_dir(), "foo")
    let (mutable f, mutable err) = create(filename)
    if err != nil {
        t.fatal(err)
    }
    f.close()
    {
        let (list, err) = read_dir(filename)
        if list != nil or not errors::is(err, syscall::ENOTDIR) {
            t.fatalf("ReadDir %s: (nil, ENOTDIR) expected, got (%v, %v)", filename, list, err)
        }
    }
    dirname = "."
    let (list, _re_2_1) = read_dir(dirname)
    err = _re_2_1
    if err != nil {
        t.fatalf("ReadDir %s: %v", dirname, err)
    }
    let mutable found_file = false
    let mutable found_sub_dir = false
    for dir in list {
        when {
            not dir.is_dir() and dir.name() == "read_test.x" => {
                found_file = true
            }
            dir.is_dir() and dir.name() == "exec" => {
                found_sub_dir = true
            }
        }
    }
    if not found_file {
        t.fatalf("ReadDir %s: read_test.x file not found", dirname)
    }
    if not found_sub_dir {
        t.fatalf("ReadDir %s: exec directory not found", dirname)
    }
}

export function test_read_dir_fd(mutable t: &testing::T) {
    let mutable dir = "/dev/fd"
    if runtime::GOOS == "plan9" {
        dir = "#f"
    }
    {
        let (_, err) = stat(dir)
        if err != nil {
            t.skipf("skipping on %s: %v", runtime::GOOS, err)
        }
    }
    let (_, err) = read_dir(dir)
    if err != nil {
        t.fatal(err)
    }
}
