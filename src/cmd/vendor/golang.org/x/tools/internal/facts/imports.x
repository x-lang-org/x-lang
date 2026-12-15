// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/tools/internal/facts/imports.x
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
    add_type = function(t_1: types::Type) {
        when t_1 is {
            &types::Basic => {
            }
            typesinternal::NamedOrAlias as t_1 => {
                {
                    let mutable targs = t_1.type_args()
                    if targs.len() > 0 {
                        for t in targs.types() {
                            add_type(t)
                        }
                    }
                }
                t_1 = typesinternal::origin(t_1)
                if not typs[t_1] {
                    typs[t_1] = true
                    add_obj(t_1.obj())
                    {
                        let mutable tparams = t_1.type_params()
                        if tparams.len() > 0 {
                            for tparam in tparams.type_params() {
                                add_type(tparam)
                            }
                        }
                    }
                    when t_1 is {
                        &types::Alias as t_1 => {
                            add_type(t_1.rhs())
                        }
                        &types::Named as t_1 => {
                            add_type(t_1.underlying())
                            for method in t_1.methods() {
                                add_obj(method)
                            }
                        }
                    }
                }
            }
            &types::Pointer as t_1 => {
                add_type(t_1.elem())
            }
            &types::Slice as t_1 => {
                add_type(t_1.elem())
            }
            &types::Array as t_1 => {
                add_type(t_1.elem())
            }
            &types::Chan as t_1 => {
                add_type(t_1.elem())
            }
            &types::Map as t_1 => {
                add_type(t_1.key())
                add_type(t_1.elem())
            }
            &types::Signature as t_1 => {
                add_type(t_1.params())
                add_type(t_1.results())
                {
                    let mutable tparams = t_1.type_params()
                    if tparams != nil {
                        for tparam in tparams.type_params() {
                            add_type(tparam)
                        }
                    }
                }
            }
            &types::Struct as t_1 => {
                for field in t_1.fields() {
                    add_obj(field)
                }
            }
            &types::Tuple as t_1 => {
                for v in t_1.variables() {
                    add_obj(v)
                }
            }
            &types::Interface as t_1 => {
                for method in t_1.methods() {
                    add_obj(method)
                }
                for etyp in t_1.embedded_types() {
                    add_type(etyp)
                }
            }
            &types::Union as t_1 => {
                for term in t_1.terms() {
                    add_type(term.type())
                }
            }
            &types::TypeParam as t_1 => {
                if not typs[t_1] {
                    typs[t_1] = true
                    add_obj(t_1.obj())
                    add_type(t_1.constraint())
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
