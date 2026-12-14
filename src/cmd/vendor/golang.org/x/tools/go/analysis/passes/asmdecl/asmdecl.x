// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package asmdecl defines an Analyzer that reports mismatches between
// assembly files and Go declarations.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/go/analysis/passes/asmdecl/asmdecl.go
module asmdecl

import bytes
import fmt
import go.ast
import go.build
import go.token
import go.types
import log
import regexp
import strconv
import strings
import "golang.org/x/tools/go/analysis"
import "golang.org/x/tools/internal/analysis/analyzerutil"

export const DOC = "report mismatches between assembly files and Go declarations"

export let analyzer = &analysis::Analyzer {
    name: "asmdecl",
    doc: DOC,
    url: "https://pkg.go.dev/golang.org/x/tools/go/analysis/passes/asmdecl",
    run: run,
}

// 'kind' is a kind of assembly variable.
// The kinds 1, 2, 4, 8 stand for values of that size.
type AsmKind = integer

const ASM_STRING: AsmKind = 100

const ASM_SLICE: AsmKind = 101

const ASM_ARRAY: AsmKind = 102

const ASM_INTERFACE: AsmKind = 103

const ASM_EMPTY_INTERFACE: AsmKind = 104

const ASM_STRUCT: AsmKind = 105

const ASM_COMPLEX: AsmKind = 106

// An asmArch describes assembly parameters for an architecture
struct AsmArch {
    name: string,
    big_endian: boolean,
    stack: string,
    lr: boolean,
    ret_regs: [string],
    write_result: [string],
    sizes: types::Sizes,
    int_size: integer,
    ptr_size: integer,
    max_align: integer,
}

// An asmFunc describes the expected variables for a function on a given architecture.
struct AsmFunc {
    arch: &AsmArch,
    size: integer,
    vars: {string: &AsmVar},
    var_by_offset: {integer: &AsmVar},
}

// An asmVar describes a single assembly variable.
struct AsmVar {
    name: string,
    kind: AsmKind,
    typ: string,
    off: integer,
    size: integer,
    inner: [&AsmVar],
}

let mutable asm_arch386 = AsmArch { name: "386", big_endian: false, stack: "SP", lr: false }

let mutable asm_arch_arm = AsmArch { name: "arm", big_endian: false, stack: "R13", lr: true }

let mutable asm_arch_arm64 = AsmArch { name: "arm64", big_endian: false, stack: "RSP", lr: true, ret_regs: ["R0", "F0"], write_result: ["SVC"] }

let mutable asm_arch_amd64 = AsmArch { name: "amd64", big_endian: false, stack: "SP", lr: false, ret_regs: ["AX", "X0"], write_result: ["SYSCALL"] }

let mutable asm_arch_mips = AsmArch { name: "mips", big_endian: true, stack: "R29", lr: true }

let mutable asm_arch_mips_le = AsmArch { name: "mipsle", big_endian: false, stack: "R29", lr: true }

let mutable asm_arch_mips64 = AsmArch { name: "mips64", big_endian: true, stack: "R29", lr: true }

let mutable asm_arch_mips64_le = AsmArch { name: "mips64le", big_endian: false, stack: "R29", lr: true }

let mutable asm_arch_ppc64 = AsmArch { name: "ppc64", big_endian: true, stack: "R1", lr: true, ret_regs: ["R3", "F1"], write_result: ["SYSCALL"] }

let mutable asm_arch_ppc64_le = AsmArch { name: "ppc64le", big_endian: false, stack: "R1", lr: true, ret_regs: ["R3", "F1"], write_result: ["SYSCALL"] }

let mutable asm_arch_riscv64 = AsmArch { name: "riscv64", big_endian: false, stack: "SP", lr: true, ret_regs: ["X10", "F10"], write_result: ["ECALL"] }

let mutable asm_arch_s390_x = AsmArch { name: "s390x", big_endian: true, stack: "R15", lr: true }

let mutable asm_arch_wasm = AsmArch { name: "wasm", big_endian: false, stack: "SP", lr: false }

