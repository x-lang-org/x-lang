// X standard library: Go text/template/parse compatibility helpers (module gotparse)
//
// Adds the Go NodeType constants (matching Go's numeric values), Mode flags,
// and reference accessors over gotmpl's TemplateNode representation:
// identifier/field/variable chains, command arguments, pipeline declarations
// and commands, and numeric constant parsing (int/uint/float/complex).

module gotparse

import errors
import gotmpl
import parse
import strings

alias GoParseNodeType = integer
alias GoParseMode = integer
alias GoParsePos = integer

constant GOTPARSE_NODETEXT = 0
constant GOTPARSE_NODEACTION = 1
constant GOTPARSE_NODEBOOL = 2
constant GOTPARSE_NODECHAIN = 3
constant GOTPARSE_NODECOMMAND = 4
constant GOTPARSE_NODEDOT = 5
constant GOTPARSE_NODEELSE = 6
constant GOTPARSE_NODEEND = 7
constant GOTPARSE_NODEFIELD = 8
constant GOTPARSE_NODEIDENTIFIER = 9
constant GOTPARSE_NODEIF = 10
constant GOTPARSE_NODELIST = 11
constant GOTPARSE_NODENIL = 12
constant GOTPARSE_NODENUMBER = 13
constant GOTPARSE_NODEPIPE = 14
constant GOTPARSE_NODERANGE = 15
constant GOTPARSE_NODESTRING = 16
constant GOTPARSE_NODETEMPLATE = 17
constant GOTPARSE_NODEVARIABLE = 18
constant GOTPARSE_NODEWITH = 19
constant GOTPARSE_NODECOMMENT = 20
constant GOTPARSE_NODEBREAK = 21
constant GOTPARSE_NODECONTINUE = 22

constant GOTPARSE_PARSECOMMENTS = 1
constant GOTPARSE_SKIPFUNCCHECK = 2

record GoParseComplex {
    real_part: float,
    imag_part: float,
}

function gotparse_node_type_of(node: TemplateNode) -> integer {
    let kind = node.kind
    if kind == TMPL_NODE_TEXT then { return GOTPARSE_NODETEXT }
    if kind == TMPL_NODE_ACTION then { return GOTPARSE_NODEACTION }
    if kind == TMPL_NODE_IF then { return GOTPARSE_NODEIF }
    if kind == TMPL_NODE_RANGE then { return GOTPARSE_NODERANGE }
    if kind == TMPL_NODE_WITH then { return GOTPARSE_NODEWITH }
    if kind == TMPL_NODE_TEMPLATE then { return GOTPARSE_NODETEMPLATE }
    if kind == TMPL_NODE_BLOCK then { return GOTPARSE_NODETEMPLATE }
    if kind == TMPL_NODE_DEFINE then { return GOTPARSE_NODETEMPLATE }
    if kind == TMPL_NODE_END then { return GOTPARSE_NODEEND }
    if kind == TMPL_NODE_ELSE then { return GOTPARSE_NODEELSE }
    if kind == TMPL_NODE_COMMENT then { return GOTPARSE_NODECOMMENT }
    if kind == TMPL_NODE_BREAK then { return GOTPARSE_NODEBREAK }
    if kind == TMPL_NODE_CONTINUE then { return GOTPARSE_NODECONTINUE }
    if kind == TMPL_NODE_BOOL_TYPE then { return GOTPARSE_NODEBOOL }
    if kind == TMPL_NODE_CHAIN_TYPE then { return GOTPARSE_NODECHAIN }
    if kind == TMPL_NODE_COMMAND_TYPE then { return GOTPARSE_NODECOMMAND }
    if kind == TMPL_NODE_DOT_TYPE then { return GOTPARSE_NODEDOT }
    if kind == TMPL_NODE_FIELD_TYPE then { return GOTPARSE_NODEFIELD }
    if kind == TMPL_NODE_IDENTIFIER_TYPE then { return GOTPARSE_NODEIDENTIFIER }
    if kind == TMPL_NODE_LIST_TYPE then { return GOTPARSE_NODELIST }
    if kind == TMPL_NODE_NIL_TYPE then { return GOTPARSE_NODENIL }
    if kind == TMPL_NODE_NUMBER_TYPE then { return GOTPARSE_NODENUMBER }
    if kind == TMPL_NODE_PIPE_TYPE then { return GOTPARSE_NODEPIPE }
    if kind == TMPL_NODE_STRING_TYPE then { return GOTPARSE_NODESTRING }
    if kind == TMPL_NODE_VARIABLE_TYPE then { return GOTPARSE_NODEVARIABLE }
    return GOTPARSE_NODEACTION
}

