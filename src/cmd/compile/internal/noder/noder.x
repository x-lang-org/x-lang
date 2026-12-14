// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/noder/noder.go
module noder

import errors
import fmt
import internal.buildcfg
import os
import path.filepath
import runtime
import strconv
import strings
import unicode
import unicode.utf8
import cmd.compile.internal.base
import cmd.compile.internal.ir
import cmd.compile.internal.syntax
import cmd.compile.internal.typecheck
import cmd.compile.internal.types
import cmd.internal.objabi

export function load_package(filenames: [string]) {
    base::timer.start("fe", "parse")
    let sem = Channel<struct {}>::new(runtime::gomaxprocs(0) + 10)
    let mutable noders = ([&Noder])::with_length(filenames.length())
    for i in 0..<noders.length() {
        let mutable p = Noder { err: Channel<syntax::ErrorValue>::new() }
        noders[i] = &p
    }
    concurrently { function() {
        for (i, filename) in filenames {
            let mutable p = noders[i]
            sem.send(struct {})
            concurrently { function() {
                defer function() {
                    sem.receive()
                }()
                defer p.err.close()
                let fbase = syntax::new_file_base(filename)
                let (mutable f, err) = os::open(filename)
                if err != nil {
                    p.error(syntax::ErrorValue { msg: err.error() })
                    return
                }
                defer f.close()
                (p.file, _) = syntax::parse(fbase, f, p.error, p.pragma, syntax::CHECK_BRANCHES)
            }() }
        }
    }() }
    let mutable lines: uint = 0
    let mutable m = PosMap {}
    for p in noders {
        for e in p.err {
            base::errorf_at(m.make_x_pos(e.pos), 0, "%s", e.msg)
        }
        if p.file == nil {
            base::error_exit()
        }
        lines += p.file.eof.line()
    }
    base::timer.add_event(lines as int64, "lines")
    unified(m, noders)
}

// trim_filename returns the "trimmed" filename of b, which is the
// absolute filename after applying -trimpath processing. This
// filename form is suitable for use in object files and export data.
// If b's filename has already been trimmed (i.e., because it was read
// in from an imported package's export data), then the filename is
// returned unchanged.
function trim_filename(mutable b: &syntax::PosBase) -> string {
    let mutable filename = b.filename()
    if not b.trimmed() {
        let mutable dir = ""
        if b.is_file_base() {
            dir = base::ctxt.pathname
        }
        filename = objabi::abs_file(dir, filename, base::flag.trim_path)
    }
    return filename
}

// Noder transforms package syntax's AST into a Node tree.
struct Noder {
    file: &syntax::File,
    linknames: [Linkname],
    pragcgobuf: [[string]],
    err: Channel<syntax::ErrorValue>,
}

// Linkname records a //go:linkname or //go:linknamestd directive.
struct Linkname {
    pos: syntax::Pos,
    std: boolean,
    local: string,
    remote: string,
}

let un_ops: [ir::Op; 21] = [
    0, 0, ir::ONOT, ir::ORECV, 0, 0, 0, 0, 0, 0, 0, 0, 0, ir::OPLUS, ir::ONEG, 0, ir::OBITNOT,
    ir::ODEREF, 0, 0, ir::OADDR
]

let bin_ops: [ir::Op; 24] = [
    0, 0, 0, 0, 0, ir::OOROR, ir::OANDAND, ir::OEQ, ir::ONE, ir::OLT, ir::OLE, ir::OGT,
    ir::OGE, ir::OADD, ir::OSUB, ir::OOR, ir::OXOR, ir::OMUL, ir::ODIV, ir::OMOD, ir::OAND,
    ir::OANDNOT, ir::OLSH, ir::ORSH
]

// Noder.error is called concurrently if files are parsed concurrently.
function (p: &Noder).error(err: Error) {
    p.err.send(assert_as<syntax::ErrorValue>(err))
}

// pragmas that are allowed in the std lib, but don't have
// a syntax.Pragma value (see lex.go) associated with them.
let allowed_std_pragmas = {
    "go:cgo_export_static": true,
    "go:cgo_export_dynamic": true,
    "go:cgo_import_static": true,
    "go:cgo_import_dynamic": true,
    "go:cgo_ldflag": true,
    "go:cgo_dynamic_linker": true,
    "go:embed": true,
    "go:fix": true,
    "go:generate": true,
}

