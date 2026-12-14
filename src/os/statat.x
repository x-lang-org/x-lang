// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !windows

// Translated from go1.27.5 src/os/statat.go
module os

import internal.testlog

function (mutable f: &File).lstatat(name: string) -> (FileInfo, Error) {
    if stathook != nil {
        let (fi, err) = stathook(f, name)
        if fi != nil or err != nil {
            return (fi, err)
        }
    }
    {
        let log = testlog::logger()
        if log != nil {
            log.stat(join_path(f.name(), name))
        }
    }
    return f.lstatat_nolog(name)
}
