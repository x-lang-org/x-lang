// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/comment_test.go
module doc

import bytes
import go.parser
import go.token
import internal.diff
import testing

export function test_comment(mutable t: &testing::T) {
    let fset = token::new_file_set()
    let (pkgs, err) = parser::parse_dir(fset, "testdata/pkgdoc", nil, parser::PARSE_COMMENTS)
    if err != nil {
        t.common.fatal(err)
    }
    if pkgs["pkgdoc"] == nil {
        t.common.fatal("missing package pkgdoc")
    }
    let mutable pkg = new(pkgs["pkgdoc"], "testdata/pkgdoc", 0)
    let input = "[T] and [U] are types, and [T.M] is a method, but [V] is a broken link. [rand.Int] and [crand.Reader] are things. [G.X] is a field, [G.M1] and [G.M2] are generic methods. [I.F] is an interface method and [I.V] is a broken link.\n"
    let want_html = "<p><a href=\"#T\">T</a> and <a href=\"#U\">U</a> are types, and <a href=\"#T.M\">T.M</a> is a method, but [V] is a broken link. <a href=\"/math/rand#Int\">rand.Int</a> and <a href=\"/crypto/rand#Reader\">crand.Reader</a> are things. <a href=\"#G.X\">G.X</a> is a field, <a href=\"#G.M1\">G.M1</a> and <a href=\"#G.M2\">G.M2</a> are generic methods. <a href=\"#I.F\">I.F</a> is an interface method and [I.V] is a broken link." + "\n"
    let want_old_html = "<p>[T] and [U] are <i>types</i>, and [T.M] is a method, but [V] is a broken link. [rand.Int] and [crand.Reader] are things. [G.X] is a field, [G.M1] and [G.M2] are generic methods. [I.F] is an interface method and [I.V] is a broken link.\n"
    let want_markdown = "[T](#T) and [U](#U) are types, and [T.M](#T.M) is a method, but \\[V] is a broken link. [rand.Int](/math/rand#Int) and [crand.Reader](/crypto/rand#Reader) are things. [G.X](#G.X) is a field, [G.M1](#G.M1) and [G.M2](#G.M2) are generic methods. [I.F](#I.F) is an interface method and \\[I.V] is a broken link.\n"
    let want_text = "T and U are types, and T.M is a method, but [V] is a broken link. rand.Int and\ncrand.Reader are things. G.X is a field, G.M1 and G.M2 are generic methods.\nI.F is an interface method and [I.V] is a broken link.\n"
    let want_old_text = "[T] and [U] are types, and [T.M] is a method, but [V] is a broken link.\n[rand.Int] and [crand.Reader] are things. [G.X] is a field, [G.M1] and [G.M2]\nare generic methods. [I.F] is an interface method and [I.V] is a broken link.\n"
    let want_synopsis = "T and U are types, and T.M is a method, but [V] is a broken link."
    let want_old_synopsis = "[T] and [U] are types, and [T.M] is a method, but [V] is a broken link."
    {
        let b = pkg.html(input)
        if b as string != want_html {
            t.common.errorf("%s", diff::diff("pkg.HTML", b, "want", want_html as [byte]))
        }
    }
    {
        let b = pkg.markdown(input)
        if b as string != want_markdown {
            t.common.errorf("%s", diff::diff("pkg.Markdown", b, "want", want_markdown as [byte]))
        }
    }
    {
        let b = pkg.text(input)
        if b as string != want_text {
            t.common.errorf("%s", diff::diff("pkg.Text", b, "want", want_text as [byte]))
        }
    }
    {
        let b = pkg.synopsis(input)
        if b != want_synopsis {
            t.common.errorf("%s", diff::diff("pkg.Synopsis", b as [byte], "want", want_text as [byte]))
        }
    }
    let mutable buf = bytes::Buffer {}
    buf.reset()
    to_html(&buf, input, { "types": "" })
    {
        let b = buf.bytes()
        if b as string != want_old_html {
            t.common.errorf("%s", diff::diff("ToHTML", b, "want", want_old_html as [byte]))
        }
    }
    buf.reset()
    to_text(&buf, input, "", "\t", 80)
    {
        let b = buf.bytes()
        if b as string != want_old_text {
            t.common.errorf("%s", diff::diff("ToText", b, "want", want_old_text as [byte]))
        }
    }
    {
        let b = synopsis(input)
        if b != want_old_synopsis {
            t.common.errorf("%s", diff::diff("Synopsis", b as [byte], "want", want_old_text as [byte]))
        }
    }
}
