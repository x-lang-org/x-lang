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
// Package driver provides an external entry point to the pprof driver.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/driver/driver.go
module driver

import io
import maps
import net.http
import regexp
import time
import "github.com/google/pprof/internal/driver" as internaldriver
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/profile"

// p_prof acquires a profile, and symbolizes it using a profile
// manager. Then it generates a report formatted according to the
// options selected through the flags package.
export function p_prof(mutable o: &Options) -> Error {
    return internaldriver::p_prof(o.internal_options())
}

function (o: &Options).internal_options() -> &plugin::Options {
    let mutable obj: plugin::ObjTool = nil
    if o.obj != nil {
        obj = &InternalObjTool { obj_tool: o.obj }
    }
    let mutable sym: plugin::Symbolizer = nil
    if o.sym != nil {
        sym = &InternalSymbolizer { symbolizer: o.sym }
    }
    let mutable http_server: (&plugin::HTTPServerArgs) -> Error = nil
    if o.http_server != nil {
        http_server = function(args: &plugin::HTTPServerArgs) -> Error {
            return o.http_server(args as &HTTPServerArgs)
        }
    }
    return &plugin::Options {
        writer: o.writer,
        flagset: o.flagset,
        fetch: o.fetch,
        sym: sym,
        obj: obj,
        ui: o.ui,
        http_server: http_server,
        http_transport: o.http_transport,
    }
}

// HTTPServerArgs contains arguments needed by an HTTP server that
// is exporting a pprof web interface.
export type HTTPServerArgs = plugin::HTTPServerArgs

// Options groups all the optional plugins into pprof.
export struct Options {
    export writer: Writer,
    export flagset: FlagSet,
    export fetch: Fetcher,
    export sym: Symbolizer,
    export obj: ObjTool,
    export ui: UI,
    export http_server: (&HTTPServerArgs) -> Error,
    export http_transport: http::RoundTripper,
}

// Writer provides a mechanism to write data under a certain name,
// typically a filename.
export interface Writer {
    function open(name: string) -> (io::WriteCloser, Error)
}

// A FlagSet creates and parses command-line flags.
// It is similar to the standard flag.FlagSet.
export interface FlagSet {
    function bool(name: string, def: boolean, usage: string) -> &boolean
    function int(name: string, def: integer, usage: string) -> &integer
    function float64(name: string, def: float, usage: string) -> &float
    function string(name: string, def: string, usage: string) -> &string
    function string_list(name: string, def: string, usage: string) -> &[&string]
    function extra_usage() -> string
    function add_extra_usage(eu: string)
    function parse(usage: () -> unit) -> [string]
}

// A Fetcher reads and returns the profile named by src, using
// the specified duration and timeout. It returns the fetched
// profile and a string indicating a URL from where the profile
// was fetched, which may be different than src.
export interface Fetcher {
    function fetch(src: string, duration: time::Duration, timeout: time::Duration) -> (&profile::Profile, string, Error)
}

// A Symbolizer introduces symbol information into a profile.
export interface Symbolizer {
    function symbolize(mode: string, srcs: MappingSources, prof: &profile::Profile) -> Error
}

// MappingSources map each profile.Mapping to the source of the profile.
// The key is either Mapping.File or Mapping.BuildId.
export type MappingSources = {string: [struct { export source: string, export start: uint64 }]}

// An ObjTool inspects shared libraries and executable files.
export interface ObjTool {
    function open(file: string, start: uint64, limit: uint64, offset: uint64, relocation_symbol: string) -> (ObjFile, Error)
    function disasm(file: string, start: uint64, end: uint64, intel_syntax: boolean) -> ([Inst], Error)
}

// An Inst is a single instruction in an assembly listing.
export struct Inst {
    export addr: uint64,
    export text: string,
    export function: string,
    export file: string,
    export line: integer,
}

