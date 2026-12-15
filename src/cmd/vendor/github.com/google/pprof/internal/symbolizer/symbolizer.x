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
// Package symbolizer provides a routine to populate a profile with
// symbol, file and line number information. It relies on the
// addr2liner and demangle packages to do the actual work.

// X 0.0.3 — src/cmd/vendor/github.com/google/pprof/internal/symbolizer/symbolizer.x
module symbolizer

import fmt
import io
import net.http
import net.url
import path.filepath
import strings
import "github.com/google/pprof/internal/binutils"
import "github.com/google/pprof/internal/plugin"
import "github.com/google/pprof/internal/symbolz"
import "github.com/google/pprof/profile"
import "github.com/ianlancetaylor/demangle" as demangle_pkg

// Symbolizer implements the plugin.Symbolize interface.
export struct Symbolizer {
    export obj: plugin::ObjTool,
    export ui: plugin::UI,
    export transport: http::RoundTripper,
}

// test taps for dependency injection
let symbolz_symbolize = symbolz::symbolize

let local_symbolize = do_local_symbolize

let demangle_function = demangle

// Symbolizer.symbolize attempts to symbolize profile p. First uses binutils on
// local binaries; if the source is a URL it attempts to get any
// missed entries using symbolz.
export function (s: &Symbolizer).symbolize(mode: string, sources: plugin::MappingSources, p: &profile::Profile) -> Error {
    let mutable remote = true
    let mutable local = true
    let mutable fast = false
    let mutable force = false
    let mutable demangler_mode = ""
    for o in strings::split(strings::to_lower(mode), ":") {
        when o is {
            "" => {
                continue
            }
            "none" | "no" => {
                return nil
            }
            "local" => {
                (remote, local) = (false, true)
            }
            "fastlocal" => {
                (remote, local, fast) = (false, true, true)
            }
            "remote" => {
                (remote, local) = (true, false)
            }
            "force" => {
                force = true
            }
            _ => {
                {
                    let d = strings::trim_prefix(o, "demangle=")
                    when d is {
                        "full" | "none" | "templates" => {
                            demangler_mode = d
                            force = true
                            continue
                        }
                        "default" => {
                            continue
                        }
                    }
                }
                s.ui.print_err("ignoring unrecognized symbolization option: " + mode)
                s.ui.print_err("expecting -symbolize=[local|fastlocal|remote|none][:force][:demangle=[none|full|templates|default]")
            }
        }
    }
    let mutable err: Error = nil
    if local {
        {
            err = local_symbolize(p, fast, force, s.obj, s.ui)
            if err != nil {
                s.ui.print_err("local symbolization: " + err.error())
            }
        }
    }
    if remote {
        let post = function(source: string, post: string) -> ([byte], Error) {
            return post_url(source, post, s.transport)
        }
        {
            err = symbolz_symbolize(p, force, sources, post, s.ui)
            if err != nil {
                return err
            }
        }
    }
    demangle_function(p, force, demangler_mode)
    return nil
}

