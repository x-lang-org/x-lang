// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build windows

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/windows/eventlog.go
module windows

export const EVENTLOG_SUCCESS = 0

export const EVENTLOG_ERROR_TYPE = 1

export const EVENTLOG_WARNING_TYPE = 2

export const EVENTLOG_INFORMATION_TYPE = 4

export const EVENTLOG_AUDIT_SUCCESS = 8

export const EVENTLOG_AUDIT_FAILURE = 16
