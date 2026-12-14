// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/scope2_test.go
module types_test

import fmt
import go.ast
import go.token
import reflect
import regexp
import strings
import testing
import go.types as .

// test_scope_lookup_parent ensures that (*Scope).LookupParent returns
// the correct result at various positions with the source.
export function test_scope_lookup_parent(mutable t: &testing::T) {
    let mutable fset = token::new_file_set()
    let mutable imports = TestImporter::new()
    let mutable conf = Config { importer: imports }
    let mutable info: Info = types::Info {}
    let make_pkg = function(path: string, files: [&ast::File]...) {
        let mutable err: Error = nil
        (imports[path], err) = conf.check(path, fset, files, &info)
        if err != nil {
            t.common.fatal(err)
        }
    }
    make_pkg("lib", must_parse(fset, "package lib; var X int"))
    let main_src = "\n/*lib=pkgname:5*/ /*X=var:1*/ /*Pi=const:8*/ /*T=typename:9*/ /*Y=var:10*/ /*F=func:12*/\npackage main\n\nimport \"lib\"\nimport . \"lib\"\n\nconst Pi = 3.1415\ntype T struct{}\nvar Y, _ = lib.X, X\n\nfunc F[T *U, U any](param1, param2 int) /*param1=undef*/ (res1 /*res1=undef*/, res2 int) /*param1=var:12*/ /*res1=var:12*/ /*U=typename:12*/ {\n\tconst pi, e = 3.1415, /*pi=undef*/ 2.71828 /*pi=const:13*/ /*e=const:13*/\n\ttype /*t=undef*/ t /*t=typename:14*/ *t\n\tprint(Y) /*Y=var:10*/\n\tx, Y := Y, /*x=undef*/ /*Y=var:10*/ Pi /*x=var:16*/ /*Y=var:16*/ ; _ = x; _ = Y\n\tvar F = /*F=func:12*/ F[*int, int] /*F=var:17*/ ; _ = F\n\n\tvar a []int\n\tfor i, x := range a /*i=undef*/ /*x=var:16*/ { _ = i; _ = x }\n\n\tvar i interface{}\n\tswitch y := i.(type) { /*y=undef*/\n\tcase /*y=undef*/ int /*y=undef*/ : /*y=var:23*/ ;\n\tcase float32, /*y=undef*/ float64 /*y=undef*/ : /*y=var:23*/ ;\n\tdefault /*y=undef*/ : /*y=var:23*/\n\t\tprintln(y)\n\t}\n\t/*y=undef*/\n\n        switch int := i.(type) {\n        case /*int=typename:0*/ int /*int=typename:0*/ : /*int=var:31*/\n        \tprintln(int)\n        default /*int=typename:0*/ : /*int=var:31*/ ;\n        }\n\n\t_ = param1\n\t_ = res1\n\treturn\n}\n/*main=undef*/\n"
    info.uses = ({&ast::Ident: Object})::new()
    let f = must_parse(fset, main_src)
    make_pkg("main", f)
    let mutable main_scope = imports["main"].scope()
    let mutable rx = regexp::must_compile("^/\\*(\\w*)=([\\w:]*)\\*/$")
    for group in f.comments {
        for comment in group.list {
            let m = rx.find_string_submatch(comment.text)
            if m == nil {
                t.common.errorf("%s: bad comment: %s", fset.position(comment.pos()), comment.text)
                continue
            }
            let name = m[1]
            let want = m[2]
            let mutable inner = main_scope.innermost(comment.pos())
            if inner == nil {
                t.common.errorf("%s: at %s: can't find innermost scope", fset.position(comment.pos()), comment.text)
                continue
            }
            let mutable got = "undef"
            {
                let (_, obj) = inner.lookup_parent(name, comment.pos())
                if obj != nil {
                    let kind = strings::to_lower(strings::trim_prefix(reflect::type_of(obj).string(), "*types."))
                    got = fmt::sprintf("%s:%d", kind, fset.position(obj.pos()).line)
                }
            }
            if got != want {
                t.common.errorf("%s: at %s: %s resolved to %s, want %s", fset.position(comment.pos()), comment.text, name, got, want)
            }
        }
    }
    for (id, want_obj) in info.uses {
        let mutable inner = main_scope.innermost(id.pos())
        if inner == nil {
            t.common.errorf("%s: can't find innermost scope enclosing %q", fset.position(id.pos()), id.name)
            continue
        }
        if id.name == "X" {
            continue
        }
        let (_, got_obj) = inner.lookup_parent(id.name, id.pos())
        if got_obj != want_obj {
            let mutable print_scope_tree: (string, &Scope) -> unit = nil
            print_scope_tree = function(indent: string, mutable s: &Scope) {
                t.common.logf("%sscope %s %v-%v = %v", indent, scope_comment(s), s.pos(), s.end(), s.names())
                for i in 0..<s.num_children() {
                    print_scope_tree(indent + "  ", s.child(i))
                }
            }
            print_scope_tree("", main_scope)
            t.common.errorf("%s: Scope(%s).LookupParent(%s@%v) got %v, want %v [scopePos=%v]", fset.position(id.pos()), scope_comment(inner), id.name, id.pos(), got_obj, want_obj, object_scope_pos(want_obj))
            continue
        }
    }
}
