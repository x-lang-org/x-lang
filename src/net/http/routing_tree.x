// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// This file implements a decision tree for fast matching of requests to
// patterns.
//
// The root of the tree branches on the host of the request.
// The next level branches on the method.
// The remaining levels branch on consecutive segments of the path.
//
// The "more specific wins" precedence rule can result in backtracking.
// For example, given the patterns
//     /a/b/z
//     /a/{x}/c
// we will first try to match the path "/a/b/c" with /a/b/z, and
// when that fails we will try against /a/{x}/c.

// Translated from go1.27.5 src/net/http/routing_tree.go
module http

import strings

// A routingNode is a node in the decision tree.
// The same struct is used for leaf and interior nodes.
struct RoutingNode {
    pattern: &Pattern,
    handler: Handler,
    children: Mapping<string, &RoutingNode>,
    multi_child: &RoutingNode,
    empty_child: &RoutingNode,
}

// RoutingNode.add_pattern adds a pattern and its associated Handler to the tree
// at root.
function (mutable root: &RoutingNode).add_pattern(p: &Pattern, h: Handler) {
    let mutable n = root.add_child(p.host)
    n = n.add_child(p.method)
    n.add_segments(p.segments, p, h)
}

// RoutingNode.add_segments adds the given segments to the tree rooted at n.
// If there are no segments, then n is a leaf node that holds
// the given pattern and handler.
function (mutable n: &RoutingNode).add_segments(segs: [Segment], p: &Pattern, h: Handler) {
    if segs.length() == 0 {
        n.set(p, h)
        return
    }
    let seg = segs[0]
    if seg.multi {
        if segs.length() != 1 {
            panic("multi wildcard not last")
        }
        let mutable c = &RoutingNode {}
        n.multi_child = c
        c.set(p, h)
    } else if seg.wild {
        n.add_child("").add_segments(segs[1..], p, h)
    } else {
        n.add_child(seg.s).add_segments(segs[1..], p, h)
    }
}

// RoutingNode.set sets the pattern and handler for n, which
// must be a leaf node.
function (mutable n: &RoutingNode).set(p: &Pattern, h: Handler) {
    if n.pattern != nil or n.handler != nil {
        panic("non-nil leaf fields")
    }
    n.pattern = p
    n.handler = h
}

// RoutingNode.add_child adds a child node with the given key to n
// if one does not exist, and returns the child.
function (mutable n: &RoutingNode).add_child(key: string) -> &RoutingNode {
    if key == "" {
        if n.empty_child == nil {
            n.empty_child = &RoutingNode {}
        }
        return n.empty_child
    }
    {
        let c = n.find_child(key)
        if c != nil {
            return c
        }
    }
    let c = &RoutingNode {}
    n.children.add(key, c)
    return c
}

// RoutingNode.find_child returns the child of n with the given key, or nil
// if there is no child with that key.
function (mutable n: &RoutingNode).find_child(key: string) -> &RoutingNode {
    if key == "" {
        return n.empty_child
    }
    let (r, _) = n.children.find(key)
    return r
}

// RoutingNode.match returns the leaf node under root that matches the arguments, and a list
// of values for pattern wildcards in the order that the wildcards appear.
// For example, if the request path is "/a/b/c" and the pattern is "/{x}/b/{y}",
// then the second return value will be []string{"a", "c"}.
function (mutable root: &RoutingNode).match(host: string, method: string, path: string) -> (&RoutingNode, [string]) {
    if host != "" {
        {
            let (l, m) = root.find_child(host).match_method_and_path(method, path)
            if l != nil {
                return (l, m)
            }
        }
    }
    return root.empty_child.match_method_and_path(method, path)
}

// RoutingNode.match_method_and_path matches the method and path.
// Its return values are the same as `RoutingNode.match`.
// The receiver should be a child of the root.
function (mutable n: &RoutingNode).match_method_and_path(method: string, path: string) -> (&RoutingNode, [string]) {
    if n == nil {
        return (nil, nil)
    }
    {
        let (l, m) = n.find_child(method).match_path(path, nil)
        if l != nil {
            return (l, m)
        }
    }
    if method == "HEAD" {
        {
            let (l, m) = n.find_child("GET").match_path(path, nil)
            if l != nil {
                return (l, m)
            }
        }
    }
    return n.empty_child.match_path(path, nil)
}

// RoutingNode.match_path matches a path.
// Its return values are the same as `RoutingNode.match`.
// matchPath calls itself recursively. The matches argument holds the wildcard matches
// found so far.
function (mutable n: &RoutingNode).match_path(path: string, mutable matches: [string]) -> (&RoutingNode, [string]) {
    if n == nil {
        return (nil, nil)
    }
    if path == "" {
        if n.pattern == nil {
            return (nil, nil)
        }
        return (n, matches)
    }
    let (seg, rest) = first_segment(path)
    {
        let (n, m) = n.find_child(seg).match_path(rest, matches)
        if n != nil {
            return (n, m)
        }
    }
    if seg != "/" {
        {
            let (n, m) = n.empty_child.match_path(rest, matches.appending(seg))
            if n != nil {
                return (n, m)
            }
        }
    }
    {
        let mutable c = n.multi_child
        if c != nil {
            if c.pattern.last_segment().s != "" {
                matches = matches.appending(path_unescape(path[1..]))
            }
            return (c, matches)
        }
    }
    return (nil, nil)
}

// first_segment splits path into its first segment, and the rest.
// The path must begin with "/".
// If path consists of only a slash, firstSegment returns ("/", "").
// The segment is returned unescaped, if possible.
function first_segment(mutable path: string) -> (string, string) {
    if path == "/" {
        return ("/", "")
    }
    path = path[1..]
    let mutable i = strings::index_byte(path, '/')
    if i < 0 {
        i = path.length()
    }
    return (path_unescape(path[..<i]), path[i..])
}

// RoutingNode.matching_methods adds to methodSet all the methods that would result in a
// match if passed to routingNode.match with the given host and path.
function (mutable root: &RoutingNode).matching_methods(host: string, path: string, mutable method_set: {string: boolean}) {
    if host != "" {
        root.find_child(host).matching_methods_path(path, method_set)
    }
    root.empty_child.matching_methods_path(path, method_set)
    if method_set["GET"] {
        method_set["HEAD"] = true
    }
}

function (mutable n: &RoutingNode).matching_methods_path(path: string, mutable set: {string: boolean}) {
    if n == nil {
        return
    }
    n.children.each_pair(function(method: string, mutable c: &RoutingNode) -> boolean {
        {
            let (p, _) = c.match_path(path, nil)
            if p != nil {
                set[method] = true
            }
        }
        return true
    })
}