// post_url issues a POST to a URL over HTTP.
function post_url(source: string, post: string, tr: http::RoundTripper) -> ([byte], Error) {
    let mutable client = &http::Client { transport: tr }
    let (resp, err) = client.post(source, "application/octet-stream", strings::new_reader(post))
    if err != nil {
        return (nil, fmt::errorf("http post %s: %v", source, err))
    }
    defer resp.body.close()
    if resp.status_code != http::STATUS_OK {
        return (nil, fmt::errorf("http post %s: %v", source, status_code_error(resp)))
    }
    return io::read_all(resp.body)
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

// do_local_symbolize adds symbol and line number information to all locations
// in a profile. mode enables some options to control
// symbolization.
function do_local_symbolize(mutable prof: &profile::Profile, fast: boolean, force: boolean, obj: plugin::ObjTool, ui: plugin::UI) -> Error {
    if fast {
        {
            let (mutable bu, ok) = try_as<&binutils::Binutils>(obj)
            if ok {
                bu.set_fast_symbolization(true)
            }
        }
    }
    let mutable functions = ({profile::Function: &profile::Function})::new()
    let add_function = function(mutable f: &profile::Function) -> &profile::Function {
        {
            let fp = functions[*f]
            if fp != nil {
                return fp
            }
        }
        functions[*f] = f
        f.id = (prof.function.length() as uint64) + 1
        prof.function = prof.function.appending(f)
        return f
    }
    let mutable missing_binaries = false
    let mutable mapping_locs = ({&profile::Mapping: [&profile::Location]})::new()
    for l in prof.location {
        mapping_locs[l.mapping] = mapping_locs[l.mapping].appending(l)
    }
    for (midx, m) in prof.mapping {
        let locs = mapping_locs[m]
        if locs.length() == 0 {
            continue
        }
        if not force and (m.has_functions or m.has_filenames or m.has_line_numbers) {
            continue
        }
        if m.file == "" {
            if midx == 0 {
                ui.print_err("Main binary filename not available.")
                continue
            }
            missing_binaries = true
            continue
        }
        if m.unsymbolizable() {
            continue
        }
        if m.build_id == "" {
            {
                let (mutable u, err) = url::parse(m.file)
                if err == nil and u.is_abs() and strings::contains(strings::to_lower(u.scheme), "http") {
                    continue
                }
            }
        }
        let mutable name = filepath::base(m.file)
        if m.build_id != "" {
            name += fmt::sprintf(" (build ID %s)", m.build_id)
        }
        let (f, err) = obj.open(m.file, m.start, m.limit, m.offset, m.kernel_relocation_symbol)
        if err != nil {
            ui.print_err("Local symbolization failed for ", name, ": ", err)
            missing_binaries = true
            continue
        }
        {
            let fid = f.build_id()
            if m.build_id != "" and fid != "" and fid != m.build_id {
                ui.print_err("Local symbolization failed for ", name, ": build ID mismatch")
                f.close()
                continue
            }
        }
        symbolize_one_mapping(m, locs, f, add_function)
        f.close()
    }
    if missing_binaries {
        ui.print_err("Some binary filenames not available. Symbolization may be incomplete.\n" + "Try setting PPROF_BINARY_PATH to the search path for local binaries.")
    }
    return nil
}

function symbolize_one_mapping(mutable m: &profile::Mapping, locs: [&profile::Location], obj: plugin::ObjFile, add_function: (&profile::Function) -> &profile::Function) {
    for l in locs {
        let (stack, err) = obj.source_line(l.address)
        if err != nil or stack.length() == 0 {
            continue
        }
        l.line = ([profile::Line])::with_length(stack.length())
        l.is_folded = false
        for (i, frame) in stack {
            if frame.func != "" {
                m.has_functions = true
            }
            if frame.file != "" {
                m.has_filenames = true
            }
            if frame.line != 0 {
                m.has_line_numbers = true
            }
            let f = add_function(&profile::Function {
                name: frame.func,
                system_name: frame.func,
                filename: frame.file,
                start_line: frame.start_line as int64,
            })
            l.line[i] = profile::Line { function: f, line: frame.line as int64, column: frame.column as int64 }
        }
        if stack.length() > 0 {
            m.has_inline_frames = true
        }
    }
}

// demangle updates the function names in a profile with demangled C++
// names, simplified according to demanglerMode. If force is set,
// overwrite any names that appear already demangled.
export function demangle(prof: &profile::Profile, force: boolean, demangler_mode: string) {
    if force {
        for f in prof.function {
            if f.name != "" and f.system_name != "" {
                f.name = f.system_name
            }
        }
    }
    let options = demangler_mode_to_options(demangler_mode)
    if options.length() == 0 {
        return
    }
    for fn in prof.function {
        demangle_single_function(fn, options)
    }
}

function demangler_mode_to_options(demangler_mode: string) -> [demangle_pkg::Option] {
    when demangler_mode is {
        "" => {
            return [demangle_pkg::NO_PARAMS, demangle_pkg::NO_ENCLOSING_PARAMS, demangle_pkg::NO_TEMPLATE_PARAMS]
        }
        "templates" => {
            return [demangle_pkg::NO_PARAMS, demangle_pkg::NO_ENCLOSING_PARAMS]
        }
        "full" => {
            return [demangle_pkg::NO_CLONES]
        }
        "none" => {
            return ([demangle_pkg::Option])::with_length(0)
        }
    }
    panic(fmt::sprintf("unknown demanglerMode %s", demangler_mode))
}

function demangle_single_function(mutable fn: &profile::Function, opts: [demangle_pkg::Option]) {
    if fn.name != "" and fn.system_name != fn.name {
        return
    }
    {
        let demangled = demangle_pkg::filter(fn.system_name, opts...)
        if demangled != fn.system_name {
            fn.name = demangled
            return
        }
    }
    if strings::has_prefix(fn.system_name, "_") {
        {
            let demangled = demangle_pkg::filter(fn.system_name[1..], opts...)
            if demangled != fn.system_name[1..] {
                fn.name = demangled
                return
            }
        }
    }
    let mutable name = fn.system_name
    if looks_like_demangled_c_plus_plus(name) {
        for o in opts {
            when o is {
                demangle_pkg::NO_PARAMS => {
                    name = remove_matching(name, '(', ')')
                }
                demangle_pkg::NO_TEMPLATE_PARAMS => {
                    name = remove_matching(name, '<', '>')
                }
            }
        }
    }
    fn.name = name
}

// looks_like_demangled_c_plus_plus is a heuristic to decide if a name is
// the result of demangling C++. If so, further heuristics will be
// applied to simplify the name.
function looks_like_demangled_c_plus_plus(demangled: string) -> boolean {
    if strings::contains(demangled, ".<") {
        return false
    }
    if strings::contains(demangled, "]).") {
        return false
    }
    return strings::contains_any(demangled, "<>[]") or strings::contains(demangled, "::")
}

// remove_matching removes nested instances of start..end from name.
function remove_matching(mutable name: string, start: byte, end: byte) -> string {
    let s = (start as string) + (end as string)
    let mutable nesting: integer = 0
    let mutable first: integer = 0
    let mutable current: integer = 0
    {
        let mutable index = strings::index_any(name[current..], s)
        while index != -1 {
            {
                current += index
                when name[current] is {
                    start => {
                        nesting += 1
                        if nesting == 1 {
                            first = current
                        }
                    }
                    end => {
                        nesting -= 1
                        when {
                            nesting < 0 => {
                                return name
                            }
                            nesting == 0 => {
                                name = name[..<first] + name[current + 1..]
                                current = first - 1
                            }
                        }
                    }
                }
            }
            current += 1
            index = strings::index_any(name[current..], s)
        }
    }
    return name
}
