// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Parse nodes.

// X 0.0.3 — src/text/template/parse/node.x
module parse

import fmt
import strconv
import strings

let text_format = "%s"

// A Node is an element in the parse tree. The interface is trivial.
// The interface contains an unexported method so that only
// types local to this package can satisfy it.
export interface Node {
    function type() -> NodeType
    function string() -> string
    function copy() -> Node
    function position() -> Pos
    private function tree() -> &Tree
    private function write_to(_: &strings::Builder)
}

// NodeType identifies the type of a parse tree node.
export type NodeType = integer

// Pos represents a byte position in the original input text from which
// this template was parsed.
export type Pos = integer

export function (p: Pos).position() -> Pos {
    return p
}

// NodeType.type returns itself and provides an easy default implementation
// for embedding in a Node. Embedded in all non-trivial Nodes.
export function (t: NodeType).type() -> NodeType {
    return t
}

export const NODE_TEXT: NodeType = 0

export const NODE_ACTION: NodeType = 1

export const NODE_BOOL: NodeType = 2

export const NODE_CHAIN: NodeType = 3

export const NODE_COMMAND: NodeType = 4

export const NODE_DOT: NodeType = 5

const NODE_ELSE: NodeType = 6

const NODE_END: NodeType = 7

export const NODE_FIELD: NodeType = 8

export const NODE_IDENTIFIER: NodeType = 9

export const NODE_IF: NodeType = 10

export const NODE_LIST: NodeType = 11

export const NODE_NIL: NodeType = 12

export const NODE_NUMBER: NodeType = 13

export const NODE_PIPE: NodeType = 14

export const NODE_RANGE: NodeType = 15

export const NODE_STRING: NodeType = 16

export const NODE_TEMPLATE: NodeType = 17

export const NODE_VARIABLE: NodeType = 18

export const NODE_WITH: NodeType = 19

export const NODE_COMMENT: NodeType = 20

export const NODE_BREAK: NodeType = 21

export const NODE_CONTINUE: NodeType = 22

// ListNode holds a sequence of nodes.
export struct ListNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export nodes: [Node],
}

export function (self_recv: ListNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: ListNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_list(pos: Pos) -> &ListNode {
    return &ListNode { tr: t, node_type: NODE_LIST, pos: pos }
}

function (mutable l: &ListNode).append(n: Node) {
    l.nodes = l.nodes.appending(n)
}

function (l: &ListNode).tree() -> &Tree {
    return l.tr
}

export function (mutable l: &ListNode).string() -> string {
    let mutable sb = strings::Builder {}
    l.write_to(&sb)
    return sb.string()
}

function (l: &ListNode).write_to(sb: &strings::Builder) {
    for n in l.nodes {
        n.write_to(sb)
    }
}

export function (mutable l: &ListNode).copy_list() -> &ListNode {
    if l == nil {
        return l
    }
    let mutable n = l.tr.new_list(l.pos)
    for elem in l.nodes {
        n.append(elem.copy())
    }
    return n
}

export function (mutable l: &ListNode).copy() -> Node {
    return l.copy_list()
}

// TextNode holds plain text.
export struct TextNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export text: [byte],
}

export function (self_recv: TextNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: TextNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_text(pos: Pos, text: string) -> &TextNode {
    return &TextNode { tr: t, node_type: NODE_TEXT, pos: pos, text: text as [byte] }
}

export function (t: &TextNode).string() -> string {
    return fmt::sprintf(text_format, t.text)
}

function (mutable t: &TextNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(t.string())
}

function (t: &TextNode).tree() -> &Tree {
    return t.tr
}

export function (t: &TextNode).copy() -> Node {
    return &TextNode { tr: t.tr, node_type: NODE_TEXT, pos: t.pos, text: ([byte])::with_length(0).extend(t.text) }
}

// CommentNode holds a comment.
export struct CommentNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export text: string,
}

