// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/trace/traceviewer/fakep.go
module traceviewer

// Special P identifiers:
export const FAKE_P = 1000000

export const TIMER_P = 1000001

export const NETPOLL_P = 1000002

export const SYSCALL_P = 1000003

export const GCP = 1000004

export const PROFILE_P = 1000005