// *pragmas is the value stored in a syntax.pragmas during parsing.
struct Pragmas {
    export flag: ir::PragmaFlag,
    export pos: [PragmaPos],
    export embeds: [PragmaEmbed],
    export wasm_import: &WasmImport,
    export wasm_export: &WasmExport,
}

export function (p: &Pragmas).nointerface() -> boolean {
    return p.flag & ir::NOINTERFACE != 0
}

// WasmImport stores metadata associated with the //go:wasmimport pragma
export struct WasmImport {
    export pos: syntax::Pos,
    export module: string,
    export name: string,
}

// WasmExport stores metadata associated with the //go:wasmexport pragma
export struct WasmExport {
    export pos: syntax::Pos,
    export name: string,
}

struct PragmaPos {
    export flag: ir::PragmaFlag,
    export pos: syntax::Pos,
}

struct PragmaEmbed {
    export pos: syntax::Pos,
    export patterns: [string],
}

function (mutable p: &Noder).check_unused_during_parse(pragma: &Pragmas) {
    for pos in pragma.pos {
        if pos.flag & pragma.flag != 0 {
            p.error(syntax::ErrorValue { pos: pos.pos, msg: "misplaced compiler directive" })
        }
    }
    if pragma.embeds.length() > 0 {
        for e in pragma.embeds {
            p.error(syntax::ErrorValue { pos: e.pos, msg: "misplaced go:embed directive" })
        }
    }
    if pragma.wasm_import != nil {
        p.error(syntax::ErrorValue { pos: pragma.wasm_import.pos, msg: "misplaced go:wasmimport directive" })
    }
    if pragma.wasm_export != nil {
        p.error(syntax::ErrorValue { pos: pragma.wasm_export.pos, msg: "misplaced go:wasmexport directive" })
    }
}