let mutable asm_arch_loong64 = AsmArch { name: "loong64", big_endian: false, stack: "R3", lr: true, ret_regs: ["R4", "F0"], write_result: ["SYSCALL"] }

let arches: [&AsmArch] = [
    &asm_arch386, &asm_arch_arm, &asm_arch_arm64, &asm_arch_amd64, &asm_arch_mips,
    &asm_arch_mips_le, &asm_arch_mips64, &asm_arch_mips64_le, &asm_arch_ppc64,
    &asm_arch_ppc64_le, &asm_arch_riscv64, &asm_arch_s390_x, &asm_arch_wasm, &asm_arch_loong64
]

function init() {
    for arch in arches {
        arch.sizes = types::sizes_for("gc", arch.name)
        if arch.sizes == nil {
            arch.sizes = types::sizes_for("gc", "amd64")
            log::printf("unknown architecture %s", arch.name)
        }
        arch.int_size = arch.sizes.sizeof(types::typ[types::INT]) as integer
        arch.ptr_size = arch.sizes.sizeof(types::typ[types::UNSAFE_POINTER]) as integer
        arch.max_align = arch.sizes.alignof(types::typ[types::INT64]) as integer
    }
}

let re = regexp::must_compile

let mutable asm_plus_build = re("//\\s+\\+build\\s+([^\\n]+)")

let mutable asm_text = re("\\bTEXT\\b(.*)·([^\\(]+)\\(SB\\)(?:\\s*,\\s*([0-9A-Z|+()]+))?(?:\\s*,\\s*\\$(-?[0-9]+)(?:-([0-9]+))?)?")

let mutable asm_data = re("\\b(DATA|GLOBL)\\b")

let mutable asm_named_fp = re("\\$?([a-zA-Z0-9_\\xFF-\\x{10FFFF}]+)(?:\\+([0-9]+))\\(FP\\)")

let mutable asm_unnamed_fp = re("[^+\\-0-9](([0-9]+)\\(FP\\))")

let mutable asm_sp = re("[^+\\-0-9](([0-9]+)\\(([A-Z0-9]+)\\))")

let mutable asm_opcode = re("^\\s*(?:[A-Z0-9a-z_]+:)?\\s*([A-Z]+)\\s*([^,]*)(?:,\\s*(.*))?")

let mutable ppc64_suff = re("([BHWD])(ZU|Z|U|BR)?$")

let mutable abi_suff = re("^(.+)<(ABI.+)>$")

