// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/compile/internal/base/link.x
module base

import cmd.internal.obj
import unsafe as _

// reserved_imports are import paths used internally for generated
// symbols by the compiler.
// The linker uses the magic symbol prefixes "go:" and "type:".
// Avoid potential confusion between import paths and symbols
// by rejecting these reserved imports for now. Also, people
// "can do weird things in GOPATH and we'd prefer they didn't
// do _that_ weird thing" (per rsc). See also #4257.
export let reserved_imports: {string: boolean} = { "go": true, "type": true }

export let mutable ctxt: &obj::Link

// pkg_linksym returns the linker symbol for name within the given
// package prefix. For user packages, prefix should be the package
// path encoded with objabi.PathToPrefix.
export function pkg_linksym(prefix: string, name: string, abi: obj::ABI) -> &obj::LSym {
    if name == "_" {
        return linksym(prefix, "_", abi)
    }
    let mutable sep = "."
    if reserved_imports[prefix] {
        sep = ":"
    }
    return linksym(prefix, prefix + sep + name, abi)
}

// linkname returns the linker symbol for the given name as it might
// appear within a //go:linkname directive.
export function linkname(name: string, abi: obj::ABI) -> &obj::LSym {
    return linksym("_", name, abi)
}

// linksym is an internal helper function for implementing the above
// exported APIs.
function linksym(pkg: string, name: string, abi: obj::ABI) -> &obj::LSym {
    return ctxt.lookup_abi_init(name, abi, function(mutable r: &obj::LSym) {
        r.pkg = pkg
    })
}
