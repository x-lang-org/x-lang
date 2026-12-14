// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/buildid/buildid.go
module main

import flag
import fmt
import log
import os
import strings
import cmd.internal.buildid
import cmd.internal.telemetry.counter

function usage() {
    fmt::fprintf(os::stderr, "usage: go tool buildid [-w] file\n")
    flag::print_defaults()
    os::exit(2)
}

let wflag = flag::bool_val("w", false, "write build ID")

function main() {
    log::set_prefix("buildid: ")
    log::set_flags(0)
    counter::open()
    flag::usage = usage
    flag::parse()
    counter::inc("buildid/invocations")
    counter::count_flags("buildid/flag:", *flag::command_line)
    if flag::n_arg() != 1 {
        usage()
    }
    let file = flag::arg(0)
    let (id, mutable err) = buildid::read_file(file)
    if err != nil {
        log::fatal(err)
    }
    if not (*wflag) {
        fmt::printf("%s\n", id)
        return
    }
    let mutable f: &os::File = nil
    (f, err) = os::open(file)
    if err != nil {
        log::fatal(err)
    }
    let mutable matches: [int64] = nil
    let mutable hash: [byte; 32] = ([byte; 32])::zero()
    (matches, hash, err) = buildid::find_and_hash(f, id, 0)
    f.close()
    if err != nil {
        log::fatal(err)
    }
    if not strings::contains(id, "/") {
        log::fatalf("%s: build ID is a legacy format...binary too old for this tool", file)
    }
    let new_id = id[..<strings::last_index(id, "/")] + "/" + buildid::hash_to_string(hash)
    if new_id.length() != id.length() {
        log::fatalf("%s: build ID length mismatch %q vs %q", file, id, new_id)
    }
    if matches.length() == 0 {
        return
    }
    (f, err) = os::open_file(file, os::O_RDWR, 0)
    if err != nil {
        log::fatal(err)
    }
    {
        let err = buildid::rewrite(f, matches, new_id)
        if err != nil {
            log::fatal(err)
        }
    }
    {
        let err = f.close()
        if err != nil {
            log::fatal(err)
        }
    }
}
