// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build unix

// Translated from go1.27.5 src/syscall/dirent_test.go
module syscall_test

import bytes
import fmt
import os
import path.filepath
import runtime
import slices
import strconv
import strings
import syscall
import testing
import unsafe

export function test_dirent(mutable t: &testing::T) {
    const DIRENT_BUF_SIZE = 2048
    const FILENAME_MIN_SIZE = 11
    let d = t.common.temp_dir()
    t.common.logf("tmpdir: %s", d)
    for (i, c) in "0123456789" as [byte] {
        let name = bytes::repeat([c], FILENAME_MIN_SIZE + i) as string
        let err = os::write_file(filepath::join(d, name), nil, 0o644)
        if err != nil {
            t.common.fatalf("writefile: %v", err)
        }
    }
    let mutable names = ([string])::with_capacity(10)
    let (fd, err) = syscall::open(d, syscall::O_RDONLY, 0)
    if err != nil {
        t.common.fatalf("syscall.open: %v", err)
    }
    defer syscall::close(fd)
    let mutable buf = bytes::repeat([0xCD], DIRENT_BUF_SIZE)
    loop {
        let (n, err) = syscall::read_dirent(fd, buf)
        if err == syscall::EINVAL {
            t.common.logf("ReadDirent: %v; retrying with larger buffer", err)
            buf = bytes::repeat([0xCD], buf.length() * 2)
            continue
        }
        if err != nil {
            t.common.fatalf("syscall.readdir: %v", err)
        }
        t.common.logf("ReadDirent: read %d bytes", n)
        if n == 0 {
            break
        }
        let mutable consumed: integer = 0
        let mutable count: integer = 0
        (consumed, count, names) = syscall::parse_dirent(buf[..<n], -1, names)
        t.common.logf("ParseDirent: %d new name(s)", count)
        if consumed != n {
            t.common.fatalf("ParseDirent: consumed %d bytes; expected %d", consumed, n)
        }
    }
    slices::sort(names)
    t.common.logf("names: %q", names)
    if names.length() != 10 {
        t.common.errorf("got %d names; expected 10", names.length())
    }
    for (i, name) in names {
        let (ord, err) = strconv::atoi(name[..<1])
        if err != nil {
            t.common.fatalf("names[%d] is non-integer %q: %v", i, names[i], err)
        }
        {
            let expected = strings::repeat(name[..<1], FILENAME_MIN_SIZE + ord)
            if name != expected {
                t.common.errorf("names[%d] is %q (len %d); expected %q (len %d)", i, name, name.length(), expected, expected.length())
            }
        }
    }
}

export function test_dirent_repeat(mutable t: &testing::T) {
    const N = 100
    let mutable size = N * unsafe::offsetof(syscall::Dirent {}.name) / 4
    if runtime::GOOS == "freebsd" or runtime::GOOS == "netbsd" {
        if size < 1024 {
            size = 1024
        }
    }
    let d = t.common.temp_dir()
    let mutable files: [string] = nil
    {
        let mutable i = 0
        while i < N {
            files = files.appending(fmt::sprintf("file%d", i))
            i += 1
        }
    }
    for file in files {
        let err = os::write_file(filepath::join(d, file), "contents" as [byte], 0o644)
        if err != nil {
            t.common.fatalf("writefile: %v", err)
        }
    }
    let (fd, err) = syscall::open(d, syscall::O_RDONLY, 0)
    if err != nil {
        t.common.fatalf("syscall.open: %v", err)
    }
    defer syscall::close(fd)
    let mutable files2: [string] = nil
    loop {
        let mutable buf = ([byte])::with_length(size)
        let (n, err) = syscall::read_dirent(fd, buf)
        if err != nil {
            t.common.fatalf("syscall.readdir: %v", err)
        }
        if n == 0 {
            break
        }
        buf = buf[..<n]
        while buf.length() > 0 {
            let mutable consumed: integer = 0
            (consumed, _, files2) = syscall::parse_dirent(buf, -1, files2)
            buf = buf[consumed..]
        }
    }
    slices::sort(files)
    slices::sort(files2)
    if not slices::equal(files, files2) {
        t.common.errorf("bad file list: want\n%q\ngot\n%q", files, files2)
    }
}