export function (self_recv: CommentNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: CommentNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_comment(pos: Pos, text: string) -> &CommentNode {
    return &CommentNode { tr: t, node_type: NODE_COMMENT, pos: pos, text: text }
}

export function (mutable c: &CommentNode).string() -> string {
    let mutable sb = strings::Builder {}
    c.write_to(&sb)
    return sb.string()
}

function (c: &CommentNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(c.tr.left_delim)
    sb.write_string(c.text)
    sb.write_string(c.tr.right_delim)
}

function (c: &CommentNode).tree() -> &Tree {
    return c.tr
}

export function (c: &CommentNode).copy() -> Node {
    return &CommentNode { tr: c.tr, node_type: NODE_COMMENT, pos: c.pos, text: c.text }
}

// PipeNode holds a pipeline with optional declaration
export struct PipeNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export line: integer,
    export is_assign: boolean,
    export decl: [&VariableNode],
    export cmds: [&CommandNode],
}

export function (self_recv: PipeNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: PipeNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_pipeline(pos: Pos, line: integer, vars: [&VariableNode]) -> &PipeNode {
    return &PipeNode { tr: t, node_type: NODE_PIPE, pos: pos, line: line, decl: vars }
}

function (mutable p: &PipeNode).append(command: &CommandNode) {
    p.cmds = p.cmds.appending(command)
}

export function (mutable p: &PipeNode).string() -> string {
    let mutable sb = strings::Builder {}
    p.write_to(&sb)
    return sb.string()
}

function (p: &PipeNode).write_to(mutable sb: &strings::Builder) {
    if p.decl.length() > 0 {
        for (i, v) in p.decl {
            if i > 0 {
                sb.write_string(", ")
            }
            v.write_to(sb)
        }
        if p.is_assign {
            sb.write_string(" = ")
        } else {
            sb.write_string(" := ")
        }
    }
    for (i, c) in p.cmds {
        if i > 0 {
            sb.write_string(" | ")
        }
        c.write_to(sb)
    }
}

function (p: &PipeNode).tree() -> &Tree {
    return p.tr
}

export function (mutable p: &PipeNode).copy_pipe() -> &PipeNode {
    if p == nil {
        return p
    }
    let mutable vars = ([&VariableNode])::with_length(p.decl.length())
    for (i, d) in p.decl {
        vars[i] = assert_as<&VariableNode>(d.copy())
    }
    let mutable n = p.tr.new_pipeline(p.pos, p.line, vars)
    n.is_assign = p.is_assign
    for c in p.cmds {
        n.append(assert_as<&CommandNode>(c.copy()))
    }
    return n
}

export function (mutable p: &PipeNode).copy() -> Node {
    return p.copy_pipe()
}

// ActionNode holds an action (something bounded by delimiters).
// Control actions have their own nodes; ActionNode represents simple
// ones such as field evaluations and parenthesized pipelines.
export struct ActionNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export line: integer,
    export pipe: &PipeNode,
}

export function (self_recv: ActionNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: ActionNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_action(pos: Pos, line: integer, pipe: &PipeNode) -> &ActionNode {
    return &ActionNode { tr: t, node_type: NODE_ACTION, pos: pos, line: line, pipe: pipe }
}

export function (mutable a: &ActionNode).string() -> string {
    let mutable sb = strings::Builder {}
    a.write_to(&sb)
    return sb.string()
}

function (mutable a: &ActionNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(a.tr.left_delim)
    a.pipe.write_to(sb)
    sb.write_string(a.tr.right_delim)
}

function (a: &ActionNode).tree() -> &Tree {
    return a.tr
}

export function (mutable a: &ActionNode).copy() -> Node {
    return a.tr.new_action(a.pos, a.line, a.pipe.copy_pipe())
}

// CommandNode holds a command (a pipeline inside an evaluating action).
export struct CommandNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export args: [Node],
}

