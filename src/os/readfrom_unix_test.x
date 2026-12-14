// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build freebsd || linux || solaris

// Translated from go1.27.5 src/os/readfrom_unix_test.go
module os_test

import bytes
import io
import math.rand
import os as .
import runtime
import strconv
import strings
import syscall
import testing
import time

type CopyFileTestFunc = (&testing::T, int64) -> (&File, &File, [byte], &CopyFileHook, string)

type CopyFileTestHook = (&testing::T) -> (&CopyFileHook, string)

export function test_copy_file(mutable t: &testing::T) {
    let sizes = [1, 42, 1025, syscall::getpagesize() + 1, 32769]
    t.run("Basic", function(mutable t: &testing::T) {
        for size in sizes {
            t.run(strconv::itoa(size), function(t: &testing::T) {
                test_copy_files(t, size as int64, -1)
            })
        }
    })
    t.run("Limited", function(mutable t: &testing::T) {
        t.run("OneLess", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_copy_files(t, size as int64, (size as int64) - 1)
                })
            }
        })
        t.run("Half", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_copy_files(t, size as int64, (size as int64) / 2)
                })
            }
        })
        t.run("More", function(mutable t: &testing::T) {
            for size in sizes {
                t.run(strconv::itoa(size), function(t: &testing::T) {
                    test_copy_files(t, size as int64, (size as int64) + 7)
                })
            }
        })
    })
    t.run("DoesntTryInAppendMode", function(mutable t: &testing::T) {
        for new_test in copy_file_tests {
            let (mutable dst, src, data, hook, test_name) = new_test(t, 42)
            let (mutable dst2, err) = open_file(dst.name(), O_RDWR | O_APPEND, 0o755)
            if err != nil {
                t.common.fatalf("%s: %v", test_name, err)
            }
            defer dst2.close()
            {
                let (_, err) = io::copy(dst2, src)
                if err != nil {
                    t.common.fatalf("%s: %v", test_name, err)
                }
            }
            when runtime::GOOS is {
                "illumos" | "solaris" => {
                    if not hook.called {
                        t.common.fatalf("%s: should have called the hook even with destination in O_APPEND mode", test_name)
                    }
                }
                _ => {
                    if hook.called {
                        t.common.fatalf("%s: hook shouldn't be called with destination in O_APPEND mode", test_name)
                    }
                }
            }
            must_seek_start(t, dst2)
            must_contain_data(t, dst2, data)
        }
    })
    t.run("CopyFileItself", function(mutable t: &testing::T) {
        for hook_func in copy_file_hooks {
            let (hook, test_name) = hook_func(t)
            let (mutable f, mutable err) = create_temp("", "file-readfrom-itself-test")
            if err != nil {
                t.common.fatalf("%s: failed to create tmp file: %v", test_name, err)
            }
            t.common.cleanup(function() {
                f.close()
                remove(f.name())
            })
            let data = "hello world!" as [byte]
            {
                let (_, err) = f.write(data)
                if err != nil {
                    t.common.fatalf("%s: failed to create and feed the file: %v", test_name, err)
                }
            }
            {
                let err = f.sync()
                if err != nil {
                    t.common.fatalf("%s: failed to save the file: %v", test_name, err)
                }
            }
            {
                let (_, err) = f.seek(0, io::SEEK_START)
                if err != nil {
                    t.common.fatalf("%s: failed to rewind the file: %v", test_name, err)
                }
            }
            {
                let (_, err) = io::copy(f, f)
                if err != nil {
                    t.common.fatalf("%s: failed to read from the file: %v", test_name, err)
                }
            }
            if hook.written != 0 or hook.handled or hook.err != nil {
                t.common.fatalf("%s: File.readFrom is expected not to use any zero-copy techniques when copying itself." + "got hook.written=%d, hook.handled=%t, hook.err=%v; expected hook.written=0, hook.handled=false, hook.err=nil", test_name, hook.written, hook.handled, hook.err)
            }
            when test_name is {
                "hookCopyFileRange" => {
                    if not hook.called {
                        t.common.fatalf("%s: should have called the hook", test_name)
                    }
                }
                "hookSendFile" | "hookSendFileOverCopyFileRange" => {
                    if hook.called {
                        t.common.fatalf("%s: shouldn't have called the hook", test_name)
                    }
                }
                _ => {
                    t.common.fatalf("%s: unexpected test", test_name)
                }
            }
            {
                let (_, err) = f.seek(0, io::SEEK_START)
                if err != nil {
                    t.common.fatalf("%s: failed to rewind the file: %v", test_name, err)
                }
            }
            let mutable data2: [byte] = nil
            (data2, err) = io::read_all(f)
            if err != nil {
                t.common.fatalf("%s: failed to read from the file: %v", test_name, err)
            }
            {
                let s = strings::repeat(data as string, 2)
                if s != data2 as string {
                    t.common.fatalf("%s: file contained %s, expected %s", test_name, data2, s)
                }
            }
        }
    })
    t.run("NotRegular", function(mutable t: &testing::T) {
        t.run("BothPipes", function(mutable t: &testing::T) {
            for hook_func in copy_file_hooks {
                let (hook, test_name) = hook_func(t)
                let (mutable pr1, mutable pw1, mutable err) = pipe()
                if err != nil {
                    t.common.fatalf("%s: %v", test_name, err)
                }
                defer pr1.close()
                defer pw1.close()
                let mutable pr2: &os::File = nil
                let mutable pw2: &os::File = nil
                (pr2, pw2, err) = pipe()
                if err != nil {
                    t.common.fatalf("%s: %v", test_name, err)
                }
                defer pr2.close()
                defer pw2.close()
                let data = "hello" as [byte]
                {
                    let (_, err) = pw1.write(data)
                    if err != nil {
                        t.common.fatalf("%s: %v", test_name, err)
                    }
                }
                pw1.close()
                let mutable n: int64 = 0
                (n, err) = io::copy(pw2, pr1)
                if err != nil {
                    t.common.fatalf("%s: %v", test_name, err)
                }
                if n != data.length() as int64 {
                    t.common.fatalf("%s: transferred %d, want %d", test_name, n, data.length())
                }
                when runtime::GOOS is {
                    "illumos" | "solaris" => {
                        if hook.called {
                            t.common.fatalf("%s: shouldn't have called the hook with a source or a destination of pipe", test_name)
                        }
                    }
                    _ => {
                        if not hook.called {
                            t.common.fatalf("%s: should have called the hook with both source and destination of pipe", test_name)
                        }
                    }
                }
                pw2.close()
                must_contain_data(t, pr2, data)
            }
        })
        t.run("DstPipe", function(mutable t: &testing::T) {
            for new_test in copy_file_tests {
                let (mutable dst, src, data, hook, test_name) = new_test(t, 255)
                dst.close()
                let (mutable pr, mutable pw, mutable err) = pipe()
                if err != nil {
                    t.common.fatalf("%s: %v", test_name, err)
                }
                defer pr.close()
                defer pw.close()
                let mutable n: int64 = 0
                (n, err) = io::copy(pw, src)
                if err != nil {
                    t.common.fatalf("%s: %v", test_name, err)
                }
                if n != data.length() as int64 {
                    t.common.fatalf("%s: transferred %d, want %d", test_name, n, data.length())
                }
                when runtime::GOOS is {
                    "illumos" => {
                        if hook.called {
                            t.common.fatalf("%s: shouldn't have called the hook with a destination of pipe", test_name)
                        }
                    }
                    _ => {
                        if not hook.called {
                            t.common.fatalf("%s: should have called the hook with a destination of pipe", test_name)
                        }
                    }
                }
                pw.close()
                must_contain_data(t, pr, data)
            }
        })
        t.run("SrcPipe", function(mutable t: &testing::T) {
            for new_test in copy_file_tests {
                let (dst, mutable src, data, hook, test_name) = new_test(t, 255)
                src.close()
                let (mutable pr, mutable pw, mutable err) = pipe()
                if err != nil {
                    t.common.fatalf("%s: %v", test_name, err)
                }
                defer pr.close()
                defer pw.close()
                {
                    let (_, err) = pw.write(data)
                    if err != nil {
                        t.common.fatalf("%s: %v", test_name, err)
                    }
                }
                pw.close()
                let mutable n: int64 = 0
                (n, err) = io::copy(dst, pr)
                if err != nil {
                    t.common.fatalf("%s: %v", test_name, err)
                }
                if n != data.length() as int64 {
                    t.common.fatalf("%s: transferred %d, want %d", test_name, n, data.length())
                }
                when runtime::GOOS is {
                    "illumos" | "solaris" => {
                        if hook.called {
                            t.common.fatalf("%s: shouldn't have called the hook with a source of pipe", test_name)
                        }
                    }
                    _ => {
                        if not hook.called {
                            t.common.fatalf("%s: should have called the hook with a source of pipe", test_name)
                        }
                    }
                }
                must_seek_start(t, dst)
                must_contain_data(t, dst, data)
            }
        })
    })
    t.run("Nil", function(mutable t: &testing::T) {
        let mutable nil_file: &File = nil
        let (mutable any_file, err) = create_temp("", "")
        if err != nil {
            t.common.fatal(err)
        }
        defer remove(any_file.name())
        defer any_file.close()
        {
            let (_, err) = io::copy(nil_file, nil_file)
            if err != err_invalid {
                t.common.errorf("io.Copy(nilFile, nilFile) = %v, want %v", err, err_invalid)
            }
        }
        {
            let (_, err) = io::copy(any_file, nil_file)
            if err != err_invalid {
                t.common.errorf("io.Copy(anyFile, nilFile) = %v, want %v", err, err_invalid)
            }
        }
        {
            let (_, err) = io::copy(nil_file, any_file)
            if err != err_invalid {
                t.common.errorf("io.Copy(nilFile, anyFile) = %v, want %v", err, err_invalid)
            }
        }
        {
            let (_, err) = nil_file.read_from(nil_file)
            if err != err_invalid {
                t.common.errorf("nilFile.ReadFrom(nilFile) = %v, want %v", err, err_invalid)
            }
        }
        {
            let (_, err) = any_file.read_from(nil_file)
            if err != err_invalid {
                t.common.errorf("anyFile.ReadFrom(nilFile) = %v, want %v", err, err_invalid)
            }
        }
        {
            let (_, err) = nil_file.read_from(any_file)
            if err != err_invalid {
                t.common.errorf("nilFile.ReadFrom(anyFile) = %v, want %v", err, err_invalid)
            }
        }
    })
}

