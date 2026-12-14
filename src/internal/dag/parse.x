// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package dag implements a language for expressing directed acyclic
// graphs.
//
// The general syntax of a rule is:
//
//	a, b < c, d;
//
// which means c and d come after a and b in the partial order
// (that is, there are edges from c and d to a and b),
// but doesn't provide a relative order between a vs b or c vs d.
//
// The rules can chain together, as in:
//
//	e < f, g < h;
//
// which is equivalent to
//
//	e < f, g;
//	f, g < h;
//
// Except for the special bottom element "NONE", each name
// must appear exactly once on the right-hand side of any rule.
// That rule serves as the definition of the allowed successor
// for that name. The definition must appear before any uses
// of the name on the left-hand side of a rule. (That is, the
// rules themselves must be ordered according to the partial
// order, for easier reading by people.)
//
// Negative assertions double-check the partial order:
//
//	i !< j
//
// means that it must NOT be the case that i < j.
// Negative assertions may appear anywhere in the rules,
// even before i and j have been defined.
//
// Comments begin with #.

// Translated from go1.27.5 src/internal/dag/parse.go
module dag

import cmp
import fmt
import slices
import strings

export struct Graph {
    export nodes: [string],
    by_label: {string: integer},
    edges_field: {string: {string: boolean}},
}

function new_graph() -> &Graph {
    return &Graph { by_label: ({string: integer})::new(), edges_field: ({string: {string: boolean}})::new() }
}

function (mutable g: &Graph).add_node(label: string) -> boolean {
    {
        let (_, ok) = g.by_label[label]
        if ok {
            return false
        }
    }
    g.by_label[label] = g.nodes.length()
    g.nodes = g.nodes.appending(label)
    g.edges_field[label] = ({string: boolean})::new()
    return true
}

export function (mutable g: &Graph).add_edge(from: string, to: string) {
    g.edges_field[from][to] = true
}

export function (g: &Graph).del_edge(from: string, to: string) {
    g.edges_field[from].remove(to)
}

export function (g: &Graph).has_edge(from: string, to: string) -> boolean {
    return g.edges_field[from] != nil and g.edges_field[from][to]
}

export function (g: &Graph).edges(from: string) -> [string] {
    let mutable edges = ([string])::with_capacity(16)
    for k in g.edges_field[from].keys() {
        edges = edges.appending(k)
    }
    slices::sort_func(edges, function(a: string, b: string) -> integer {
        return cmp::compare(g.by_label[a], g.by_label[b])
    })
    return edges
}

// parse parses the DAG language and returns the transitive closure of
// the described graph. In the returned graph, there is an edge from "b"
// to "a" if b < a (or a > b) in the partial order.
export function parse(dag: string) -> (&Graph, Error) {
    let mutable g = new_graph()
    let mutable disallowed: [Rule] = []
    let (rules, err) = parse_rules(dag)
    if err != nil {
        return (nil, err)
    }
    let mutable errors: [string] = nil
    let errorf = function(format: string, a: [any]...) {
        errors = errors.appending(fmt::sprintf(format, a...))
    }
    for r in rules {
        if r.op == "!<" {
            disallowed = disallowed.appending(r)
            continue
        }
        for def in r.def {
            if def == "NONE" {
                errorf("NONE cannot be a predecessor")
                continue
            }
            if not g.add_node(def) {
                errorf("multiple definitions for %s", def)
            }
            for less in r.less {
                if less == "NONE" {
                    continue
                }
                {
                    let (_, ok) = g.by_label[less]
                    if not ok {
                        errorf("use of %s before its definition", less)
                    } else {
                        g.add_edge(def, less)
                    }
                }
            }
        }
    }
    for tos in g.edges_field.values() {
        for to in tos.keys() {
            if g.edges_field[to] == nil {
                errorf("missing definition for %s", to)
            }
        }
    }
    for k in g.nodes {
        for i in g.nodes {
            for j in g.nodes {
                if i != k and k != j and g.has_edge(i, k) and g.has_edge(k, j) {
                    if i == j {
                        errorf("graph cycle: %s < %s < %s", j, k, i)
                    }
                    g.add_edge(i, j)
                }
            }
        }
    }
    for bad in disallowed {
        for less in bad.less {
            for def in bad.def {
                if g.has_edge(def, less) {
                    errorf("graph edge assertion failed: %s !< %s", less, def)
                }
            }
        }
    }
    if errors.length() > 0 {
        return (nil, fmt::errorf("%s", strings::join(errors, "\n")))
    }
    return (g, nil)
}