export function (self_recv: CommandNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: CommandNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_command(pos: Pos) -> &CommandNode {
    return &CommandNode { tr: t, node_type: NODE_COMMAND, pos: pos }
}

function (mutable c: &CommandNode).append(arg: Node) {
    c.args = c.args.appending(arg)
}

export function (mutable c: &CommandNode).string() -> string {
    let mutable sb = strings::Builder {}
    c.write_to(&sb)
    return sb.string()
}

function (c: &CommandNode).write_to(mutable sb: &strings::Builder) {
    for (i, arg) in c.args {
        if i > 0 {
            sb.write_byte(' ')
        }
        {
            let (mutable arg, ok) = try_as<&PipeNode>(arg)
            if ok {
                sb.write_byte('(')
                arg.write_to(sb)
                sb.write_byte(')')
                continue
            }
        }
        arg.write_to(sb)
    }
}

function (c: &CommandNode).tree() -> &Tree {
    return c.tr
}

export function (mutable c: &CommandNode).copy() -> Node {
    if c == nil {
        return c
    }
    let mutable n = c.tr.new_command(c.pos)
    for c in c.args {
        n.append(c.copy())
    }
    return n
}

// IdentifierNode holds an identifier.
export struct IdentifierNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export ident: string,
}

export function (self_recv: IdentifierNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: IdentifierNode).type() -> NodeType {
    return self_recv.node_type.type()
}

// new_identifier returns a new `IdentifierNode` with the given identifier name.
export function new_identifier(ident: string) -> &IdentifierNode {
    return &IdentifierNode { node_type: NODE_IDENTIFIER, ident: ident }
}

// IdentifierNode.set_pos sets the position. `new_identifier` is a public method so we can't modify its signature.
// Chained for convenience.
// TODO: fix one day?
export function (mutable i: &IdentifierNode).set_pos(pos: Pos) -> &IdentifierNode {
    i.pos = pos
    return i
}

// IdentifierNode.set_tree sets the parent tree for the node. `new_identifier` is a public method so we can't modify its signature.
// Chained for convenience.
// TODO: fix one day?
export function (mutable i: &IdentifierNode).set_tree(t: &Tree) -> &IdentifierNode {
    i.tr = t
    return i
}

export function (i: &IdentifierNode).string() -> string {
    return i.ident
}

function (mutable i: &IdentifierNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(i.string())
}

function (i: &IdentifierNode).tree() -> &Tree {
    return i.tr
}

export function (i: &IdentifierNode).copy() -> Node {
    return new_identifier(i.ident).set_tree(i.tr).set_pos(i.pos)
}

// VariableNode holds a list of variable names, possibly with chained field
// accesses. The dollar sign is part of the (first) name.
export struct VariableNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export ident: [string],
}

export function (self_recv: VariableNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: VariableNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_variable(pos: Pos, ident: string) -> &VariableNode {
    return &VariableNode { tr: t, node_type: NODE_VARIABLE, pos: pos, ident: strings::split(ident, ".") }
}

export function (mutable v: &VariableNode).string() -> string {
    let mutable sb = strings::Builder {}
    v.write_to(&sb)
    return sb.string()
}

function (v: &VariableNode).write_to(mutable sb: &strings::Builder) {
    for (i, id) in v.ident {
        if i > 0 {
            sb.write_byte('.')
        }
        sb.write_string(id)
    }
}

function (v: &VariableNode).tree() -> &Tree {
    return v.tr
}

export function (v: &VariableNode).copy() -> Node {
    return &VariableNode { tr: v.tr, node_type: NODE_VARIABLE, pos: v.pos, ident: ([string])::with_length(0).extend(v.ident) }
}

// DotNode holds the special identifier '.'.
export struct DotNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
}

export function (self_recv: DotNode).position() -> Pos {
    return self_recv.pos.position()
}

function (t: &Tree).new_dot(pos: Pos) -> &DotNode {
    return &DotNode { tr: t, node_type: NODE_DOT, pos: pos }
}

