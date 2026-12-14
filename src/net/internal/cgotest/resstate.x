// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !netgo && cgo && darwin

// Translated from go1.27.5 src/net/internal/cgotest/resstate.go
module cgotest

import "C" as c
import internal.syscall.unix
import unsafe

// This will cause a compile error when the size of
// unix.ResState is too small.
type _ = [byte; unsafe::sizeof(unix::ResState {}) - unsafe::sizeof(c::Struct___res_state {})]
