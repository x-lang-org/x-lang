// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package nettrace contains internal hooks for tracing activity in
// the net package. This package is purely internal for use by the
// net/http/httptrace package and has no stable API exposed to end
// users.

// Translated from go1.27.5 src/internal/nettrace/nettrace.go
module nettrace

// TraceKey is a context.Context Value key. Its associated value should
// be a *Trace struct.
export struct TraceKey {}

// LookupIPAltResolverKey is a context.Context Value key used by tests to
// specify an alternate resolver func.
// It is not exposed to outsider users. (But see issue 12503)
// The value should be the same type as lookupIP:
// func lookupIP(ctx context.Context, host string) ([]IPAddr, error)
export struct LookupIPAltResolverKey {}

// Trace contains a set of hooks for tracing events within
// the net package. Any specific hook may be nil.
export struct Trace {
    export dns_start: (string) -> unit,
    export dns_done: ([any], boolean, Error) -> unit,
    export connect_start: (string, string) -> unit,
    export connect_done: (string, string, Error) -> unit,
}