export function (d: &DotNode).type() -> NodeType {
    return NODE_DOT
}

export function (d: &DotNode).string() -> string {
    return "."
}

function (mutable d: &DotNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(d.string())
}

function (d: &DotNode).tree() -> &Tree {
    return d.tr
}

export function (mutable d: &DotNode).copy() -> Node {
    return d.tr.new_dot(d.pos)
}

// NilNode holds the special identifier 'nil' representing an untyped nil constant.
export struct NilNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
}

export function (self_recv: NilNode).position() -> Pos {
    return self_recv.pos.position()
}

function (t: &Tree).new_nil(pos: Pos) -> &NilNode {
    return &NilNode { tr: t, node_type: NODE_NIL, pos: pos }
}

export function (n: &NilNode).type() -> NodeType {
    return NODE_NIL
}

export function (n: &NilNode).string() -> string {
    return "nil"
}

function (mutable n: &NilNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(n.string())
}

function (n: &NilNode).tree() -> &Tree {
    return n.tr
}

export function (mutable n: &NilNode).copy() -> Node {
    return n.tr.new_nil(n.pos)
}

// FieldNode holds a field (identifier starting with '.').
// The names may be chained ('.x.y').
// The period is dropped from each ident.
export struct FieldNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export ident: [string],
}

export function (self_recv: FieldNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: FieldNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_field(pos: Pos, ident: string) -> &FieldNode {
    return &FieldNode { tr: t, node_type: NODE_FIELD, pos: pos, ident: strings::split(ident[1..], ".") }
}

export function (mutable f: &FieldNode).string() -> string {
    let mutable sb = strings::Builder {}
    f.write_to(&sb)
    return sb.string()
}

function (f: &FieldNode).write_to(mutable sb: &strings::Builder) {
    for id in f.ident {
        sb.write_byte('.')
        sb.write_string(id)
    }
}

function (f: &FieldNode).tree() -> &Tree {
    return f.tr
}

export function (f: &FieldNode).copy() -> Node {
    return &FieldNode { tr: f.tr, node_type: NODE_FIELD, pos: f.pos, ident: ([string])::with_length(0).extend(f.ident) }
}

// ChainNode holds a term followed by a chain of field accesses (identifier starting with '.').
// The names may be chained ('.x.y').
// The periods are dropped from each ident.
export struct ChainNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export node: Node,
    export field: [string],
}

export function (self_recv: ChainNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: ChainNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_chain(pos: Pos, node: Node) -> &ChainNode {
    return &ChainNode { tr: t, node_type: NODE_CHAIN, pos: pos, node: node }
}

// ChainNode.add adds the named field (which should start with a period) to the end of the chain.
export function (mutable c: &ChainNode).add(mutable field: string) {
    if field.length() == 0 or field[0] != '.' {
        panic("no dot in field")
    }
    field = field[1..]
    if field == "" {
        panic("empty field")
    }
    c.field = c.field.appending(field)
}

export function (mutable c: &ChainNode).string() -> string {
    let mutable sb = strings::Builder {}
    c.write_to(&sb)
    return sb.string()
}

function (c: &ChainNode).write_to(mutable sb: &strings::Builder) {
    {
        let (_, ok) = try_as<&PipeNode>(c.node)
        if ok {
            sb.write_byte('(')
            c.node.write_to(sb)
            sb.write_byte(')')
        } else {
            c.node.write_to(sb)
        }
    }
    for field in c.field {
        sb.write_byte('.')
        sb.write_string(field)
    }
}

function (c: &ChainNode).tree() -> &Tree {
    return c.tr
}

export function (c: &ChainNode).copy() -> Node {
    return &ChainNode {
        tr: c.tr,
        node_type: NODE_CHAIN,
        pos: c.pos,
        node: c.node,
        field: ([string])::with_length(0).extend(c.field),
    }
}

// BoolNode holds a boolean constant.
export struct BoolNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export true_val: boolean,
}

