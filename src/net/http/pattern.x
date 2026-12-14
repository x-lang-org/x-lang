// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Patterns for ServeMux routing.

// Translated from go1.27.5 src/net/http/pattern.go
module http

import errors
import fmt
import net.url
import strings
import unicode

// A pattern is something that can be matched against an HTTP request.
// It has an optional method, an optional host, and a path.
struct Pattern {
    str: string,
    method: string,
    host: string,
    segments: [Segment],
    loc: string,
}

export function (p: &Pattern).string() -> string {
    return p.str
}

function (p: &Pattern).last_segment() -> Segment {
    return p.segments[p.segments.length() - 1]
}

// A segment is a pattern piece that matches one or more path segments, or
// a trailing slash.
// If wild is false, it matches a literal segment, or, if s == "/", a trailing slash.
// Examples:
// "a" => segment{s: "a"}
// "/{$}" => segment{s: "/"}
// If wild is true and multi is false, it matches a single path segment.
// Example:
// "{x}" => segment{s: "x", wild: true}
// If both wild and multi are true, it matches all remaining path segments.
// Example:
// "{rest...}" => segment{s: "rest", wild: true, multi: true}
struct Segment {
    s: string,
    wild: boolean,
    multi: boolean,
}

// parse_pattern parses a string into a Pattern.
// The string's syntax is
// [METHOD] [HOST]/[PATH]
// where:
// - METHOD is an HTTP method
// - HOST is a hostname
// - PATH consists of slash-separated segments, where each segment is either
// a literal or a wildcard of the form "{name}", "{name...}", or "{$}".
// METHOD, HOST and PATH are all optional; that is, the string can be "/".
// If METHOD is present, it must be followed by at least one space or tab.
// Wildcard names must be valid Go identifiers.
// The "{$}" and "{name...}" wildcard must occur at the end of PATH.
// PATH may end with a '/'.
// Wildcard names in a path must be distinct.
function parse_pattern(s: string) -> (&Pattern, Error) {
    let mutable err: Error = nil
    if s.length() == 0 {
        return (nil, errors::new("empty pattern"))
    }
    let mutable off = 0
    defer function() {
        if err != nil {
            err = fmt::errorf("at offset %d: %w", off, err)
        }
    }()
    let mutable method = s
    let mutable rest = ""
    let mutable found = false
    {
        let i = strings::index_any(s, " \t")
        if i >= 0 {
            (method, rest, found) = (s[..<i], strings::trim_left(s[i + 1..], " \t"), true)
        }
    }
    if not found {
        rest = method
        method = ""
    }
    if method != "" and not valid_method(method) {
        return (nil, fmt::errorf("invalid method %q", method))
    }
    let mutable p = &Pattern { str: s, method: method }
    if found {
        off = method.length() + 1
    }
    let i = strings::index_byte(rest, '/')
    if i < 0 {
        return (nil, errors::new("host/path missing /"))
    }
    p.host = rest[..<i]
    rest = rest[i..]
    {
        let j = strings::index_byte(p.host, '{')
        if j >= 0 {
            off += j
            return (nil, errors::new("host contains '{' (missing initial '/'?)"))
        }
    }
    off += i
    if method != "" and method != "CONNECT" and rest != clean_path(rest) {
        return (nil, errors::new("non-CONNECT pattern with unclean path can never match"))
    }
    let mutable seen_names = ({string: boolean})::new()
    while rest.length() > 0 {
        rest = rest[1..]
        off = s.length() - rest.length()
        if rest.length() == 0 {
            p.segments = p.segments.appending(Segment { wild: true, multi: true })
            break
        }
        let mutable i = strings::index_byte(rest, '/')
        if i < 0 {
            i = rest.length()
        }
        let mutable seg: string = ""
        (seg, rest) = (rest[..<i], rest[i..])
        {
            let i = strings::index_byte(seg, '{')
            if i < 0 {
                seg = path_unescape(seg)
                p.segments = p.segments.appending(Segment { s: seg })
            } else {
                if i != 0 {
                    return (nil, errors::new("bad wildcard segment (must start with '{')"))
                }
                if seg[seg.length() - 1] != '}' {
                    return (nil, errors::new("bad wildcard segment (must end with '}')"))
                }
                let mutable name = seg[1..<seg.length() - 1]
                if name == "$" {
                    if rest.length() != 0 {
                        return (nil, errors::new("{$} not at end"))
                    }
                    p.segments = p.segments.appending(Segment { s: "/" })
                    break
                }
                let mutable multi: boolean = false
                (name, multi) = strings::cut_suffix(name, "...")
                if multi and rest.length() != 0 {
                    return (nil, errors::new("{...} wildcard not at end"))
                }
                if name == "" {
                    return (nil, errors::new("empty wildcard"))
                }
                if not is_valid_wildcard_name(name) {
                    return (nil, fmt::errorf("bad wildcard name %q", name))
                }
                if seen_names[name] {
                    return (nil, fmt::errorf("duplicate wildcard name %q", name))
                }
                seen_names[name] = true
                p.segments = p.segments.appending(Segment { s: name, wild: true, multi: multi })
            }
        }
    }
    return (p, nil)
}

