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

// X 0.0.3 — src/cmd/vendor/github.com/google/pprof/internal/binutils/addr2liner_llvm.x
module binutils

import bufio
import encoding.json
import fmt
import io
import os.exec
import strconv
import strings
import sync
import "github.com/google/pprof/internal/plugin"

const DEFAULT_LLVM_SYMBOLIZER = "llvm-symbolizer"

// LlvmSymbolizer is a connection to an llvm-symbolizer command for
// obtaining address and line number information from a binary.
struct LlvmSymbolizer {
    export mutex: sync::Mutex,
    filename: string,
    rw: LineReaderWriter,
    base: uint64,
    is_data: boolean,
}

export function (self_recv: &LlvmSymbolizer).lock() {
    self_recv.mutex.lock()
}

export function (self_recv: &LlvmSymbolizer).try_lock() -> boolean {
    return self_recv.mutex.try_lock()
}

export function (self_recv: &LlvmSymbolizer).unlock() {
    self_recv.mutex.unlock()
}

struct LlvmSymbolizerJob {
    cmd: &exec::Cmd,
    in: io::WriteCloser,
    out: &bufio::Reader,
    sym_type: string,
}

function (a: &LlvmSymbolizerJob).write(s: string) -> Error {
    let (_, err) = fmt::fprintln(a.in, a.sym_type, s)
    return err
}

function (mutable a: &LlvmSymbolizerJob).read_line() -> (string, Error) {
    let (s, err) = a.out.read_string('\n')
    if err != nil {
        return ("", err)
    }
    return (strings::trim_space(s), nil)
}

// LlvmSymbolizerJob.close releases any resources used by the llvmSymbolizer object.
function (mutable a: &LlvmSymbolizerJob).close() {
    a.in.close()
    a.cmd.wait()
}

// new_llvm_symbolizer starts the given llvmSymbolizer command reporting
// information about the given executable file. If file is a shared
// library, base should be the address at which it was mapped in the
// program under consideration.
function new_llvm_symbolizer(mutable cmd: string, file: string, base: uint64, is_data: boolean) -> (&LlvmSymbolizer, Error) {
    if cmd == "" {
        cmd = DEFAULT_LLVM_SYMBOLIZER
    }
    let mutable j = &LlvmSymbolizerJob { cmd: exec::command(cmd, "--inlining", "-demangle=false", "--output-style=JSON"), sym_type: "CODE" }
    if is_data {
        j.sym_type = "DATA"
    }
    let mutable err: Error = nil
    {
        (j.in, err) = j.cmd.stdin_pipe()
        if err != nil {
            return (nil, err)
        }
    }
    let (out_pipe, _re_0_1) = j.cmd.stdout_pipe()
    err = _re_0_1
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
    let a = &LlvmSymbolizer { filename: file, rw: j, base: base, is_data: is_data }
    return (a, nil)
}

// LlvmSymbolizer.read_data_frames parses the llvm-symbolizer DATA output for a single address. It
// returns a populated plugin.Frame array with a single entry.
function (d: &LlvmSymbolizer).read_data_frames() -> ([plugin::Frame], Error) {
    let (line, mutable err) = d.rw.read_line()
    if err != nil {
        return (nil, err)
    }
    let mutable frame: struct { export address: string `json:"Address"`, export module_name: string `json:"ModuleName"`, export data: struct { export start: string `json:"Start"`, export size: string `json:"Size"`, export name: string `json:"Name"` } `json:"Data"` } = struct { export address: string "json:\"Address\"", export module_name: string "json:\"ModuleName\"", export data: struct { export start: string "json:\"Start\"", export size: string "json:\"Size\"", export name: string "json:\"Name\"" } "json:\"Data\"" } {}
    {
        let err = json::unmarshal(line as [byte], &frame)
        if err != nil {
            return (nil, err)
        }
    }
    let (size, _re_1_1) = strconv::parse_int(frame.data.size, 0, 0)
    err = _re_1_1
    if err != nil {
        return (nil, err)
    }
    let mutable stack: [plugin::Frame] = nil
    stack = stack.appending(plugin::Frame { func: frame.data.name, file: fmt::sprintf("%s %d", frame.data.start, size) })
    return (stack, nil)
}

// LlvmSymbolizer.read_code_frames parses the llvm-symbolizer CODE output for a single address. It
// returns a populated plugin.Frame array.
function (d: &LlvmSymbolizer).read_code_frames() -> ([plugin::Frame], Error) {
    let (line, err) = d.rw.read_line()
    if err != nil {
        return (nil, err)
    }
    let mutable frame: struct { export address: string `json:"Address"`, export module_name: string `json:"ModuleName"`, export symbol: [struct { export line: integer `json:"Line"`, export column: integer `json:"Column"`, export function_name: string `json:"FunctionName"`, export file_name: string `json:"FileName"`, export start_line: integer `json:"StartLine"` }] `json:"Symbol"` } = struct { export address: string "json:\"Address\"", export module_name: string "json:\"ModuleName\"", export symbol: [struct { export line: integer "json:\"Line\"", export column: integer "json:\"Column\"", export function_name: string "json:\"FunctionName\"", export file_name: string "json:\"FileName\"", export start_line: integer "json:\"StartLine\"" }] "json:\"Symbol\"" } {}
    {
        let err = json::unmarshal(line as [byte], &frame)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable stack: [plugin::Frame] = nil
    for s in frame.symbol {
        stack = stack.appending(plugin::Frame { func: s.function_name, file: s.file_name, line: s.line, column: s.column, start_line: s.start_line })
    }
    return (stack, nil)
}

// LlvmSymbolizer.addr_info returns the stack frame information for a specific program
// address. It returns nil if the address could not be identified.
function (mutable d: &LlvmSymbolizer).addr_info(addr: uint64) -> ([plugin::Frame], Error) {
    d.mutex.lock()
    defer d.mutex.unlock()
    {
        let err = d.rw.write(fmt::sprintf("%s 0x%x", d.filename, addr - d.base))
        if err != nil {
            return (nil, err)
        }
    }
    if d.is_data {
        return d.read_data_frames()
    }
    return d.read_code_frames()
}
