// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/text/template/template.go
module template

import maps
import reflect
import sync
import text.template.parse

// Common holds the information shared by related templates.
struct Common {
    tmpl: {string: &Template},
    mu_tmpl: sync::RWMutex,
    option: Option,
    mu_funcs: sync::RWMutex,
    parse_funcs: FuncMap,
    exec_funcs: {string: reflect::Value},
}

// Template is the representation of a parsed template. The *parse.Tree
// field is exported only for use by [html/template] and should be treated
// as unexported by all other clients.
export struct Template {
    name_field: string,
    export tree: &parse::Tree,
    common: &Common,
    left_delim: string,
    right_delim: string,
}

export function (self_recv: Template).error_context(n: parse::Node) -> (string, string) {
    return self_recv.tree.error_context(n)
}

// new allocates a new, undefined template with the given name.
export function new(name: string) -> &Template {
    let mutable t = &Template { name_field: name }
    t.init()
    return t
}

// Template.name returns the name of the template.
export function (t: &Template).name() -> string {
    return t.name_field
}

// Template.new allocates a new, undefined template associated with the given one and with the same
// delimiters. The association, which is transitive, allows one template to
// invoke another with a {{template}} action.
// Because associated templates share underlying data, template construction
// cannot be done safely in parallel. Once the templates are constructed, they
// can be executed in parallel.
export function (mutable t: &Template).new(name: string) -> &Template {
    t.init()
    let nt = &Template { name_field: name, common: t.common, left_delim: t.left_delim, right_delim: t.right_delim }
    return nt
}

// Template.init guarantees that t has a valid common structure.
function (mutable t: &Template).init() {
    if t.common == nil {
        let mutable c = &Common {}
        c.tmpl = ({string: &Template})::new()
        c.parse_funcs = FuncMap::new()
        c.exec_funcs = ({string: reflect::Value})::new()
        t.common = c
    }
}

// Template.clone returns a duplicate of the template, including all associated
// templates. The actual representation is not copied, but the name space of
// associated templates is, so further calls to `Template.parse` in the copy will add
// templates to the copy but not to the original. Clone can be used to prepare
// common templates and use them with variant definitions for other templates
// by adding the variants after the clone is made.
export function (mutable t: &Template).clone() -> (&Template, Error) {
    let mutable nt = t.copy(nil)
    nt.init()
    if t.common == nil {
        return (nt, nil)
    }
    nt.common.option = t.common.option
    t.common.mu_tmpl.r_lock()
    defer t.common.mu_tmpl.r_unlock()
    for (k, v) in t.common.tmpl {
        if k == t.name_field {
            nt.common.tmpl[t.name_field] = nt
            continue
        }
        let tmpl = v.copy(nt.common)
        nt.common.tmpl[k] = tmpl
    }
    t.common.mu_funcs.r_lock()
    defer t.common.mu_funcs.r_unlock()
    maps::copy(nt.common.parse_funcs, t.common.parse_funcs)
    maps::copy(nt.common.exec_funcs, t.common.exec_funcs)
    return (nt, nil)
}

// Template.copy returns a shallow copy of t, with common set to the argument.
function (t: &Template).copy(c: &Common) -> &Template {
    return &Template { name_field: t.name_field, tree: t.tree, common: c, left_delim: t.left_delim, right_delim: t.right_delim }
}

// Template.add_parse_tree associates the argument parse tree with the template t, giving
// it the specified name. If the template has not been defined, this tree becomes
// its definition. If it has been defined and already has that name, the existing
// definition is replaced; otherwise a new template is created, defined, and returned.
export function (mutable t: &Template).add_parse_tree(name: string, tree: &parse::Tree) -> (&Template, Error) {
    t.init()
    t.common.mu_tmpl.lock()
    defer t.common.mu_tmpl.unlock()
    let mutable nt = t
    if name != t.name_field {
        nt = t.new(name)
    }
    if t.associate(nt, tree) or nt.tree == nil {
        nt.tree = tree
    }
    return (nt, nil)
}

// Template.templates returns a slice of defined templates associated with t.
export function (mutable t: &Template).templates() -> [&Template] {
    if t.common == nil {
        return nil
    }
    t.common.mu_tmpl.r_lock()
    defer t.common.mu_tmpl.r_unlock()
    let mutable m = ([&Template])::with_capacity(t.common.tmpl.length())
    for v in t.common.tmpl.values() {
        m = m.appending(v)
    }
    return m
}

// Template.delims sets the action delimiters to the specified strings, to be used in
// subsequent calls to `Template.parse`, `Template.parse_files`, or `Template.parse_glob`. Nested template
// definitions will inherit the settings. An empty delimiter stands for the
// corresponding default: {{ or }}.
// The return value is the template, so calls can be chained.
export function (mutable t: &Template).delims(left: string, right: string) -> &Template {
    t.init()
    t.left_delim = left
    t.right_delim = right
    return t
}

// Template.funcs adds the elements of the argument map to the template's function map.
// Any function used in the template must be added before the template is
// parsed. Funcs may be called more than once, including after parsing (for
// example, after `Template.clone`), to replace a function of the same name;
// the replacement is used when the template is executed.
// It panics if a value in the map is not a function with appropriate return
// type or if the name cannot be used syntactically as a function in a template.
// The return value is the template, so calls can be chained.
export function (mutable t: &Template).funcs(func_map: FuncMap) -> &Template {
    t.init()
    t.common.mu_funcs.lock()
    defer t.common.mu_funcs.unlock()
    add_value_funcs(t.common.exec_funcs, func_map)
    add_funcs(t.common.parse_funcs, func_map)
    return t
}

// Template.lookup returns the template with the given name that is associated with t.
// It returns nil if there is no such template or the template has no definition.
export function (mutable t: &Template).lookup(name: string) -> &Template {
    if t.common == nil {
        return nil
    }
    t.common.mu_tmpl.r_lock()
    defer t.common.mu_tmpl.r_unlock()
    return t.common.tmpl[name]
}

// Template.parse parses text as a template body for t.
// Named template definitions ({{define ...}} or {{block ...}} statements) in text
// define additional templates associated with t and are removed from the
// definition of t itself.
// Templates can be redefined in successive calls to Parse.
// A template definition with a body containing only white space and comments
// is considered empty and will not replace an existing template's body.
// This allows using Parse to add new named template definitions without
// overwriting the main template body.
export function (mutable t: &Template).parse(text: string) -> (&Template, Error) {
    t.init()
    t.common.mu_funcs.r_lock()
    let (trees, err) = parse::parse(t.name_field, text, t.left_delim, t.right_delim, t.common.parse_funcs, builtins())
    t.common.mu_funcs.r_unlock()
    if err != nil {
        return (nil, err)
    }
    for (name, tree) in trees {
        {
            let (_, err) = t.add_parse_tree(name, tree)
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (t, nil)
}

// Template.associate installs the new template into the group of templates associated
// with t. The two are already known to share the common structure.
// The boolean return value reports whether to store this tree as t.Tree.
function (mutable t: &Template).associate(new: &Template, tree: &parse::Tree) -> boolean {
    if new.common != t.common {
        panic("internal error: associate not common")
    }
    {
        let old = t.common.tmpl[new.name_field]
        if old != nil and parse::is_empty_tree(tree.root) and old.tree != nil {
            return false
        }
    }
    t.common.tmpl[new.name_field] = new
    return true
}
