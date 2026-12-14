// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !faketime

// Translated from go1.27.5 src/syscall/time_nofake.go
module syscall

const FAKETIME = false

function faketime_write(fd: integer, p: [byte]) -> integer {
    panic("not implemented")
}
