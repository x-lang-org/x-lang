// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package parse builds parse trees for templates as defined by text/template
// and html/template. Clients should use those packages to construct templates
// rather than this one, which provides shared internal data structures not
// intended for general use.

// Translated from go1.27.5 src/text/template/parse/parse.go
module parse

import bytes
import fmt
import runtime
import strconv
import strings

// Tree is the representation of a single parsed template.
export struct Tree {
    export name: string,
    export parse_name: string,
    export root: &ListNode,
    export mode: Mode,
    text: string,
    funcs: [{string: any}],
    lex: &Lexer,
    token: [Item; 3],
    peek_count: integer,
    vars: [string],
    tree_set: {string: &Tree},
    action_line: integer,
    range_depth: integer,
    stack_depth: integer,
    left_delim: string,
    right_delim: string,
}

// A Mode value is a set of flags (or 0). Modes control parser behavior.
export type Mode = uint

export const PARSE_COMMENTS: Mode = 1

export const SKIP_FUNC_CHECK: Mode = 2

// max_stack_depth is the maximum depth permitted for nested
// parenthesized expressions.
let mutable max_stack_depth = 10000

// init reduces maxStackDepth for WebAssembly due to its smaller stack size.
function init() {
    if runtime::GOARCH == "wasm" {
        max_stack_depth = 1000
    }
}

// Tree.copy returns a copy of the `Tree`. Any parsing state is discarded.
export function (mutable t: &Tree).copy() -> &Tree {
    if t == nil {
        return nil
    }
    return &Tree {
        name: t.name,
        parse_name: t.parse_name,
        root: t.root.copy_list(),
        text: t.text,
        left_delim: t.left_delim,
        right_delim: t.right_delim,
    }
}

// parse returns a map from template name to `Tree`, created by parsing the
// templates described in the argument string. The top-level template will be
// given the specified name. If an error is encountered, parsing stops and an
// empty map is returned with the error.
export function parse(name: string, text: string, left_delim: string, right_delim: string, funcs: [{string: any}]...) -> ({string: &Tree}, Error) {
    let tree_set = ({string: &Tree})::new()
    let mutable t = new(name)
    t.text = text
    let (_, err) = t.parse(text, left_delim, right_delim, tree_set, funcs...)
    return (tree_set, err)
}

// Tree.next returns the next token.
function (mutable t: &Tree).next() -> Item {
    if t.peek_count > 0 {
        t.peek_count -= 1
    } else {
        t.token[0] = t.lex.next_item()
    }
    return t.token[t.peek_count]
}

// Tree.backup backs the input stream up one token.
function (mutable t: &Tree).backup() {
    t.peek_count += 1
}

// Tree.backup2 backs the input stream up two tokens.
// The zeroth token is already there.
function (mutable t: &Tree).backup2(t1: Item) {
    t.token[1] = t1
    t.peek_count = 2
}

// Tree.backup3 backs the input stream up three tokens
// The zeroth token is already there.
function (mutable t: &Tree).backup3(t2: Item, t1: Item) {
    t.token[1] = t1
    t.token[2] = t2
    t.peek_count = 3
}

// Tree.peek returns but does not consume the next token.
function (mutable t: &Tree).peek() -> Item {
    if t.peek_count > 0 {
        return t.token[t.peek_count - 1]
    }
    t.peek_count = 1
    t.token[0] = t.lex.next_item()
    return t.token[0]
}

// Tree.next_non_space returns the next non-space token.
function (mutable t: &Tree).next_non_space() -> Item {
    let mutable token = Item {}
    loop {
        token = t.next()
        if token.typ != ITEM_SPACE {
            break
        }
    }
    return token
}

// Tree.peek_non_space returns but does not consume the next non-space token.
function (mutable t: &Tree).peek_non_space() -> Item {
    let token = t.next_non_space()
    t.backup()
    return token
}

// new allocates a new parse tree with the given name.
export function new(name: string, funcs: [{string: any}]...) -> &Tree {
    return &Tree { name: name, funcs: funcs }
}

// Tree.error_context returns a textual representation of the location of the node in the input text.
// The receiver is only used when the node does not have a pointer to the tree inside,
// which can occur in old code.
export function (t: &Tree).error_context(n: Node) -> (string, string) {
    let mutable context: string = ""
    let pos = n.position() as integer
    let mutable tree = n.tree()
    if tree == nil {
        tree = t
    }
    let text = tree.text[..<pos]
    let mutable byte_num = strings::last_index(text, "\n")
    if byte_num == -1 {
        byte_num = pos
    } else {
        byte_num += 1
        byte_num = pos - byte_num
    }
    let line_num = 1 + strings::count(text, "\n")
    context = n.string()
    return (fmt::sprintf("%s:%d:%d", tree.parse_name, line_num, byte_num), context)
}