function run(mutable pass: &analysis::Pass) -> (any, Error) {
    let mutable sfiles: [string] = nil
    for fname in pass.other_files {
        if strings::has_suffix(fname, ".s") {
            sfiles = sfiles.appending(fname)
        }
    }
    if sfiles == nil {
        return (nil, nil)
    }
    let mutable known_func = ({string: {string: &AsmFunc}})::new()
    for f in pass.files {
        for decl in f.decls {
            {
                let (decl, ok) = try_as<&ast::FuncDecl>(decl)
                if ok and decl.body == nil {
                    known_func[decl.name.name] = asm_parse_decl(pass, decl)
                }
            }
        }
    }
    label 'files:
    for fname in sfiles {
        let (content, mutable tf, err) = analyzerutil::read_file(pass, fname)
        if err != nil {
            return (nil, err)
        }
        let mutable arch: string = ""
        let mutable arch_def: &AsmArch = nil
        for a in arches {
            if strings::has_suffix(fname, "_" + a.name + ".s") {
                arch = a.name
                arch_def = a
                break
            }
        }
        let lines = strings::split_after(content as string, "\n")
        let mutable fn: &AsmFunc = nil
        let mutable fn_name: string = ""
        let mutable abi: string = ""
        let mutable local_size: integer = 0
        let mutable arg_size: integer = 0
        let mutable wrote_sp: boolean = false
        let mutable noframe: boolean = false
        let mutable have_ret_arg: boolean = false
        let mutable ret_line: [integer] = nil
        let flush_ret = function() {
            if fn != nil and fn.vars["ret"] != nil and not have_ret_arg and ret_line.length() > 0 {
                let v = fn.vars["ret"]
                let mutable result_str = fmt::sprintf("%d-byte ret+%d(FP)", v.size, v.off)
                if abi == "ABIInternal" {
                    result_str = "result register"
                }
                for line in ret_line {
                    pass.reportf(tf.line_start(line), "[%s] %s: RET without writing to %s", arch, fn_name, result_str)
                }
            }
            ret_line = nil
        }
        let trim_abi = function(fn_name: string) -> (string, string) {
            let m = abi_suff.find_string_submatch(fn_name)
            if m != nil {
                return (m[1], m[2])
            }
            return (fn_name, "")
        }
        for (lineno, line) in lines {
            lineno += 1
            let badf = function(format: string, args: [any]...) {
                pass.reportf(tf.line_start(lineno), "[%s] %s: %s", arch, fn_name, fmt::sprintf(format, args...))
            }
            if arch == "" {
                {
                    let m = asm_plus_build.find_string_submatch(line)
                    if m != nil {
                        let mutable arch_candidates: [&AsmArch] = nil
                        for fld in strings::fields_seq(m[1]) {
                            for a in arches {
                                if a.name == fld {
                                    arch_candidates = arch_candidates.appending(a)
                                }
                            }
                        }
                        for a in arch_candidates {
                            if a.name == build::default.goarch {
                                arch_candidates = [a]
                                break
                            }
                        }
                        if arch_candidates.length() > 0 {
                            arch = arch_candidates[0].name
                            arch_def = arch_candidates[0]
                        }
                    }
                }
            }
            {
                let i = strings::index(line, "//")
                if i >= 0 {
                    line = line[..<i]
                }
            }
            {
                let m = asm_text.find_string_submatch(line)
                if m != nil {
                    flush_ret()
                    if arch == "" {
                        for a in arches {
                            if a.name == build::default.goarch {
                                arch = a.name
                                arch_def = a
                                break
                            }
                        }
                        if arch == "" {
                            log::printf("%s: cannot determine architecture for assembly file", fname)
                            continue 'files
                        }
                    }
                    fn_name = m[2]
                    {
                        let mutable pkg_path = strings::trim_space(m[1])
                        if pkg_path != "" {
                            pkg_path = strings::replace(pkg_path, "∕", "/", -1)
                            if pkg_path != pass.pkg.path() {
                                fn = nil
                                fn_name = ""
                                abi = ""
                                continue
                            }
                        }
                    }
                    (fn_name, abi) = trim_abi(fn_name)
                    let flag = m[3]
                    fn = known_func[fn_name][arch]
                    if fn != nil {
                        let (size, _) = strconv::atoi(m[5])
                        if size != fn.size and ((flag != "7" and not strings::contains(flag, "NOSPLIT")) or size != 0) {
                            badf("wrong argument size %d; expected $...-%d", size, fn.size)
                        }
                    }
                    (local_size, _) = strconv::atoi(m[4])
                    local_size += arch_def.int_size
                    if arch_def.lr and not strings::contains(flag, "NOFRAME") {
                        local_size += arch_def.int_size
                    }
                    (arg_size, _) = strconv::atoi(m[5])
                    noframe = strings::contains(flag, "NOFRAME")
                    if fn == nil and not strings::contains(fn_name, "<>") and not noframe {
                        badf("function %s missing Go declaration", fn_name)
                    }
                    wrote_sp = false
                    have_ret_arg = false
                    continue
                } else if strings::contains(line, "TEXT") and strings::contains(line, "SB") {
                    flush_ret()
                    fn = nil
                    fn_name = ""
                    abi = ""
                    continue
                }
            }
            if strings::contains(line, "RET") and not strings::contains(line, "(SB)") {
                ret_line = ret_line.appending(lineno)
            }
            if fn_name == "" {
                continue
            }
            if asm_data.find_string_submatch(line) != nil {
                fn = nil
            }
            if arch_def == nil {
                continue
            }
            if strings::contains(line, ", " + arch_def.stack) or strings::contains(line, ",\t" + arch_def.stack) or strings::contains(line, "NOP " + arch_def.stack) or strings::contains(line, "NOP\t" + arch_def.stack) {
                wrote_sp = true
                continue
            }
            if arch == "wasm" and strings::contains(line, "CallImport") {
                have_ret_arg = true
            }
            if abi == "ABIInternal" and not have_ret_arg {
                for ins in arch_def.write_result {
                    if strings::contains(line, ins) {
                        have_ret_arg = true
                        break
                    }
                }
                for reg in arch_def.ret_regs {
                    if strings::contains(line, reg) {
                        have_ret_arg = true
                        break
                    }
                }
            }
            for m in asm_sp.find_all_string_submatch(line, -1) {
                if m[3] != arch_def.stack or wrote_sp or noframe {
                    continue
                }
                let mutable off = 0
                if m[1] != "" {
                    (off, _) = strconv::atoi(m[2])
                }
                if off >= local_size {
                    if fn != nil {
                        let v = fn.var_by_offset[off - local_size]
                        if v != nil {
                            badf("%s should be %s+%d(FP)", m[1], v.name, off - local_size)
                            continue
                        }
                    }
                    if off >= local_size + arg_size {
                        badf("use of %s points beyond argument frame", m[1])
                        continue
                    }
                    badf("use of %s to access argument frame", m[1])
                }
            }
            if fn == nil {
                continue
            }
            for m in asm_unnamed_fp.find_all_string_submatch(line, -1) {
                let (off, _) = strconv::atoi(m[2])
                let v = fn.var_by_offset[off]
                if v != nil {
                    badf("use of unnamed argument %s; offset %d is %s+%d(FP)", m[1], off, v.name, v.off)
                } else {
                    badf("use of unnamed argument %s", m[1])
                }
            }
            for m in asm_named_fp.find_all_string_submatch(line, -1) {
                let name = m[1]
                let mutable off = 0
                if m[2] != "" {
                    (off, _) = strconv::atoi(m[2])
                }
                if name == "ret" or strings::has_prefix(name, "ret_") {
                    have_ret_arg = true
                }
                let mutable v = fn.vars[name]
                if v == nil {
                    if name == "argframe" and off == 0 {
                        continue
                    }
                    v = fn.var_by_offset[off]
                    if v != nil {
                        badf("unknown variable %s; offset %d is %s+%d(FP)", name, off, v.name, v.off)
                    } else {
                        badf("unknown variable %s", name)
                    }
                    continue
                }
                asm_check_var(badf, fn, line, m[0], off, v, arch_def)
            }
        }
        flush_ret()
    }
    return (nil, nil)
}

