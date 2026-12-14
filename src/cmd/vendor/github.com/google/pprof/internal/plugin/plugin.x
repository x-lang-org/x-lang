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
// Package plugin defines the plugin implementations that the main pprof driver requires.

// Translated from go1.27.5 src/cmd/vendor/github.com/google/pprof/internal/plugin/plugin.go
module plugin

import io
import net.http
import regexp
import time
import "github.com/google/pprof/profile"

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

// A Fetcher reads and returns the profile named by src. src can be a
// local file path or a URL. duration and timeout are units specified
// by the end user, or 0 by default. duration refers to the length of
// the profile collection, if applicable, and timeout is the amount of
// time to wait for a profile before returning an error. Returns the
// fetched profile, the URL of the actual source of the profile, or an
// error.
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

// A Frame describes a location in a single line in a source file.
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

// HTTPServerArgs contains arguments needed by an HTTP server that
// is exporting a pprof web interface.
export struct HTTPServerArgs {
    export hostport: string,
    export host: string,
    export port: integer,
    export handlers: {string: http::Handler},
}
