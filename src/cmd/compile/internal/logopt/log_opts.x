// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/cmd/compile/internal/logopt/log_opts.x
module logopt

import cmd.internal.obj
import cmd.internal.src
import encoding.json
import fmt
import internal.buildcfg
import io
import log
import net.url
import os
import path.filepath
import sort
import strconv
import strings
import sync
import unicode

export struct VersionHeader {
    export version: integer `json:"version"`,
    export package: string `json:"package"`,
    export goos: string `json:"goos"`,
    export goarch: string `json:"goarch"`,
    export gc_version: string `json:"gc_version"`,
    export file: string `json:"file,omitempty"`,
}

export type DocumentURI = string

export struct Position {
    export line: uint `json:"line"`,
    export character_val: uint `json:"character"`,
}

// A Range in a text document expressed as (zero-based) start and end positions.
// A range is comparable to a selection in an editor. Therefore the end position is exclusive.
// If you want to specify a range that contains a line including the line ending character(s)
// then use an end position denoting the start of the next line.
export struct Range {
    export start: Position `json:"start"`,
    export end: Position `json:"end"`,
}

// A Location represents a location inside a resource, such as a line inside a text file.
export struct Location {
    export uri: DocumentURI `json:"uri"`,
    export range: Range `json:"range"`,
}

// DiagnosticRelatedInformation defined:
// Represents a related message and source code location for a diagnostic. This should be
// used to point to code locations that cause or related to a diagnostics, e.g when duplicating
// a symbol in a scope.
export struct DiagnosticRelatedInformation {
    export location: Location `json:"location"`,
    export message: string `json:"message"`,
}

// DiagnosticSeverity defines constants
export type DiagnosticSeverity = uint

// SEVERITY_INFORMATION defined:
// Reports an information.
export const SEVERITY_INFORMATION: DiagnosticSeverity = 3

// DiagnosticTag defines constants
export type DiagnosticTag = uint

// Diagnostic defined:
// Represents a diagnostic, such as a compiler error or warning. Diagnostic objects
// are only valid in the scope of a resource.
export struct Diagnostic {
    export range: Range `json:"range"`,
    export severity: DiagnosticSeverity `json:"severity,omitempty"`,
    export code: string `json:"code,omitempty"`,
    export source: string `json:"source,omitempty"`,
    export message: string `json:"message"`,
    export tags: [DiagnosticTag] `json:"tags,omitempty"`,
    export related_information: [DiagnosticRelatedInformation] `json:"relatedInformation,omitempty"`,
}

// A LoggedOpt is what the compiler produces and accumulates,
// to be converted to JSON for human or IDE consumption.
export struct LoggedOpt {
    pos: src::XPos,
    last_pos: src::XPos,
    compiler_pass: string,
    function_name: string,
    what: string,
    target: [any],
}

type LogFormat = uint8

export const NONE: LogFormat = 0

export const JSON0: LogFormat = 1

export let mutable format = NONE

let mutable dest: string

// log_json_option parses and validates the version,directory value attached to the -json compiler flag.
export function log_json_option(flag_value: string) {
    let (version, directory) = parse_log_flag("json", flag_value)
    if version != 0 {
        log::fatal("-json version must be 0")
    }
    dest = check_log_path(directory)
    format = JSON0
}

// parse_log_flag checks the flag passed to -json
// for version,destination format and returns the two parts.
function parse_log_flag(flag: string, value: string) -> (integer, string) {
    let mutable version: integer = 0
    let mutable directory: string = ""
    if format != NONE {
        log::fatal("Cannot repeat -json flag")
    }
    let comma_at = strings::index(value, ",")
    if comma_at <= 0 {
        log::fatalf("-%s option should be '<version>,<destination>' where <version> is a number", flag)
    }
    let (v, err) = strconv::atoi(value[..<comma_at])
    if err != nil {
        log::fatalf("-%s option should be '<version>,<destination>' where <version> is a number: err=%v", flag, err)
    }
    version = v
    directory = value[comma_at + 1..]
    return (version, directory)
}

// is_windows_drive_uri_path returns true if the file URI is of the format used by
// Windows URIs. The url.Parse package does not specially handle Windows paths
// (see golang/go#6027), so we check if the URI path has a drive prefix (e.g. "/C:").
// (copied from tools/internal/span/uri.go)
// this is less comprehensive that the processing in filepath.IsAbs on Windows.
function is_windows_drive_uri_path(uri: string) -> boolean {
    if uri.length() < 4 {
        return false
    }
    return uri[0] == '/' and unicode::is_letter(uri[1] as character) and uri[2] == ':'
}