// An ObjFile is a single object file: a shared library or executable.
export interface ObjFile {
    function name() -> string
    function obj_addr(addr: uint64) -> (uint64, Error)
    function build_id() -> string
    function source_line(addr: uint64) -> ([Frame], Error)
    function symbols(r: &regexp::Regexp, addr: uint64) -> ([&Sym], Error)
    function close() -> Error
}

// A Frame describes a single line in a source file.
export struct Frame {
    export func: string,
    export file: string,
    export line: integer,
    export column: integer,
    export start_line: integer,
}

// A Sym describes a single symbol in an object file.
export struct Sym {
    export name: [string],
    export file: string,
    export start: uint64,
    export end: uint64,
}

// A UI manages user interactions.
export interface UI {
    function read_line(prompt: string) -> (string, Error)
    function print(_: [any]...)
    function print_err(_: [any]...)
    function is_terminal() -> boolean
    function want_browser() -> boolean
    function set_auto_complete(complete: (string) -> string)
}

// InternalObjTool is a wrapper to map from the pprof external
// interface to the internal interface.
struct InternalObjTool {
    export obj_tool: ObjTool,
}

export function (o: &InternalObjTool).open(file: string, start: uint64, limit: uint64, offset: uint64, relocation_symbol: string) -> (plugin::ObjFile, Error) {
    let (f, err) = o.obj_tool.open(file, start, limit, offset, relocation_symbol)
    if err != nil {
        return (nil, err)
    }
    return (&InternalObjFile { obj_file: f }, err)
}

struct InternalObjFile {
    export obj_file: ObjFile,
}

export function (self_recv: InternalObjFile).build_id() -> string {
    return self_recv.obj_file.build_id()
}

export function (self_recv: InternalObjFile).close() -> Error {
    return self_recv.obj_file.close()
}

export function (self_recv: InternalObjFile).name() -> string {
    return self_recv.obj_file.name()
}

export function (self_recv: InternalObjFile).obj_addr(addr: uint64) -> (uint64, Error) {
    return self_recv.obj_file.obj_addr(addr)
}

export function (f: &InternalObjFile).source_line(frame: uint64) -> ([plugin::Frame], Error) {
    let (frames, err) = f.obj_file.source_line(frame)
    if err != nil {
        return (nil, err)
    }
    let mutable plugin_frames: [plugin::Frame] = nil
    for f in frames {
        plugin_frames = plugin_frames.appending(f as plugin::Frame)
    }
    return (plugin_frames, nil)
}

export function (f: &InternalObjFile).symbols(r: &regexp::Regexp, addr: uint64) -> ([&plugin::Sym], Error) {
    let (syms, err) = f.obj_file.symbols(r, addr)
    if err != nil {
        return (nil, err)
    }
    let mutable plugin_syms: [&plugin::Sym] = nil
    for s in syms {
        let mutable ps = (*s) as plugin::Sym
        plugin_syms = plugin_syms.appending(&ps)
    }
    return (plugin_syms, nil)
}

export function (o: &InternalObjTool).disasm(file: string, start: uint64, end: uint64, intel_syntax: boolean) -> ([plugin::Inst], Error) {
    let (insts, err) = o.obj_tool.disasm(file, start, end, intel_syntax)
    if err != nil {
        return (nil, err)
    }
    let mutable plugin_inst: [plugin::Inst] = nil
    for inst in insts {
        plugin_inst = plugin_inst.appending(inst as plugin::Inst)
    }
    return (plugin_inst, nil)
}

// InternalSymbolizer is a wrapper to map from the pprof external
// interface to the internal interface.
struct InternalSymbolizer {
    export symbolizer: Symbolizer,
}

export function (s: &InternalSymbolizer).symbolize(mode: string, srcs: plugin::MappingSources, prof: &profile::Profile) -> Error {
    let isrcs = MappingSources::new()
    maps::copy(isrcs, srcs)
    return s.symbolizer.symbolize(mode, isrcs, prof)
}