// Tree.errorf formats the error and terminates processing.
function (mutable t: &Tree).errorf(mutable format: string, args: [any]...) {
    t.root = nil
    format = fmt::sprintf("template: %s:%d: %s", t.parse_name, t.token[0].line, format)
    panic(fmt::errorf(format, args...))
}

// Tree.error terminates processing.
function (mutable t: &Tree).error(err: Error) {
    t.errorf("%s", err)
}

// Tree.expect consumes the next token and guarantees it has the required type.
function (mutable t: &Tree).expect(expected: ItemType, context: string) -> Item {
    let token = t.next_non_space()
    if token.typ != expected {
        t.unexpected(token, context)
    }
    return token
}

// Tree.expect_one_of consumes the next token and guarantees it has one of the required types.
function (mutable t: &Tree).expect_one_of(expected1: ItemType, expected2: ItemType, context: string) -> Item {
    let token = t.next_non_space()
    if token.typ != expected1 and token.typ != expected2 {
        t.unexpected(token, context)
    }
    return token
}

// Tree.unexpected complains about the token and terminates processing.
function (mutable t: &Tree).unexpected(token: Item, context: string) {
    if token.typ == ITEM_ERROR {
        let mutable extra = ""
        if t.action_line != 0 and t.action_line != token.line {
            extra = fmt::sprintf(" in action started at %s:%d", t.parse_name, t.action_line)
            if strings::has_suffix(token.val, " action") {
                extra = extra[" in action".length()..]
            }
        }
        t.errorf("%s%s", token, extra)
    }
    t.errorf("unexpected %s in %s", token, context)
}

// Tree.recover is the handler that turns panics into returns from the top level of Parse.
function (mutable t: &Tree).recover(mutable errp: &Error) {
    let e = recover()
    if e != nil {
        {
            let (_, ok) = try_as<runtime::ErrorValue>(e)
            if ok {
                panic(e)
            }
        }
        if t != nil {
            t.stop_parse()
        }
        *errp = assert_as<Error>(e)
    }
}

// Tree.start_parse initializes the parser, using the lexer.
function (mutable t: &Tree).start_parse(funcs: [{string: any}], mutable lex: &Lexer, tree_set: {string: &Tree}) {
    t.root = nil
    t.lex = lex
    t.vars = ["$"]
    t.funcs = funcs
    t.tree_set = tree_set
    t.stack_depth = 0
    lex.options = LexOptions { emit_comment: t.mode & PARSE_COMMENTS != 0, break_ok: not t.has_function("break"), continue_ok: not t.has_function("continue") }
}

// Tree.stop_parse terminates parsing.
function (mutable t: &Tree).stop_parse() {
    t.lex = nil
    t.vars = nil
    t.funcs = nil
    t.tree_set = nil
}

// Tree.parse parses the template definition string to construct a representation of
// the template for execution. If either action delimiter string is empty, the
// default ("{{" or "}}") is used. Embedded template definitions are added to
// the treeSet map.
export function (mutable t: &Tree).parse(text: string, left_delim: string, right_delim: string, tree_set: {string: &Tree}, funcs: [{string: any}]...) -> (&Tree, Error) {
    let mutable err: Error = nil
    defer t.recover(&err)
    t.parse_name = t.name
    t.left_delim = left_delim
    if t.left_delim == "" {
        t.left_delim = DEFAULT_LEFT_DELIM
    }
    t.right_delim = right_delim
    if t.right_delim == "" {
        t.right_delim = DEFAULT_RIGHT_DELIM
    }
    let lexer = lex(t.name, text, t.left_delim, t.right_delim)
    t.start_parse(funcs, lexer, tree_set)
    t.text = text
    t.parse_inner()
    t.add()
    t.stop_parse()
    return (t, nil)
}

// Tree.add adds tree to t.treeSet.
function (mutable t: &Tree).add() {
    let tree = t.tree_set[t.name]
    if tree == nil or is_empty_tree(tree.root) {
        t.tree_set[t.name] = t
        return
    }
    if not is_empty_tree(t.root) {
        t.errorf("template: multiple definition of template %q", t.name)
    }
}