function gotparse_pos_position(pos: integer) -> integer {
    return pos
}

function gotparse_node_type_type(t: integer) -> integer {
    return t
}

function gotparse_branch_node_type(node: TemplateNode) -> integer {
    return gotparse_node_type_of(node)
}

function gotparse_bool_node_true(node: TemplateNode) -> boolean {
    let mutable text = node.text
    if node.pipeline.length() > 0 then { text = node.pipeline }
    return strings.trim(text) == "true"
}

function gotparse_chain_field(node: TemplateNode) -> [string] {
    let mutable text = strings.trim(node.pipeline)
    while text.length() > 0 and text[0] == '.' {
        text = text[from 1 until text.length()]
    }
    if text.length() == 0 then { return [] }
    let parts = strings.split(text, ".")
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        if parts[i].length() > 0 then { out.push(parts[i]) }
        i += 1
    }
    return out
}

function gotparse_chain_add(node: TemplateNode, field_name: string) -> TemplateNode {
    let mutable out = node
    if out.pipeline.length() == 0 then {
        out.pipeline = "." + field_name
    } else {
        out.pipeline = out.pipeline + "." + field_name
    }
    return out
}

function gotparse_chain_node(node: TemplateNode) -> TemplateNode {
    return node
}

function gotparse_command_args(node: TemplateNode) -> [string] {
    return gotmpl.split_args(node.pipeline)
}

function gotparse_field_ident(node: TemplateNode) -> [string] {
    return gotparse_chain_field(node)
}

function gotparse_identifier_ident(node: TemplateNode) -> string {
    if node.text.length() > 0 then { return node.text }
    return gotmpl.first_word(node.pipeline)
}

function gotparse_identifier_set_pos(node: TemplateNode, pos: integer) -> TemplateNode {
    let mutable out = node
    out.pos = pos
    return out
}

function gotparse_identifier_set_tree(node: TemplateNode, tree: Template) -> TemplateNode {
    return node
}

function gotparse_number_text(node: TemplateNode) -> string {
    if node.text.length() > 0 then { return node.text }
    return strings.trim(node.pipeline)
}

function gotparse_number_is_complex(node: TemplateNode) -> boolean {
    let text = gotparse_number_text(node)
    return text.length() > 0 and text[text.length() - 1] == 'i'
}

function gotparse_number_is_int(node: TemplateNode) -> boolean {
    let text = gotparse_number_text(node)
    if text.length() == 0 or text[text.length() - 1] == 'i' then { return false }
    when parse.integer(text, 0, false) is {
        Result.ok(value: v) => { return true }
        Result.error(problem: e) => { return false }
    }
}

function gotparse_number_is_uint(node: TemplateNode) -> boolean {
    let text = gotparse_number_text(node)
    if text.length() == 0 or text[text.length() - 1] == 'i' then { return false }
    when parse.integer(text, 0, false) is {
        Result.ok(value: v) => { return v >= 0 }
        Result.error(problem: e) => { return false }
    }
}

function gotparse_number_is_float(node: TemplateNode) -> boolean {
    let text = gotparse_number_text(node)
    if text.length() == 0 or text[text.length() - 1] == 'i' then { return false }
    if gotparse_number_is_int(node) or gotparse_number_is_uint(node) then { return true }
    when parse.float(text, false) is {
        Result.ok(value: v) => { return true }
        Result.error(problem: e) => { return false }
    }
}

