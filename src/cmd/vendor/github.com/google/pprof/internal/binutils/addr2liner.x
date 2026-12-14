// Copyright 2014 Google Inc. All Rights Reserved.
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/binutils/addr2liner.go
module binutils

import bufio
import fmt
import io
import os.exec
import strconv
import strings
import sync
import "github.com/google/pprof/internal/plugin"

const DEFAULT_ADDR2LINE = "addr2line"

// addr2line may produce multiple lines of output. We
// use this sentinel to identify the end of the output.
const SENTINEL = ~(0 as uint64)

// Addr2Liner is a connection to an addr2line command for obtaining
// address and line number information from a binary.
struct Addr2Liner {
    mu: sync::Mutex,
    rw: LineReaderWriter,
    base: uint64,
    nm: &Addr2LinerNM,
}

// LineReaderWriter is an interface to abstract the I/O to an addr2line
// process. It writes a line of input to the job, and reads its output
// one line at a time.
interface LineReaderWriter {
    private function write(_: string) -> Error
    private function read_line() -> (string, Error)
    private function close()
}

struct Addr2LinerJob {
    cmd: &exec::Cmd,
    in: io::WriteCloser,
    out: &bufio::Reader,
}

function (a: &Addr2LinerJob).write(s: string) -> Error {
    let (_, err) = fmt::fprint(a.in, s + "\n")
    return err
}

function (mutable a: &Addr2LinerJob).read_line() -> (string, Error) {
    let (s, err) = a.out.read_string('\n')
    if err != nil {
        return ("", err)
    }
    return (strings::trim_space(s), nil)
}

// Addr2LinerJob.close releases any resources used by the addr2liner object.
function (mutable a: &Addr2LinerJob).close() {
    a.in.close()
    a.cmd.wait()
}

// new_addr2_liner starts the given addr2liner command reporting
// information about the given executable file. If file is a shared
// library, base should be the address at which it was mapped in the
// program under consideration.
function new_addr2_liner(mutable cmd: string, file: string, base: uint64) -> (&Addr2Liner, Error) {
    if cmd == "" {
        cmd = DEFAULT_ADDR2LINE
    }
    let mutable j = &Addr2LinerJob { cmd: exec::command(cmd, "-aif", "-e", file) }
    let mutable err: Error = nil
    {
        (j.in, err) = j.cmd.stdin_pipe()
        if err != nil {
            return (nil, err)
        }
    }
    let mutable out_pipe: io::ReadCloser = nil
    (out_pipe, err) = j.cmd.stdout_pipe()
    if err != nil {
        return (nil, err)
    }
    j.out = bufio::new_reader(out_pipe)
    {
        let err = j.cmd.start()
        if err != nil {
            return (nil, err)
        }
    }
    let a = &Addr2Liner { rw: j, base: base }
    return (a, nil)
}

// Addr2Liner.read_frame parses the addr2line output for a single address. It
// returns a populated plugin.Frame and whether it has reached the end of the
// data.
function (d: &Addr2Liner).read_frame() -> (plugin::Frame, boolean) {
    let (mutable funcname, mutable err) = d.rw.read_line()
    if err != nil {
        return (plugin::Frame {}, true)
    }
    if strings::has_prefix(funcname, "0x") {
        d.rw.read_line()
        d.rw.read_line()
        return (plugin::Frame {}, true)
    }
    let mutable fileline: string = ""
    (fileline, err) = d.rw.read_line()
    if err != nil {
        return (plugin::Frame {}, true)
    }
    let mutable linenumber = 0
    if funcname == "??" {
        funcname = ""
    }
    if fileline == "??:0" {
        fileline = ""
    } else {
        {
            let i = strings::last_index(fileline, ":")
            if i >= 0 {
                {
                    let disc = strings::index(fileline, " (discriminator")
                    if disc > 0 {
                        fileline = fileline[..<disc]
                    }
                }
                {
                    let (line, err) = strconv::atoi(fileline[i + 1..])
                    if err == nil {
                        linenumber = line
                        fileline = fileline[..<i]
                    }
                }
            }
        }
    }
    return (plugin::Frame { func: funcname, file: fileline, line: linenumber }, false)
}

function (mutable d: &Addr2Liner).raw_addr_info(addr: uint64) -> ([plugin::Frame], Error) {
    d.mu.lock()
    defer d.mu.unlock()
    {
        let err = d.rw.write(fmt::sprintf("%x", addr - d.base))
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err = d.rw.write(fmt::sprintf("%x", SENTINEL))
        if err != nil {
            return (nil, err)
        }
    }
    let (resp, err) = d.rw.read_line()
    if err != nil {
        return (nil, err)
    }
    if not strings::has_prefix(resp, "0x") {
        return (nil, fmt::errorf("unexpected addr2line output: %s", resp))
    }
    let mutable stack: [plugin::Frame] = nil
    loop {
        let (frame, end) = d.read_frame()
        if end {
            break
        }
        if frame != plugin::Frame {} {
            stack = stack.appending(frame)
        }
    }
    return (stack, err)
}

// Addr2Liner.addr_info returns the stack frame information for a specific program
// address. It returns nil if the address could not be identified.
function (mutable d: &Addr2Liner).addr_info(addr: uint64) -> ([plugin::Frame], Error) {
    let (mutable stack, err) = d.raw_addr_info(addr)
    if err != nil {
        return (nil, err)
    }
    if stack.length() > 0 and d.nm != nil {
        let (nm, err) = d.nm.addr_info(addr)
        if err == nil and nm.length() > 0 {
            let nm_name = nm[nm.length() - 1].func
            let a2l_name = stack[stack.length() - 1].func
            if nm_name.length() > a2l_name.length() + 1 {
                stack[stack.length() - 1].func = nm_name
            }
        }
    }
    return (stack, nil)
}
