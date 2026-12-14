// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/template.go
module template

import fmt
import io
import io.fs
import os
import path
import path.filepath
import sync
import text.template
import text.template.parse

// Template is a specialized Template from "text/template" that produces a safe
// HTML document fragment.
export struct Template {
    escape_err: Error,
    text: &template::Template,
    export tree: &parse::Tree,
    name_space: &NameSpace,
}

// escape_ok is a sentinel value used to indicate valid escaping.
let escape_ok = fmt::errorf("template escaped correctly")

// NameSpace is the data structure shared by all templates in an association.
struct NameSpace {
    mu: sync::Mutex,
    set: {string: &Template},
    escaped: boolean,
    esc: Escaper,
}

// Template.templates returns a slice of the templates associated with t, including t
// itself.
export function (t: &Template).templates() -> [&Template] {
    let mutable ns = t.name_space
    ns.mu.lock()
    defer ns.mu.unlock()
    let mutable m = ([&Template])::with_capacity(ns.set.length())
    for v in ns.set.values() {
        m = m.appending(v)
    }
    return m
}

// Template.option sets options for the template. Options are described by
// strings, either a simple string or "key=value". There can be at
// most one equals sign in an option string. If the option string
// is unrecognized or otherwise invalid, Option panics.
// Known options:
// missingkey: Control the behavior during execution if a map is
// indexed with a key that is not present in the map.
// "missingkey=default" or "missingkey=invalid"
// The default behavior: Do nothing and continue execution.
// If printed, the result of the index operation is the string
// "<no value>".
// "missingkey=zero"
// The operation returns the zero value for the map type's element.
// "missingkey=error"
// Execution stops immediately with an error.
export function (mutable t: &Template).option(opt: [string]...) -> &Template {
    t.text.option(opt...)
    return t
}

// Template.check_can_parse checks whether it is OK to parse templates.
// If not, it returns an error.
function (mutable t: &Template).check_can_parse() -> Error {
    if t == nil {
        return nil
    }
    t.name_space.mu.lock()
    defer t.name_space.mu.unlock()
    if t.name_space.escaped {
        return fmt::errorf("html/template: cannot Parse after Execute")
    }
    return nil
}

// Template.escape escapes all associated templates.
function (mutable t: &Template).escape() -> Error {
    t.name_space.mu.lock()
    defer t.name_space.mu.unlock()
    t.name_space.escaped = true
    if t.escape_err == nil {
        if t.tree == nil {
            return fmt::errorf("template: %q is an incomplete or empty template", t.name())
        }
        {
            let err = escape_template(t, t.text.tree.root, t.name())
            if err != nil {
                return err
            }
        }
    } else if t.escape_err != escape_ok {
        return t.escape_err
    }
    return nil
}

// Template.execute applies a parsed template to the specified data object,
// writing the output to wr.
// If an error occurs executing the template or writing its output,
// execution stops, but partial results may already have been written to
// the output writer.
// A template may be executed safely in parallel, although if parallel
// executions share a Writer the output may be interleaved.
export function (mutable t: &Template).execute(wr: io::Writer, data: any) -> Error {
    {
        let err = t.escape()
        if err != nil {
            return err
        }
    }
    return t.text.execute(wr, data)
}

// Template.execute_template applies the template associated with t that has the given
// name to the specified data object and writes the output to wr.
// If an error occurs executing the template or writing its output,
// execution stops, but partial results may already have been written to
// the output writer.
// A template may be executed safely in parallel, although if parallel
// executions share a Writer the output may be interleaved.
export function (mutable t: &Template).execute_template(wr: io::Writer, name: string, data: any) -> Error {
    let (mutable tmpl, err) = t.lookup_and_escape_template(name)
    if err != nil {
        return err
    }
    return tmpl.text.execute(wr, data)
}

// Template.lookup_and_escape_template guarantees that the template with the given name
// is escaped, or returns an error if it cannot be. It returns the named
// template.
function (mutable t: &Template).lookup_and_escape_template(name: string) -> (&Template, Error) {
    let mutable tmpl: &Template = nil
    let mutable err: Error = nil
    t.name_space.mu.lock()
    defer t.name_space.mu.unlock()
    t.name_space.escaped = true
    tmpl = t.name_space.set[name]
    if tmpl == nil {
        return (nil, fmt::errorf("html/template: %q is undefined", name))
    }
    if tmpl.escape_err != nil and tmpl.escape_err != escape_ok {
        return (nil, tmpl.escape_err)
    }
    if tmpl.text.tree == nil or tmpl.text.tree.root == nil {
        return (nil, fmt::errorf("html/template: %q is an incomplete template", name))
    }
    if t.text.lookup(name) == nil {
        panic("html/template internal error: template escaping out of sync")
    }
    if tmpl.escape_err == nil {
        err = escape_template(tmpl, tmpl.text.tree.root, name)
    }
    return (tmpl, err)
}

