// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/readfrom_freebsd_test.go
module os_test

import internal.poll
import os as .
import testing
import unsafe as _

//go:linkname copy_file_tests os.copyFileTests
let copy_file_tests: [CopyFileTestFunc] = [new_copy_file_range_test]

//go:linkname copy_file_hooks os.copyFileHooks
let copy_file_hooks: [CopyFileTestHook] = [hook_copy_file_range]

//go:linkname test_copy_files os.testCopyFiles
function test_copy_files(t: &testing::T, size: int64, limit: int64) {
    test_copy_file_range(t, size, limit)
}

//go:linkname test_copy_file_range os.testCopyFileRange
function test_copy_file_range(t: &testing::T, size: int64, limit: int64) {
    let (dst, src, data, hook, name) = new_copy_file_range_test(t, size)
    test_copy_file_inner(t, dst, src, data, hook, limit, name)
}

//go:linkname new_copy_file_range_test os.newCopyFileRangeTest
// new_copy_file_range_test initializes a new test for copy_file_range.
// It hooks package os' call to poll.CopyFileRange and returns the hook,
// so it can be inspected.
function new_copy_file_range_test(mutable t: &testing::T, size: int64) -> (&File, &File, [byte], &CopyFileHook, string) {
    let mutable dst: &File = nil
    let mutable src: &File = nil
    let mutable data: [byte] = nil
    let mutable hook: &CopyFileHook = nil
    let mutable name: string = ""
    t.helper()
    name = "newCopyFileRangeTest"
    (dst, src, data) = new_copy_file_test(t, size)
    (hook, _) = hook_copy_file_range(t)
    return (dst, src, data, hook, name)
}

//go:linkname hook_copy_file_range os.hookCopyFileRange
function hook_copy_file_range(mutable t: &testing::T) -> (&CopyFileHook, string) {
    let mutable hook: &CopyFileHook = nil
    let mutable name: string = ""
    name = "hookCopyFileRange"
    hook = &CopyFileHook {}
    let orig = *poll_copy_file_range_p
    t.cleanup(function() {
        *poll_copy_file_range_p = orig
    })
    *poll_copy_file_range_p = function(dst: &poll::FD, src: &poll::FD, remain: int64) -> (int64, boolean, Error) {
        hook.called = true
        hook.dstfd = dst.sysfd
        hook.srcfd = src.sysfd
        (hook.written, hook.handled, hook.err) = orig(dst, src, remain)
        return (hook.written, hook.handled, hook.err)
    }
    return (hook, name)
}
