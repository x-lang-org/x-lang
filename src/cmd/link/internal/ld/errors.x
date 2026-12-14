// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/link/internal/ld/errors.go
module ld

import cmd.internal.obj
import cmd.link.internal.loader
import cmd.link.internal.sym
import sync

struct UnresolvedSymKey {
    from: loader::Sym,
    to: loader::Sym,
}

type SymNameFn = (loader::Sym) -> string

// ErrorReporter is used to make error reporting thread safe.
export struct ErrorReporter {
    export error_reporter: loader::ErrorReporter,
    unres_syms: {UnresolvedSymKey: boolean},
    unres_mutex: sync::Mutex,
    export sym_name: SymNameFn,
}

export function (self_recv: &ErrorReporter).errorf(s: loader::Sym, format: string, args: any...) {
    self_recv.error_reporter.errorf(s, format, args...)
}

// ErrorReporter.error_unresolved prints unresolved symbol error for rs that is referenced from s.
function (mutable reporter: &ErrorReporter).error_unresolved(mutable ldr: &loader::Loader, s: loader::Sym, rs: loader::Sym) {
    reporter.unres_mutex.lock()
    defer reporter.unres_mutex.unlock()
    if reporter.unres_syms == nil {
        reporter.unres_syms = ({UnresolvedSymKey: boolean})::new()
    }
    let k = UnresolvedSymKey { from: s, to: rs }
    if not reporter.unres_syms[k] {
        reporter.unres_syms[k] = true
        let name = ldr.sym_name(rs)
        let mutable req_abi: obj::ABI = 0
        let mutable have_abi: obj::ABI = 0
        have_abi = ~(0 as obj::ABI)
        let mutable ok: boolean = false
        (req_abi, ok) = sym::version_to_abi(ldr.sym_version(rs))
        if ok {
            {
                let mutable abi = 0 as obj::ABI
                while abi < obj::ABI_COUNT {
                    let v = sym::abi_to_version(abi)
                    if v == -1 {
                        abi += 1
                        continue
                    }
                    {
                        let rs1 = ldr.lookup(name, v)
                        if rs1 != 0 and ldr.sym_type(rs1) != sym::SXXX and ldr.sym_type(rs1) != sym::SXREF {
                            have_abi = abi
                        }
                    }
                    abi += 1
                }
            }
        }
        if name == "main.main" {
            reporter.error_reporter.errorf(s, "function main is undeclared in the main package")
        } else if have_abi != ~(0 as obj::ABI) {
            reporter.error_reporter.errorf(s, "relocation target %s not defined for %s (but is defined for %s)", name, req_abi, have_abi)
        } else {
            reporter.error_reporter.errorf(s, "relocation target %s not defined", name)
        }
    }
}