export function (self_recv: BoolNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: BoolNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_bool(pos: Pos, true_val: boolean) -> &BoolNode {
    return &BoolNode { tr: t, node_type: NODE_BOOL, pos: pos, true_val: true_val }
}

export function (b: &BoolNode).string() -> string {
    if b.true_val {
        return "true"
    }
    return "false"
}

function (mutable b: &BoolNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(b.string())
}

function (b: &BoolNode).tree() -> &Tree {
    return b.tr
}

export function (mutable b: &BoolNode).copy() -> Node {
    return b.tr.new_bool(b.pos, b.true_val)
}

// NumberNode holds a number: signed or unsigned integer, float, or complex.
// The value is parsed and stored under all the types that can represent the value.
// This simulates in a small amount of code the behavior of Go's ideal constants.
export struct NumberNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export is_int: boolean,
    export is_uint: boolean,
    export is_float: boolean,
    export is_complex: boolean,
    export int64: int64,
    export uint64: uint64,
    export float64: float,
    export complex128: complex64,
    export text: string,
}

export function (self_recv: NumberNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: NumberNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_number(pos: Pos, text: string, typ: ItemType) -> (&NumberNode, Error) {
    let mutable n = &NumberNode { tr: t, node_type: NODE_NUMBER, pos: pos, text: text }
    when typ is {
        ITEM_CHAR_CONSTANT => {
            let (rune_val, _, tail, err) = strconv::unquote_char(text[1..], text[0])
            if err != nil {
                return (nil, err)
            }
            if tail != "'" {
                return (nil, fmt::errorf("malformed character constant: %s", text))
            }
            n.int64 = rune_val as int64
            n.is_int = true
            n.uint64 = rune_val as uint64
            n.is_uint = true
            n.float64 = rune_val as float
            n.is_float = true
            return (n, nil)
        }
        ITEM_COMPLEX => {
            {
                let (_, err) = fmt::sscan(text, &n.complex128)
                if err != nil {
                    return (nil, err)
                }
            }
            n.is_complex = true
            n.simplify_complex()
            return (n, nil)
        }
    }
    if text.length() > 0 and text[text.length() - 1] == 'i' {
        let (f, err) = strconv::parse_float(text[..<text.length() - 1], 64)
        if err == nil {
            n.is_complex = true
            n.complex128 = complex(0, f)
            n.simplify_complex()
            return (n, nil)
        }
    }
    let (u, mutable err) = strconv::parse_uint(text, 0, 64)
    if err == nil {
        n.is_uint = true
        n.uint64 = u
    }
    let (i, _re_0_1) = strconv::parse_int(text, 0, 64)
    err = _re_0_1
    if err == nil {
        n.is_int = true
        n.int64 = i
        if i == 0 {
            n.is_uint = true
            n.uint64 = u
        }
    }
    if n.is_int {
        n.is_float = true
        n.float64 = n.int64 as float
    } else if n.is_uint {
        n.is_float = true
        n.float64 = n.uint64 as float
    } else {
        let (f, err) = strconv::parse_float(text, 64)
        if err == nil {
            if not strings::contains_any(text, ".eEpP") {
                return (nil, fmt::errorf("integer overflow: %q", text))
            }
            n.is_float = true
            n.float64 = f
            if not n.is_int and f as int64 as float == f {
                n.is_int = true
                n.int64 = f as int64
            }
            if not n.is_uint and f as uint64 as float == f {
                n.is_uint = true
                n.uint64 = f as uint64
            }
        }
    }
    if not n.is_int and not n.is_uint and not n.is_float {
        return (nil, fmt::errorf("illegal number syntax: %q", text))
    }
    return (n, nil)
}

// NumberNode.simplify_complex pulls out any other types that are represented by the complex number.
// These all require that the imaginary part be zero.
function (mutable n: &NumberNode).simplify_complex() {
    n.is_float = n.complex128.imag() == 0
    if n.is_float {
        n.float64 = n.complex128.real()
        n.is_int = n.float64 as int64 as float == n.float64
        if n.is_int {
            n.int64 = n.float64 as int64
        }
        n.is_uint = n.float64 as uint64 as float == n.float64
        if n.is_uint {
            n.uint64 = n.float64 as uint64
        }
    }
}

export function (n: &NumberNode).string() -> string {
    return n.text
}

function (mutable n: &NumberNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(n.string())
}

function (n: &NumberNode).tree() -> &Tree {
    return n.tr
}

export function (n: &NumberNode).copy() -> Node {
    let mutable nn = &NumberNode {}
    *nn = *n
    return nn
}

// StringNode holds a string constant. The value has been "unquoted".
export struct StringNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export quoted: string,
    export text: string,
}

