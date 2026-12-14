// Derived from Inferno utils/6l/l.h and related files.
// https://bitbucket.org/inferno-os/inferno-os/src/master/utils/6l/l.h
//
//	Copyright © 1994-1999 Lucent Technologies Inc.  All rights reserved.
//	Portions Copyright © 1995-1997 C H Forsyth (forsyth@terzarima.net)
//	Portions Copyright © 1997-1999 Vita Nuova Limited
//	Portions Copyright © 2000-2007 Vita Nuova Holdings Limited (www.vitanuova.com)
//	Portions Copyright © 2004,2006 Bruce Ellis
//	Portions Copyright © 2005-2007 C H Forsyth (forsyth@terzarima.net)
//	Revisions Copyright © 2000-2007 Lucent Technologies Inc. and others
//	Portions Copyright © 2009 The Go Authors. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.  IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.

// Translated from go1.27.5 src/cmd/link/internal/ld/link.go
module ld

import bufio
import cmd.internal.objabi
import cmd.link.internal.loader
import cmd.link.internal.sym
import debug.elf
import fmt

export struct Shlib {
    export path: string,
    export hash: [byte],
    export deps: [string],
    export file: &elf::File,
    sym_addr: {string: uint64},
    reloc_target: {uint64: string},
}

// A relocation that applies to part of the shared library.
struct ShlibReloc {
    addr: uint64,
    target: string,
}

type ShlibRelocs = [ShlibReloc]

export function (s: ShlibRelocs).len() -> integer {
    return s.length()
}

export function (mutable s: ShlibRelocs).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

export function (s: ShlibRelocs).less(i: integer, j: integer) -> boolean {
    return s[i].addr < s[j].addr
}

// Link holds the context for writing object code from a compiler
// or for reading that input into the linker.
export struct Link {
    export target: Target,
    export error_reporter: ErrorReporter,
    export arch_syms: ArchSyms,
    out_sem: Channel<integer>,
    export out: &OutBuf,
    version: integer,
    export debugvlog: integer,
    export bso: &bufio::Writer,
    export loaded: boolean,
    compress_dwarf: boolean,
    export libdir: [string],
    export library: [&sym::Library],
    export library_by_pkg: {string: &sym::Library},
    export shlibs: [Shlib],
    export textp: [loader::Sym],
    export moduledata: loader::Sym,
    moduledata_type_desc_offset: int64,
    moduledata_itab_offset: int64,
    moduledata_itab_size_offset: int64,
    export package_file: {string: string},
    export package_shlib: {string: string},
    tramps: [loader::Sym],
    comp_units: [&sym::CompilationUnit],
    runtime_cu: &sym::CompilationUnit,
    loader: &loader::Loader,
    cgodata: [Cgodata],
    datap: [loader::Sym],
    dynexp: [loader::Sym],
    numelfsym: integer,
    generator_syms: {loader::Sym: GeneratorFunc},
}

export function (self_recv: &Link).is386() -> boolean {
    return self_recv.target.is386()
}

export function (self_recv: &Link).is_aix() -> boolean {
    return self_recv.target.is_aix()
}

export function (self_recv: &Link).is_amd64() -> boolean {
    return self_recv.target.is_amd64()
}

export function (self_recv: &Link).is_arm() -> boolean {
    return self_recv.target.is_arm()
}

export function (self_recv: &Link).is_arm64() -> boolean {
    return self_recv.target.is_arm64()
}

export function (self_recv: &Link).is_big_endian() -> boolean {
    return self_recv.target.is_big_endian()
}

export function (self_recv: &Link).is_darwin() -> boolean {
    return self_recv.target.is_darwin()
}

export function (self_recv: &Link).is_dynlinking_go() -> boolean {
    return self_recv.target.is_dynlinking_go()
}

export function (self_recv: &Link).is_elf_inner() -> boolean {
    return self_recv.target.is_elf_inner()
}

export function (self_recv: &Link).is_exe() -> boolean {
    return self_recv.target.is_exe()
}

export function (self_recv: &Link).is_external() -> boolean {
    return self_recv.target.is_external()
}

export function (self_recv: &Link).is_freebsd() -> boolean {
    return self_recv.target.is_freebsd()
}

export function (self_recv: &Link).is_internal() -> boolean {
    return self_recv.target.is_internal()
}

export function (self_recv: &Link).is_loong64() -> boolean {
    return self_recv.target.is_loong64()
}