function is_valid_wildcard_name(s: string) -> boolean {
    if s == "" {
        return false
    }
    for (i, c) in s {
        if not unicode::is_letter(c) and c != '_' and (i == 0 or not unicode::is_digit(c)) {
            return false
        }
    }
    return true
}

function path_unescape(path: string) -> string {
    let (u, err) = url::path_unescape(path)
    if err != nil {
        return path
    }
    return u
}

// Relationship is a relationship between two patterns, p1 and p2.
type Relationship = string

const EQUIVALENT: Relationship = "equivalent"

const MORE_GENERAL: Relationship = "moreGeneral"

const MORE_SPECIFIC: Relationship = "moreSpecific"

const DISJOINT: Relationship = "disjoint"

const OVERLAPS: Relationship = "overlaps"

// Pattern.conflicts_with reports whether p1 conflicts with p2, that is, whether
// there is a request that both match but where neither is higher precedence
// than the other.
// Precedence is defined by two rules:
// 1. Patterns with a host win over patterns without a host.
// 2. Patterns whose method and path is more specific win. One pattern is more
// specific than another if the second matches all the (method, path) pairs
// of the first and more.
// If rule 1 doesn't apply, then two patterns conflict if their relationship
// is either equivalence (they match the same set of requests) or overlap
// (they both match some requests, but neither is more specific than the other).
function (mutable p1: &Pattern).conflicts_with(p2: &Pattern) -> boolean {
    if p1.host != p2.host {
        return false
    }
    let rel = p1.compare_paths_and_methods(p2)
    return rel == EQUIVALENT or rel == OVERLAPS
}

function (mutable p1: &Pattern).compare_paths_and_methods(p2: &Pattern) -> Relationship {
    let mrel = p1.compare_methods(p2)
    if mrel == DISJOINT {
        return DISJOINT
    }
    let prel = p1.compare_paths(p2)
    return combine_relationships(mrel, prel)
}

// Pattern.compare_methods determines the relationship between the method
// part of patterns p1 and p2.
// A method can either be empty, "GET", or something else.
// The empty string matches any method, so it is the most general.
// "GET" matches both GET and HEAD.
// Anything else matches only itself.
function (p1: &Pattern).compare_methods(p2: &Pattern) -> Relationship {
    if p1.method == p2.method {
        return EQUIVALENT
    }
    if p1.method == "" {
        return MORE_GENERAL
    }
    if p2.method == "" {
        return MORE_SPECIFIC
    }
    if p1.method == "GET" and p2.method == "HEAD" {
        return MORE_GENERAL
    }
    if p2.method == "GET" and p1.method == "HEAD" {
        return MORE_SPECIFIC
    }
    return DISJOINT
}