function gotparse_number_int64(node: TemplateNode) -> integer {
    let text = gotparse_number_text(node)
    when parse.integer(text, 0, false) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { return 0 }
    }
    return 0
}

function gotparse_number_uint64(node: TemplateNode) -> integer {
    let v = gotparse_number_int64(node)
    if v < 0 then { return 0 }
    return v
}

function gotparse_number_float64(node: TemplateNode) -> float {
    let text = gotparse_number_text(node)
    when parse.float(text, false) is {
        Result.ok(value: v) => { return v as float }
        Result.error(problem: e) => { }
    }
    if gotparse_number_is_int(node) or gotparse_number_is_uint(node) then {
        return gotparse_number_int64(node) as float
    }
    return 0.0
}

function gotparse_parse_float_or_zero(text: string) -> float {
    when parse.float(text, false) is {
        Result.ok(value: v) => { return v as float }
        Result.error(problem: e) => { return 0.0 }
    }
    return 0.0
}

function gotparse_number_complex128(node: TemplateNode) -> GoParseComplex {
    let text = gotparse_number_text(node)
    if text.length() == 0 or text[text.length() - 1] != 'i' then {
        return GoParseComplex(real_part: gotparse_number_float64(node), imag_part: 0.0)
    }
    let body = text[from 0 until text.length() - 1]
    let mutable split = -1
    let mutable i = 1
    while i < body.length() {
        if (body[i] == '+' or body[i] == '-') and body[i - 1] != 'e' and body[i - 1] != 'E' then {
            split = i
        }
        i += 1
    }
    if split > 0 then {
        let real_part = gotparse_parse_float_or_zero(body[from 0 until split])
        let imag_part = gotparse_parse_float_or_zero(body[from split until body.length()])
        return GoParseComplex(real_part: real_part, imag_part: imag_part)
    }
    return GoParseComplex(real_part: 0.0, imag_part: gotparse_parse_float_or_zero(body))
}

function gotparse_pipe_cmds(node: TemplateNode) -> [string] {
    let parts = strings.split(node.pipeline, "|")
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        out.push(strings.trim(parts[i]))
        i += 1
    }
    return out
}

function gotparse_find_substring(text: string, needle: string) -> integer {
    if needle.length() == 0 then { return 0 }
    if needle.length() > text.length() then { return -1 }
    let mutable i = 0
    while i + needle.length() <= text.length() {
        if text[from i until i + needle.length()] == needle then { return i }
        i += 1
    }
    return -1
}

function gotparse_pipe_is_assign(node: TemplateNode) -> boolean {
    let decl_end = gotparse_find_substring(node.pipeline, ":=")
    if decl_end >= 0 then { return false }
    let assign_at = gotparse_find_substring(node.pipeline, "=")
    return assign_at >= 0
}

function gotparse_pipe_decl(node: TemplateNode) -> [string] {
    let pipeline = node.pipeline
    let mutable marker = gotparse_find_substring(pipeline, ":=")
    if marker < 0 then {
        marker = gotparse_find_substring(pipeline, "=")
    }
    if marker < 0 then { return [] }
    let prefix = strings.trim(pipeline[from 0 until marker])
    if prefix.length() == 0 then { return [] }
    let parts = strings.split(prefix, ",")
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        let name = strings.trim(parts[i])
        if name.length() > 0 then { out.push(name) }
        i += 1
    }
    return out
}

function gotparse_string_quoted(node: TemplateNode) -> string {
    return node.text
}

function gotparse_tree_parse_name(t: Template) -> string {
    return t.tree.name
}

function gotparse_tree_mode(t: Template) -> integer {
    return 0
}

function gotparse_variable_ident(node: TemplateNode) -> [string] {
    let mutable text = strings.trim(node.pipeline)
    if text.length() == 0 then {
        text = node.text
    }
    if text.length() == 0 then { return [] }
    let parts = strings.split(text, ".")
    let mutable out: [string] = []
    let mutable i = 0
    while i < parts.length() {
        if parts[i].length() > 0 then { out.push(parts[i]) }
        i += 1
    }
    return out
}
