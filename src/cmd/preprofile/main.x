// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Preprofile creates an intermediate representation of a pprof profile for use
// during PGO in the compiler. This transformation depends only on the profile
// itself and is thus wasteful to perform in every invocation of the compiler.
//
// Usage:
//
//	go tool preprofile [-V] [-o output] -i input

// Translated from go1.27.5 src/cmd/preprofile/main.go
module main

import bufio
import cmd.internal.objabi
import cmd.internal.pgo
import cmd.internal.telemetry.counter
import flag
import fmt
import log
import os

function usage() {
    fmt::fprintf(os::stderr, "usage: go tool preprofile [-V] [-o output] -i input\n\n")
    flag::print_defaults()
    os::exit(2)
}

let output = flag::string_val("o", "", "output file path")

let input = flag::string_val("i", "", "input pprof file path")

function preprocess(profile_file: string, output_file: string) -> Error {
    let (mutable f, mutable err) = os::open(profile_file)
    if err != nil {
        return fmt::errorf("error opening profile: %w", err)
    }
    defer f.close()
    let r = bufio::new_reader(f)
    let mutable d: &pgo::Profile = nil
    (d, err) = pgo::from_p_prof(r)
    if err != nil {
        return fmt::errorf("error parsing profile: %w", err)
    }
    let mutable out: &os::File = nil
    if output_file == "" {
        out = os::stdout
    } else {
        (out, err) = os::create(output_file)
        if err != nil {
            return fmt::errorf("error creating output file: %w", err)
        }
        defer out.close()
    }
    let w = bufio::new_writer(out)
    {
        let (_, err) = d.write_to(w)
        if err != nil {
            return fmt::errorf("error writing output file: %w", err)
        }
    }
    return nil
}

function main() {
    objabi::add_version_flag()
    log::set_flags(0)
    log::set_prefix("preprofile: ")
    counter::open()
    flag::usage = usage
    flag::parse()
    counter::inc("preprofile/invocations")
    counter::count_flags("preprofile/flag:", *flag::command_line)
    if *input == "" {
        log::print("Input pprof path required (-i)")
        usage()
    }
    {
        let err = preprocess(*input, *output)
        if err != nil {
            log::fatal(err)
        }
    }
}
