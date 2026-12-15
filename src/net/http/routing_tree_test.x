// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/http/routing_tree_test.x
module http

import fmt
import io
import maps
import strings
import testing
import slices

export function test_routing_first_segment(mutable t: &testing::T) {
    for test in (([struct { in: string, want: [string] }]) { struct { in: string, want: [string] } { in: "/a/b/c", want: ["a", "b", "c"] }, struct { in: string, want: [string] } { in: "/a/b/", want: ["a", "b", "/"] }, struct { in: string, want: [string] } { in: "/", want: ["/"] }, struct { in: string, want: [string] } { in: "/a/%62/c", want: ["a", "b", "c"] }, struct { in: string, want: [string] } { in: "/a%2Fb%2fc", want: ["a/b/c"] } }) {
        let mutable got: [string] = nil
        let mutable rest = test.in
        while rest.length() > 0 {
            let mutable seg: string = ""
            (seg, rest) = first_segment(rest)
            got = got.appending(seg)
        }
        if not slices::equal(got, test.want) {
            t.errorf("%q: got %v, want %v", test.in, got, test.want)
        }
    }
}

// TODO: test host and method
let mutable test_tree: &RoutingNode

function get_test_tree() -> &RoutingNode {
    if test_tree == nil {
        test_tree = build_tree("/a", "/a/b", "/a/{x}", "/g/h/i", "/g/{x}/j", "/a/b/{x...}", "/a/b/{y}", "/a/b/{$}")
    }
    return test_tree
}

function build_tree(pats: [string]...) -> &RoutingNode {
    let mutable root = &RoutingNode {}
    for p in pats {
        let (pat, err) = parse_pattern(p)
        if err != nil {
            panic(err)
        }
        root.add_pattern(pat, nil)
    }
    return root
}

export function test_routing_add_pattern(mutable t: &testing::T) {
    let want = "\"\":\n    \"\":\n        \"a\":\n            \"/a\"\n            \"\":\n                \"/a/{x}\"\n            \"b\":\n                \"/a/b\"\n                \"\":\n                    \"/a/b/{y}\"\n                \"/\":\n                    \"/a/b/{$}\"\n                MULTI:\n                    \"/a/b/{x...}\"\n        \"g\":\n            \"\":\n                \"j\":\n                    \"/g/{x}/j\"\n            \"h\":\n                \"i\":\n                    \"/g/h/i\"\n"
    let mutable b = strings::Builder {}
    get_test_tree().print(&b, 0)
    let got = b.string()
    if got != want {
        t.errorf("got\n%s\nwant\n%s", got, want)
    }
}

struct TestCase {
    method: string,
    host: string,
    path: string,
    want_pat: string,
    want_matches: [string],
}

