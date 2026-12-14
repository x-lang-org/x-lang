// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// Mkzip creates a FIPS snapshot zip file.
// See GOROOT/lib/fips140/README.md and GOROOT/lib/fips140/Makefile
// for more details about when and why to use this.
//
// Usage:
//
//	cd GOROOT/lib/fips140
//	go run ../../src/cmd/go/internal/fips140/mkzip.go [-b branch] v1.2.3
//
// Mkzip creates a zip file named for the version on the command line
// using the sources in the named branch (default origin/master,
// to avoid accidentally including local commits).

// Translated from go1.27.5 src/cmd/go/internal/fips140/mkzip.go
module main

import archive.zip
import bytes
import flag
import fmt
import io
import log
import os
import path.filepath
import strings
import "golang.org/x/mod/module" as module_val
import "golang.org/x/mod/semver"
import "golang.org/x/mod/zip" as modzip

let flag_branch = flag::string_val("b", "origin/master", "branch to use")

function usage() {
    fmt::fprintf(os::stderr, "usage: go run mkzip.go [-b branch] vX.Y.Z\n")
    os::exit(2)
}

function main() {
    log::set_flags(0)
    log::set_prefix("mkzip: ")
    flag::usage = usage
    flag::parse()
    if flag::n_arg() != 1 {
        usage()
    }
    let (wd, mutable err) = os::getwd()
    if err != nil {
        log::fatal(err)
    }
    if not strings::has_suffix(filepath::to_slash(wd), "lib/fips140") {
        log::fatalf("must be run in lib/fips140 directory")
    }
    let version = flag::arg(0)
    if semver::canonical(version) != version {
        log::fatalf("invalid version %q; must be vX.Y.Z", version)
    }
    {
        let (_, err) = os::stat(version + ".zip")
        if err == nil {
            log::fatalf("%s.zip already exists", version)
        }
    }
    let goroot = "../.."
    let mutable zbuf = bytes::Buffer {}
    err = modzip::create_from_vcs(&zbuf, module_val::Version { path: "golang.org/fips140", version: version }, goroot, *flag_branch, "src/crypto/internal/fips140")
    if err != nil {
        log::fatal(err)
    }
    let mutable zr: &zip::Reader = nil
    (zr, err) = zip::new_reader(bytes::new_reader(zbuf.bytes()), zbuf.len() as int64)
    if err != nil {
        log::fatal(err)
    }
    let mutable zbuf2 = bytes::Buffer {}
    let mutable zw = zip::new_writer(&zbuf2)
    let mutable found_version = false
    for f in zr.file {
        if f.file_header.name != "golang.org/fips140@" + version + "/LICENSE" {
            f.file_header.name = "golang.org/fips140@" + version + "/fips140/" + version + strings::trim_prefix(f.file_header.name, "golang.org/fips140@" + version)
        }
        if f.file_header.name == "golang.org/fips140@" + version + "/fips140/" + version + "/fips140.go" {
            let (rf, mutable err) = f.open()
            if err != nil {
                log::fatal(err)
            }
            let mutable contents: [byte] = nil
            (contents, err) = io::read_all(rf)
            if err != nil {
                log::fatal(err)
            }
            let return_line = "return \"latest\" //mkzip:version"
            if not bytes::contains(contents, return_line as [byte]) {
                log::fatalf("did not find %q in fips140.go", return_line)
            }
            let (v, _, _) = strings::cut(version, "-")
            let new_line = "return \"" + v + "\""
            contents = bytes::replace_all(contents, return_line as [byte], new_line as [byte])
            let mutable wf: io::Writer = nil
            (wf, err) = zw.create(f.file_header.name)
            if err != nil {
                log::fatal(err)
            }
            {
                let (_, err) = wf.write(contents)
                if err != nil {
                    log::fatal(err)
                }
            }
            found_version = true
            continue
        }
        let (wf, mutable err) = zw.create_raw(&f.file_header)
        if err != nil {
            log::fatal(err)
        }
        let mutable rf: io::Reader = nil
        (rf, err) = f.open_raw()
        if err != nil {
            log::fatal(err)
        }
        {
            let (_, err) = io::copy(wf, rf)
            if err != nil {
                log::fatal(err)
            }
        }
    }
    {
        let err = zw.close()
        if err != nil {
            log::fatal(err)
        }
    }
    if not found_version {
        log::fatal("did not find fips140.go file")
    }
    err = os::write_file(version + ".zip", zbuf2.bytes(), 0o666)
    if err != nil {
        log::fatal(err)
    }
    log::printf("wrote %s.zip", version)
}
