// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/tools/internal/facts/imports.go
module facts

import go.types
import "golang.org/x/tools/internal/typesinternal"

// import_map computes the import map for a package by traversing the
// entire exported API each of its imports.
// This is a workaround for the fact that we cannot access the map used
// internally by the types.Importer returned by go/importer. The entries
// in this map are the packages and objects that may be relevant to the
// current analysis unit.
// Packages in the map that are only indirectly imported may be
// incomplete (!pkg.Complete()).
// This function scales very poorly with packages' transitive object
// references, which can be more than a million for each package near
// the top of a large project. (This was a significant contributor to
// #60621.)
// TODO(adonovan): opt: compute this information more efficiently
// by obtaining it from the internals of the gcexportdata decoder.
function import_map(imports: [&types::Package]) -> {string: &types::Package} {
    let mutable objects = ({types::Object: boolean})::new()
    let mutable typs = ({types::Type: boolean})::new()
    let mutable packages = ({string: &types::Package})::new()
    let mutable add_obj: (types::Object) -> unit = nil
    let mutable add_type: (types::Type) -> unit = nil
    add_obj = function(obj: types::Object) {
        if not objects[obj] {
            objects[obj] = true
            add_type(obj.type())
            {
                let mutable pkg = obj.pkg()
                if pkg != nil {
                    packages[pkg.path()] = pkg
                }
            }
        }
    }
    add_type = function(t: types::Type) {
        when t is {
            &types::Basic => {
            }
            typesinternal::NamedOrAlias as t => {
                {
                    let mutable targs = t.type_args()
                    if targs.len() > 0 {
                        for t in targs.types() {
                            add_type(t)
                        }
                    }
                }
                t = typesinternal::origin(t)
                if not typs[t] {
                    typs[t] = true
                    add_obj(t.obj())
                    {
                        let mutable tparams = t.type_params()
                        if tparams.len() > 0 {
                            for tparam in tparams.type_params() {
                                add_type(tparam)
                            }
                        }
                    }
                    when t is {
                        &types::Alias as t => {
                            add_type(t.rhs())
                        }
                        &types::Named as t => {
                            add_type(t.underlying())
                            for method in t.methods() {
                                add_obj(method)
                            }
                        }
                    }
                }
            }
            &types::Pointer as t => {
                add_type(t.elem())
            }
            &types::Slice as t => {
                add_type(t.elem())
            }
            &types::Array as t => {
                add_type(t.elem())
            }
            &types::Chan as t => {
                add_type(t.elem())
            }
            &types::Map as t => {
                add_type(t.key())
                add_type(t.elem())
            }
            &types::Signature as t => {
                add_type(t.params())
                add_type(t.results())
                {
                    let mutable tparams = t.type_params()
                    if tparams != nil {
                        for tparam in tparams.type_params() {
                            add_type(tparam)
                        }
                    }
                }
            }
            &types::Struct as t => {
                for field in t.fields() {
                    add_obj(field)
                }
            }
            &types::Tuple as t => {
                for v in t.variables() {
                    add_obj(v)
                }
            }
            &types::Interface as t => {
                for method in t.methods() {
                    add_obj(method)
                }
                for etyp in t.embedded_types() {
                    add_type(etyp)
                }
            }
            &types::Union as t => {
                for term in t.terms() {
                    add_type(term.type())
                }
            }
            &types::TypeParam as t => {
                if not typs[t] {
                    typs[t] = true
                    add_obj(t.obj())
                    add_type(t.constraint())
                }
            }
        }
    }
    for imp in imports {
        packages[imp.path()] = imp
        let mutable scope = imp.scope()
        for name in scope.names() {
            add_obj(scope.lookup(name))
        }
    }
    return packages
}
