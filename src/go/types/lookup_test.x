// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/lookup_test.go
module types_test

import go.token
import path.filepath
import runtime
import testing
import go.types as .

// benchmark_lookup_field_or_method measures types.LookupFieldOrMethod performance.
// LookupFieldOrMethod is a performance hotspot for both type-checking and
// external API calls.
export function benchmark_lookup_field_or_method(mutable b: &testing::B) {
    let path = filepath::join(runtime::goroot(), "src", "net", "http")
    let fset = token::new_file_set()
    let (files, mutable err) = pkg_files(fset, path)
    if err != nil {
        b.common.fatal(err)
    }
    let mutable conf = Config { importer: default_importer(fset) }
    let mutable pkg: &types::Package = nil
    (pkg, err) = conf.check("http", fset, files, nil)
    if err != nil {
        b.common.fatal(err)
    }
    let mutable scope = pkg.scope()
    let names = scope.names()
    let lookup = function() {
        for name in names {
            let typ = scope.lookup(name).type()
            lookup_field_or_method(typ, true, pkg, "m")
        }
    }
    lookup()
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            lookup()
            i += 1
        }
    }
}
