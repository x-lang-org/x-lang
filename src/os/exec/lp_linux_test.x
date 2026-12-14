// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/os/exec/lp_linux_test.go
module exec_test

import errors
import internal.syscall.unix
import internal.testenv
import os
import os.exec
import path.filepath
import syscall
import testing

export function test_find_executable_vs_noexec(mutable t: &testing::T) {
    t.parallel()
    if not unix::kernel_version_ge(5, 8) {
        t.common.skip("requires Linux kernel v5.8 with faccessat2(2) syscall")
    }
    let tmp = t.common.temp_dir()
    let mutable err = syscall::mount("tmpfs", tmp, "tmpfs", 0, "")
    if testenv::syscall_is_not_supported(err) {
        t.common.skipf("requires ability to mount tmpfs (%v)", err)
    } else if err != nil {
        t.common.fatalf("mount %s failed: %v", tmp, err)
    }
    t.common.cleanup(function() {
        {
            let err = syscall::unmount(tmp, 0)
            if err != nil {
                t.common.error(err)
            }
        }
    })
    let path = filepath::join(tmp, "program")
    err = os::write_file(path, "#!/bin/sh\necho 123\n" as [byte], 0o755)
    if err != nil {
        t.common.fatal(err)
    }
    (_, err) = exec::look_path(path)
    if err != nil {
        t.common.fatalf("LookPath: got %v, want nil", err)
    }
    loop {
        err = exec::command(path).run()
        if err == nil {
            break
        }
        if errors::is(err, syscall::ETXTBSY) {
        } else {
            t.common.fatalf("exec: got %v, want nil", err)
        }
    }
    err = syscall::mount("", tmp, "", syscall::MS_REMOUNT | syscall::MS_NOEXEC, "")
    if testenv::syscall_is_not_supported(err) {
        t.common.skipf("requires ability to re-mount tmpfs (%v)", err)
    } else if err != nil {
        t.common.fatalf("remount %s with noexec failed: %v", tmp, err)
    }
    {
        let err = exec::command(path).run()
        if err == nil {
            t.common.fatal("exec on noexec filesystem: got nil, want error")
        }
    }
    (_, err) = exec::look_path(path)
    if err == nil {
        t.common.fatalf("LookPath: got nil, want error")
    }
}
