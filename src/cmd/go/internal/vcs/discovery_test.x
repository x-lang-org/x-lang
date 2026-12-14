// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/go/internal/vcs/discovery_test.go
module vcs

import reflect
import strings
import testing

let parse_meta_go_imports_tests: [struct { in: string, mod: ModuleMode, out: [MetaImport] }] = [struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar\">", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar\">\n\t\t<meta name=\"go-import\" content=\"baz/quux git http://github.com/rsc/baz/quux\">", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "" }, MetaImport { prefix: "baz/quux", vcs: "git", repo_root: "http://github.com/rsc/baz/quux", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar\">\n\t\t<meta name=\"go-import\" content=\"foo/bar mod http://github.com/rsc/baz/quux\">", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"foo/bar mod http://github.com/rsc/baz/quux\">\n\t\t<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar\">", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"foo/bar mod http://github.com/rsc/baz/quux\">\n\t\t<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar\">", mod: PREFER_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "mod", repo_root: "http://github.com/rsc/baz/quux", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<head>\n\t\t<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar\">\n\t\t</head>", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar\">\n\t\t<body>", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<!doctype html><meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar\">", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<!doctype html><title>Page Not Found</title><meta name=go-import content=\"chitin.io/chitin git https://github.com/chitin-io/chitin\"><div style=position:relative>DRAFT</div>", mod: IGNORE_MOD, out: [MetaImport { prefix: "chitin.io/chitin", vcs: "git", repo_root: "https://github.com/chitin-io/chitin", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"myitcv.io git https://github.com/myitcv/x\">\n\t        <meta name=\"go-import\" content=\"myitcv.io/blah2 mod https://raw.githubusercontent.com/myitcv/pubx/master\">\n\t        ", mod: IGNORE_MOD, out: [MetaImport { prefix: "myitcv.io", vcs: "git", repo_root: "https://github.com/myitcv/x", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"myitcv.io git https://github.com/myitcv/x\">\n\t        <meta name=\"go-import\" content=\"myitcv.io/blah2 mod https://raw.githubusercontent.com/myitcv/pubx/master\">\n\t        ", mod: PREFER_MOD, out: [MetaImport {
    prefix: "myitcv.io/blah2",
    vcs: "mod",
    repo_root: "https://raw.githubusercontent.com/myitcv/pubx/master",
    sub_dir: "",
}, MetaImport { prefix: "myitcv.io", vcs: "git", repo_root: "https://github.com/myitcv/x", sub_dir: "" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar subdir\">", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "subdir" }] }, struct { in: string, mod: ModuleMode, out: [MetaImport] } { in: "<meta name=\"go-import\" content=\"foo/bar git https://github.com/rsc/foo/bar subdir/path\">", mod: IGNORE_MOD, out: [MetaImport { prefix: "foo/bar", vcs: "git", repo_root: "https://github.com/rsc/foo/bar", sub_dir: "subdir/path" }] }]

export function test_parse_meta_go_imports(mutable t: &testing::T) {
    for (i, tt) in parse_meta_go_imports_tests {
        let (out, err) = parse_meta_go_imports(strings::new_reader(tt.in), tt.mod)
        if err != nil {
            t.common.errorf("test#%d: %v", i, err)
            continue
        }
        if not reflect::deep_equal(out, tt.out) {
            t.common.errorf("test#%d:\n\thave %q\n\twant %q", i, out, tt.out)
        }
    }
}