function asm_kind_for_type(t: types::Type, size: integer) -> AsmKind {
    when t.underlying() is {
        &types::Basic as t => {
            when t.kind() is {
                types::STRING => {
                    return ASM_STRING
                }
                types::COMPLEX64 | types::COMPLEX128 => {
                    return ASM_COMPLEX
                }
            }
            return size as AsmKind
        }
        &types::Pointer | &types::Chan | &types::Map | &types::Signature => {
            return size as AsmKind
        }
        &types::Struct => {
            return ASM_STRUCT
        }
        &types::Interface as t => {
            if t.empty() {
                return ASM_EMPTY_INTERFACE
            }
            return ASM_INTERFACE
        }
        &types::Array => {
            return ASM_ARRAY
        }
        &types::Slice => {
            return ASM_SLICE
        }
    }
    panic("unreachable")
}

// A component is an assembly-addressable component of a composite type,
// or a composite type itself.
struct Component {
    size: integer,
    offset: integer,
    kind: AsmKind,
    typ: string,
    suffix: string,
    outer: string,
}

function new_component(suffix: string, kind: AsmKind, typ: string, offset: integer, size: integer, outer: string) -> Component {
    return Component { suffix: suffix, kind: kind, typ: typ, offset: offset, size: size, outer: outer }
}

// components_of_type generates a list of components of type t.
// For example, given string, the components are the string itself, the base, and the length.
function components_of_type(arch: &AsmArch, t: types::Type) -> [Component] {
    return append_components_recursive(arch, t, nil, "", 0)
}

