// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/embed/internal/embedtest/embed_test.go
module embedtest

import embed
import io
import reflect
import slices
import testing
import testing.fstest
import io.fs

//go:embed testdata/h*.txt
//go:embed c*.txt testdata/g*.txt
let mutable global = embed::FS {}

//go:embed c*txt
let mutable concurrency: string = ""

//go:embed testdata/g*.txt
let mutable glass: [byte] = nil

function test_files(mutable t: &testing::T, f: embed::FS, name: string, data: string) {
    t.common.helper()
    let (d, err) = f.read_file(name)
    if err != nil {
        t.common.error(err)
        return
    }
    if d as string != data {
        t.common.errorf("read %v = %q, want %q", name, d, data)
    }
}

function test_string(mutable t: &testing::T, s: string, name: string, data: string) {
    t.common.helper()
    if s != data {
        t.common.errorf("%v = %q, want %q", name, s, data)
    }
}

function test_dir_inner(mutable t: &testing::T, f: embed::FS, name: string, expect: [string]...) {
    t.common.helper()
    let (dirs, err) = f.read_dir(name)
    if err != nil {
        t.common.error(err)
        return
    }
    let mutable names: [string] = nil
    for d in dirs {
        let mutable name = d.name()
        if d.is_dir() {
            name += "/"
        }
        names = names.appending(name)
    }
    if not slices::equal(names, expect) {
        t.common.errorf("readdir %v = %v, want %v", name, names, expect)
    }
}

export function test_global(mutable t: &testing::T) {
    test_files(t, global, "concurrency.txt", "Concurrency is not parallelism.\n")
    test_files(t, global, "testdata/hello.txt", "hello, world\n")
    test_files(t, global, "testdata/glass.txt", "I can eat glass and it doesn't hurt me.\n")
    {
        let err = fstest::test_fs(global, "concurrency.txt", "testdata/hello.txt")
        if err != nil {
            t.common.fatal(err)
        }
    }
    test_string(t, concurrency, "concurrency", "Concurrency is not parallelism.\n")
    test_string(t, glass as string, "glass", "I can eat glass and it doesn't hurt me.\n")
}

//go:embed testdata
let mutable test_dir_all = embed::FS {}

export function test_dir(t: &testing::T) {
    let all = test_dir_all
    test_files(t, all, "testdata/hello.txt", "hello, world\n")
    test_files(t, all, "testdata/i/i18n.txt", "internationalization\n")
    test_files(t, all, "testdata/i/j/k/k8s.txt", "kubernetes\n")
    test_files(t, all, "testdata/ken.txt", "If a program is too slow, it must have a loop.\n")
    test_dir_inner(t, all, ".", "testdata/")
    test_dir_inner(t, all, "testdata/i", "i18n.txt", "j/")
    test_dir_inner(t, all, "testdata/i/j", "k/")
    test_dir_inner(t, all, "testdata/i/j/k", "k8s.txt")
}

//go:embed testdata
let mutable test_hidden_dir = embed::FS {}

//go:embed testdata/*
let mutable test_hidden_star = embed::FS {}

export function test_hidden(mutable t: &testing::T) {
    let dir = test_hidden_dir
    let star = test_hidden_star
    t.common.logf("//go:embed testdata")
    test_dir_inner(t, dir, "testdata", "-not-hidden/", "ascii.txt", "glass.txt", "hello.txt", "i/", "ken.txt")
    t.common.logf("//go:embed testdata/*")
    test_dir_inner(t, star, "testdata", "-not-hidden/", ".hidden/", "_hidden/", "ascii.txt", "glass.txt", "hello.txt", "i/", "ken.txt")
    test_dir_inner(t, star, "testdata/.hidden", "fortune.txt", "more/")
}

export function test_uninitialized(mutable t: &testing::T) {
    let uninitialized = embed::FS {}
    test_dir_inner(t, uninitialized, ".")
    let (f, mutable err) = uninitialized.open(".")
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable fi: fs::FileInfo = nil
    (fi, err) = f.stat()
    if err != nil {
        t.common.fatal(err)
    }
    if not fi.is_dir() {
        t.common.errorf("in uninitialized embed.FS, . is not a directory")
    }
}

//go:embed "testdata/hello.txt"
let mutable hello_t: [T] = nil

//go:embed "testdata/hello.txt"
let mutable hello_uint8: [uint8] = nil

//go:embed "testdata/hello.txt"
let mutable hello_e_uint8: [EmbedUint8] = nil

//go:embed "testdata/hello.txt"
let mutable hello_bytes: EmbedBytes = nil

//go:embed "testdata/hello.txt"
let mutable hello_string: EmbedString = ""

export type T = byte

export type EmbedUint8 = uint8

export type EmbedBytes = [byte]

export type EmbedString = string

// golang.org/issue/47735
export function test_aliases(mutable t: &testing::T) {
    let all = test_dir_all
    let (want, e) = all.read_file("testdata/hello.txt")
    if e != nil {
        t.common.fatal("ReadFile:", e)
    }
    let check = function(g: any) {
        let got = reflect::value_of(g)
        {
            let mutable i = 0
            while i < got.len() {
                if got.index(i).uint() as byte != want[i] {
                    t.common.fatalf("got %v want %v", got.bytes(), want)
                }
                i += 1
            }
        }
    }
    check(hello_t)
    check(hello_uint8)
    check(hello_e_uint8)
    check(hello_bytes)
    check(hello_string)
}

export function test_offset(mutable t: &testing::T) {
    let (file, mutable err) = test_dir_all.open("testdata/hello.txt")
    if err != nil {
        t.common.fatal("Open:", err)
    }
    let mutable want = "hello, world\n"
    let mutable got = ([byte])::with_length(want.length())
    let mutable n: integer = 0
    (n, err) = file.read(got)
    if err != nil {
        t.common.fatal("Read:", err)
    }
    if n != want.length() {
        t.common.fatal("Read:", n)
    }
    if got as string != want {
        t.common.fatalf("Read: %q", got)
    }
    let buf: [byte; 1] = ([byte; 1])::zero()
    (n, err) = file.read(buf[..])
    if err != io::eof {
        t.common.fatal("Read:", err)
    }
    if n != 0 {
        t.common.fatal("Read:", n)
    }
    let seeker = assert_as<io::Seeker>(file)
    let mutable off: int64 = 0
    (off, err) = seeker.seek(0, io::SEEK_CURRENT)
    if err != nil {
        t.common.fatal("Seek:", err)
    }
    if off != want.length() as int64 {
        t.common.fatal("Seek:", off)
    }
    let at = assert_as<io::ReaderAt>(file)
    got = ([byte])::with_length(want.length())
    (n, err) = at.read_at(got, 0)
    if err != nil {
        t.common.fatal("ReadAt:", err)
    }
    if n != want.length() {
        t.common.fatalf("ReadAt: got %d bytes, want %d bytes", n, want.length())
    }
    if got as string != want {
        t.common.fatalf("ReadAt: got %q, want %q", got, want)
    }
    off = 7 as int64
    want = want[off..]
    got = ([byte])::with_length(want.length())
    (n, err) = at.read_at(got, off)
    if err != nil {
        t.common.fatal("ReadAt:", err)
    }
    if n != want.length() {
        t.common.fatalf("ReadAt: got %d bytes, want %d bytes", n, want.length())
    }
    if got as string != want {
        t.common.fatalf("ReadAt: got %q, want %q", got, want)
    }
}