// Pattern.compare_paths determines the relationship between the path
// part of two patterns.
function (mutable p1: &Pattern).compare_paths(mutable p2: &Pattern) -> Relationship {
    if p1.segments.length() != p2.segments.length() and not p1.last_segment().multi and not p2.last_segment().multi {
        return DISJOINT
    }
    let mutable segs1: [Segment] = nil
    let mutable segs2: [Segment] = nil
    let mutable rel = EQUIVALENT
    {
        (segs1, segs2) = (p1.segments, p2.segments)
        while segs1.length() > 0 and segs2.length() > 0 {
            rel = combine_relationships(rel, compare_segments(segs1[0], segs2[0]))
            if rel == DISJOINT {
                return rel
            }
            (segs1, segs2) = (segs1[1..], segs2[1..])
        }
    }
    if segs1.length() == 0 and segs2.length() == 0 {
        return rel
    }
    if segs1.length() < segs2.length() and p1.last_segment().multi {
        return combine_relationships(rel, MORE_GENERAL)
    }
    if segs2.length() < segs1.length() and p2.last_segment().multi {
        return combine_relationships(rel, MORE_SPECIFIC)
    }
    return DISJOINT
}

// compare_segments determines the relationship between two segments.
function compare_segments(s1: Segment, s2: Segment) -> Relationship {
    if s1.multi and s2.multi {
        return EQUIVALENT
    }
    if s1.multi {
        return MORE_GENERAL
    }
    if s2.multi {
        return MORE_SPECIFIC
    }
    if s1.wild and s2.wild {
        return EQUIVALENT
    }
    if s1.wild {
        if s2.s == "/" {
            return DISJOINT
        }
        return MORE_GENERAL
    }
    if s2.wild {
        if s1.s == "/" {
            return DISJOINT
        }
        return MORE_SPECIFIC
    }
    if s1.s == s2.s {
        return EQUIVALENT
    }
    return DISJOINT
}

// combine_relationships determines the overall relationship of two patterns
// given the relationships of a partition of the patterns into two parts.
// For example, if p1 is more general than p2 in one way but equivalent
// in the other, then it is more general overall.
// Or if p1 is more general in one way and more specific in the other, then
// they overlap.
function combine_relationships(r1: Relationship, r2: Relationship) -> Relationship {
    when r1 is {
        EQUIVALENT => {
            return r2
        }
        DISJOINT => {
            return DISJOINT
        }
        OVERLAPS => {
            if r2 == DISJOINT {
                return DISJOINT
            }
            return OVERLAPS
        }
        MORE_GENERAL | MORE_SPECIFIC => {
            when r2 is {
                EQUIVALENT => {
                    return r1
                }
                inverse_relationship(r1) => {
                    return OVERLAPS
                }
                _ => {
                    return r2
                }
            }
        }
        _ => {
            panic(fmt::sprintf("unknown relationship %q", r1))
        }
    }
}

// If p1 has relationship `r` to p2, then
// p2 has inverseRelationship(r) to p1.
function inverse_relationship(r: Relationship) -> Relationship {
    when r is {
        MORE_SPECIFIC => {
            return MORE_GENERAL
        }
        MORE_GENERAL => {
            return MORE_SPECIFIC
        }
        _ => {
            return r
        }
    }
}