function test_copy_file_inner(mutable t: &testing::T, mutable dst: &File, mutable src: &File, mutable data: [byte], hook: &CopyFileHook, limit: int64, test_name: string) {
    let mutable realsrc: io::Reader = nil
    let mutable lr: &io::LimitedReader = nil
    if limit >= 0 {
        lr = &io::LimitedReader { n: limit, r: src }
        realsrc = lr
        if limit < data.length() as int64 {
            data = data[..<limit]
        }
    } else {
        realsrc = src
    }
    let (n, mutable err) = io::copy(dst, realsrc)
    if err != nil {
        t.common.fatalf("%s: %v", test_name, err)
    }
    if limit != 0 and not hook.called {
        t.common.fatalf("%s: never called the hook", test_name)
    }
    if hook.called and hook.dstfd != dst.fd() as integer {
        t.common.fatalf("%s: wrong destination file descriptor: got %d, want %d", test_name, hook.dstfd, dst.fd())
    }
    if hook.called and hook.srcfd != src.fd() as integer {
        t.common.fatalf("%s: wrong source file descriptor: got %d, want %d", test_name, hook.srcfd, src.fd())
    }
    let mutable dstoff: int64 = 0
    (dstoff, err) = dst.seek(0, io::SEEK_CURRENT)
    if err != nil {
        t.common.fatalf("%s: %v", test_name, err)
    }
    let mutable srcoff: int64 = 0
    (srcoff, err) = src.seek(0, io::SEEK_CURRENT)
    if err != nil {
        t.common.fatalf("%s: %v", test_name, err)
    }
    if dstoff != srcoff {
        t.common.errorf("%s: offsets differ: dstoff = %d, srcoff = %d", test_name, dstoff, srcoff)
    }
    if dstoff != data.length() as int64 {
        t.common.errorf("%s: dstoff = %d, want %d", test_name, dstoff, data.length())
    }
    if n != data.length() as int64 {
        t.common.errorf("%s: short ReadFrom: wrote %d bytes, want %d", test_name, n, data.length())
    }
    must_seek_start(t, dst)
    must_contain_data(t, dst, data)
    if lr != nil {
        {
            let want = limit - n
            if lr.n != want {
                t.common.fatalf("%s: didn't update limit correctly: got %d, want %d", test_name, lr.n, want)
            }
        }
    }
}

