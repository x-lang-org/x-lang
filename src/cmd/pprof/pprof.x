// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// pprof is a tool for visualization of profile.data. It is based on
// the upstream version at github.com/google/pprof, with minor
// modifications specific to the Go distribution. Please consider
// upstreaming any modifications to these packages.

// Translated from go1.27.5 src/cmd/pprof/pprof.go
module main

import crypto.tls
import debug.dwarf
import flag
import fmt
import io
import net.http
import net.url
import os
import regexp
import strconv
import strings
import sync
import time
import cmd.internal.disasm
import cmd.internal.objfile
import cmd.internal.telemetry.counter
import "github.com/google/pprof/driver"
import "github.com/google/pprof/profile"

function main() {
    counter::open()
    counter::inc("pprof/invocations")
    let options = &driver::Options { fetch: &Fetcher {}, obj: &ObjTool {}, ui: new_ui() }
    let err = driver::p_prof(options)
    counter::count_flags("pprof/flag:", *flag::command_line)
    if err != nil {
        fmt::fprintf(os::stderr, "%v\n", err)
        os::exit(2)
    }
}

struct Fetcher {}

export function (f: &Fetcher).fetch(src: string, duration: time::Duration, mutable timeout: time::Duration) -> (&profile::Profile, string, Error) {
    {
        let (_, open_err) = os::stat(src)
        if open_err == nil {
            return (nil, "", nil)
        }
    }
    let mutable source_url: string = ""
    (source_url, timeout) = adjust_url(src, duration, timeout)
    if source_url == "" {
        return (nil, "", nil)
    }
    fmt::fprintln(os::stderr, "Fetching profile over HTTP from", source_url)
    if duration > 0 {
        fmt::fprintf(os::stderr, "Please wait... (%v)\n", duration)
    }
    let (p, err) = get_profile(source_url, timeout)
    return (p, source_url, err)
}

function get_profile(mutable source: string, timeout: time::Duration) -> (&profile::Profile, Error) {
    let (mutable url, mutable err) = url::parse(source)
    if err != nil {
        return (nil, err)
    }
    let mutable tls_config: &tls::Config = nil
    if url.scheme == "https+insecure" {
        tls_config = &tls::Config { insecure_skip_verify: true }
        url.scheme = "https"
        source = url.string()
    }
    let mutable client = &http::Client { transport: &http::Transport { response_header_timeout: timeout + 5 * time::SECOND, proxy: http::proxy_from_environment, tls_client_config: tls_config } }
    let mutable resp: &http::Response = nil
    (resp, err) = client.get(source)
    if err != nil {
        return (nil, err)
    }
    defer resp.body.close()
    if resp.status_code != http::STATUS_OK {
        return (nil, status_code_error(resp))
    }
    return profile::parse(resp.body)
}

function status_code_error(resp: &http::Response) -> Error {
    if resp.header.get("X-Go-Pprof") != "" and strings::contains(resp.header.get("Content-Type"), "text/plain") {
        {
            let (body, err) = io::read_all(resp.body)
            if err == nil {
                return fmt::errorf("server response: %s - %s", resp.status, body)
            }
        }
    }
    return fmt::errorf("server response: %s", resp.status)
}

// CPU_PROFILE_HANDLER is the Go pprof CPU profile handler URL.
const CPU_PROFILE_HANDLER = "/debug/pprof/profile"

// adjust_url applies the duration/timeout values and Go specific defaults.
function adjust_url(source: string, mutable duration: time::Duration, mutable timeout: time::Duration) -> (string, time::Duration) {
    let (mutable u, mutable err) = url::parse(source)
    if err != nil or (u.host == "" and u.scheme != "" and u.scheme != "file") {
        (u, err) = url::parse("http://" + source)
    }
    if err != nil or u.host == "" {
        return ("", 0)
    }
    if u.path == "" or u.path == "/" {
        u.path = CPU_PROFILE_HANDLER
    }
    let values = u.query()
    if duration > 0 {
        values.set("seconds", fmt::sprint(duration.seconds() as integer))
    } else {
        {
            let url_seconds = values.get("seconds")
            if url_seconds != "" {
                {
                    let (us, err) = strconv::parse_int(url_seconds, 10, 32)
                    if err == nil {
                        duration = (us as time::Duration) * time::SECOND
                    }
                }
            }
        }
    }
    if timeout <= 0 {
        if duration > 0 {
            timeout = duration + duration / 2
        } else {
            timeout = 60 * time::SECOND
        }
    }
    u.raw_query = values.encode()
    return (u.string(), timeout)
}

// ObjTool implements driver.ObjTool using Go libraries
// (instead of invoking GNU binutils).
struct ObjTool {
    mu: sync::Mutex,
    disasm_cache: {string: &disasm::Disasm},
}

export function (&ObjTool).open(name: string, start: uint64, limit: uint64, offset: uint64, relocation_symbol: string) -> (driver::ObjFile, Error) {
    let (mutable of, err) = objfile::open(name)
    if err != nil {
        return (nil, err)
    }
    let mutable f = &File { name_field: name, file: of }
    if start != 0 {
        {
            let (load, err) = of.load_address()
            if err == nil {
                f.offset = start - load
            }
        }
    }
    return (f, nil)
}

export function (&ObjTool).demangle(names: [string]) -> ({string: string}, Error) {
    return (({string: string})::new(), nil)
}