// Template.defined_templates returns a string listing the defined templates,
// prefixed by the string "; defined templates are: ". If there are none,
// it returns the empty string. Used to generate an error message.
export function (mutable t: &Template).defined_templates() -> string {
    return t.text.defined_templates()
}

// Template.parse parses text as a template body for t.
// Named template definitions ({{define ...}} or {{block ...}} statements) in text
// define additional templates associated with t and are removed from the
// definition of t itself.
// Templates can be redefined in successive calls to Parse,
// before the first use of `Template.execute` on t or any associated template.
// A template definition with a body containing only white space and comments
// is considered empty and will not replace an existing template's body.
// This allows using Parse to add new named template definitions without
// overwriting the main template body.
export function (mutable t: &Template).parse(text: string) -> (&Template, Error) {
    {
        let err = t.check_can_parse()
        if err != nil {
            return (nil, err)
        }
    }
    let (mutable ret, err) = t.text.parse(text)
    if err != nil {
        return (nil, err)
    }
    t.name_space.mu.lock()
    defer t.name_space.mu.unlock()
    for v in ret.templates() {
        let name = v.name()
        let mutable tmpl = t.name_space.set[name]
        if tmpl == nil {
            tmpl = t.new_inner(name)
        }
        tmpl.text = v
        tmpl.tree = v.tree
    }
    return (t, nil)
}

// Template.add_parse_tree creates a new template with the name and parse tree
// and associates it with t.
// It returns an error if t or any associated template has already been executed.
export function (mutable t: &Template).add_parse_tree(name: string, tree: &parse::Tree) -> (&Template, Error) {
    {
        let err = t.check_can_parse()
        if err != nil {
            return (nil, err)
        }
    }
    t.name_space.mu.lock()
    defer t.name_space.mu.unlock()
    let (text, err) = t.text.add_parse_tree(name, tree)
    if err != nil {
        return (nil, err)
    }
    let ret = &Template { escape_err: nil, text: text, tree: text.tree, name_space: t.name_space }
    t.name_space.set[name] = ret
    return (ret, nil)
}

// Template.clone returns a duplicate of the template, including all associated
// templates. The actual representation is not copied, but the name space of
// associated templates is, so further calls to `Template.parse` in the copy will add
// templates to the copy but not to the original. `Template.clone` can be used to prepare
// common templates and use them with variant definitions for other templates
// by adding the variants after the clone is made.
// It returns an error if t has already been executed.
export function (mutable t: &Template).clone() -> (&Template, Error) {
    t.name_space.mu.lock()
    defer t.name_space.mu.unlock()
    if t.escape_err != nil {
        return (nil, fmt::errorf("html/template: cannot Clone %q after it has executed", t.name()))
    }
    let (mutable text_clone, err) = t.text.clone()
    if err != nil {
        return (nil, err)
    }
    let mutable ns = &NameSpace { set: ({string: &Template})::new() }
    ns.esc = make_escaper(ns)
    let mutable ret = &Template { escape_err: nil, text: text_clone, tree: text_clone.tree, name_space: ns }
    ret.name_space.set[ret.name()] = ret
    for x in text_clone.templates() {
        let name = x.name()
        let src = t.name_space.set[name]
        if src == nil or src.escape_err != nil {
            return (nil, fmt::errorf("html/template: cannot Clone %q after it has executed", t.name()))
        }
        x.tree = x.tree.copy()
        ret.name_space.set[name] = &Template { escape_err: nil, text: x, tree: x.tree, name_space: ret.name_space }
    }
    return (ret.name_space.set[ret.name()], nil)
}

// new allocates a new HTML template with the given name.
export function new(name: string) -> &Template {
    let mutable ns = &NameSpace { set: ({string: &Template})::new() }
    ns.esc = make_escaper(ns)
    let mutable tmpl = &Template { escape_err: nil, text: template::new(name), tree: nil, name_space: ns }
    tmpl.name_space.set[name] = tmpl
    return tmpl
}

