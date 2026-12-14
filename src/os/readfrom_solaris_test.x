// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/readfrom_solaris_test.go
module os_test

import internal.poll
import os as .
import testing
import unsafe as _

//go:linkname copy_file_tests os.copyFileTests
let copy_file_tests: [CopyFileTestFunc] = [new_sendfile_test]

//go:linkname copy_file_hooks os.copyFileHooks
let copy_file_hooks: [CopyFileTestHook] = [hook_send_file]

//go:linkname test_copy_files os.testCopyFiles
function test_copy_files(t: &testing::T, size: int64, limit: int64) {
    test_sendfile(t, size, limit)
}

//go:linkname test_sendfile os.testSendfile
function test_sendfile(t: &testing::T, size: int64, limit: int64) {
    let (dst, src, data, hook, name) = new_sendfile_test(t, size)
    test_copy_file_inner(t, dst, src, data, hook, limit, name)
}

//go:linkname new_sendfile_test os.newSendfileTest
// newSendFileTest initializes a new test for sendfile over copy_file_range.
// It hooks package os' call to poll.SendFile and returns the hook,
// so it can be inspected.
function new_sendfile_test(mutable t: &testing::T, size: int64) -> (&File, &File, [byte], &CopyFileHook, string) {
    let mutable dst: &File = nil
    let mutable src: &File = nil
    let mutable data: [byte] = nil
    let mutable hook: &CopyFileHook = nil
    let mutable name: string = ""
    t.helper()
    name = "newSendfileTest"
    (dst, src, data) = new_copy_file_test(t, size)
    (hook, _) = hook_send_file(t)
    return (dst, src, data, hook, name)
}

//go:linkname hook_send_file os.hookSendFile
function hook_send_file(t: &testing::T) -> (&CopyFileHook, string) {
    return (hook_send_file_tb(t), "hookSendFile")
}

//go:linkname hook_send_file_tb os.hookSendFileTB
function hook_send_file_tb(tb: testing::TB) -> &CopyFileHook {
    let mutable hook = &CopyFileHook {}
    let orig = poll::test_hook_did_send_file
    tb.cleanup(function() {
        poll::test_hook_did_send_file = orig
    })
    poll::test_hook_did_send_file = function(dst_fd: &poll::FD, src: uintptr, written: int64, err: Error, handled: boolean) {
        hook.called = true
        hook.dstfd = dst_fd.sysfd
        hook.srcfd = src as integer
        hook.written = written
        hook.err = err
        hook.handled = handled
    }
    return hook
}
