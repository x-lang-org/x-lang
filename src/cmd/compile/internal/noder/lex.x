// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/lex.go
module noder

import fmt
import internal.buildcfg
import strconv
import strings
import cmd.compile.internal.ir
import cmd.compile.internal.syntax

function is_space(c: character) -> boolean {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r'
}

function is_quoted(s: string) -> boolean {
    return s.length() >= 2 and s[0] == '"' and s[s.length() - 1] == '"'
}

const FUNC_PRAGMAS = ir::NOINTERFACE | ir::NOESCAPE | ir::NORACE | ir::NOSPLIT | ir::NOINLINE | ir::NO_CHECK_PTR | ir::REGISTER_PARAMS | ir::CGO_UNSAFE_ARGS | ir::UINTPTR_KEEP_ALIVE | ir::UINTPTR_ESCAPES | ir::SYSTEMSTACK | ir::NOWRITEBARRIER | ir::NOWRITEBARRIERREC | ir::YESWRITEBARRIERREC

function pragma_flag(verb: string) -> ir::PragmaFlag {
    when verb is {
        "go:build" => {
            return ir::GO_BUILD_PRAGMA
        }
        "go:nointerface" => {
            if buildcfg::experiment.flags.field_track {
                return ir::NOINTERFACE
            }
        }
        "go:noescape" => {
            return ir::NOESCAPE
        }
        "go:norace" => {
            return ir::NORACE
        }
        "go:nosplit" => {
            return ir::NOSPLIT | ir::NO_CHECK_PTR
        }
        "go:noinline" => {
            return ir::NOINLINE
        }
        "go:nocheckptr" => {
            return ir::NO_CHECK_PTR
        }
        "go:systemstack" => {
            return ir::SYSTEMSTACK
        }
        "go:nowritebarrier" => {
            return ir::NOWRITEBARRIER
        }
        "go:nowritebarrierrec" => {
            return ir::NOWRITEBARRIERREC | ir::NOWRITEBARRIER
        }
        "go:yeswritebarrierrec" => {
            return ir::YESWRITEBARRIERREC
        }
        "go:cgo_unsafe_args" => {
            return ir::CGO_UNSAFE_ARGS | ir::NO_CHECK_PTR
        }
        "go:uintptrkeepalive" => {
            return ir::UINTPTR_KEEP_ALIVE
        }
        "go:uintptrescapes" => {
            return ir::UINTPTR_ESCAPES | ir::UINTPTR_KEEP_ALIVE
        }
        "go:registerparams" => {
            return ir::REGISTER_PARAMS
        }
    }
    return 0
}

// Noder.pragcgo is called concurrently if files are parsed concurrently.
function (mutable p: &Noder).pragcgo(pos: syntax::Pos, text: string) {
    let mutable f = pragma_fields(text)
    let verb = strings::trim_prefix(f[0], "go:")
    f[0] = verb
    when verb is {
        "cgo_export_static" | "cgo_export_dynamic" => {
            when {
                f.length() == 2 and not is_quoted(f[1]) => {
                }
                f.length() == 3 and not is_quoted(f[1]) and not is_quoted(f[2]) => {
                }
                _ => {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("usage: //go:%s local [remote]", verb) })
                    return
                }
            }
            for sym_name in f[1..] {
                if strings::contains(sym_name, ",") {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("invalid symbol name %q in //go:%s", sym_name, verb) })
                    return
                }
            }
        }
        "cgo_import_dynamic" => {
            when {
                f.length() == 2 and not is_quoted(f[1]) => {
                }
                f.length() == 3 and not is_quoted(f[1]) and not is_quoted(f[2]) => {
                }
                f.length() == 4 and not is_quoted(f[1]) and not is_quoted(f[2]) and is_quoted(f[3]) => {
                    let mutable err: Error = nil
                    (f[3], err) = strconv::unquote(f[3])
                    if err != nil {
                        p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:cgo_import_dynamic local [remote [\"library\"]]" })
                        return
                    }
                    if buildcfg::goos == "aix" and f[3] != "" {
                        let n = strings::split(f[3], "/")
                        if n.length() != 2 or not strings::has_suffix(n[0], ".a") or (not strings::has_suffix(n[1], ".o") and not strings::contains(n[1], ".so.")) {
                            p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:cgo_import_dynamic local [remote [\"lib.a/object.o\"]]" })
                            return
                        }
                    }
                }
                _ => {
                    p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:cgo_import_dynamic local [remote [\"library\"]]" })
                    return
                }
            }
            let mutable end = f.length()
            if end > 3 {
                end = 3
            }
            for sym_name in f[1..<end] {
                if strings::contains(sym_name, ",") {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("invalid symbol name %q in //go:%s", sym_name, verb) })
                    return
                }
            }
        }
        "cgo_import_static" => {
            when {
                f.length() == 2 and not is_quoted(f[1]) => {
                }
                _ => {
                    p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:cgo_import_static local" })
                    return
                }
            }
            if strings::contains(f[1], ",") {
                p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("invalid symbol name %q in //go:%s", f[1], verb) })
                return
            }
        }
        "cgo_dynamic_linker" => {
            when {
                f.length() == 2 and is_quoted(f[1]) => {
                    let mutable err: Error = nil
                    (f[1], err) = strconv::unquote(f[1])
                    if err != nil {
                        p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:cgo_dynamic_linker \"path\"" })
                        return
                    }
                }
                _ => {
                    p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:cgo_dynamic_linker \"path\"" })
                    return
                }
            }
            if strings::contains(f[1], ",") {
                p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("invalid path %q in //go:%s", f[1], verb) })
                return
            }
        }
        "cgo_ldflag" => {
            when {
                f.length() == 2 and is_quoted(f[1]) => {
                    let mutable err: Error = nil
                    (f[1], err) = strconv::unquote(f[1])
                    if err != nil {
                        p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:cgo_ldflag \"arg\"" })
                        return
                    }
                }
                _ => {
                    p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:cgo_ldflag \"arg\"" })
                    return
                }
            }
        }
        _ => {
            return
        }
    }
    p.pragcgobuf = p.pragcgobuf.appending(f)
}

// pragma_fields is similar to strings.FieldsFunc(s, isSpace)
// but does not split when inside double quoted regions and always
// splits before the start and after the end of a double quoted region.
// If a quote in s is not closed the part after the opening quote will
// not be returned as a field.
function pragma_fields(s: string) -> [string] {
    let mutable a: [string] = nil
    let mutable in_quote = false
    let mutable escaped = false
    let mutable field_start = -1
    for (i, c) in s {
        if escaped {
            escaped = false
            continue
        }
        if in_quote and c == '\\' {
            escaped = true
            continue
        }
        when {
            c == '"' => {
                if in_quote {
                    in_quote = false
                    a = a.appending(s[field_start..<i + 1])
                    field_start = -1
                } else {
                    in_quote = true
                    if field_start >= 0 {
                        a = a.appending(s[field_start..<i])
                    }
                    field_start = i
                }
            }
            not in_quote and is_space(c) => {
                if field_start >= 0 {
                    a = a.appending(s[field_start..<i])
                    field_start = -1
                }
            }
            _ => {
                if field_start == -1 {
                    field_start = i
                }
            }
        }
    }
    if not in_quote and field_start >= 0 {
        a = a.appending(s[field_start..])
    }
    return a
}
