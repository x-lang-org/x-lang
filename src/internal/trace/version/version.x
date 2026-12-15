// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/internal/trace/version/version.x
module version

import fmt
import io
import internal.trace.tracev2

// Version represents the version of a trace file.
export type Version = uint32

export const GO111: Version = 11

export const GO119: Version = 19

export const GO121: Version = 21

export const GO122: Version = 22

export const GO123: Version = 23

export const GO125: Version = 25

export const GO126: Version = 26

export const CURRENT = GO126

let versions: {Version: [tracev2::EventSpec]} = {
    GO111: nil,
    GO119: nil,
    GO121: nil,
    GO122: tracev2::specs()[..<tracev2::EV_USER_LOG + 1],
    GO123: tracev2::specs()[..<tracev2::EV_EXPERIMENTAL_BATCH + 1],
    GO125: tracev2::specs()[..<tracev2::EV_CLOCK_SNAPSHOT + 1],
    GO126: tracev2::specs(),
}

// Version.specs returns the set of event.Specs for this version.
export function (v: Version).specs() -> [tracev2::EventSpec] {
    return versions[v]
}

// Version.event_name returns a string name of a wire format event
// for a particular trace version.
export function (v: Version).event_name(typ: tracev2::EventType) -> string {
    if not v.valid() {
        return "<invalid trace version>"
    }
    let s = v.specs()
    if s.length() == 0 {
        return "<v1 trace event type>"
    }
    if typ as integer < s.length() and s[typ].name != "" {
        return s[typ].name
    }
    return fmt::sprintf("Invalid(%d)", typ)
}

export function (v: Version).valid() -> boolean {
    let (_, ok) = versions[v]
    return ok
}

// HEADER_FMT is the format of the header of all Go execution traces.
const HEADER_FMT = "go 1.%d trace\x00\x00\x00"

// read_header reads the version of the trace out of the trace file's
// header, whose prefix must be present in v.
export function read_header(r: io::Reader) -> (Version, Error) {
    let mutable v: Version = 0
    let (_, err) = fmt::fscanf(r, HEADER_FMT, &v)
    if err != nil {
        return (v, fmt::errorf("bad file format: not a Go execution trace?"))
    }
    if not v.valid() {
        return (v, fmt::errorf("unknown or unsupported trace version go 1.%d", v))
    }
    return (v, nil)
}

// write_header writes a header for a trace version v to w.
export function write_header(w: io::Writer, v: Version) -> (integer, Error) {
    return fmt::fprintf(w, HEADER_FMT, v)
}