// Template.new allocates a new HTML template associated with the given one
// and with the same delimiters. The association, which is transitive,
// allows one template to invoke another with a {{template}} action.
// If a template with the given name already exists, the new HTML template
// will replace it. The existing template will be reset and disassociated with
// t.
export function (mutable t: &Template).new(name: string) -> &Template {
    t.name_space.mu.lock()
    defer t.name_space.mu.unlock()
    return t.new_inner(name)
}

// Template.new_inner is the implementation of New, without the lock.
function (mutable t: &Template).new_inner(name: string) -> &Template {
    let mutable tmpl = &Template { escape_err: nil, text: t.text.new(name), tree: nil, name_space: t.name_space }
    {
        let (mutable existing, ok) = tmpl.name_space.set[name]
        if ok {
            let empty_tmpl = new(existing.name())
            *existing = *empty_tmpl
        }
    }
    tmpl.name_space.set[name] = tmpl
    return tmpl
}

// Template.name returns the name of the template.
export function (mutable t: &Template).name() -> string {
    return t.text.name()
}

export alias FuncMap = template::FuncMap

// Template.funcs adds the elements of the argument map to the template's function map.
// Any function used in the template must be added before the template is
// parsed. Funcs may be called more than once, including after parsing (for
// example, after `Template.clone`), to replace a function of the same name;
// the replacement is used when the template is executed.
// It panics if a value in the map is not a function with appropriate return
// type. The return value is the template, so calls can be chained.
export function (mutable t: &Template).funcs(func_map: FuncMap) -> &Template {
    t.text.funcs(func_map as template::FuncMap)
    return t
}

// Template.delims sets the action delimiters to the specified strings, to be used in
// subsequent calls to `Template.parse`, `parse_files`, or `parse_glob`. Nested template
// definitions will inherit the settings. An empty delimiter stands for the
// corresponding default: {{ or }}.
// The return value is the template, so calls can be chained.
export function (mutable t: &Template).delims(left: string, right: string) -> &Template {
    t.text.delims(left, right)
    return t
}

// Template.lookup returns the template with the given name that is associated with t,
// or nil if there is no such template.
export function (mutable t: &Template).lookup(name: string) -> &Template {
    t.name_space.mu.lock()
    defer t.name_space.mu.unlock()
    return t.name_space.set[name]
}

// must is a helper that wraps a call to a function returning (`&Template`, error)
// and panics if the error is non-nil. It is intended for use in variable initializations
// such as
// var t = template.Must(template.New("name").Parse("html"))
export function must(t: &Template, err: Error) -> &Template {
    if err != nil {
        panic(err)
    }
    return t
}

// parse_files creates a new `Template` and parses the template definitions from
// the named files. The returned template's name will have the (base) name and
// (parsed) contents of the first file. There must be at least one file.
// If an error occurs, parsing stops and the returned `&Template` is nil.
// When parsing multiple files with the same name in different directories,
// the last one mentioned will be the one that results.
// For instance, ParseFiles("a/foo", "b/foo") stores "b/foo" as the template
// named "foo", while "a/foo" is unavailable.
export function parse_files(filenames: [string]...) -> (&Template, Error) {
    return parse_files_inner(nil, read_file_os, filenames...)
}

// Template.parse_files parses the named files and associates the resulting templates with
// t. If an error occurs, parsing stops and the returned template is nil;
// otherwise it is t. There must be at least one file.
// When parsing multiple files with the same name in different directories,
// the last one mentioned will be the one that results.
// ParseFiles returns an error if t or any associated template has already been executed.
export function (t: &Template).parse_files(filenames: [string]...) -> (&Template, Error) {
    return parse_files_inner(t, read_file_os, filenames...)
}

// parse_files_inner is the helper for the method and function. If the argument
// template is nil, it is created from the first file.
function parse_files_inner(mutable t: &Template, read_file: (string) -> (string, [byte], Error), filenames: [string]...) -> (&Template, Error) {
    {
        let err = t.check_can_parse()
        if err != nil {
            return (nil, err)
        }
    }
    if filenames.length() == 0 {
        return (nil, fmt::errorf("html/template: no files named in call to ParseFiles"))
    }
    for filename in filenames {
        let (name, b, mutable err) = read_file(filename)
        if err != nil {
            return (nil, err)
        }
        let s = b as string
        let mutable tmpl: &Template = nil
        if t == nil {
            t = new(name)
        }
        if name == t.name() {
            tmpl = t
        } else {
            tmpl = t.new(name)
        }
        (_, err) = tmpl.parse(s)
        if err != nil {
            return (nil, err)
        }
    }
    return (t, nil)
}