// Noder.pragma is called concurrently if files are parsed concurrently.
function (mutable p: &Noder).pragma(pos: syntax::Pos, blank_line: boolean, text: string, old: syntax::Pragma) -> syntax::Pragma {
    let (mutable pragma, _) = try_as<&Pragmas>(old)
    if pragma == nil {
        pragma = &Pragmas {}
    }
    if text == "" {
        p.check_unused_during_parse(pragma)
        return nil
    }
    if strings::has_prefix(text, "line ") {
        panic("unreachable")
    }
    if not blank_line {
        p.error(syntax::ErrorValue { pos: pos, msg: "misplaced compiler directive" })
        return pragma
    }
    when {
        strings::has_prefix(text, "go:wasmimport ") => {
            let f = strings::fields(text)
            if f.length() != 3 {
                p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:wasmimport importmodule importname" })
                break
            }
            if buildcfg::goarch == "wasm" {
                pragma.wasm_import = &WasmImport { pos: pos, module: f[1], name: f[2] }
            }
        }
        strings::has_prefix(text, "go:wasmexport ") => {
            let f = strings::fields(text)
            if f.length() != 2 {
                p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:wasmexport exportname" })
                break
            }
            if buildcfg::goarch == "wasm" {
                pragma.wasm_export = &WasmExport { pos: pos, name: f[1] }
            }
        }
        strings::has_prefix(text, "go:linkname ") | strings::has_prefix(text, "go:linknamestd ") => {
            let f = strings::fields(text)
            if not (2 <= f.length() and f.length() <= 3) {
                p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("usage: //%s localname [linkname]", f[0]) })
                break
            }
            let mutable target: string = ""
            if f.length() == 3 {
                target = f[2]
            } else if base::ctxt.pkgpath != "" {
                target = objabi::path_to_prefix(base::ctxt.pkgpath) + "." + f[1]
            } else {
                panic("missing pkgpath")
            }
            p.linknames = p.linknames.appending(Linkname { pos: pos, std: f[0] == "go:linknamestd", local: f[1], remote: target })
        }
        text == "go:embed" | strings::has_prefix(text, "go:embed ") => {
            let (args, err) = parse_go_embed(text["go:embed".length()..])
            if err != nil {
                p.error(syntax::ErrorValue { pos: pos, msg: err.error() })
            }
            if args.length() == 0 {
                p.error(syntax::ErrorValue { pos: pos, msg: "usage: //go:embed pattern..." })
                break
            }
            pragma.embeds = pragma.embeds.appending(PragmaEmbed { pos: pos, patterns: args })
        }
        strings::has_prefix(text, "go:cgo_import_dynamic ") => {
            let fields = pragma_fields(text)
            if fields.length() >= 4 {
                let lib = strings::trim(fields[3], "\"")
                if lib != "" and not safe_arg(lib) and (not is_cgo_generated_file(pos) or buildcfg::goos == "windows") {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("invalid library name %q in cgo_import_dynamic directive", lib) })
                }
                p.pragcgo(pos, text)
                pragma.flag |= pragma_flag("go:cgo_import_dynamic")
                break
            }
            {
                if not is_cgo_generated_file(pos) and not base::flag.std {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s only allowed in cgo-generated code", text) })
                }
                p.pragcgo(pos, text)
            }
            {
                let mutable verb = text
                {
                    let i = strings::index(text, " ")
                    if i >= 0 {
                        verb = verb[..<i]
                    }
                }
                let flag = pragma_flag(verb)
                const RUNTIME_PRAGMAS = ir::SYSTEMSTACK | ir::NOWRITEBARRIER | ir::NOWRITEBARRIERREC | ir::YESWRITEBARRIERREC
                if not base::flag.compiling_runtime and flag & RUNTIME_PRAGMAS != 0 {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s only allowed in runtime", verb) })
                }
                if flag == ir::UINTPTR_KEEP_ALIVE and not base::flag.std {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s is only allowed in the standard library", verb) })
                }
                if flag == 0 and not allowed_std_pragmas[verb] and base::flag.std {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s is not allowed in the standard library", verb) })
                }
                pragma.flag |= flag
                pragma.pos = pragma.pos.appending(PragmaPos { flag: flag, pos: pos })
            }
        }
        strings::has_prefix(text, "go:cgo_") => {
            if not is_cgo_generated_file(pos) and not base::flag.std {
                p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s only allowed in cgo-generated code", text) })
            }
            p.pragcgo(pos, text)
            {
                let mutable verb = text
                {
                    let i = strings::index(text, " ")
                    if i >= 0 {
                        verb = verb[..<i]
                    }
                }
                let flag = pragma_flag(verb)
                const RUNTIME_PRAGMAS = ir::SYSTEMSTACK | ir::NOWRITEBARRIER | ir::NOWRITEBARRIERREC | ir::YESWRITEBARRIERREC
                if not base::flag.compiling_runtime and flag & RUNTIME_PRAGMAS != 0 {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s only allowed in runtime", verb) })
                }
                if flag == ir::UINTPTR_KEEP_ALIVE and not base::flag.std {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s is only allowed in the standard library", verb) })
                }
                if flag == 0 and not allowed_std_pragmas[verb] and base::flag.std {
                    p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s is not allowed in the standard library", verb) })
                }
                pragma.flag |= flag
                pragma.pos = pragma.pos.appending(PragmaPos { flag: flag, pos: pos })
            }
        }
        _ => {
            let mutable verb = text
            {
                let i = strings::index(text, " ")
                if i >= 0 {
                    verb = verb[..<i]
                }
            }
            let flag = pragma_flag(verb)
            const RUNTIME_PRAGMAS = ir::SYSTEMSTACK | ir::NOWRITEBARRIER | ir::NOWRITEBARRIERREC | ir::YESWRITEBARRIERREC
            if not base::flag.compiling_runtime and flag & RUNTIME_PRAGMAS != 0 {
                p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s only allowed in runtime", verb) })
            }
            if flag == ir::UINTPTR_KEEP_ALIVE and not base::flag.std {
                p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s is only allowed in the standard library", verb) })
            }
            if flag == 0 and not allowed_std_pragmas[verb] and base::flag.std {
                p.error(syntax::ErrorValue { pos: pos, msg: fmt::sprintf("//%s is not allowed in the standard library", verb) })
            }
            pragma.flag |= flag
            pragma.pos = pragma.pos.appending(PragmaPos { flag: flag, pos: pos })
        }
    }
    return pragma
}

// is_cgo_generated_file reports whether pos is in a file
// generated by cgo, which is to say a file with name
// beginning with "_cgo_". Such files are allowed to
// contain cgo directives, and for security reasons
// (primarily misuse of linker flags), other files are not.
// See golang.org/issue/23672.
// Note that cmd/go ignores files whose names start with underscore,
// so the only _cgo_ files we will see from cmd/go are generated by cgo.
// It's easy to bypass this check by calling the compiler directly;
// we only protect against uses by cmd/go.
function is_cgo_generated_file(pos: syntax::Pos) -> boolean {
    return strings::has_prefix(filepath::base(trim_filename(pos.base().pos().base())), "_cgo_")
}

