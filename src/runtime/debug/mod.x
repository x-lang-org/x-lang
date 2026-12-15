// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/runtime/debug/mod.x
module debug

import fmt
import runtime
import strconv
import strings
import unsafe as _

// exported from runtime.
extern function modinfo() -> string

//x:linkname read_build_info runtime/debug.ReadBuildInfo
// read_build_info returns the build information embedded
// in the running binary. The information is available only
// in binaries built with module support.
export function read_build_info() -> (&BuildInfo, boolean) {
    let mutable data = modinfo()
    if data.length() < 32 {
        return (nil, false)
    }
    data = data[16..<data.length() - 16]
    let (mutable bi, err) = parse_build_info(data)
    if err != nil {
        return (nil, false)
    }
    bi.go_version = runtime::version()
    return (bi, true)
}

// BuildInfo represents the build information read from a Go binary.
export struct BuildInfo {
    export go_version: string `json:",omitempty"`,
    export path: string `json:",omitempty"`,
    export main: Module `json:""`,
    export deps: [&Module] `json:",omitempty"`,
    export settings: [BuildSetting] `json:",omitempty"`,
}

// A Module describes a single module included in a build.
export struct Module {
    export path: string `json:",omitempty"`,
    export version: string `json:",omitempty"`,
    export sum: string `json:",omitempty"`,
    export replace: &Module `json:",omitempty"`,
}

// A BuildSetting is a key-value pair describing one setting that influenced a build.
// Defined keys include:
// - -buildmode: the buildmode flag used (typically "exe")
// - -compiler: the compiler toolchain flag used (typically "gc")
// - CGO_ENABLED: the effective CGO_ENABLED environment variable
// - CGO_CFLAGS: the effective CGO_CFLAGS environment variable
// - CGO_CPPFLAGS: the effective CGO_CPPFLAGS environment variable
// - CGO_CXXFLAGS:  the effective CGO_CXXFLAGS environment variable
// - CGO_LDFLAGS: the effective CGO_LDFLAGS environment variable
// - DefaultGODEBUG: the effective GODEBUG settings
// - GOARCH: the architecture target
// - GOAMD64/GOARM/GO386/etc: the architecture feature level for GOARCH
// - GOOS: the operating system target
// - GOFIPS140: the frozen FIPS 140-3 module version, if any
// - vcs: the version control system for the source tree where the build ran
// - vcs.revision: the revision identifier for the current commit or checkout
// - vcs.time: the modification time associated with vcs.revision, in RFC3339 format
// - vcs.modified: true or false indicating whether the source tree had local modifications
export struct BuildSetting {
    export key: string `json:",omitempty"`,
    export value: string `json:",omitempty"`,
}

//x:linkname quote_key runtime/debug.quoteKey
// quote_key reports whether key is required to be quoted.
function quote_key(key: string) -> boolean {
    return key.length() == 0 or strings::contains_any(key, "= \t\r\n\"`")
}

//x:linkname quote_value runtime/debug.quoteValue
// quote_value reports whether value is required to be quoted.
function quote_value(value: string) -> boolean {
    return strings::contains_any(value, " \t\r\n\"`")
}

// BuildInfo.string returns a string representation of a `BuildInfo`.
export function (bi: &BuildInfo).string() -> string {
    let mutable buf = &strings::Builder {}
    if bi.go_version != "" {
        fmt::fprintf(buf, "go\t%s\n", bi.go_version)
    }
    if bi.path != "" {
        fmt::fprintf(buf, "path\t%s\n", bi.path)
    }
    let mutable format_mod: (string, Module) -> unit = nil
    format_mod = function(word: string, m: Module) {
        buf.write_string(word)
        buf.write_byte('\t')
        buf.write_string(m.path)
        buf.write_byte('\t')
        buf.write_string(m.version)
        if m.replace == nil {
            buf.write_byte('\t')
            buf.write_string(m.sum)
        } else {
            buf.write_byte('\n')
            format_mod("=>", *m.replace)
        }
        buf.write_byte('\n')
    }
    if bi.main != (Module {}) {
        format_mod("mod", bi.main)
    }
    for dep in bi.deps {
        format_mod("dep", *dep)
    }
    for s in bi.settings {
        let mutable key = s.key
        if quote_key(key) {
            key = strconv::quote(key)
        }
        let mutable value = s.value
        if quote_value(value) {
            value = strconv::quote(value)
        }
        fmt::fprintf(buf, "build\t%s=%s\n", key, value)
    }
    return buf.string()
}