export function (mutable t: &ObjTool).disasm(file: string, start: uint64, end: uint64, intel_syntax: boolean) -> ([driver::Inst], Error) {
    if intel_syntax {
        return (nil, fmt::errorf("printing assembly in Intel syntax is not supported"))
    }
    let (mutable d, err) = t.cached_disasm(file)
    if err != nil {
        return (nil, err)
    }
    let mutable asm: [driver::Inst] = nil
    d.decode(start, end, nil, false, function(pc: uint64, size: uint64, file: string, line: integer, text: string) {
        asm = asm.appending(driver::Inst { addr: pc, file: file, line: line, text: text })
    })
    return (asm, nil)
}

function (mutable t: &ObjTool).cached_disasm(file: string) -> (&disasm::Disasm, Error) {
    t.mu.lock()
    defer t.mu.unlock()
    if t.disasm_cache == nil {
        t.disasm_cache = ({string: &disasm::Disasm})::new()
    }
    let mutable d = t.disasm_cache[file]
    if d != nil {
        return (d, nil)
    }
    let (mutable f, mutable err) = objfile::open(file)
    if err != nil {
        return (nil, err)
    }
    (d, err) = disasm::disasm_for_file(f)
    f.close()
    if err != nil {
        return (nil, err)
    }
    t.disasm_cache[file] = d
    return (d, nil)
}

export function (&ObjTool).set_config(config: string) {
}

// File implements driver.ObjFile using Go libraries
// (instead of invoking GNU binutils).
// A file represents a single executable being analyzed.
struct File {
    name_field: string,
    offset: uint64,
    sym: [objfile::Sym],
    file: &objfile::File,
    pcln: objfile::Liner,
    tried_dwarf: boolean,
    dwarf: &dwarf::Data,
}

export function (f: &File).name() -> string {
    return f.name_field
}

export function (f: &File).obj_addr(addr: uint64) -> (uint64, Error) {
    return (addr - f.offset, nil)
}

export function (f: &File).build_id() -> string {
    return ""
}

export function (mutable f: &File).source_line(mutable addr: uint64) -> ([driver::Frame], Error) {
    if f.pcln == nil {
        let (pcln, err) = f.file.pc_line_table()
        if err != nil {
            return (nil, err)
        }
        f.pcln = pcln
    }
    addr -= f.offset
    let (file, line, fn) = f.pcln.pc_to_line(addr)
    if fn != nil {
        let frame: [driver::Frame] = [driver::Frame { func: fn.sym.name, file: file, line: line }]
        return (frame, nil)
    }
    let frames = f.dwarf_source_line(addr)
    if frames != nil {
        return (frames, nil)
    }
    return (nil, fmt::errorf("no line information for PC=%#x", addr))
}

// File.dwarf_source_line tries to get file/line information using DWARF.
// This is for C functions that appear in the profile.
// Returns nil if there is no information available.
function (mutable f: &File).dwarf_source_line(addr: uint64) -> [driver::Frame] {
    if f.dwarf == nil and not f.tried_dwarf {
        (f.dwarf, _) = f.file.dwarf()
        f.tried_dwarf = true
    }
    if f.dwarf != nil {
        let mutable r = f.dwarf.reader()
        let (unit_val, err) = r.seek_pc(addr)
        if err == nil {
            {
                let frames = f.dwarf_source_line_entry(r, unit_val, addr)
                if frames != nil {
                    return frames
                }
            }
        }
    }
    return nil
}

// File.dwarf_source_line_entry tries to get file/line information from a
// DWARF compilation unit. Returns nil if it doesn't find anything.
function (mutable f: &File).dwarf_source_line_entry(mutable r: &dwarf::Reader, entry: &dwarf::Entry, addr: uint64) -> [driver::Frame] {
    let (mutable lines, err) = f.dwarf.line_reader(entry)
    if err != nil {
        return nil
    }
    let mutable lentry = dwarf::LineEntry {}
    {
        let err = lines.seek_pc(addr, &lentry)
        if err != nil {
            return nil
        }
    }
    let mutable name = ""
    label 'find_name:
    let (mutable entry, mutable err) = r.next()
    while entry != nil and err == nil {
        if entry.tag == dwarf::TAG_SUBPROGRAM {
            let (ranges, err) = f.dwarf.ranges(entry)
            if err != nil {
                return nil
            }
            for pcs in ranges {
                if pcs[0] <= addr and addr < pcs[1] {
                    let mutable ok: boolean = false
                    (name, ok) = try_as<string>(entry.val(dwarf::ATTR_NAME))
                    if ok {
                        break 'find_name
                    }
                }
            }
        }
        (entry, err) = r.next()
    }
    let frames: [driver::Frame] = [driver::Frame { func: name, file: lentry.file.name, line: lentry.line }]
    return frames
}

export function (mutable f: &File).symbols(mutable r: &regexp::Regexp, addr: uint64) -> ([&driver::Sym], Error) {
    if f.sym == nil {
        let (sym, err) = f.file.symbols()
        if err != nil {
            return (nil, err)
        }
        f.sym = sym
    }
    let mutable out: [&driver::Sym] = nil
    for s in f.sym {
        if s.addr == 0 and s.size == 0 {
            continue
        }
        if (r == nil or r.match_string(s.name)) and (addr == 0 or (s.addr <= addr and addr < s.addr + (s.size as uint64))) {
            out = out.appending(&driver::Sym { name: [s.name], file: f.name_field, start: s.addr, end: s.addr + (s.size as uint64) - 1 })
        }
    }
    return (out, nil)
}

export function (mutable f: &File).close() -> Error {
    f.file.close()
    return nil
}

// new_ui will be set in readlineui.go in some platforms
// for interactive readline functionality.
let mutable new_ui = function() -> driver::UI {
    return nil
}
