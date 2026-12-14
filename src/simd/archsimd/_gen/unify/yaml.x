// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/simd/archsimd/_gen/unify/yaml.go
module unify

import errors
import fmt
import io
import io.fs
import os
import path.filepath
import regexp
import strings
import "gopkg.in/yaml.v3"

// ReadOpts provides options to `read` and related functions. The zero value is
// the default options.
export struct ReadOpts {
    export fs: fs::FS,
}

// read reads a `Closure` in YAML format from r, using path for error messages.
// It maps YAML nodes into terminal Values as follows:
// - "_" or !top _ is the top value (`Top`).
// - "_|_" or !bottom _ is the bottom value. This is an error during
// unmarshaling, but can appear in marshaled values.
// - "$<name>" or !var <name> is a variable (`Var`). Everywhere the same name
// appears within a single unmarshal operation, it is mapped to the same
// variable. Different unmarshal operations get different variables, even if
// they have the same string name.
// - !regex "x" is a regular expression (`StringValue`), as is any string that
// doesn't match "_", "_|_", or "$...". Regular expressions are implicitly
// anchored at the beginning and end. If the string doesn't contain any
// meta-characters (that is, it's a "literal" regular expression), then it's
// treated as an exact string.
// - !string "x", or any int, float, bool, or binary value is an exact string
// (`StringValue`).
// - !regex [x, y, ...] is an intersection of regular expressions (`StringValue`).
// It maps YAML nodes into non-terminal Values as follows:
// - Sequence nodes like [x, y, z] are tuples (`Tuple`).
// - !repeat [x] is a repeated tuple (`Tuple`), which is 0 or more instances of
// x. There must be exactly one element in the list.
// - Mapping nodes like {a: x, b: y} are defs (`Def`). Any fields not listed are
// implicitly top.
// - !sum [x, y, z] is a sum of its children. This can be thought of as a union
// of the values x, y, and z, or as a non-deterministic choice between x, y, and
// z. If a variable appears both inside the sum and outside of it, only the
// non-deterministic choice view really works. The unifier does not directly
// implement sums; instead, this is decoded as a fresh variable that's
// simultaneously bound to x, y, and z.
// - !import glob is like a !sum, but its children are read from all files
// matching the given glob pattern, which is interpreted relative to the current
// file path. Each file gets its own variable scope.
export function read(r: io::Reader, path: string, opts: ReadOpts) -> (Closure, Error) {
    let mutable dec = YamlDecoder { opts: opts, path: path, env: top_env }
    let (v, err) = dec.read(r)
    if err != nil {
        return (Closure {}, err)
    }
    return (dec.close(v), nil)
}

// read_file reads a `Closure` in YAML format from a file.
// The file must consist of a single YAML document.
// If opts.FS is not set, this sets it to a FS rooted at path's directory.
// See `read` for details.
export function read_file(path: string, mutable opts: ReadOpts) -> (Closure, Error) {
    let (mutable f, err) = os::open(path)
    if err != nil {
        return (Closure {}, err)
    }
    defer f.close()
    if opts.fs == nil {
        opts.fs = os::dir_fs(filepath::dir(path))
    }
    return read(f, path, opts)
}

// Closure.unmarshal_yaml implements [yaml.Unmarshaler].
// Since there is no way to pass `ReadOpts` to this function, it assumes default
// options.
export function (mutable c: &Closure).unmarshal_yaml(node: &Node) -> Error {
    let mutable dec = YamlDecoder { path: "<yaml.Node>", env: top_env }
    let (v, err) = dec.root(node)
    if err != nil {
        return err
    }
    *c = dec.close(v)
    return nil
}

struct YamlDecoder {
    opts: ReadOpts,
    path: string,
    vars: {string: &Ident},
    n_sums: integer,
    env: EnvSet,
}

function (mutable dec: &YamlDecoder).read(r: io::Reader) -> (&Value, Error) {
    let (n, mutable err) = read_one_node(r)
    if err != nil {
        return (nil, fmt::errorf("%s: %w", dec.path, err))
    }
    let mutable v: &Value = nil
    (v, err) = dec.root(n)
    if err != nil {
        return (nil, fmt::errorf("%s: %w", dec.path, err))
    }
    return (v, nil)
}

