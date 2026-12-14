// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/io/ioutil/ioutil_test.go
module ioutil_test

import bytes
import io.ioutil as .
import os
import path.filepath
import runtime
import testing
import io.fs

function check_size(mutable t: &testing::T, path: string, size: int64) {
    let (dir, err) = os::stat(path)
    if err != nil {
        t.common.fatalf("Stat %q (looking for size %d): %s", path, size, err)
    }
    if dir.size() != size {
        t.common.errorf("Stat %q: size %d want %d", path, dir.size(), size)
    }
}

export function test_read_file(mutable t: &testing::T) {
    let mutable filename = "rumpelstilzchen"
    let (mutable contents, mutable err) = read_file(filename)
    if err == nil {
        t.common.fatalf("ReadFile %s: error expected, none found", filename)
    }
    filename = "ioutil_test.go"
    (contents, err) = read_file(filename)
    if err != nil {
        t.common.fatalf("ReadFile %s: %v", filename, err)
    }
    check_size(t, filename, contents.length() as int64)
}

export function test_write_file(mutable t: &testing::T) {
    let (mutable f, mutable err) = temp_file("", "ioutil-test")
    if err != nil {
        t.common.fatal(err)
    }
    let filename = f.name()
    let data = "Programming today is a race between software engineers striving to " + "build bigger and better idiot-proof programs, and the Universe trying " + "to produce bigger and better idiots. So far, the Universe is winning."
    {
        let err = write_file(filename, data as [byte], 0o644)
        if err != nil {
            t.common.fatalf("WriteFile %s: %v", filename, err)
        }
    }
    let mutable contents: [byte] = nil
    (contents, err) = read_file(filename)
    if err != nil {
        t.common.fatalf("ReadFile %s: %v", filename, err)
    }
    if contents as string != data {
        t.common.fatalf("contents = %q\nexpected = %q", contents as string, data)
    }
    f.close()
    os::remove(filename)
}

export function test_read_only_write_file(mutable t: &testing::T) {
    if os::getuid() == 0 {
        t.common.skipf("Root can write to read-only files anyway, so skip the read-only test.")
    }
    if runtime::GOOS == "wasip1" {
        t.common.skip("file permissions are not supported by wasip1")
    }
    let (temp_dir, mutable err) = temp_dir("", t.common.name())
    if err != nil {
        t.common.fatalf("TempDir %s: %v", t.common.name(), err)
    }
    defer os::remove_all(temp_dir)
    let filename = filepath::join(temp_dir, "blurp.txt")
    let shmorp = "shmorp" as [byte]
    let florp = "florp" as [byte]
    err = write_file(filename, shmorp, 0o444)
    if err != nil {
        t.common.fatalf("WriteFile %s: %v", filename, err)
    }
    err = write_file(filename, florp, 0o444)
    if err == nil {
        t.common.fatalf("Expected an error when writing to read-only file %s", filename)
    }
    let mutable got: [byte] = nil
    (got, err) = read_file(filename)
    if err != nil {
        t.common.fatalf("ReadFile %s: %v", filename, err)
    }
    if not bytes::equal(got, shmorp) {
        t.common.fatalf("want %s, got %s", shmorp, got)
    }
}

export function test_read_dir(mutable t: &testing::T) {
    let mutable dirname = "rumpelstilzchen"
    let (_, mutable err) = read_dir(dirname)
    if err == nil {
        t.common.fatalf("ReadDir %s: error expected, none found", dirname)
    }
    dirname = ".."
    let mutable list: [fs::FileInfo] = nil
    (list, err) = read_dir(dirname)
    if err != nil {
        t.common.fatalf("ReadDir %s: %v", dirname, err)
    }
    let mutable found_file = false
    let mutable found_sub_dir = false
    for dir in list {
        when {
            not dir.is_dir() and dir.name() == "io_test.go" => {
                found_file = true
            }
            dir.is_dir() and dir.name() == "ioutil" => {
                found_sub_dir = true
            }
        }
    }
    if not found_file {
        t.common.fatalf("ReadDir %s: io_test.go file not found", dirname)
    }
    if not found_sub_dir {
        t.common.fatalf("ReadDir %s: ioutil directory not found", dirname)
    }
}
