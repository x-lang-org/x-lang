// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin && !ios

// X 0.0.2 — src/cmd/vendor/golang.org/x/sys/unix/ptrace_darwin.x
module unix

function ptrace(request: integer, pid: integer, addr: uintptr, data: uintptr) -> Error {
    return ptrace1(request, pid, addr, data)
}