export function (self_recv: StringNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: StringNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_string(pos: Pos, orig: string, text: string) -> &StringNode {
    return &StringNode { tr: t, node_type: NODE_STRING, pos: pos, quoted: orig, text: text }
}

export function (s: &StringNode).string() -> string {
    return s.quoted
}

function (mutable s: &StringNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(s.string())
}

function (s: &StringNode).tree() -> &Tree {
    return s.tr
}

export function (mutable s: &StringNode).copy() -> Node {
    return s.tr.new_string(s.pos, s.quoted, s.text)
}

// EndNode represents an {{end}} action.
// It does not appear in the final parse tree.
struct EndNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
}

export function (self_recv: EndNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: EndNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_end(pos: Pos) -> &EndNode {
    return &EndNode { tr: t, node_type: NODE_END, pos: pos }
}

export function (e: &EndNode).string() -> string {
    return e.tr.left_delim + "end" + e.tr.right_delim
}

function (mutable e: &EndNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(e.string())
}

function (e: &EndNode).tree() -> &Tree {
    return e.tr
}

export function (mutable e: &EndNode).copy() -> Node {
    return e.tr.new_end(e.pos)
}

// ElseNode represents an {{else}} action. Does not appear in the final tree.
struct ElseNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export line: integer,
}

export function (self_recv: ElseNode).position() -> Pos {
    return self_recv.pos.position()
}

function (t: &Tree).new_else(pos: Pos, line: integer) -> &ElseNode {
    return &ElseNode { tr: t, node_type: NODE_ELSE, pos: pos, line: line }
}

export function (e: &ElseNode).type() -> NodeType {
    return NODE_ELSE
}

export function (e: &ElseNode).string() -> string {
    return e.tr.left_delim + "else" + e.tr.right_delim
}

function (mutable e: &ElseNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(e.string())
}

function (e: &ElseNode).tree() -> &Tree {
    return e.tr
}

export function (mutable e: &ElseNode).copy() -> Node {
    return e.tr.new_else(e.pos, e.line)
}

// BranchNode is the common representation of if, range, and with.
export struct BranchNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export line: integer,
    export pipe: &PipeNode,
    export list: &ListNode,
    export else_list: &ListNode,
}

export function (self_recv: BranchNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: BranchNode).type() -> NodeType {
    return self_recv.node_type.type()
}

export function (mutable b: &BranchNode).string() -> string {
    let mutable sb = strings::Builder {}
    b.write_to(&sb)
    return sb.string()
}

function (mutable b: &BranchNode).write_to(mutable sb: &strings::Builder) {
    let mutable name = ""
    when b.node_type is {
        NODE_IF => {
            name = "if"
        }
        NODE_RANGE => {
            name = "range"
        }
        NODE_WITH => {
            name = "with"
        }
        _ => {
            panic("unknown branch type")
        }
    }
    sb.write_string(b.tr.left_delim)
    sb.write_string(name)
    sb.write_byte(' ')
    b.pipe.write_to(sb)
    sb.write_string(b.tr.right_delim)
    b.list.write_to(sb)
    if b.else_list != nil {
        sb.write_string(b.tr.left_delim)
        sb.write_string("else")
        sb.write_string(b.tr.right_delim)
        b.else_list.write_to(sb)
    }
    sb.write_string(b.tr.left_delim)
    sb.write_string("end")
    sb.write_string(b.tr.right_delim)
}