// A rule is a line in the DAG language where "less < def" or "less !< def".
struct Rule {
    less: [string],
    op: string,
    def: [string],
}

type SyntaxError = string

export function (e: SyntaxError).error() -> string {
    return e as string
}

// parse_rules parses the rules of a DAG.
function parse_rules(rules: string) -> ([Rule], Error) {
    let mutable out: [Rule] = nil
    let mutable err: Error = nil
    defer function() {
        let e = recover()
        {
            let e = e
            when e is {
                nil => {
                    return
                }
                SyntaxError as e => {
                    err = e
                }
                _ => {
                    panic(e)
                }
            }
        }
    }()
    let mutable p = &RulesParser { lineno: 1, text: rules }
    let mutable prev: [string] = nil
    let mutable op: string = ""
    loop {
        let (list, tok) = p.next_list()
        if tok == "" {
            if prev == nil {
                break
            }
            p.syntax_error("unexpected EOF")
        }
        if prev != nil {
            out = out.appending(Rule { less: prev, op: op, def: list })
        }
        prev = list
        if tok == ";" {
            prev = nil
            op = ""
            continue
        }
        if tok != "<" and tok != "!<" {
            p.syntax_error("missing <")
        }
        op = tok
    }
    return (out, err)
}

// A rulesParser parses the depsRules syntax described above.
struct RulesParser {
    lineno: integer,
    last_word: string,
    text: string,
}

// RulesParser.syntax_error reports a parsing error.
function (p: &RulesParser).syntax_error(msg: string) {
    panic(fmt::sprintf("parsing graph: line %d: syntax error: %s near %s", p.lineno, msg, p.last_word) as SyntaxError)
}

// RulesParser.next_list parses and returns a comma-separated list of names.
function (mutable p: &RulesParser).next_list() -> ([string], string) {
    let mutable list: [string] = nil
    loop {
        let mutable tok = p.next_token()
        when tok is {
            "" => {
                if list.length() == 0 {
                    return (nil, "")
                }
                {
                    p.syntax_error("bad list syntax")
                }
            }
            "," | "<" | "!<" | ";" => {
                p.syntax_error("bad list syntax")
            }
        }
        list = list.appending(tok)
        tok = p.next_token()
        if tok != "," {
            return (list, tok)
        }
    }
}

// RulesParser.next_token returns the next token in the deps rules,
// one of ";" "," "<" "!<" or a name.
function (mutable p: &RulesParser).next_token() -> string {
    loop {
        if p.text == "" {
            return ""
        }
        when p.text[0] is {
            ';' | ',' | '<' => {
                let t = p.text[..<1]
                p.text = p.text[1..]
                return t
            }
            '!' => {
                if p.text.length() < 2 or p.text[1] != '<' {
                    p.syntax_error("unexpected token !")
                }
                p.text = p.text[2..]
                return "!<"
            }
            '#' => {
                let mutable i = strings::index(p.text, "\n")
                if i < 0 {
                    i = p.text.length()
                }
                p.text = p.text[i..]
                continue
            }
            '\n' => {
                p.lineno += 1
                {
                    p.text = p.text[1..]
                    continue
                }
            }
            ' ' | '\t' => {
                p.text = p.text[1..]
                continue
            }
            _ => {
                let mutable i = strings::index_any(p.text, "!;,<#\n \t")
                if i < 0 {
                    i = p.text.length()
                }
                let t = p.text[..<i]
                p.text = p.text[i..]
                p.last_word = t
                return t
            }
        }
    }
}