// must_contain_data ensures that the specified file contains exactly the
// specified data.
function must_contain_data(mutable t: &testing::T, mutable f: &File, data: [byte]) {
    t.common.helper()
    let got = ([byte])::with_length(data.length())
    {
        let (_, err) = io::read_full(f, got)
        if err != nil {
            t.common.fatal(err)
        }
    }
    if not bytes::equal(got, data) {
        t.common.fatalf("didn't get the same data back from %s", f.name())
    }
    {
        let (_, err) = f.read(([byte])::with_length(1))
        if err != io::eof {
            t.common.fatalf("not at EOF")
        }
    }
}

function must_seek_start(mutable t: &testing::T, mutable f: &File) {
    {
        let (_, err) = f.seek(0, io::SEEK_START)
        if err != nil {
            t.common.fatal(err)
        }
    }
}

// new_copy_file_test initializes a new test for copying data between files.
// It creates source and destination files, and populates the source file
// with random data of the specified size, then rewind it, so it can be
// consumed by copy_file_range(2) or sendfile(2).
function new_copy_file_test(mutable t: &testing::T, size: int64) -> (&File, &File, [byte]) {
    let mutable dst: &File = nil
    let mutable src: &File = nil
    let mutable data: [byte] = nil
    (src, data) = create_temp_file(t, "test-copy-file-src", size)
    let mutable err: Error = nil
    (dst, err) = create_temp(t.common.temp_dir(), "test-copy-file-dst")
    if err != nil {
        t.common.fatal(err)
    }
    t.common.cleanup(function() {
        dst.close()
    })
    return (dst, src, data)
}

struct CopyFileHook {
    called: boolean,
    dstfd: integer,
    srcfd: integer,
    written: int64,
    handled: boolean,
    err: Error,
}

function create_temp_file(tb: testing::TB, name: string, size: int64) -> (&File, [byte]) {
    let (mutable f, err) = create_temp(tb.temp_dir(), name)
    if err != nil {
        tb.fatalf("failed to create temporary file: %v", err)
    }
    tb.cleanup(function() {
        f.close()
    })
    let rand_seed = time::now().unix()
    tb.logf("random data seed: %d\n", rand_seed)
    let mutable prng = rand::new(rand::new_source(rand_seed))
    let data = ([byte])::with_length(size)
    prng.read(data)
    {
        let (_, err) = f.write(data)
        if err != nil {
            tb.fatalf("failed to create and feed the file: %v", err)
        }
    }
    {
        let err = f.sync()
        if err != nil {
            tb.fatalf("failed to save the file: %v", err)
        }
    }
    {
        let (_, err) = f.seek(0, io::SEEK_START)
        if err != nil {
            tb.fatalf("failed to rewind the file: %v", err)
        }
    }
    return (f, data)
}
