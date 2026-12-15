// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build ignore

module main

import bytes
import fmt
import internal.trace.raw
import internal.trace.version
import internal.txtar
import io
import log
import os
import os.exec
import path.filepath
import regexp

function main() {
    log::set_flags(0)
    let (mutable ctx, mutable err) = new_context()
    if err != nil {
        log::fatal(err)
    }
    {
        let mutable err_1 = ctx.run_generators()
        if err_1 != nil {
            log::fatal(err_1)
        }
    }
    {
        let mutable err_2 = ctx.run_test_prog("./testprog/annotations.go")
        if err_2 != nil {
            log::fatal(err_2)
        }
    }
    {
        let mutable err_3 = ctx.run_test_prog("./testprog/annotations-stress.go")
        if err_3 != nil {
            log::fatal(err_3)
        }
    }
}

struct Context {
    test_names: {string: struct {}},
    filter: &regexp::Regexp,
}

function new_context() -> (&Context, Error) {
    let mutable filter: &regexp::Regexp = nil
    let mutable err: Error = nil
    {
        let mutable pattern = os::getenv("GOTRACETEST")
        if pattern != "" {
            (filter, err) = regexp::compile(pattern)
            if err != nil {
                return (nil, fmt::errorf("compiling regexp %q for GOTRACETEST: %v", pattern, err))
            }
        }
    }
    return (&Context { test_names: ({string: struct {}})::new(), filter: filter }, nil)
}

function (mutable ctx: &Context).register(mutable test_name: string) -> (boolean, Error) {
    {
        let (_, mutable ok) = ctx.test_names[test_name]
        if ok {
            return (true, fmt::errorf("duplicate test %s found", test_name))
        }
    }
    if ctx.filter != nil {
        return (not ctx.filter.match_string(test_name), nil)
    }
    return (false, nil)
}

function (mutable ctx: &Context).run_generators() -> Error {
    let (mutable generators, mutable err) = filepath::glob("./generators/*.go")
    if err != nil {
        return fmt::errorf("reading generators: %v", err)
    }
    let mutable genroot = "./tests"
    {
        let mutable err_1 = os::mkdir_all(genroot, 0777)
        if err_1 != nil {
            return fmt::errorf("creating generated root: %v", err_1)
        }
    }
    for path in generators {
        let mutable name = filepath::base(path)
        name = name[..<name.length() - filepath::ext(name).length()]
        let (mutable skip, mutable err_2) = ctx.register(name)
        if err_2 != nil {
            return err_2
        }
        if skip {
            continue
        }
        fmt::fprintf(os::stderr, "generating %s... ", name)
        let mutable test_path = filepath::join(genroot, fmt::sprintf("%s.test", name))
        let mutable cmd = exec::command("go", "run", path, test_path)
        {
            let (mutable out, mutable err_3) = cmd.combined_output()
            if err_3 != nil {
                return fmt::errorf("running generator %s: %v:\n%s", name, err_3, out)
            }
        }
        fmt::fprintln(os::stderr)
    }
    return nil
}

function (mutable ctx: &Context).run_test_prog(mutable prog_path: string) -> Error {
    let mutable name = filepath::base(prog_path)
    name = name[..<name.length() - filepath::ext(name).length()]
    name = fmt::sprintf("go1%d-%s", version::CURRENT, name)
    let (mutable skip, mutable err) = ctx.register(name)
    if err != nil {
        return err
    }
    if skip {
        return nil
    }
    let mutable trace: bytes::Buffer = bytes::Buffer {}
    let mutable stderr: bytes::Buffer = bytes::Buffer {}
    let mutable cmd = exec::command("go", "run", prog_path)
    cmd.stdout = &trace
    cmd.stderr = &stderr
    fmt::fprintf(os::stderr, "running trace program %s...\n", name)
    {
        let mutable err_1 = cmd.run()
        if err_1 != nil {
            log::fatalf("running trace program: %v:\n%s", err_1, stderr.string())
        }
    }
    let mutable text_trace: bytes::Buffer = bytes::Buffer {}
    let (mutable r, _tmp) = raw::new_reader(&trace)
    err = _tmp
    if err != nil {
        log::fatalf("reading trace: %v", err)
    }
    let (mutable w, _tmp_1) = raw::new_text_writer(&text_trace, version::CURRENT)
    err = _tmp_1
    loop {
        let (mutable ev, mutable err_2) = r.read_event()
        if err_2 == io::eof {
            break
        }
        if err_2 != nil {
            log::fatalf("reading trace: %v", err_2)
        }
        {
            let mutable err_3 = w.write_event(ev)
            if err_3 != nil {
                log::fatalf("writing trace: %v", err_3)
            }
        }
    }
    let mutable test_data = txtar::format(&txtar::Archive { files: ([txtar::File]) { txtar::File { name: "expect", data: ("SUCCESS" as [byte]) }, txtar::File { name: "trace", data: text_trace.bytes() } } })
    return os::write_file(fmt::sprintf("./tests/%s.test", name), test_data, 0o664)
}