export function (self_recv: &Link).is_linux() -> boolean {
    return self_recv.target.is_linux()
}

export function (self_recv: &Link).is_mips() -> boolean {
    return self_recv.target.is_mips()
}

export function (self_recv: &Link).is_mips64() -> boolean {
    return self_recv.target.is_mips64()
}

export function (self_recv: &Link).is_netbsd() -> boolean {
    return self_recv.target.is_netbsd()
}

export function (self_recv: &Link).is_openbsd() -> boolean {
    return self_recv.target.is_openbsd()
}

export function (self_recv: &Link).is_pie() -> boolean {
    return self_recv.target.is_pie()
}

export function (self_recv: &Link).is_ppc64() -> boolean {
    return self_recv.target.is_ppc64()
}

export function (self_recv: &Link).is_plan9() -> boolean {
    return self_recv.target.is_plan9()
}

export function (self_recv: &Link).is_plugin() -> boolean {
    return self_recv.target.is_plugin()
}

export function (self_recv: &Link).is_riscv64() -> boolean {
    return self_recv.target.is_riscv64()
}

export function (self_recv: &Link).is_s390_x() -> boolean {
    return self_recv.target.is_s390_x()
}

export function (self_recv: &Link).is_shared() -> boolean {
    return self_recv.target.is_shared()
}

export function (self_recv: &Link).is_shared_go_link() -> boolean {
    return self_recv.target.is_shared_go_link()
}

export function (self_recv: &Link).is_solaris() -> boolean {
    return self_recv.target.is_solaris()
}

export function (self_recv: &Link).is_wasm() -> boolean {
    return self_recv.target.is_wasm()
}

export function (self_recv: &Link).is_windows() -> boolean {
    return self_recv.target.is_windows()
}

export function (self_recv: &Link).use_relro() -> boolean {
    return self_recv.target.use_relro()
}

export function (self_recv: &Link).uses_libc() -> boolean {
    return self_recv.target.uses_libc()
}

function (self_recv: &Link).error_unresolved(ldr: &loader::Loader, s: loader::Sym, rs: loader::Sym) {
    self_recv.error_reporter.error_unresolved(ldr, s, rs)
}

function (self_recv: &Link).must_set_head_type() {
    self_recv.target.must_set_head_type()
}

struct Cgodata {
    file: string,
    pkg: string,
    directives: [[string]],
}

export function (mutable ctxt: &Link).logf(format: string, args: [any]...) {
    fmt::fprintf(ctxt.bso, format, args...)
    ctxt.bso.flush()
}

function add_imports(ctxt: &Link, mutable l: &sym::Library, pn: string) {
    let pkg = objabi::path_to_prefix(l.pkg)
    for imp in l.autolib {
        let lib = addlib(ctxt, pkg, pn, imp.pkg, imp.fingerprint)
        if lib != nil {
            l.imports = l.imports.appending(lib)
        }
    }
    l.autolib = nil
}

// Allocate a new version (i.e. symbol namespace).
export function (mutable ctxt: &Link).inc_version() -> integer {
    ctxt.version += 1
    return ctxt.version - 1
}

// returns the maximum version number
export function (ctxt: &Link).max_version() -> integer {
    return ctxt.version
}

// GeneratorFunc is a convenience type.
// Some linker-created Symbols are large and shouldn't really live in the heap.
// Such Symbols can define a generator function. Their bytes can be generated
// directly in the output mmap.
// Relocations are applied prior to emitting generator Symbol contents.
// Generator Symbols that require relocations can be written in two passes.
// The first pass, at Symbol creation time, adds only relocations.
// The second pass, at content generation time, adds the rest.
// See generateFunctab for an example.
// Generator functions shouldn't grow the Symbol size.
// Generator functions must be safe for concurrent use.
// Generator Symbols have their Data set to the mmapped area when the
// generator is called.
type GeneratorFunc = (&Link, loader::Sym) -> unit

// Link.create_generator_symbol is a convenience method for creating a generator
// symbol.
function (mutable ctxt: &Link).create_generator_symbol(name: string, version: integer, t: sym::SymKind, size: int64, gen: GeneratorFunc) -> loader::Sym {
    let mutable ldr = ctxt.loader
    let s = ldr.lookup_or_create_sym(name, version)
    ldr.set_is_generated_sym(s, true)
    let mutable sb = ldr.make_symbol_updater(s)
    sb.set_type(t)
    sb.set_size(size)
    ctxt.generator_syms[s] = gen
    return s
}