function parse_log_path(mutable destination: string) -> (string, string) {
    if filepath::is_abs(destination) {
        return (filepath::clean(destination), "")
    }
    if strings::has_prefix(destination, "file://") {
        let (uri, err) = url::parse(destination)
        if err != nil {
            return ("", fmt::sprintf("optimizer logging destination looked like file:// URI but failed to parse: err=%v", err))
        }
        destination = uri.host + uri.path
        if is_windows_drive_uri_path(destination) {
            destination = destination[1..]
        }
        return (filepath::clean(destination), "")
    }
    return ("", fmt::sprintf("optimizer logging destination %s was neither %s-prefixed directory nor file://-prefixed file URI", destination, filepath::SEPARATOR as string))
}

// check_log_path does superficial early checking of the string specifying
// the directory to which optimizer logging is directed, and if
// it passes the test, stores the string in LO_dir.
function check_log_path(destination: string) -> string {
    let (path, complaint) = parse_log_path(destination)
    if complaint != "" {
        log::fatal(complaint)
    }
    let err = os::mkdir_all(path, 0o755)
    if err != nil {
        log::fatalf("optimizer logging destination '<version>,<directory>' but could not create <directory>: err=%v", err)
    }
    return path
}

let mutable logged_opts: [&LoggedOpt]

let mutable mu = sync::Mutex {}

// new_logged_opt allocates a new LoggedOpt, to later be passed to either NewLoggedOpt or LogOpt as "args".
// Pos is the source position (including inlining), what is the message, pass is which pass created the message,
// funcName is the name of the function
// A typical use for this to accumulate an explanation for a missed optimization, for example, why did something escape?
export function new_logged_opt(pos: src::XPos, last_pos: src::XPos, what: string, mutable pass: string, func_name: string, args: [any]...) -> &LoggedOpt {
    pass = strings::replace_all(pass, " ", "_")
    return &LoggedOpt { pos: pos, last_pos: last_pos, compiler_pass: pass, function_name: func_name, what: what, target: args }
}

// log_opt logs information about a (usually missed) optimization performed by the compiler.
// Pos is the source position (including inlining), what is the message, pass is which pass created the message,
// funcName is the name of the function.
export function log_opt(pos: src::XPos, what: string, pass: string, func_name: string, args: [any]...) {
    if format == NONE {
        return
    }
    let lo = new_logged_opt(pos, pos, what, pass, func_name, args...)
    mu.lock()
    defer mu.unlock()
    logged_opts = logged_opts.appending(lo)
}

// log_opt_range is the same as LogOpt, but includes the ability to express a range of positions,
// not just a point.
export function log_opt_range(pos: src::XPos, last_pos: src::XPos, what: string, pass: string, func_name: string, args: [any]...) {
    if format == NONE {
        return
    }
    let lo = new_logged_opt(pos, last_pos, what, pass, func_name, args...)
    mu.lock()
    defer mu.unlock()
    logged_opts = logged_opts.appending(lo)
}

// enabled returns whether optimization logging is enabled.
export function enabled() -> boolean {
    when format is {
        NONE => {
            return false
        }
        JSON0 => {
            return true
        }
    }
    panic("Unexpected optimizer-logging level")
}

// ByPos sorts diagnostics by source position.
struct ByPos {
    ctxt: &obj::Link,
    a: [&LoggedOpt],
}

export function (x: ByPos).len() -> integer {
    return x.a.length()
}

export function (mutable x: ByPos).less(i: integer, j: integer) -> boolean {
    return x.ctxt.outermost_pos(x.a[i].pos).before(x.ctxt.outermost_pos(x.a[j].pos))
}

export function (mutable x: ByPos).swap(i: integer, j: integer) {
    (x.a[i], x.a[j]) = (x.a[j], x.a[i])
}

function writer_for_lsp(subdirpath: string, file: string) -> io::WriteCloser {
    let mutable basename = file
    let lastslash = strings::last_index_any(basename, "\\/")
    if lastslash != -1 {
        basename = basename[lastslash + 1..]
    }
    let lastdot = strings::last_index(basename, ".go")
    if lastdot != -1 {
        basename = basename[..<lastdot]
    }
    basename = url::path_escape(basename)
    let p = filepath::join(subdirpath, basename + ".json")
    let (w, err) = os::create(p)
    if err != nil {
        log::fatalf("Could not create file %s for logging optimizer actions, %v", p, err)
    }
    return w
}

function fix_slash(f: string) -> string {
    if os::PATH_SEPARATOR == '/' {
        return f
    }
    return strings::replace_all(f, os::PATH_SEPARATOR as string, "/")
}

function uri_ify(f: string) -> DocumentURI {
    let mutable url = url::URL { scheme: "file", path: fix_slash(f) }
    return url.string() as DocumentURI
}