// describe_conflict returns an explanation of why two patterns conflict.
function describe_conflict(mutable p1: &Pattern, p2: &Pattern) -> string {
    let mrel = p1.compare_methods(p2)
    let prel = p1.compare_paths(p2)
    let rel = combine_relationships(mrel, prel)
    if rel == EQUIVALENT {
        return fmt::sprintf("%s matches the same requests as %s", p1, p2)
    }
    if rel != OVERLAPS {
        panic("describeConflict called with non-conflicting patterns")
    }
    if prel == OVERLAPS {
        return fmt::sprintf("%[1]s and %[2]s both match some paths, like %[3]q.\nBut neither is more specific than the other.\n%[1]s matches %[4]q, but %[2]s doesn't.\n%[2]s matches %[5]q, but %[1]s doesn't.", p1, p2, common_path(p1, p2), difference_path(p1, p2), difference_path(p2, p1))
    }
    if mrel == MORE_GENERAL and prel == MORE_SPECIFIC {
        return fmt::sprintf("%s matches more methods than %s, but has a more specific path pattern", p1, p2)
    }
    if mrel == MORE_SPECIFIC and prel == MORE_GENERAL {
        return fmt::sprintf("%s matches fewer methods than %s, but has a more general path pattern", p1, p2)
    }
    return fmt::sprintf("bug: unexpected way for two patterns %s and %s to conflict: methods %s, paths %s", p1, p2, mrel, prel)
}

// write_matching_path writes to b a path that matches the segments.
function write_matching_path(b: &strings::Builder, segs: [Segment]) {
    for s in segs {
        write_segment(b, s)
    }
}

function write_segment(mutable b: &strings::Builder, s: Segment) {
    b.write_byte('/')
    if not s.multi and s.s != "/" {
        b.write_string(s.s)
    }
}

// common_path returns a path that both p1 and p2 match.
// It assumes there is such a path.
function common_path(p1: &Pattern, p2: &Pattern) -> string {
    let mutable b = strings::Builder {}
    let mutable segs1: [Segment] = nil
    let mutable segs2: [Segment] = nil
    {
        (segs1, segs2) = (p1.segments, p2.segments)
        while segs1.length() > 0 and segs2.length() > 0 {
            {
                let s1 = segs1[0]
                if s1.wild {
                    write_segment(&b, segs2[0])
                } else {
                    write_segment(&b, s1)
                }
            }
            (segs1, segs2) = (segs1[1..], segs2[1..])
        }
    }
    if segs1.length() > 0 {
        write_matching_path(&b, segs1)
    } else if segs2.length() > 0 {
        write_matching_path(&b, segs2)
    }
    return b.string()
}

// difference_path returns a path that p1 matches and p2 doesn't.
// It assumes there is such a path.
function difference_path(p1: &Pattern, p2: &Pattern) -> string {
    let mutable b = strings::Builder {}
    let mutable segs1: [Segment] = nil
    let mutable segs2: [Segment] = nil
    {
        (segs1, segs2) = (p1.segments, p2.segments)
        while segs1.length() > 0 and segs2.length() > 0 {
            let s1 = segs1[0]
            let s2 = segs2[0]
            if s1.multi and s2.multi {
                b.write_byte('/')
                return b.string()
            }
            if s1.multi and not s2.multi {
                b.write_byte('/')
                if s2.s == "/" {
                    if s1.s != "" {
                        b.write_string(s1.s)
                    } else {
                        b.write_string("x")
                    }
                }
                return b.string()
            }
            if not s1.multi and s2.multi {
                write_segment(&b, s1)
            } else if s1.wild and s2.wild {
                write_segment(&b, s1)
            } else if s1.wild and not s2.wild {
                if s1.s != s2.s {
                    write_segment(&b, s1)
                } else {
                    b.write_byte('/')
                    b.write_string(s2.s + "x")
                }
            } else if not s1.wild and s2.wild {
                write_segment(&b, s1)
            } else {
                if s1.s != s2.s {
                    panic(fmt::sprintf("literals differ: %q and %q", s1.s, s2.s))
                }
                write_segment(&b, s1)
            }
            (segs1, segs2) = (segs1[1..], segs2[1..])
        }
    }
    if segs1.length() > 0 {
        write_matching_path(&b, segs1)
    } else if segs2.length() > 0 {
        write_matching_path(&b, segs2)
    }
    return b.string()
}