function (b: &BranchNode).tree() -> &Tree {
    return b.tr
}

export function (mutable b: &BranchNode).copy() -> Node {
    when b.node_type is {
        NODE_IF => {
            return b.tr.new_if(b.pos, b.line, b.pipe, b.list, b.else_list)
        }
        NODE_RANGE => {
            return b.tr.new_range(b.pos, b.line, b.pipe, b.list, b.else_list)
        }
        NODE_WITH => {
            return b.tr.new_with(b.pos, b.line, b.pipe, b.list, b.else_list)
        }
        _ => {
            panic("unknown branch type")
        }
    }
}

// IfNode represents an {{if}} action and its commands.
export struct IfNode {
    export branch_node: BranchNode,
}

export function (self_recv: IfNode).position() -> Pos {
    return self_recv.branch_node.pos.position()
}

export function (self_recv: &IfNode).string() -> string {
    return self_recv.branch_node.string()
}

export function (self_recv: IfNode).type() -> NodeType {
    return self_recv.branch_node.node_type.type()
}

function (self_recv: &IfNode).tree() -> &Tree {
    return self_recv.branch_node.tree()
}

function (self_recv: &IfNode).write_to(sb: &strings::Builder) {
    self_recv.branch_node.write_to(sb)
}

function (t: &Tree).new_if(pos: Pos, line: integer, pipe: &PipeNode, list: &ListNode, else_list: &ListNode) -> &IfNode {
    return &IfNode { branch_node: BranchNode { tr: t, node_type: NODE_IF, pos: pos, line: line, pipe: pipe, list: list, else_list: else_list } }
}

export function (mutable i: &IfNode).copy() -> Node {
    return i.branch_node.tr.new_if(i.branch_node.pos, i.branch_node.line, i.branch_node.pipe.copy_pipe(), i.branch_node.list.copy_list(), i.branch_node.else_list.copy_list())
}

// BreakNode represents a {{break}} action.
export struct BreakNode {
    tr: &Tree,
    export node_type: NodeType,
    export pos: Pos,
    export line: integer,
}