// append_components_recursive implements componentsOfType.
// Recursion is required to correct handle structs and arrays,
// which can contain arbitrary other types.
function append_components_recursive(arch: &AsmArch, t: types::Type, mutable cc: [Component], suffix: string, off: integer) -> [Component] {
    let s = t.string()
    let size = arch.sizes.sizeof(t) as integer
    let kind = asm_kind_for_type(t, size)
    cc = cc.appending(new_component(suffix, kind, s, off, size, suffix))
    when kind is {
        8 => {
            if arch.ptr_size == 4 {
                let mutable w1 = "lo"
                let mutable w2 = "hi"
                if arch.big_endian {
                    (w1, w2) = (w2, w1)
                }
                cc = cc.appending(new_component(suffix + "_" + w1, 4, "half " + s, off, 4, suffix))
                cc = cc.appending(new_component(suffix + "_" + w2, 4, "half " + s, off + 4, 4, suffix))
            }
        }
        ASM_EMPTY_INTERFACE => {
            cc = cc.appending(new_component(suffix + "_type", arch.ptr_size as AsmKind, "interface type", off, arch.ptr_size, suffix))
            cc = cc.appending(new_component(suffix + "_data", arch.ptr_size as AsmKind, "interface data", off + arch.ptr_size, arch.ptr_size, suffix))
        }
        ASM_INTERFACE => {
            cc = cc.appending(new_component(suffix + "_itable", arch.ptr_size as AsmKind, "interface itable", off, arch.ptr_size, suffix))
            cc = cc.appending(new_component(suffix + "_data", arch.ptr_size as AsmKind, "interface data", off + arch.ptr_size, arch.ptr_size, suffix))
        }
        ASM_SLICE => {
            cc = cc.appending(new_component(suffix + "_base", arch.ptr_size as AsmKind, "slice base", off, arch.ptr_size, suffix))
            cc = cc.appending(new_component(suffix + "_len", arch.int_size as AsmKind, "slice len", off + arch.ptr_size, arch.int_size, suffix))
            cc = cc.appending(new_component(suffix + "_cap", arch.int_size as AsmKind, "slice cap", off + arch.ptr_size + arch.int_size, arch.int_size, suffix))
        }
        ASM_STRING => {
            cc = cc.appending(new_component(suffix + "_base", arch.ptr_size as AsmKind, "string base", off, arch.ptr_size, suffix))
            cc = cc.appending(new_component(suffix + "_len", arch.int_size as AsmKind, "string len", off + arch.ptr_size, arch.int_size, suffix))
        }
        ASM_COMPLEX => {
            let fsize = size / 2
            cc = cc.appending(new_component(suffix + "_real", fsize as AsmKind, fmt::sprintf("real(complex%d)", size * 8), off, fsize, suffix))
            cc = cc.appending(new_component(suffix + "_imag", fsize as AsmKind, fmt::sprintf("imag(complex%d)", size * 8), off + fsize, fsize, suffix))
        }
        ASM_STRUCT => {
            let mutable tu = assert_as<&types::Struct>(t.underlying())
            let mutable fields = ([&types::Var])::with_length(tu.num_fields())
            {
                let mutable i = 0
                while i < tu.num_fields() {
                    fields[i] = tu.field(i)
                    i += 1
                }
            }
            let offsets = arch.sizes.offsetsof(fields)
            for (i, f) in fields {
                cc = append_components_recursive(arch, f.type(), cc, suffix + "_" + f.name(), off + (offsets[i] as integer))
            }
        }
        ASM_ARRAY => {
            let mutable tu = assert_as<&types::Array>(t.underlying())
            let elem = tu.elem()
            let fields: [&types::Var] = [types::new_field(token::NO_POS, nil, "fake0", elem, false), types::new_field(token::NO_POS, nil, "fake1", elem, false)]
            let offsets = arch.sizes.offsetsof(fields)
            let elemoff = offsets[1] as integer
            {
                let mutable i = 0
                while i < tu.len() as integer {
                    cc = append_components_recursive(arch, elem, cc, suffix + "_" + strconv::itoa(i), off + i * elemoff)
                    i += 1
                }
            }
        }
    }
    return cc
}