// read_one_node reads a single YAML document from r and returns an error if there
// are more documents in r.
function read_one_node(r: io::Reader) -> (&Node, Error) {
    let yd = yaml.new_decoder(r)
    let mutable node: Node = any::zero()
    {
        let err = yd.decode(&node)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable np = &node
    if np.kind == yaml.document_node {
        np = node.content[0]
    }
    {
        let err = yd.decode(nil)
        if err == nil {
            return (nil, fmt::errorf("must not contain multiple documents"))
        } else if err != io::eof {
            return (nil, err)
        }
    }
    return (np, nil)
}

// YamlDecoder.root parses the root of a file.
function (mutable dec: &YamlDecoder).root(node: &Node) -> (&Value, Error) {
    let old_vars = dec.vars
    let old_n_sums = dec.n_sums
    defer function() {
        (dec.vars, dec.n_sums) = (old_vars, old_n_sums)
    }()
    dec.vars = ({string: &Ident})::with_capacity(0)
    dec.n_sums = 0
    return dec.value(node)
}

// YamlDecoder.close wraps a decoded `Value` into a `Closure`.
function (dec: &YamlDecoder).close(v: &Value) -> Closure {
    return Closure { val: v, env: dec.env }
}

function (mutable dec: &YamlDecoder).value(mutable node: &Node) -> (&Value, Error) {
    let pos = &Pos { path: dec.path, line: node.line }
    if node.kind == yaml.alias_node {
        node = node.alias
    }
    let mk = function(d: Domain) -> (&Value, Error) {
        let v = &Value { domain: d, pos_field: pos }
        return (v, nil)
    }
    let mk2 = function(d: Domain, err: Error) -> (&Value, Error) {
        if err != nil {
            return (nil, err)
        }
        return mk(d)
    }
    let is = function(kind: Kind, tag: string) -> boolean {
        return node.kind == kind and node.long_tag() == tag
    }
    let is_exact = function() -> boolean {
        if node.kind != yaml.scalar_node {
            return false
        }
        when node.long_tag() is {
            "!string" | "tag:yaml.org,2002:int" | "tag:yaml.org,2002:float" | "tag:yaml.org,2002:bool" | "tag:yaml.org,2002:binary" => {
                return true
            }
        }
        return false
    }
    let mutable str_val = ""
    let is_str = is(yaml.scalar_node, "tag:yaml.org,2002:str")
    if is_str {
        str_val = node.value
    }
    when {
        is(yaml.scalar_node, "!var") => {
            str_val = "$" + node.value
            {
                let (mutable id, ok) = dec.vars[str_val]
                if not ok {
                    let (name, _, _) = strings::cut(str_val, "#")
                    id = new_ident(name)
                    dec.vars[str_val] = id
                    dec.env = dec.env.bind(id, top_value)
                }
                return mk(Var { id: id })
            }
        }
        strings::has_prefix(str_val, "$") => {
            let (mutable id, ok) = dec.vars[str_val]
            if not ok {
                let (name, _, _) = strings::cut(str_val, "#")
                id = new_ident(name)
                dec.vars[str_val] = id
                dec.env = dec.env.bind(id, top_value)
            }
            return mk(Var { id: id })
        }
        str_val == "_" or is(yaml.scalar_node, "!top") => {
            return mk(Top {})
        }
        str_val == "_|_" or is(yaml.scalar_node, "!bottom") => {
            return (nil, errors::new("found bottom"))
        }
        is_exact() => {
            let val = node.value
            return mk(new_string_exact(val))
        }
        is_str or is(yaml.scalar_node, "!regex") => {
            let val = node.value
            return mk2(new_string_regex(val))
        }
        is(yaml.sequence_node, "!regex") => {
            let mutable vals: [string] = nil
            {
                let err = node.decode(&vals)
                if err != nil {
                    return (nil, err)
                }
            }
            return mk2(new_string_regex(vals...))
        }
        is(yaml.mapping_node, "tag:yaml.org,2002:map") => {
            let mutable db = DefBuilder {}
            {
                let mutable i = 0
                while i < node.content.length() {
                    let key = node.content[i]
                    if key.kind != yaml.scalar_node {
                        return (nil, fmt::errorf("non-scalar key %q", key.value))
                    }
                    let (val, err) = dec.value(node.content[i + 1])
                    if err != nil {
                        return (nil, err)
                    }
                    db.add(key.value, val)
                    i += 2
                }
            }
            return mk(db.build())
        }
        is(yaml.sequence_node, "tag:yaml.org,2002:seq") => {
            let elts = node.content
            let mutable vs = ([&Value])::with_capacity(elts.length())
            for (_, elt) in elts {
                let (v, err) = dec.value(elt)
                if err != nil {
                    return (nil, err)
                }
                vs = vs.appending(v)
            }
            return mk(new_tuple(vs...))
        }
        is(yaml.sequence_node, "!repeat") or is(yaml.sequence_node, "!repeat-unify") => {
            if node.long_tag() == "!repeat" and node.content.length() != 1 {
                return (nil, fmt::errorf("!repeat must have exactly one child"))
            }
            let mutable gen: [(EnvSet) -> (&Value, EnvSet)] = nil
            let orig_env = dec.env
            let elts = node.content
            for (i, elt) in elts {
                let (_, err) = dec.value(elt)
                if err != nil {
                    return (nil, err)
                }
                dec.env = orig_env
                gen = gen.appending(function(e: EnvSet) -> (&Value, EnvSet) {
                    dec.env = e
                    let (v, err) = dec.value(elts[i])
                    if err != nil {
                        panic("decoding repeat element failed")
                    }
                    return (v, dec.env)
                })
            }
            return mk(new_repeat(gen...))
        }
        is(yaml.sequence_node, "!sum") => {
            let mutable vs = ([&Value])::with_capacity(node.content.length())
            for (_, elt) in node.content {
                let (v, err) = dec.value(elt)
                if err != nil {
                    return (nil, err)
                }
                vs = vs.appending(v)
            }
            if vs.length() == 1 {
                return (vs[0], nil)
            }
            let id = new_ident(fmt::sprintf("sum%d", dec.n_sums))
            dec.n_sums += 1
            dec.env = dec.env.bind(id, vs...)
            return mk(Var { id: id })
        }
        is(yaml.scalar_node, "!import") => {
            if dec.opts.fs == nil {
                return (nil, fmt::errorf("!import not allowed (ReadOpts.FS not set)"))
            }
            let pat = node.value
            if not fs::valid_path(pat) {
                return (nil, fmt::errorf("!import path must not contain '.' or '..'"))
            }
            let (ms, err) = fs::glob(dec.opts.fs, pat)
            if err != nil {
                return (nil, fmt::errorf("resolving !import: %w", err))
            }
            if ms.length() == 0 {
                return (nil, fmt::errorf("!import did not match any files"))
            }
            let mutable vs = ([&Value])::with_capacity(ms.length())
            for m in ms {
                let (v, err) = dec.import1(m)
                if err != nil {
                    return (nil, err)
                }
                vs = vs.appending(v)
            }
            if vs.length() == 1 {
                return (vs[0], nil)
            }
            let id = new_ident("import")
            dec.env = dec.env.bind(id, vs...)
            return mk(Var { id: id })
        }
    }
    return (nil, fmt::errorf("unknown node kind %d %v", node.kind, node.tag))
}

function (mutable dec: &YamlDecoder).import1(path: string) -> (&Value, Error) {
    let (f, mutable err) = dec.opts.fs.open(path)
    if err != nil {
        return (nil, fmt::errorf("!import failed: %w", err))
    }
    defer f.close()
    let old_fs = dec.opts.fs
    let old_path = dec.path
    defer function() {
        (dec.opts.fs, dec.path) = (old_fs, old_path)
    }()
    let new_path = filepath::join(filepath::dir(dec.path), path)
    let mutable sub_fs: fs::FS = nil
    (sub_fs, err) = fs::sub(dec.opts.fs, filepath::dir(path))
    if err != nil {
        return (nil, err)
    }
    (dec.opts.fs, dec.path) = (sub_fs, new_path)
    return dec.read(f)
}

struct YamlEncoder {
    idp: IdentPrinter,
    e: EnvSet,
}

export function (c: Closure).marshal_yaml() -> (any, Error) {
    let mutable enc = &YamlEncoder {}
    return (enc.closure(c), nil)
}

export function (c: Closure).string() -> string {
    let (b, err) = yaml.marshal(c)
    if err != nil {
        return fmt::sprintf("marshal failed: %s", err)
    }
    return b as string
}

export function (v: &Value).marshal_yaml() -> (any, Error) {
    let mutable enc = &YamlEncoder { e: top_env }
    return (enc.value(v), nil)
}

export function (v: &Value).string() -> string {
    let (b, err) = yaml.marshal(v)
    if err != nil {
        return fmt::sprintf("marshal failed: %s", err)
    }
    return b as string
}

function (mutable enc: &YamlEncoder).closure(c: Closure) -> &Node {
    enc.e = c.env
    let mutable n: Node = any::zero()
    n.kind = yaml.mapping_node
    n.tag = "!closure"
    n.content = ([&Node])::with_length(4)
    n.content[0] = &Node::zero()
    n.content[0].set_string("env")
    n.content[2] = &Node::zero()
    n.content[2].set_string("in")
    n.content[3] = enc.value(c.val)
    n.content[1] = enc.env(enc.e)
    enc.e = EnvSet {}
    return &n
}

function (mutable enc: &YamlEncoder).env(e: EnvSet) -> &Node {
    let mutable encode: (&EnvExpr) -> &Node = nil
    encode = function(e: &EnvExpr) -> &Node {
        let mutable n: Node = any::zero()
        when e.kind is {
            ENV_ZERO => {
                n.set_string("0")
            }
            ENV_UNIT => {
                n.set_string("1")
            }
            ENV_BINDING => {
                let mutable id: Node = any::zero()
                id.set_string(enc.idp.unique(e.id))
                n.kind = yaml.mapping_node
                n.content = [&id, enc.value(e.val)]
            }
            ENV_PRODUCT | ENV_SUM => {
                n.kind = yaml.sequence_node
                if e.kind == ENV_PRODUCT {
                    n.tag = "!product"
                } else {
                    n.tag = "!sum"
                }
                for e2 in e.operands {
                    n.content = n.content.appending(encode(e2))
                }
            }
            _ => {
                panic("bad kind")
            }
        }
        return &n
    }
    return encode(e.root)
}

let mutable yaml_int_re = regexp::must_compile("^-?[0-9]+$")

function (mutable enc: &YamlEncoder).value(mutable v: &Value) -> &Node {
    let mutable n: Node = any::zero()
    when v.domain is {
        nil => {
            n.set_string("_|_")
            return &n
        }
        Top => {
            n.set_string("_")
            return &n
        }
        Def as d => {
            n.kind = yaml.mapping_node
            for (k, elt) in d.all() {
                let mutable kn: Node = any::zero()
                kn.set_string(k)
                n.content = n.content.appending_all([&kn, enc.value(elt)])
            }
            n.head_comment = v.pos_string()
            return &n
        }
        Tuple as d => {
            n.kind = yaml.sequence_node
            if d.repeat == nil {
                for elt in d.vs {
                    n.content = n.content.appending(enc.value(elt))
                }
            } else {
                if d.repeat.length() == 1 {
                    n.tag = "!repeat"
                } else {
                    n.tag = "!repeat-unify"
                }
                for gen in d.repeat {
                    let (v, e) = gen(enc.e)
                    enc.e = e
                    n.content = n.content.appending(enc.value(v))
                }
            }
            return &n
        }
        StringValue as d => {
            when d.kind is {
                STRING_EXACT => {
                    n.set_string(d.exact_field)
                    when {
                        yaml_int_re.match_string(d.exact_field) => {
                            n.tag = "tag:yaml.org,2002:int"
                        }
                        d.exact_field == "false" or d.exact_field == "true" => {
                            n.tag = "tag:yaml.org,2002:bool"
                        }
                        d.exact_field != regexp::quote_meta(d.exact_field) => {
                            n.tag = "!string"
                        }
                    }
                    return &n
                }
                STRING_REGEX => {
                    let mutable o = ([string])::with_capacity(1)
                    for re in d.re {
                        let mutable s = re.string()
                        s = strings::trim_suffix(strings::trim_prefix(s, "\\A(?:"), ")\\z")
                        o = o.appending(s)
                    }
                    if o.length() == 1 {
                        n.set_string(o[0])
                        return &n
                    }
                    n.encode(o)
                    n.tag = "!regex"
                    return &n
                }
            }
            panic("bad String kind")
        }
        Var as d => {
            if false {
                let vs: [&Value] = nil
                if vs.length() == 1 {
                    return enc.value(vs[0])
                }
                n.kind = yaml.sequence_node
                n.tag = "!sum"
                for elt in vs {
                    n.content = n.content.appending(enc.value(elt))
                }
                return &n
            }
            n.set_string(enc.idp.unique(d.id))
            if not strings::has_prefix(d.id.name, "$") {
                n.tag = "!var"
            }
            return &n
        }
    }
    panic(fmt::sprintf("unknown domain type %T", v.domain))
}