// is_empty_tree reports whether this tree (node) is empty of everything but space or comments.
export function is_empty_tree(n: Node) -> boolean {
    {
        let n = n
        when n is {
            nil => {
                return true
            }
            &ActionNode => {
            }
            &CommentNode => {
                return true
            }
            &IfNode => {
            }
            &ListNode as n => {
                for node in n.nodes {
                    if not is_empty_tree(node) {
                        return false
                    }
                }
                return true
            }
            &RangeNode => {
            }
            &TemplateNode => {
            }
            &TextNode as n => {
                return bytes::trim_space(n.text).length() == 0
            }
            &WithNode => {
            }
            _ => {
                panic("unknown node: " + n.string())
            }
        }
    }
    return false
}

// Tree.parse_inner is the top-level parser for a template, essentially the same
// as itemList except it also parses {{define}} actions.
// It runs to EOF.
function (mutable t: &Tree).parse_inner() {
    t.root = t.new_list(t.peek().pos)
    while t.peek().typ != ITEM_EOF {
        if t.peek().typ == ITEM_LEFT_DELIM {
            let delim = t.next()
            if t.next_non_space().typ == ITEM_DEFINE {
                let mutable new_t = new("definition")
                new_t.text = t.text
                new_t.mode = t.mode
                new_t.left_delim = t.left_delim
                new_t.right_delim = t.right_delim
                new_t.parse_name = t.parse_name
                new_t.start_parse(t.funcs, t.lex, t.tree_set)
                new_t.parse_definition()
                continue
            }
            t.backup2(delim)
        }
        {
            let n = t.text_or_action()
            when n.type() is {
                NODE_END | NODE_ELSE => {
                    t.errorf("unexpected %s", n)
                }
                _ => {
                    t.root.append(n)
                }
            }
        }
    }
}

// Tree.parse_definition parses a {{define}} ...  {{end}} template definition and
// installs the definition in t.treeSet. The "define" keyword has already
// been scanned.
function (mutable t: &Tree).parse_definition() {
    const CONTEXT = "define clause"
    let name = t.expect_one_of(ITEM_STRING, ITEM_RAW_STRING, CONTEXT)
    let mutable err: Error = nil
    (t.name, err) = strconv::unquote(name.val)
    if err != nil {
        t.error(err)
    }
    t.expect(ITEM_RIGHT_DELIM, CONTEXT)
    let mutable end: Node = nil
    (t.root, end) = t.item_list()
    if end.type() != NODE_END {
        t.errorf("unexpected %s in %s", end, CONTEXT)
    }
    t.add()
    t.stop_parse()
}

// itemList:
// textOrAction*
// Terminates at {{end}} or {{else}}, returned separately.
function (mutable t: &Tree).item_list() -> (&ListNode, Node) {
    let mutable list: &ListNode = nil
    let next: Node = nil
    list = t.new_list(t.peek_non_space().pos)
    while t.peek_non_space().typ != ITEM_EOF {
        let n = t.text_or_action()
        when n.type() is {
            NODE_END | NODE_ELSE => {
                return (list, n)
            }
        }
        list.append(n)
    }
    t.errorf("unexpected EOF")
    return (list, next)
}

// textOrAction:
// text | comment | action
function (mutable t: &Tree).text_or_action() -> Node {
    {
        let token = t.next_non_space()
        when token.typ is {
            ITEM_TEXT => {
                return t.new_text(token.pos, token.val)
            }
            ITEM_LEFT_DELIM => {
                t.action_line = token.line
                defer t.clear_action_line()
                return t.action()
            }
            ITEM_COMMENT => {
                return t.new_comment(token.pos, token.val)
            }
            _ => {
                t.unexpected(token, "input")
            }
        }
    }
    return nil
}

function (mutable t: &Tree).clear_action_line() {
    t.action_line = 0
}

// Action:
// control
// command ("|" command)*
// Left delim is past. Now get actions.
// First word could be a keyword such as range.
function (mutable t: &Tree).action() -> Node {
    {
        let token = t.next_non_space()
        when token.typ is {
            ITEM_BLOCK => {
                return t.block_control()
            }
            ITEM_BREAK => {
                return t.break_control(token.pos, token.line)
            }
            ITEM_CONTINUE => {
                return t.continue_control(token.pos, token.line)
            }
            ITEM_ELSE => {
                return t.else_control()
            }
            ITEM_END => {
                return t.end_control()
            }
            ITEM_IF => {
                return t.if_control()
            }
            ITEM_RANGE => {
                return t.range_control()
            }
            ITEM_TEMPLATE => {
                return t.template_control()
            }
            ITEM_WITH => {
                return t.with_control()
            }
        }
    }
    t.backup()
    let token = t.peek()
    return t.new_action(token.pos, token.line, t.pipeline("command", ITEM_RIGHT_DELIM))
}

