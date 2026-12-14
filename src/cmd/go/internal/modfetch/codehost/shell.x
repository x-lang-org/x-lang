// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build ignore
// Interactive debugging shell for codehost.Repo implementations.

// Translated from go1.27.5 src/cmd/go/internal/modfetch/codehost/shell.go
module main

import archive.zip
import bufio
import bytes
import flag
import fmt
import io
import log
import os
import strings
import time
import cmd.go.internal.cfg
import cmd.go.internal.modfetch.codehost

function usage() {
    fmt::fprintf(os::stderr, "usage: go run shell.go vcs remote\n")
    os::exit(2)
}

function main() {
    cfg::gomodcache = "/tmp/vcswork"
    log::set_flags(0)
    log::set_prefix("shell: ")
    flag::usage = usage
    flag::parse()
    if flag::n_arg() != 2 {
        usage()
    }
    let (repo, err) = codehost::new_repo(flag::arg(0), flag::arg(1))
    if err != nil {
        log::fatal(err)
    }
    let mutable b = bufio::new_reader(os::stdin)
    loop {
        fmt::fprintf(os::stderr, ">>> ")
        let (line, err) = b.read_string('\n')
        if err != nil {
            log::fatal(err)
        }
        let f = strings::fields(line)
        if f.length() == 0 {
            continue
        }
        when f[0] is {
            "tags" => {
                let mutable prefix = ""
                if f.length() == 2 {
                    prefix = f[1]
                }
                if f.length() > 2 {
                    fmt::fprintf(os::stderr, "?usage: tags [prefix]\n")
                    continue
                }
                let (tags, err) = repo.tags(prefix)
                if err != nil {
                    fmt::fprintf(os::stderr, "?%s\n", err)
                    continue
                }
                for (_, tag) in tags {
                    fmt::printf("%s\n", tag)
                }
            }
            "stat" => {
                if f.length() != 2 {
                    fmt::fprintf(os::stderr, "?usage: stat rev\n")
                    continue
                }
                let (info, err) = repo.stat(f[1])
                if err != nil {
                    fmt::fprintf(os::stderr, "?%s\n", err)
                    continue
                }
                fmt::printf("name=%s short=%s version=%s time=%s\n", info.name, info.short, info.version, info.time.utc().format(time::RFC3339))
            }
            "read" => {
                if f.length() != 3 {
                    fmt::fprintf(os::stderr, "?usage: read rev file\n")
                    continue
                }
                let (data, err) = repo.read_file(f[1], f[2], 10 << 20)
                if err != nil {
                    fmt::fprintf(os::stderr, "?%s\n", err)
                    continue
                }
                os::stdout.write(data)
            }
            "zip" => {
                if f.length() != 4 {
                    fmt::fprintf(os::stderr, "?usage: zip rev subdir output\n")
                    continue
                }
                let mutable subdir = f[2]
                if subdir == "-" {
                    subdir = ""
                }
                let (rc, mutable err) = repo.read_zip(f[1], subdir, 10 << 20)
                if err != nil {
                    fmt::fprintf(os::stderr, "?%s\n", err)
                    continue
                }
                let mutable data: [byte] = nil
                (data, err) = io::read_all(rc)
                rc.close()
                if err != nil {
                    fmt::fprintf(os::stderr, "?%s\n", err)
                    continue
                }
                if f[3] != "-" {
                    {
                        let err = os::write_file(f[3], data, 0o666)
                        if err != nil {
                            fmt::fprintf(os::stderr, "?%s\n", err)
                            continue
                        }
                    }
                }
                let mutable z: &zip::Reader = nil
                (z, err) = zip::new_reader(bytes::new_reader(data), data.length() as int64)
                if err != nil {
                    fmt::fprintf(os::stderr, "?%s\n", err)
                    continue
                }
                for f in z.file {
                    fmt::printf("%s %d\n", f.file_header.name, f.file_header.uncompressed_size64)
                }
            }
            _ => {
                fmt::fprintf(os::stderr, "?unknown command\n")
                continue
            }
        }
    }
}
