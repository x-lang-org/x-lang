// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types/pkg.go
module types

import cmd.internal.obj
import cmd.internal.objabi
import fmt
import strconv
import sync

// pkg_map_inner maps a package path to a package.
let mutable pkg_map_inner = ({string: &Pkg})::new()

export struct Pkg {
    export path: string,
    export name: string,
    export prefix: string,
    export syms: {string: &Sym},
    unexported_syms: {string: &Sym},
    export pathsym: &obj::LSym,
    export direct: boolean,
}

// new_pkg returns a new Pkg for the given package path and name.
// Unless name is the empty string, if the package exists already,
// the existing package name and the provided name must match.
export function new_pkg(path: string, name: string) -> &Pkg {
    {
        let p = pkg_map_inner[path]
        if p != nil {
            if name != "" and p.name != name {
                panic(fmt::sprintf("conflicting package names %s and %s for path %q", p.name, name, path))
            }
            return p
        }
    }
    let mutable p = &Pkg {}
    p.path = path
    p.name = name
    if path == "go.shape" {
        p.prefix = path
    } else {
        p.prefix = objabi::path_to_prefix(path)
    }
    p.syms = ({string: &Sym})::new()
    pkg_map_inner[path] = p
    return p
}

export function pkg_map() -> {string: &Pkg} {
    return pkg_map_inner
}

let nopkg = &Pkg { syms: ({string: &Sym})::new() }

export function (mutable pkg: &Pkg).lookup(name: string) -> &Sym {
    let (s, _) = pkg.lookup_ok(name)
    return s
}

// Pkg.lookup_ok looks up name in pkg and reports whether it previously existed.
export function (mutable pkg: &Pkg).lookup_ok(name: string) -> (&Sym, boolean) {
    let mutable s: &Sym = nil
    if pkg == nil {
        pkg = nopkg
    }
    {
        let s = pkg.syms[name]
        if s != nil {
            return (s, true)
        }
    }
    s = &Sym { name: name, pkg: pkg }
    pkg.syms[name] = s
    return (s, false)
}

// Pkg.lookup_unexported returns a package-scoped unexported symbol for name in pkg,
// keeping it distinct from exported selector symbols that may share LocalPkg.
export function (mutable pkg: &Pkg).lookup_unexported(name: string) -> &Sym {
    if pkg == nil {
        pkg = nopkg
    }
    if pkg.unexported_syms == nil {
        pkg.unexported_syms = ({string: &Sym})::new()
    }
    {
        let s = pkg.unexported_syms[name]
        if s != nil {
            return s
        }
    }
    let mutable s = &Sym { name: name, pkg: pkg }
    s.set_exported(false)
    pkg.unexported_syms[name] = s
    return s
}

export function (mutable pkg: &Pkg).lookup_bytes(name: [byte]) -> &Sym {
    if pkg == nil {
        pkg = nopkg
    }
    {
        let s = pkg.syms[name as string]
        if s != nil {
            return s
        }
    }
    let str = intern_string(name)
    return pkg.lookup(str)
}

// Pkg.lookup_num looks up the symbol starting with prefix and ending with
// the decimal n. If prefix is too long, LookupNum panics.
export function (mutable pkg: &Pkg).lookup_num(prefix: string, n: integer) -> &Sym {
    let buf: [byte; 20] = ([byte; 20])::zero()
    buf[..].copy_from(prefix)
    let b = strconv::append_int(buf[..<prefix.length()], n as int64, 10)
    return pkg.lookup_bytes(b)
}

// Pkg.selector looks up a selector identifier.
export function (mutable pkg: &Pkg).selector(name: string) -> &Sym {
    if is_exported(name) {
        pkg = local_pkg
    }
    return pkg.lookup(name)
}

let mutable interned_stringsmu = sync::Mutex {}

let mutable interned_strings = ({string: string})::new()

export function intern_string(b: [byte]) -> string {
    interned_stringsmu.lock()
    let (mutable s, ok) = interned_strings[b as string]
    if not ok {
        s = b as string
        interned_strings[s] = s
    }
    interned_stringsmu.unlock()
    return s
}