// safe_arg reports whether arg is a "safe" command-line argument,
// meaning that when it appears in a command-line, it probably
// doesn't have some special meaning other than its own name.
// This is based on SafeArg in cmd/go/internal/load/pkg.go, but is stricter:
// it checks every character of name and rejects ".." path traversal.
function safe_arg(name: string) -> boolean {
    if name == "" {
        return false
    }
    let mutable last: byte = 0
    {
        let mutable i = 0
        while i < name.length() {
            let c = name[i]
            if c == '.' and last == '.' {
                return false
            }
            last = c
            if ('0' <= c and c <= '9') or ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z') or c == '.' or c == '_' or c == '/' or ((c == '-' or c == '+') and i > 0) or (c == '@' and buildcfg::goos != "windows") or c >= utf8::RUNE_SELF {
                i += 1
                continue
            }
            return false
            i += 1
        }
    }
    return true
}

// parse_go_embed parses the text following "//go:embed" to extract the glob patterns.
// It accepts unquoted space-separated patterns as well as double-quoted and back-quoted Go strings.
// go/build/read.go also processes these strings and contains similar logic.
function parse_go_embed(mutable args: string) -> ([string], Error) {
    let mutable list: [string] = nil
    {
        args = strings::trim_space(args)
        while args != "" {
            let mutable path: string = ""
            label 'switch:
            when args[0] is {
                '`' => {
                    let i = strings::index(args[1..], "`")
                    if i < 0 {
                        return (nil, fmt::errorf("invalid quoted string in //go:embed: %s", args))
                    }
                    path = args[1..<1 + i]
                    args = args[1 + i + 1..]
                }
                '"' => {
                    let mutable i = 1
                    while i < args.length() {
                        if args[i] == '\\' {
                            i += 1
                            i += 1
                            continue
                        }
                        if args[i] == '"' {
                            let (q, err) = strconv::unquote(args[..<i + 1])
                            if err != nil {
                                return (nil, fmt::errorf("invalid quoted string in //go:embed: %s", args[..<i + 1]))
                            }
                            path = q
                            args = args[i + 1..]
                            break 'switch
                        }
                        i += 1
                    }
                    if i >= args.length() {
                        return (nil, fmt::errorf("invalid quoted string in //go:embed: %s", args))
                    }
                }
                _ => {
                    let mutable i = args.length()
                    for (j, c) in args {
                        if unicode::is_space(c) {
                            i = j
                            break
                        }
                    }
                    path = args[..<i]
                    args = args[i..]
                }
            }
            if args != "" {
                let (r, _) = utf8::decode_rune_in_string(args)
                if not unicode::is_space(r) {
                    return (nil, fmt::errorf("invalid quoted string in //go:embed: %s", args))
                }
            }
            list = list.appending(path)
            args = strings::trim_space(args)
        }
    }
    return (list, nil)
}

// A function named init is a special case.
// It is called by the initialization before main is run.
// To make it unique within a package and also uncallable,
// the name, normally "pkg.init", is altered to "pkg.init.0".
let mutable renameinitgen: integer = 0

export function renameinit() -> &types::Sym {
    let s = typecheck::lookup_num("init.", renameinitgen)
    renameinitgen += 1
    return s
}

function check_embed(decl: &syntax::VarDecl, have_embed: boolean, within_func: boolean) -> Error {
    when {
        not have_embed => {
            return errors::new("go:embed requires import \"embed\" (or import _ \"embed\", if package is not used)")
        }
        decl.name_list.length() > 1 => {
            return errors::new("go:embed cannot apply to multiple vars")
        }
        decl.values != nil => {
            return errors::new("go:embed cannot apply to var with initializer")
        }
        decl.type == nil => {
            return errors::new("go:embed cannot apply to var without type")
        }
        within_func => {
            return errors::new("go:embed cannot apply to var inside func")
        }
        not types::allows_go_version(1, 16) => {
            return fmt::errorf("go:embed requires go1.16 or later (-lang was set to %s; check go.mod)", base::flag.lang)
        }
        _ => {
            return nil
        }
    }
}