//x:linkname parse_build_info runtime/debug.ParseBuildInfo
// parse_build_info parses the string returned by `&BuildInfo.string`,
// restoring the original `BuildInfo`,
// except that the GoVersion field is not set.
// Programs should normally not call this function,
// but instead call `read_build_info`, [debug/buildinfo.ReadFile],
// or [debug/buildinfo.Read].
export function parse_build_info(mutable data: string) -> (mutable bi: &BuildInfo, mutable err: Error) {
    let mutable line_num = 1
    defer function() {
        if err != nil {
            err = fmt::errorf("could not parse Go build info: line %d: %w", line_num, err)
        }
    }()
    const PATH_LINE = "path\t"
    const MOD_LINE = "mod\t"
    const DEP_LINE = "dep\t"
    const REP_LINE = "=>\t"
    const BUILD_LINE = "build\t"
    const NEWLINE = "\n"
    const TAB = "\t"
    let read_module_line = function(elem: [string]) -> (Module, Error) {
        if elem.length() != 2 and elem.length() != 3 {
            return (Module {}, fmt::errorf("expected 2 or 3 columns; got %d", elem.length()))
        }
        let version = elem[1]
        let mutable sum = ""
        if elem.length() == 3 {
            sum = elem[2]
        }
        return (Module { path: elem[0], version: version, sum: sum }, nil)
    }
    bi = &BuildInfo {}
    let mutable last: &Module = nil
    let mutable line: string = ""
    let mutable ok: boolean = false
    while data.length() > 0 {
        (line, data, ok) = strings::cut(data, NEWLINE)
        if not ok {
            break
        }
        when {
            strings::has_prefix(line, PATH_LINE) => {
                let elem = line[PATH_LINE.length()..]
                bi.path = elem
            }
            strings::has_prefix(line, MOD_LINE) => {
                let elem = strings::split(line[MOD_LINE.length()..], TAB)
                last = &bi.main
                (*last, err) = read_module_line(elem)
                if err != nil {
                    return (nil, err)
                }
            }
            strings::has_prefix(line, DEP_LINE) => {
                let elem = strings::split(line[DEP_LINE.length()..], TAB)
                last = &Module {}
                bi.deps = bi.deps.appending(last)
                (*last, err) = read_module_line(elem)
                if err != nil {
                    return (nil, err)
                }
            }
            strings::has_prefix(line, REP_LINE) => {
                let elem = strings::split(line[REP_LINE.length()..], TAB)
                if elem.length() != 3 {
                    return (nil, fmt::errorf("expected 3 columns for replacement; got %d", elem.length()))
                }
                if last == nil {
                    return (nil, fmt::errorf("replacement with no module on previous line"))
                }
                last.replace = &Module { path: elem[0], version: elem[1], sum: elem[2] }
                last = nil
            }
            strings::has_prefix(line, BUILD_LINE) => {
                let kv = line[BUILD_LINE.length()..]
                if kv.length() < 1 {
                    return (nil, fmt::errorf("build line missing '='"))
                }
                let mutable key: string = ""
                let mutable raw_value: string = ""
                when kv[0] is {
                    '=' => {
                        return (nil, fmt::errorf("build line with missing key"))
                    }
                    '`' | '"' => {
                        let (raw_key, err) = strconv::quoted_prefix(kv)
                        if err != nil {
                            return (nil, fmt::errorf("invalid quoted key in build line"))
                        }
                        if kv.length() == raw_key.length() {
                            return (nil, fmt::errorf("build line missing '=' after quoted key"))
                        }
                        {
                            let c = kv[raw_key.length()]
                            if c != '=' {
                                return (nil, fmt::errorf("unexpected character after quoted key: %q", c))
                            }
                        }
                        (key, _) = strconv::unquote(raw_key)
                        raw_value = kv[raw_key.length() + 1..]
                    }
                    _ => {
                        let mutable ok: boolean = false
                        (key, raw_value, ok) = strings::cut(kv, "=")
                        if not ok {
                            return (nil, fmt::errorf("build line missing '=' after key"))
                        }
                        if quote_key(key) {
                            return (nil, fmt::errorf("unquoted key %q must be quoted", key))
                        }
                    }
                }
                let mutable value: string = ""
                if raw_value.length() > 0 {
                    when raw_value[0] is {
                        '`' | '"' => {
                            let mutable err: Error = nil
                            (value, err) = strconv::unquote(raw_value)
                            if err != nil {
                                return (nil, fmt::errorf("invalid quoted value in build line"))
                            }
                        }
                        _ => {
                            value = raw_value
                            if quote_value(value) {
                                return (nil, fmt::errorf("unquoted value %q must be quoted", value))
                            }
                        }
                    }
                }
                bi.settings = bi.settings.appending(BuildSetting { key: key, value: value })
            }
        }
        line_num += 1
    }
    return (bi, nil)
}