// Return filename, replacing a first occurrence of $GOROOT with the
// actual value of the GOROOT (because LSP does not speak "$GOROOT").
function uprooted_path(filename: string) -> string {
    if filename == "" {
        return "__unnamed__"
    }
    if buildcfg::goroot == "" or not strings::has_prefix(filename, "$GOROOT/") {
        return filename
    }
    return buildcfg::goroot + filename["$GOROOT".length()..]
}

// flush_logged_opts flushes all the accumulated optimization log entries.
export function flush_logged_opts(ctxt: &obj::Link, mutable slash_pkg_path: string) {
    if format == NONE {
        return
    }
    sort::stable(ByPos { ctxt: ctxt, a: logged_opts })
    when format is {
        JSON0 => {
            let pos_tmp: [src::Pos] = nil
            let last_tmp: [src::Pos] = nil
            let mutable encoder: &json::Encoder = nil
            let mutable w: io::WriteCloser = nil
            if slash_pkg_path == "" {
                slash_pkg_path = "\000"
            }
            let subdirpath = filepath::join(dest, url::path_escape(slash_pkg_path))
            let err = os::mkdir_all(subdirpath, 0o755)
            if err != nil {
                log::fatalf("Could not create directory %s for logging optimizer actions, %v", subdirpath, err)
            }
            let mutable diagnostic = Diagnostic { source: "go compiler", severity: SEVERITY_INFORMATION }
            let mutable current_file = ""
            for x in logged_opts {
                let (pos_tmp, p0) = parse_pos(ctxt, x.pos, pos_tmp)
                let (last_tmp, l0) = parse_pos(ctxt, x.last_pos, last_tmp)
                let p0f = uprooted_path(p0.filename())
                if current_file != p0f {
                    if w != nil {
                        w.close()
                    }
                    current_file = p0f
                    w = writer_for_lsp(subdirpath, current_file)
                    encoder = json::new_encoder(w)
                    encoder.encode(VersionHeader {
                        version: 0,
                        package: slash_pkg_path,
                        goos: buildcfg::goos,
                        goarch: buildcfg::goarch,
                        gc_version: buildcfg::version,
                        file: current_file,
                    })
                }
                let mutable target: string = ""
                if x.target.length() > 0 {
                    target = fmt::sprint(x.target[0])
                }
                diagnostic.code = x.what
                diagnostic.message = target
                diagnostic.range = new_range(p0, l0)
                diagnostic.related_information = diagnostic.related_information[..<0]
                append_inlined_pos(pos_tmp, last_tmp, &diagnostic)
                if x.target.length() > 1 {
                    when x.target[1] is {
                        [&LoggedOpt] as y => {
                            for z in y {
                                let (pos_tmp, p0) = parse_pos(ctxt, z.pos, pos_tmp)
                                let (last_tmp, l0) = parse_pos(ctxt, z.last_pos, last_tmp)
                                let loc = new_location(p0, l0)
                                let mutable msg = z.what
                                if z.target.length() > 0 {
                                    msg = msg + ": " + fmt::sprint(z.target[0])
                                }
                                diagnostic.related_information = diagnostic.related_information.appending(DiagnosticRelatedInformation { location: loc, message: msg })
                                append_inlined_pos(pos_tmp, last_tmp, &diagnostic)
                            }
                        }
                    }
                }
                encoder.encode(diagnostic)
            }
            if w != nil {
                w.close()
            }
        }
    }
}

// new_range returns a single-position Range for the compiler source location p.
function new_range(p: src::Pos, last: src::Pos) -> Range {
    return Range { start: Position { line: p.line(), character_val: p.col() }, end: Position { line: last.line(), character_val: last.col() } }
}

// new_location returns the Location for the compiler source location p.
function new_location(p: src::Pos, last: src::Pos) -> Location {
    let loc = Location { uri: uri_ify(uprooted_path(p.filename())), range: new_range(p, last) }
    return loc
}

// append_inlined_pos extracts inlining information from posTmp and append it to diagnostic.
function append_inlined_pos(pos_tmp: [src::Pos], last_tmp: [src::Pos], mutable diagnostic: &Diagnostic) {
    {
        let mutable i = 1
        while i < pos_tmp.length() {
            let loc = new_location(pos_tmp[i], last_tmp[i])
            diagnostic.related_information = diagnostic.related_information.appending(DiagnosticRelatedInformation { location: loc, message: "inlineLoc" })
            i += 1
        }
    }
}

// parse_pos expands a src.XPos into a slice of src.Pos, with the outermost first.
// It returns the slice, and the outermost.
function parse_pos(mutable ctxt: &obj::Link, pos: src::XPos, mutable pos_tmp: [src::Pos]) -> ([src::Pos], src::Pos) {
    pos_tmp = pos_tmp[..<0]
    ctxt.all_pos(pos, function(p: src::Pos) {
        pos_tmp = pos_tmp.appending(p)
    })
    return (pos_tmp, pos_tmp[0])
}