// Break:
// {{break}}
// Break keyword is past.
function (mutable t: &Tree).break_control(pos: Pos, line: integer) -> Node {
    {
        let token = t.next_non_space()
        if token.typ != ITEM_RIGHT_DELIM {
            t.unexpected(token, "{{break}}")
        }
    }
    if t.range_depth == 0 {
        t.errorf("{{break}} outside {{range}}")
    }
    return t.new_break(pos, line)
}

// Continue:
// {{continue}}
// Continue keyword is past.
function (mutable t: &Tree).continue_control(pos: Pos, line: integer) -> Node {
    {
        let token = t.next_non_space()
        if token.typ != ITEM_RIGHT_DELIM {
            t.unexpected(token, "{{continue}}")
        }
    }
    if t.range_depth == 0 {
        t.errorf("{{continue}} outside {{range}}")
    }
    return t.new_continue(pos, line)
}

// Pipeline:
// declarations? command ('|' command)*
function (mutable t: &Tree).pipeline(context: string, end: ItemType) -> &PipeNode {
    let mutable pipe: &PipeNode = nil
    let token = t.peek_non_space()
    pipe = t.new_pipeline(token.pos, token.line, nil)
    label 'decls:
    {
        let v = t.peek_non_space()
        if v.typ == ITEM_VARIABLE {
            t.next()
            let token_after_variable = t.peek()
            let next = t.peek_non_space()
            when {
                next.typ == ITEM_ASSIGN | next.typ == ITEM_DECLARE => {
                    pipe.is_assign = next.typ == ITEM_ASSIGN
                    t.next_non_space()
                    pipe.decl = pipe.decl.appending(t.new_variable(v.pos, v.val))
                    t.vars = t.vars.appending(v.val)
                }
                next.typ == ITEM_CHAR and next.val == "," => {
                    t.next_non_space()
                    pipe.decl = pipe.decl.appending(t.new_variable(v.pos, v.val))
                    t.vars = t.vars.appending(v.val)
                    if context == "range" and pipe.decl.length() < 2 {
                        when t.peek_non_space().typ is {
                            ITEM_VARIABLE | ITEM_RIGHT_DELIM | ITEM_RIGHT_PAREN => {
                                jump 'decls
                            }
                            _ => {
                                t.errorf("range can only initialize variables")
                            }
                        }
                    }
                    t.errorf("too many declarations in %s", context)
                }
                token_after_variable.typ == ITEM_SPACE => {
                    t.backup3(v, token_after_variable)
                }
                _ => {
                    t.backup2(v)
                }
            }
        }
    }
    loop {
        {
            let token = t.next_non_space()
            when token.typ is {
                end => {
                    t.check_pipeline(pipe, context)
                    return pipe
                }
                ITEM_BOOL | ITEM_CHAR_CONSTANT | ITEM_COMPLEX | ITEM_DOT | ITEM_FIELD | ITEM_IDENTIFIER | ITEM_NUMBER | ITEM_NIL | ITEM_RAW_STRING | ITEM_STRING | ITEM_VARIABLE | ITEM_LEFT_PAREN => {
                    t.backup()
                    pipe.append(t.command())
                }
                _ => {
                    t.unexpected(token, context)
                }
            }
        }
    }
}

function (mutable t: &Tree).check_pipeline(pipe: &PipeNode, context: string) {
    if pipe.cmds.length() == 0 {
        t.errorf("missing value for %s", context)
    }
    for (i, c) in pipe.cmds[1..] {
        when c.args[0].type() is {
            NODE_BOOL | NODE_DOT | NODE_NIL | NODE_NUMBER | NODE_STRING => {
                t.errorf("non executable command in pipeline stage %d", i + 2)
            }
        }
    }
}

