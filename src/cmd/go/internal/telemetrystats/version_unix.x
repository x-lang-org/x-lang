// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !cmd_go_bootstrap && unix

// Translated from go1.27.5 src/cmd/go/internal/telemetrystats/version_unix.go
module telemetrystats

import bytes
import fmt
import runtime
import strings
import cmd.internal.telemetry.counter
import "golang.org/x/sys/unix"

function increment_version_counters() {
    let convert = function(nullterm: [byte]) -> string {
        let mutable end = bytes::index_byte(nullterm, 0)
        if end < 0 {
            end = nullterm.length()
        }
        return nullterm[..<end] as string
    }
    let mutable v = unix::Utsname {}
    let err = unix::uname(&v)
    if err != nil {
        counter::inc(fmt::sprintf("go/platform/host/%s/version:unknown-uname-error", runtime::GOOS))
        return
    }
    let (mutable major, mutable minor, mutable ok) = major_minor(convert(v.release[..]))
    if runtime::GOOS == "aix" {
        (major, minor, ok) = (convert(v.version[..]), convert(v.release[..]), true)
    }
    if not ok {
        counter::inc(fmt::sprintf("go/platform/host/%s/version:unknown-bad-format", runtime::GOOS))
        return
    }
    counter::inc(fmt::sprintf("go/platform/host/%s/major-version:%s", runtime::GOOS, major))
    counter::inc(fmt::sprintf("go/platform/host/%s/version:%s-%s", runtime::GOOS, major, minor))
}

function major_minor(mutable v: string) -> (string, string, boolean) {
    let first_dot = strings::index(v, ".")
    if first_dot < 0 {
        return ("", "", false)
    }
    let major = v[..<first_dot]
    v = v[first_dot + ".".length()..]
    let mutable end_minor = strings::index_any(v, ".-_")
    if end_minor < 0 {
        end_minor = v.length()
    }
    let minor = v[..<end_minor]
    return (major, minor, true)
}