// parse_glob creates a new `Template` and parses the template definitions from
// the files identified by the pattern. The files are matched according to the
// semantics of filepath.Match, and the pattern must match at least one file.
// The returned template will have the (base) name and (parsed) contents of the
// first file matched by the pattern. ParseGlob is equivalent to calling
// `parse_files` with the list of files matched by the pattern.
// When parsing multiple files with the same name in different directories,
// the last one mentioned will be the one that results.
export function parse_glob(pattern: string) -> (&Template, Error) {
    return parse_glob_inner(nil, pattern)
}

// Template.parse_glob parses the template definitions in the files identified by the
// pattern and associates the resulting templates with t. The files are matched
// according to the semantics of filepath.Match, and the pattern must match at
// least one file. ParseGlob is equivalent to calling t.ParseFiles with the
// list of files matched by the pattern.
// When parsing multiple files with the same name in different directories,
// the last one mentioned will be the one that results.
// ParseGlob returns an error if t or any associated template has already been executed.
export function (t: &Template).parse_glob(pattern: string) -> (&Template, Error) {
    return parse_glob_inner(t, pattern)
}

// parse_glob_inner is the implementation of the function and method ParseGlob.
function parse_glob_inner(mutable t: &Template, pattern: string) -> (&Template, Error) {
    {
        let err = t.check_can_parse()
        if err != nil {
            return (nil, err)
        }
    }
    let (filenames, err) = filepath::glob(pattern)
    if err != nil {
        return (nil, err)
    }
    if filenames.length() == 0 {
        return (nil, fmt::errorf("html/template: pattern matches no files: %#q", pattern))
    }
    return parse_files_inner(t, read_file_os, filenames...)
}

// is_true reports whether the value is 'true', in the sense of not the zero of its type,
// and whether the value has a meaningful truth value. This is the definition of
// truth used by if and other such actions.
export function is_true(val: any) -> (boolean, boolean) {
    return template::is_true(val)
}

// parse_fs is like `parse_files` or `parse_glob` but reads from the file system fs
// instead of the host operating system's file system.
// It accepts a list of glob patterns.
// (Note that most file names serve as glob patterns matching only themselves.)
export function parse_fs(fs: fs::FS, patterns: [string]...) -> (&Template, Error) {
    return parse_fs_inner(nil, fs, patterns)
}

// Template.parse_fs is like `Template.parse_files` or `Template.parse_glob` but reads from the file system fs
// instead of the host operating system's file system.
// It accepts a list of glob patterns.
// (Note that most file names serve as glob patterns matching only themselves.)
export function (t: &Template).parse_fs(fs: fs::FS, patterns: [string]...) -> (&Template, Error) {
    return parse_fs_inner(t, fs, patterns)
}

function parse_fs_inner(t: &Template, fsys: fs::FS, patterns: [string]) -> (&Template, Error) {
    let mutable filenames: [string] = nil
    for pattern in patterns {
        let (list, err) = fs::glob(fsys, pattern)
        if err != nil {
            return (nil, err)
        }
        if list.length() == 0 {
            return (nil, fmt::errorf("template: pattern matches no files: %#q", pattern))
        }
        filenames = filenames.extend(list)
    }
    return parse_files_inner(t, read_file_fs(fsys), filenames...)
}

function read_file_os(file: string) -> (string, [byte], Error) {
    let mutable name: string = ""
    let mutable b: [byte] = nil
    let mutable err: Error = nil
    name = filepath::base(file)
    (b, err) = os::read_file(file)
    return (name, b, err)
}

function read_file_fs(fsys: fs::FS) -> (string) -> (string, [byte], Error) {
    return function(file: string) -> (string, [byte], Error) {
        let mutable name: string = ""
        let mutable b: [byte] = nil
        let mutable err: Error = nil
        name = path::base(file)
        (b, err) = fs::read_file(fsys, file)
        return (name, b, err)
    }
}