function (mutable t: &Tree).parse_control(context: string) -> (Pos, integer, &PipeNode, &ListNode, &ListNode) {
    let mutable pipe: &PipeNode = nil
    let mutable list: &ListNode = nil
    let mutable else_list: &ListNode = nil
    defer t.pop_vars(t.vars.length())
    pipe = t.pipeline(context, ITEM_RIGHT_DELIM)
    if context == "range" {
        t.range_depth += 1
    }
    let mutable next: Node = nil
    (list, next) = t.item_list()
    if context == "range" {
        t.range_depth -= 1
    }
    when next.type() is {
        NODE_END => {
        }
        NODE_ELSE => {
            if context == "if" and t.peek().typ == ITEM_IF {
                t.next()
                else_list = t.new_list(next.position())
                else_list.append(t.if_control())
            } else if context == "with" and t.peek().typ == ITEM_WITH {
                t.next()
                else_list = t.new_list(next.position())
                else_list.append(t.with_control())
            } else {
                (else_list, next) = t.item_list()
                if next.type() != NODE_END {
                    t.errorf("expected end; found %s", next)
                }
            }
        }
    }
    return (pipe.pos.position(), pipe.line, pipe, list, else_list)
}

// If:
// {{if pipeline}} itemList {{end}}
// {{if pipeline}} itemList {{else}} itemList {{end}}
// If keyword is past.
function (mutable t: &Tree).if_control() -> Node {
    return t.new_if(t.parse_control("if"))
}

// Range:
// {{range pipeline}} itemList {{end}}
// {{range pipeline}} itemList {{else}} itemList {{end}}
// Range keyword is past.
function (mutable t: &Tree).range_control() -> Node {
    let r = t.new_range(t.parse_control("range"))
    return r
}

// With:
// {{with pipeline}} itemList {{end}}
// {{with pipeline}} itemList {{else}} itemList {{end}}
// If keyword is past.
function (mutable t: &Tree).with_control() -> Node {
    return t.new_with(t.parse_control("with"))
}

// End:
// {{end}}
// End keyword is past.
function (mutable t: &Tree).end_control() -> Node {
    return t.new_end(t.expect(ITEM_RIGHT_DELIM, "end").pos)
}

// Else:
// {{else}}
// Else keyword is past.
function (mutable t: &Tree).else_control() -> Node {
    let peek = t.peek_non_space()
    if peek.typ == ITEM_IF or peek.typ == ITEM_WITH {
        return t.new_else(peek.pos, peek.line)
    }
    let token = t.expect(ITEM_RIGHT_DELIM, "else")
    return t.new_else(token.pos, token.line)
}

// Block:
// {{block stringValue pipeline}}
// Block keyword is past.
// The name must be something that can evaluate to a string.
// The pipeline is mandatory.
function (mutable t: &Tree).block_control() -> Node {
    const CONTEXT = "block clause"
    let token = t.next_non_space()
    let name = t.parse_template_name(token, CONTEXT)
    let pipe = t.pipeline(CONTEXT, ITEM_RIGHT_DELIM)
    let mutable block = new(name)
    block.text = t.text
    block.mode = t.mode
    block.left_delim = t.left_delim
    block.right_delim = t.right_delim
    block.parse_name = t.parse_name
    block.start_parse(t.funcs, t.lex, t.tree_set)
    let mutable end: Node = nil
    (block.root, end) = block.item_list()
    if end.type() != NODE_END {
        t.errorf("unexpected %s in %s", end, CONTEXT)
    }
    block.add()
    block.stop_parse()
    return t.new_template(token.pos, token.line, name, pipe)
}

// Template:
// {{template stringValue pipeline}}
// Template keyword is past. The name must be something that can evaluate
// to a string.
function (mutable t: &Tree).template_control() -> Node {
    const CONTEXT = "template clause"
    let token = t.next_non_space()
    let name = t.parse_template_name(token, CONTEXT)
    let mutable pipe: &PipeNode = nil
    if t.next_non_space().typ != ITEM_RIGHT_DELIM {
        t.backup()
        pipe = t.pipeline(CONTEXT, ITEM_RIGHT_DELIM)
    }
    return t.new_template(token.pos, token.line, name, pipe)
}

function (mutable t: &Tree).parse_template_name(token: Item, context: string) -> string {
    let mutable name: string = ""
    when token.typ is {
        ITEM_STRING | ITEM_RAW_STRING => {
            let (s, err) = strconv::unquote(token.val)
            if err != nil {
                t.error(err)
            }
            name = s
        }
        _ => {
            t.unexpected(token, context)
        }
    }
    return name
}

