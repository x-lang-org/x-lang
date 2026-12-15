// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/io/fs/stat_test.x
module fs_test

import fmt
import io.fs as .
import testing
import io.fs as fs_pkg

struct StatOnly {
    export stat_fs: StatFS,
}

export function (self_recv: StatOnly).stat(name: string) -> (fs_pkg::FileInfo, Error) {
    return self_recv.stat_fs.stat(name)
}

export function (StatOnly).open(name: string) -> (File, Error) {
    return (nil, err_not_exist)
}

export function test_stat(mutable t: &testing::T) {
    let check = function(desc: string, info: FileInfo, err: Error) {
        t.helper()
        if err != nil or info == nil or info.mode() != 0o456 {
            let mutable info_str = "<nil>"
            if info != nil {
                info_str = fmt::sprintf("FileInfo(Mode: %#o)", info.mode())
            }
            t.fatalf("Stat(%s) = %v, %v, want Mode:0456, nil", desc, info_str, err)
        }
    }
    let (mutable info, mutable err) = stat(StatOnly { stat_fs: test_fsys }, "hello.txt")
    check("statOnly", info, err)
    (info, err) = stat(OpenOnly { fs: test_fsys }, "hello.txt")
    check("openOnly", info, err)
}