export function test_routing_node_match(mutable t: &testing::T) {
    let test = function(mutable tree: &RoutingNode, tests: [TestCase]) {
        t.helper()
        for test in tests {
            let (mutable got_node, got_matches) = tree.match(test.host, test.method, test.path)
            let mutable got = ""
            if got_node != nil {
                got = got_node.pattern.string()
            }
            if got != test.want_pat {
                t.errorf("%s, %s, %s: got %q, want %q", test.host, test.method, test.path, got, test.want_pat)
            }
            if not slices::equal(got_matches, test.want_matches) {
                t.errorf("%s, %s, %s: got matches %v, want %v", test.host, test.method, test.path, got_matches, test.want_matches)
            }
        }
    }
    test(get_test_tree(), [
        TestCase { method: "GET", host: "", path: "/a", want_pat: "/a", want_matches: nil },
        TestCase { method: "Get", host: "", path: "/b", want_pat: "", want_matches: nil },
        TestCase { method: "Get", host: "", path: "/a/b", want_pat: "/a/b", want_matches: nil },
        TestCase { method: "Get", host: "", path: "/a/c", want_pat: "/a/{x}", want_matches: ["c"] },
        TestCase { method: "Get", host: "", path: "/a/b/", want_pat: "/a/b/{$}", want_matches: nil },
        TestCase { method: "Get", host: "", path: "/a/b/c", want_pat: "/a/b/{y}", want_matches: ["c"] },
        TestCase { method: "Get", host: "", path: "/a/b/c/d", want_pat: "/a/b/{x...}", want_matches: ["c/d"] },
        TestCase { method: "Get", host: "", path: "/g/h/i", want_pat: "/g/h/i", want_matches: nil },
        TestCase { method: "Get", host: "", path: "/g/h/j", want_pat: "/g/{x}/j", want_matches: ["h"] }
    ])
    let tree = build_tree("/item/", "POST /item/{user}", "GET /item/{user}", "/item/{user}", "/item/{user}/{id}", "/item/{user}/new", "/item/{$}", "POST alt.com/item/{user}", "GET /headwins", "HEAD /headwins", "/path/{p...}")
    test(tree, [TestCase { method: "GET", host: "", path: "/item/jba", want_pat: "GET /item/{user}", want_matches: ["jba"] }, TestCase { method: "POST", host: "", path: "/item/jba", want_pat: "POST /item/{user}", want_matches: ["jba"] }, TestCase { method: "HEAD", host: "", path: "/item/jba", want_pat: "GET /item/{user}", want_matches: ["jba"] }, TestCase { method: "get", host: "", path: "/item/jba", want_pat: "/item/{user}", want_matches: ["jba"] }, TestCase { method: "POST", host: "", path: "/item/jba/17", want_pat: "/item/{user}/{id}", want_matches: ["jba", "17"] }, TestCase { method: "GET", host: "", path: "/item/jba/new", want_pat: "/item/{user}/new", want_matches: ["jba"] }, TestCase { method: "GET", host: "", path: "/item/", want_pat: "/item/{$}", want_matches: ([string])::with_length(0) }, TestCase { method: "GET", host: "", path: "/item/jba/17/line2", want_pat: "/item/", want_matches: nil }, TestCase {
        method: "POST",
        host: "alt.com",
        path: "/item/jba",
        want_pat: "POST alt.com/item/{user}",
        want_matches: ["jba"],
    }, TestCase { method: "GET", host: "alt.com", path: "/item/jba", want_pat: "GET /item/{user}", want_matches: ["jba"] }, TestCase { method: "GET", host: "", path: "/item", want_pat: "", want_matches: nil }, TestCase { method: "GET", host: "", path: "/headwins", want_pat: "GET /headwins", want_matches: nil }, TestCase { method: "HEAD", host: "", path: "/headwins", want_pat: "HEAD /headwins", want_matches: nil }, TestCase { method: "GET", host: "", path: "/path/to/file", want_pat: "/path/{p...}", want_matches: ["to/file"] }, TestCase { method: "GET", host: "", path: "/path/*", want_pat: "/path/{p...}", want_matches: ["*"] }])
    let pat1 = "/a/b/{$}"
    test(build_tree(pat1), [TestCase { method: "GET", host: "", path: "/a/b", want_pat: "", want_matches: nil }, TestCase { method: "GET", host: "", path: "/a/b/", want_pat: pat1, want_matches: nil }, TestCase { method: "GET", host: "", path: "/a/b/c", want_pat: "", want_matches: nil }, TestCase { method: "GET", host: "", path: "/a/b/c/d", want_pat: "", want_matches: nil }])
    let pat2 = "/a/b/{w}"
    test(build_tree(pat2), [TestCase { method: "GET", host: "", path: "/a/b", want_pat: "", want_matches: nil }, TestCase { method: "GET", host: "", path: "/a/b/", want_pat: "", want_matches: nil }, TestCase { method: "GET", host: "", path: "/a/b/c", want_pat: pat2, want_matches: ["c"] }, TestCase { method: "GET", host: "", path: "/a/b/c/d", want_pat: "", want_matches: nil }])
    let pat3 = "/a/b/{w...}"
    test(build_tree(pat3), [TestCase { method: "GET", host: "", path: "/a/b", want_pat: "", want_matches: nil }, TestCase { method: "GET", host: "", path: "/a/b/", want_pat: pat3, want_matches: [""] }, TestCase { method: "GET", host: "", path: "/a/b/c", want_pat: pat3, want_matches: ["c"] }, TestCase { method: "GET", host: "", path: "/a/b/c/d", want_pat: pat3, want_matches: ["c/d"] }])
    test(build_tree(pat1, pat2, pat3), [TestCase { method: "GET", host: "", path: "/a/b", want_pat: "", want_matches: nil }, TestCase { method: "GET", host: "", path: "/a/b/", want_pat: pat1, want_matches: nil }, TestCase { method: "GET", host: "", path: "/a/b/c", want_pat: pat2, want_matches: ["c"] }, TestCase { method: "GET", host: "", path: "/a/b/c/d", want_pat: pat3, want_matches: ["c/d"] }])
}