// asm_parse_decl parses a function decl for expected assembly variables.
function asm_parse_decl(pass: &analysis::Pass, decl: &ast::FuncDecl) -> {string: &AsmFunc} {
    let mutable arch: &AsmArch = nil
    let mutable fn: &AsmFunc = nil
    let mutable offset: integer = 0
    let add_params = function(list: [&ast::Field], isret: boolean) {
        let mutable argnum = 0
        for fld in list {
            let mutable t = pass.types_info.types[fld.type].type
            if t == nil {
                {
                    let (ell, ok) = try_as<&ast::Ellipsis>(fld.type)
                    if ok {
                        t = types::new_slice(pass.types_info.types[ell.elt].type)
                    }
                }
            }
            let align = arch.sizes.alignof(t) as integer
            let size = arch.sizes.sizeof(t) as integer
            offset += -offset & (align - 1)
            let cc = components_of_type(arch, t)
            let mutable names = fld.names
            if names.length() == 0 {
                let mutable name = "arg"
                if isret {
                    name = "ret"
                }
                if argnum > 0 {
                    name += strconv::itoa(argnum)
                }
                names = [ast::new_ident(name)]
            }
            argnum += names.length()
            for id in names {
                let name = id.name
                for c in cc {
                    let outer = name + c.outer
                    let mutable v = AsmVar { name: name + c.suffix, kind: c.kind, typ: c.typ, off: offset + c.offset, size: c.size }
                    {
                        let mutable vo = fn.vars[outer]
                        if vo != nil {
                            vo.inner = vo.inner.appending(&v)
                        }
                    }
                    fn.vars[v.name] = &v
                    {
                        let mutable i = 0
                        while i < v.size {
                            fn.var_by_offset[v.off + i] = &v
                            i += 1
                        }
                    }
                }
                offset += size
            }
        }
    }
    let mutable m = ({string: &AsmFunc})::new()
    for _range_v in arches {
        arch = _range_v
        fn = &AsmFunc { arch: arch, vars: ({string: &AsmVar})::new(), var_by_offset: ({integer: &AsmVar})::new() }
        offset = 0
        add_params(decl.type.params.list, false)
        if decl.type.results != nil and decl.type.results.list.length() > 0 {
            offset += -offset & (arch.max_align - 1)
            add_params(decl.type.results.list, true)
        }
        fn.size = offset
        m[arch.name] = fn
    }
    return m
}

