// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/math/big/internal/asmgen/func.go
module asmgen

import fmt
import slices
import strings

// A Func represents a single assembly function.
export struct Func {
    export name: string,
    export asm: &Asm,
    inputs: [string],
    outputs: [string],
    args: {string: integer},
}

// Asm.func starts a new function in the assembly output.
export function (mutable a: &Asm).func(decl: string) -> &Func {
    let (mutable d, mutable ok) = strings::cut_prefix(decl, "func ")
    if not ok {
        a.fatalf("func decl does not begin with 'func '")
    }
    let mutable name: string = ""
    (name, d, ok) = strings::cut(d, "(")
    if not ok {
        a.fatalf("func decl does not have func arg list")
    }
    let mutable f = &Func { name: name, asm: a, args: ({string: integer})::new() }
    a.free_all()
    d = strings::replace_all(d, ") (", ", ")
    d = strings::trim_suffix(d, ")")
    let mutable args = strings::split(d, ",")
    let mutable typ = ""
    for (i, arg) in slices::backward(args) {
        arg = strings::trim_space(arg)
        if not strings::contains(arg, " ") {
            if typ == "" {
                a.fatalf("missing argument type")
            }
            arg += " " + typ
        } else {
            (_, typ, _) = strings::cut(arg, " ")
        }
        args[i] = arg
    }
    let mutable off = 0
    for arg in args {
        let (name, typ, _) = strings::cut(arg, " ")
        when typ is {
            "Word" | "uint" | "int" => {
                f.args[name] = off
                off += a.arch.word_bytes
            }
            "[]Word" => {
                if strings::has_prefix(name, "z") {
                    f.outputs = f.outputs.appending(name)
                } else {
                    f.inputs = f.inputs.appending(name)
                }
                f.args[name + "_base"] = off
                f.args[name + "_len"] = off + a.arch.word_bytes
                f.args[name + "_cap"] = off + 2 * a.arch.word_bytes
                off += 3 * a.arch.word_bytes
            }
            _ => {
                a.fatalf("unknown type %s", typ)
            }
        }
    }
    a.printf("\n")
    a.printf("// %s\n", decl)
    a.printf("TEXT ·%s(SB), NOSPLIT, $0\n", name)
    if a.arch.setup != nil {
        a.arch.setup(f)
    }
    return f
}

// Func.arg allocates a new register, copies the named argument (or result) into it,
// and returns that register.
export function (mutable f: &Func).arg(name: string) -> Reg {
    return f.arg_hint(name, HINT_NONE)
}

// Func.arg_hint is like Arg but uses a register allocation hint.
export function (mutable f: &Func).arg_hint(name: string, hint: Hint) -> Reg {
    let (off, ok) = f.args[name]
    if not ok {
        f.asm.fatalf("unknown argument %s", name)
    }
    let mem = Reg { name: fmt::sprintf("%s+%d(FP)", name, off) }
    if hint == HINT_MEM_OK and f.asm.arch.mem_ok {
        return mem
    }
    let r = f.asm.reg_hint(hint)
    f.asm.mov(mem, r)
    return r
}

// Func.arg_ptr is like Arg but returns a RegPtr.
export function (mutable f: &Func).arg_ptr(name: string) -> RegPtr {
    return f.arg(name) as RegPtr
}

// Func.store_arg stores src into the named argument (or result).
export function (mutable f: &Func).store_arg(src: Reg, name: string) {
    let (off, ok) = f.args[name]
    if not ok {
        f.asm.fatalf("unknown argument %s", name)
    }
    let mutable a = f.asm
    let mem = Reg { name: fmt::sprintf("%s+%d(FP)", name, off) }
    if src.is_imm() and not a.arch.mem_ok {
        let r = a.reg()
        a.mov(src, r)
        a.mov(r, mem)
        a.free(r)
        return
    }
    a.mov(src, mem)
}
