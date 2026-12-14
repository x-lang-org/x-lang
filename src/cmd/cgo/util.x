// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/cgo/util.go
module main

import bytes
import fmt
import go.token
import os
import os.exec
import path.filepath
import slices

// run runs the command argv, feeding in stdin on standard input.
// It returns the output to standard output and standard error.
// ok indicates whether the command exited successfully.
function run(mutable stdin: [byte], mutable argv: [string]) -> ([byte], [byte], boolean) {
    let mutable stdout: [byte] = nil
    let mutable stderr: [byte] = nil
    let mutable ok: boolean = false
    {
        let i = slices::index(argv, "-xc")
        if i >= 0 and argv[argv.length() - 1] == "-" {
            let (mutable f, err) = os::create_temp("", "cgo-gcc-input-")
            if err != nil {
                fatalf("%s", err)
            }
            let name = f.name()
            f.close()
            {
                let err = os::write_file(name + ".c", stdin, 0o666)
                if err != nil {
                    os::remove(name)
                    fatalf("%s", err)
                }
            }
            defer os::remove(name)
            defer os::remove(name + ".c")
            let mutable new = argv[..<i].clip().extend(argv[i + 1..<argv.length() - 1])
            new = new.appending_all(["-I", "."])
            new = new.appending(name + ".c")
            argv = new
            stdin = nil
        }
    }
    let mutable p = exec::command(argv[0], argv[1..]...)
    p.stdin = bytes::new_reader(stdin)
    let mutable bout = bytes::Buffer {}
    let mutable berr = bytes::Buffer {}
    p.stdout = &bout
    p.stderr = &berr
    p.env = os::environ().appending("TERM=dumb")
    let err = p.run()
    {
        let (_, ok) = try_as<&exec::ExitError>(err)
        if err != nil and not ok {
            fatalf("exec %s: %s", argv[0], err)
        }
    }
    ok = p.process_state.success()
    (stdout, stderr) = (bout.bytes(), berr.bytes())
    return (stdout, stderr, ok)
}

function lineno(pos: token::Pos) -> string {
    return fset.position(pos).string()
}

// Die with an error message.
function fatalf(msg: string, args: [any]...) {
    if nerrors == 0 {
        fmt::fprintf(os::stderr, "cgo: " + msg + "\n", args...)
    }
    os::exit(2)
}

let mutable nerrors: integer = 0

function error_(pos: token::Pos, msg: string, args: [any]...) {
    nerrors += 1
    if pos.is_valid() {
        fmt::fprintf(os::stderr, "%s: ", fset.position(pos).string())
    } else {
        fmt::fprintf(os::stderr, "cgo: ")
    }
    fmt::fprintf(os::stderr, msg, args...)
    fmt::fprintf(os::stderr, "\n")
}

// create creates a file in the output directory.
function creat(name: string) -> &os::File {
    let (f, err) = os::create(filepath::join(output_dir(), name))
    if err != nil {
        fatalf("%s", err)
    }
    return f
}

// output_dir returns the output directory, making sure that it exists.
function output_dir() -> string {
    os::mkdir_all(*obj_dir, 0o700)
    return *obj_dir
}
