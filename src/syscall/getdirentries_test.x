// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/syscall/getdirentries_test.go
module syscall_test

import fmt
import internal.testenv
import os
import path.filepath
import slices
import syscall
import testing
import unsafe

//go:linkname test_getdirentries syscall.TestGetdirentries
export function test_getdirentries(mutable t: &testing::T) {
    for count in [10, 1000] {
        t.run(fmt::sprintf("n=%d", count), function(t: &testing::T) {
            test_getdirentries_inner(t, count)
        })
    }
}

//go:linkname test_getdirentries_inner syscall.testGetdirentries
function test_getdirentries_inner(mutable t: &testing::T, count: integer) {
    if count > 100 and testing::short() and testenv::builder() == "" {
        t.skip("skipping in -short mode")
    }
    let d = t.temp_dir()
    let mutable names: [string] = nil
    {
        let mutable i = 0
        while i < count {
            names = names.appending(fmt::sprintf("file%03d", i))
            i += 1
        }
    }
    for name in names {
        let err = os::write_file(filepath::join(d, name), "data" as [byte], 0)
        if err != nil {
            t.fatalf("WriteFile: %v", err)
        }
    }
    let mutable names2: [string] = nil
    let (fd, err) = syscall::open(d, syscall::O_RDONLY, 0)
    if err != nil {
        t.fatalf("Open: %v", err)
    }
    defer syscall::close(fd)
    let mutable base: uintptr = 0
    let buf: [byte; 2048] = ([byte; 2048])::zero()
    loop {
        let (n, err) = syscall::getdirentries(fd, buf[..], &base)
        if err != nil {
            t.fatalf("Getdirentries: %v", err)
        }
        if n == 0 {
            break
        }
        let mutable data = buf[..<n]
        while data.length() > 0 {
            let mutable dirent = syscall::Dirent {}
            ((&dirent) as unsafe::Pointer as &[byte; unsafe::sizeof(dirent)])[..].copy_from(data)
            data = data[dirent.reclen..]
            let mutable name = ([byte])::with_length(dirent.namlen)
            {
                let mutable i = 0
                while i < dirent.namlen as integer {
                    name[i] = dirent.name[i] as byte
                    i += 1
                }
            }
            names2 = names2.appending(name as string)
        }
    }
    names = names.appending_all([".", ".."])
    slices::sort(names)
    slices::sort(names2)
    if not slices::equal(names, names2) {
        t.errorf("names don't match\n names: %q\nnames2: %q", names, names2)
    }
}