// asm_check_var checks a single variable reference.
function asm_check_var(badf: (string, [any]) -> unit, fn: &AsmFunc, line: string, expr: string, off: integer, v: &AsmVar, arch_def: &AsmArch) {
    let m = asm_opcode.find_string_submatch(line)
    if m == nil {
        if not strings::has_prefix(strings::trim_space(line), "//") {
            badf("cannot find assembly opcode")
        }
        return
    }
    let mutable addr = strings::has_prefix(expr, "$")
    let mutable src: AsmKind = 0
    let mutable dst: AsmKind = 0
    let mutable kind: AsmKind = 0
    let op = m[1]
    when fn.arch.name + "." + op is {
        "386.FMOVLP" => {
            (src, dst) = (8, 4)
        }
        "arm.MOVD" => {
            src = 8
        }
        "arm.MOVW" => {
            src = 4
        }
        "arm.MOVH" | "arm.MOVHU" => {
            src = 2
        }
        "arm.MOVB" | "arm.MOVBU" => {
            src = 1
        }
        "386.LEAL" => {
            dst = 4
            addr = true
        }
        "amd64.LEAQ" => {
            dst = 8
            addr = true
        }
        _ => {
            when fn.arch.name is {
                "386" | "amd64" => {
                    if strings::has_prefix(op, "F") and (strings::has_suffix(op, "D") or strings::has_suffix(op, "DP")) {
                        src = 8
                        break
                    }
                    if strings::has_prefix(op, "P") and strings::has_suffix(op, "RD") {
                        src = 4
                        break
                    }
                    if strings::has_prefix(op, "F") and (strings::has_suffix(op, "F") or strings::has_suffix(op, "FP")) {
                        src = 4
                        break
                    }
                    if strings::has_suffix(op, "SD") {
                        src = 8
                        break
                    }
                    if strings::has_suffix(op, "SS") {
                        src = 4
                        break
                    }
                    if op == "MOVO" or op == "MOVOU" {
                        src = 16
                        break
                    }
                    if strings::has_prefix(op, "SET") {
                        src = 1
                        break
                    }
                    when op[op.length() - 1] is {
                        'B' => {
                            src = 1
                        }
                        'W' => {
                            src = 2
                        }
                        'L' => {
                            src = 4
                        }
                        'D' | 'Q' => {
                            src = 8
                        }
                    }
                }
                "ppc64" | "ppc64le" => {
                    let m = ppc64_suff.find_string_submatch(op)
                    if m != nil {
                        when m[1][0] is {
                            'B' => {
                                src = 1
                            }
                            'H' => {
                                src = 2
                            }
                            'W' => {
                                src = 4
                            }
                            'D' => {
                                src = 8
                            }
                        }
                    }
                }
                "loong64" | "mips" | "mipsle" | "mips64" | "mips64le" => {
                    when op is {
                        "MOVB" | "MOVBU" => {
                            src = 1
                        }
                        "MOVH" | "MOVHU" => {
                            src = 2
                        }
                        "MOVW" | "MOVWU" | "MOVF" => {
                            src = 4
                        }
                        "MOVV" | "MOVD" => {
                            src = 8
                        }
                    }
                }
                "s390x" => {
                    when op is {
                        "MOVB" | "MOVBZ" => {
                            src = 1
                        }
                        "MOVH" | "MOVHZ" => {
                            src = 2
                        }
                        "MOVW" | "MOVWZ" | "FMOVS" => {
                            src = 4
                        }
                        "MOVD" | "FMOVD" => {
                            src = 8
                        }
                    }
                }
            }
        }
    }
    if dst == 0 {
        dst = src
    }
    if strings::index(line, expr) > strings::index(line, ",") {
        kind = dst
    } else {
        kind = src
    }
    let mutable vk = v.kind
    let mutable vs = v.size
    let mutable vt = v.typ
    when vk is {
        ASM_INTERFACE | ASM_EMPTY_INTERFACE | ASM_STRING | ASM_SLICE => {
            vk = v.inner[0].kind
            vs = v.inner[0].size
            vt = v.inner[0].typ
        }
        ASM_COMPLEX => {
            if kind as integer == vs {
                kind = ASM_COMPLEX
            }
        }
    }
    if addr {
        vk = arch_def.ptr_size as AsmKind
        vs = arch_def.ptr_size
        vt = "address"
    }
    if off != v.off {
        let mutable inner = bytes::Buffer {}
        for (i, vi) in v.inner {
            if v.inner.length() > 1 {
                fmt::fprintf(&inner, ",")
            }
            fmt::fprintf(&inner, " ")
            if i == v.inner.length() - 1 {
                fmt::fprintf(&inner, "or ")
            }
            fmt::fprintf(&inner, "%s+%d(FP)", vi.name, vi.off)
        }
        badf("invalid offset %s; expected %s+%d(FP)%s", expr, v.name, v.off, inner.string())
        return
    }
    if kind != 0 and kind != vk {
        let mutable inner = bytes::Buffer {}
        if v.inner.length() > 0 {
            fmt::fprintf(&inner, " containing")
            for (i, vi) in v.inner {
                if i > 0 and v.inner.length() > 2 {
                    fmt::fprintf(&inner, ",")
                }
                fmt::fprintf(&inner, " ")
                if i > 0 and i == v.inner.length() - 1 {
                    fmt::fprintf(&inner, "and ")
                }
                fmt::fprintf(&inner, "%s+%d(FP)", vi.name, vi.off)
            }
        }
        badf("invalid %s of %s; %s is %d-byte value%s", op, expr, vt, vs, inner.string())
    }
}