export function (self_recv: BreakNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: BreakNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_break(pos: Pos, line: integer) -> &BreakNode {
    return &BreakNode { tr: t, node_type: NODE_BREAK, pos: pos, line: line }
}

export function (mutable b: &BreakNode).copy() -> Node {
    return b.tr.new_break(b.pos, b.line)
}

export function (b: &BreakNode).string() -> string {
    return b.tr.left_delim + "break" + b.tr.right_delim
}

function (b: &BreakNode).tree() -> &Tree {
    return b.tr
}

function (mutable b: &BreakNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(b.string())
}

// ContinueNode represents a {{continue}} action.
export struct ContinueNode {
    tr: &Tree,
    export node_type: NodeType,
    export pos: Pos,
    export line: integer,
}

export function (self_recv: ContinueNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: ContinueNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_continue(pos: Pos, line: integer) -> &ContinueNode {
    return &ContinueNode { tr: t, node_type: NODE_CONTINUE, pos: pos, line: line }
}

export function (mutable c: &ContinueNode).copy() -> Node {
    return c.tr.new_continue(c.pos, c.line)
}

export function (c: &ContinueNode).string() -> string {
    return c.tr.left_delim + "continue" + c.tr.right_delim
}

function (c: &ContinueNode).tree() -> &Tree {
    return c.tr
}

function (mutable c: &ContinueNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(c.string())
}

// RangeNode represents a {{range}} action and its commands.
export struct RangeNode {
    export branch_node: BranchNode,
}

export function (self_recv: RangeNode).position() -> Pos {
    return self_recv.branch_node.pos.position()
}

export function (self_recv: &RangeNode).string() -> string {
    return self_recv.branch_node.string()
}

export function (self_recv: RangeNode).type() -> NodeType {
    return self_recv.branch_node.node_type.type()
}

function (self_recv: &RangeNode).tree() -> &Tree {
    return self_recv.branch_node.tree()
}

function (self_recv: &RangeNode).write_to(sb: &strings::Builder) {
    self_recv.branch_node.write_to(sb)
}

function (t: &Tree).new_range(pos: Pos, line: integer, pipe: &PipeNode, list: &ListNode, else_list: &ListNode) -> &RangeNode {
    return &RangeNode { branch_node: BranchNode { tr: t, node_type: NODE_RANGE, pos: pos, line: line, pipe: pipe, list: list, else_list: else_list } }
}

export function (mutable r: &RangeNode).copy() -> Node {
    return r.branch_node.tr.new_range(r.branch_node.pos, r.branch_node.line, r.branch_node.pipe.copy_pipe(), r.branch_node.list.copy_list(), r.branch_node.else_list.copy_list())
}

// WithNode represents a {{with}} action and its commands.
export struct WithNode {
    export branch_node: BranchNode,
}

export function (self_recv: WithNode).position() -> Pos {
    return self_recv.branch_node.pos.position()
}

export function (self_recv: &WithNode).string() -> string {
    return self_recv.branch_node.string()
}

export function (self_recv: WithNode).type() -> NodeType {
    return self_recv.branch_node.node_type.type()
}

function (self_recv: &WithNode).tree() -> &Tree {
    return self_recv.branch_node.tree()
}

function (self_recv: &WithNode).write_to(sb: &strings::Builder) {
    self_recv.branch_node.write_to(sb)
}

function (t: &Tree).new_with(pos: Pos, line: integer, pipe: &PipeNode, list: &ListNode, else_list: &ListNode) -> &WithNode {
    return &WithNode { branch_node: BranchNode { tr: t, node_type: NODE_WITH, pos: pos, line: line, pipe: pipe, list: list, else_list: else_list } }
}

export function (mutable w: &WithNode).copy() -> Node {
    return w.branch_node.tr.new_with(w.branch_node.pos, w.branch_node.line, w.branch_node.pipe.copy_pipe(), w.branch_node.list.copy_list(), w.branch_node.else_list.copy_list())
}

// TemplateNode represents a {{template}} action.
export struct TemplateNode {
    export node_type: NodeType,
    export pos: Pos,
    tr: &Tree,
    export line: integer,
    export name: string,
    export pipe: &PipeNode,
}

export function (self_recv: TemplateNode).position() -> Pos {
    return self_recv.pos.position()
}

export function (self_recv: TemplateNode).type() -> NodeType {
    return self_recv.node_type.type()
}

function (t: &Tree).new_template(pos: Pos, line: integer, name: string, pipe: &PipeNode) -> &TemplateNode {
    return &TemplateNode { tr: t, node_type: NODE_TEMPLATE, pos: pos, line: line, name: name, pipe: pipe }
}

export function (mutable t: &TemplateNode).string() -> string {
    let mutable sb = strings::Builder {}
    t.write_to(&sb)
    return sb.string()
}

function (mutable t: &TemplateNode).write_to(mutable sb: &strings::Builder) {
    sb.write_string(t.tr.left_delim)
    sb.write_string("template ")
    sb.write_string(strconv::quote(t.name))
    if t.pipe != nil {
        sb.write_byte(' ')
        t.pipe.write_to(sb)
    }
    sb.write_string(t.tr.right_delim)
}

function (t: &TemplateNode).tree() -> &Tree {
    return t.tr
}

export function (mutable t: &TemplateNode).copy() -> Node {
    return t.tr.new_template(t.pos, t.line, t.name, t.pipe.copy_pipe())
}