export function test_matching_methods(mutable t: &testing::T) {
    let host_tree = build_tree("GET a.com/", "PUT b.com/", "POST /foo/{x}")
    for test in (([struct { name: string, tree: &RoutingNode, host: string, path: string, want: string }]) { struct { name: string, tree: &RoutingNode, host: string, path: string, want: string } {
        name: "post",
        tree: build_tree("POST /"),
        host: "",
        path: "/foo",
        want: "POST",
    }, struct { name: string, tree: &RoutingNode, host: string, path: string, want: string } {
        name: "get",
        tree: build_tree("GET /"),
        host: "",
        path: "/foo",
        want: "GET,HEAD",
    }, struct { name: string, tree: &RoutingNode, host: string, path: string, want: string } {
        name: "host",
        tree: host_tree,
        host: "",
        path: "/foo",
        want: "",
    }, struct { name: string, tree: &RoutingNode, host: string, path: string, want: string } {
        name: "host",
        tree: host_tree,
        host: "",
        path: "/foo/bar",
        want: "POST",
    }, struct { name: string, tree: &RoutingNode, host: string, path: string, want: string } {
        name: "host2",
        tree: host_tree,
        host: "a.com",
        path: "/foo/bar",
        want: "GET,HEAD,POST",
    }, struct { name: string, tree: &RoutingNode, host: string, path: string, want: string } {
        name: "host3",
        tree: host_tree,
        host: "b.com",
        path: "/bar",
        want: "PUT",
    }, struct { name: string, tree: &RoutingNode, host: string, path: string, want: string } {
        name: "empty",
        tree: build_tree("/"),
        host: "",
        path: "/",
        want: "",
    } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            let ms = ({string: boolean})::new()
            test.tree.matching_methods(test.host, test.path, ms)
            let got = strings::join(slices::sorted(maps::keys(ms)), ",")
            if got != test.want {
                t.errorf("got %s, want %s", got, test.want)
            }
        })
    }
}

function (mutable n: &RoutingNode).print(w: io::Writer, level: integer) {
    let indent = strings::repeat("    ", level)
    if n.pattern != nil {
        fmt::fprintf(w, "%s%q\n", indent, n.pattern)
    }
    if n.empty_child != nil {
        fmt::fprintf(w, "%s%q:\n", indent, "")
        n.empty_child.print(w, level + 1)
    }
    let mutable keys: [string] = nil
    n.children.each_pair(function(k: string, _: &RoutingNode) -> boolean {
        keys = keys.appending(k)
        return true
    })
    slices::sort(keys)
    for k in keys {
        fmt::fprintf(w, "%s%q:\n", indent, k)
        let (mutable n, _) = n.children.find(k)
        n.print(w, level + 1)
    }
    if n.multi_child != nil {
        fmt::fprintf(w, "%sMULTI:\n", indent)
        n.multi_child.print(w, level + 1)
    }
}