// command:
// operand (space operand)*
// space-separated arguments up to a pipeline character or right delimiter.
// we consume the pipe character but leave the right delim to terminate the action.
function (mutable t: &Tree).command() -> &CommandNode {
    let mutable cmd = t.new_command(t.peek_non_space().pos)
    loop {
        t.peek_non_space()
        let operand = t.operand()
        if operand != nil {
            cmd.append(operand)
        }
        {
            let token = t.next()
            when token.typ is {
                ITEM_SPACE => {
                    continue
                }
                ITEM_RIGHT_DELIM | ITEM_RIGHT_PAREN => {
                    t.backup()
                }
                ITEM_PIPE => {
                }
                _ => {
                    t.unexpected(token, "operand")
                }
            }
        }
        break
    }
    if cmd.args.length() == 0 {
        t.errorf("empty command")
    }
    return cmd
}

// operand:
// term .Field*
// An operand is a space-separated component of a command,
// a term possibly followed by field accesses.
// A nil return means the next item is not an operand.
function (mutable t: &Tree).operand() -> Node {
    let mutable node = t.term()
    if node == nil {
        return nil
    }
    if t.peek().typ == ITEM_FIELD {
        let mutable chain = t.new_chain(t.peek().pos, node)
        while t.peek().typ == ITEM_FIELD {
            chain.add(t.next().val)
        }
        when node.type() is {
            NODE_FIELD => {
                node = t.new_field(chain.pos.position(), chain.string())
            }
            NODE_VARIABLE => {
                node = t.new_variable(chain.pos.position(), chain.string())
            }
            NODE_BOOL | NODE_STRING | NODE_NUMBER | NODE_NIL | NODE_DOT => {
                t.errorf("unexpected . after term %q", node.string())
            }
            _ => {
                node = chain
            }
        }
    }
    return node
}

// term:
// literal (number, string, nil, boolean)
// function (identifier)
// .
// .Field
// $
// '(' pipeline ')'
// A term is a simple "expression".
// A nil return means the next item is not a term.
function (mutable t: &Tree).term() -> Node {
    {
        let token = t.next_non_space()
        when token.typ is {
            ITEM_IDENTIFIER => {
                let check_func = t.mode & SKIP_FUNC_CHECK == 0
                if check_func and not t.has_function(token.val) {
                    t.errorf("function %q not defined", token.val)
                }
                return new_identifier(token.val).set_tree(t).set_pos(token.pos)
            }
            ITEM_DOT => {
                return t.new_dot(token.pos)
            }
            ITEM_NIL => {
                return t.new_nil(token.pos)
            }
            ITEM_VARIABLE => {
                return t.use_var(token.pos, token.val)
            }
            ITEM_FIELD => {
                return t.new_field(token.pos, token.val)
            }
            ITEM_BOOL => {
                return t.new_bool(token.pos, token.val == "true")
            }
            ITEM_CHAR_CONSTANT | ITEM_COMPLEX | ITEM_NUMBER => {
                let (number, err) = t.new_number(token.pos, token.val, token.typ)
                if err != nil {
                    t.error(err)
                }
                return number
            }
            ITEM_LEFT_PAREN => {
                if t.stack_depth >= max_stack_depth {
                    t.errorf("max expression depth exceeded")
                }
                t.stack_depth += 1
                defer function() {
                    t.stack_depth -= 1
                }()
                return t.pipeline("parenthesized pipeline", ITEM_RIGHT_PAREN)
            }
            ITEM_STRING | ITEM_RAW_STRING => {
                let (s, err) = strconv::unquote(token.val)
                if err != nil {
                    t.error(err)
                }
                return t.new_string(token.pos, token.val, s)
            }
        }
    }
    t.backup()
    return nil
}

// Tree.has_function reports if a function name exists in the Tree's maps.
function (t: &Tree).has_function(name: string) -> boolean {
    for func_map in t.funcs {
        if func_map == nil {
            continue
        }
        if func_map[name] != nil {
            return true
        }
    }
    return false
}

// Tree.pop_vars trims the variable list to the specified length
function (mutable t: &Tree).pop_vars(n: integer) {
    t.vars = t.vars[..<n]
}

// Tree.use_var returns a node for a variable reference. It errors if the
// variable is not defined.
function (mutable t: &Tree).use_var(pos: Pos, name: string) -> Node {
    let v = t.new_variable(pos, name)
    for var_name in t.vars {
        if var_name == v.ident[0] {
            return v
        }
    }
    t.errorf("undefined variable %q", v.ident[0])
    return nil
}
