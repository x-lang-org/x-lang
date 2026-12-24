// X standard library: text template lexer, parser and evaluator (module gotmpl)
//
// Implements a real subset of Go's text/template and text/template/parse:
// lexing {{ / }} actions with trim markers, parsing text/action/if/else/
// range/with/template/define/block/end/comment nodes, pipeline commands with
// literals, fields, variables and function calls, and evaluation against
// dynamic TemplateValue data.

module gotmpl

import errors
import filesystem
import path
import strings

constant TMPL_NODE_TEXT = 0
constant TMPL_NODE_ACTION = 1
constant TMPL_NODE_IF = 2
constant TMPL_NODE_RANGE = 3
constant TMPL_NODE_WITH = 4
constant TMPL_NODE_TEMPLATE = 5
constant TMPL_NODE_BLOCK = 6
constant TMPL_NODE_DEFINE = 7
constant TMPL_NODE_END = 8
constant TMPL_NODE_ELSE = 9
constant TMPL_NODE_COMMENT = 10
constant TMPL_NODE_BREAK = 11
constant TMPL_NODE_CONTINUE = 12

constant TMPL_NONE = 0
constant TMPL_STRING = 1
constant TMPL_INT = 2
constant TMPL_FLOAT = 3
constant TMPL_BOOL = 4
constant TMPL_LIST = 5
constant TMPL_FIELDS = 6

record TemplateField {
    key: string,
    value: TemplateValue,
}

record TemplateValue {
    kind: integer,
    text: string,
    number: integer,
    real: float,
    flag: boolean,
    items: [TemplateValue],
    fields: [TemplateField],
}

record TemplateFunc {
    name: string,
    fn: function([TemplateValue]) -> TemplateValue,
}

record TemplateNode {
    kind: integer,
    text: string,
    line: integer,
    pos: integer,
    pipeline: string,
    list: [TemplateNode],
    else_list: [TemplateNode],
    name: string,
}

record TemplateDefine {
    name: string,
    node: TemplateNode,
}

record TemplateParseTree {
    name: string,
    root: TemplateNode,
    defined: [TemplateDefine],
    text: string,
}

record Template {
    name: string,
    tree: TemplateParseTree,
    funcs: [TemplateFunc],
    escaped: boolean,
}

record TmplExecState {
    output: string,
    dot: TemplateValue,
    vars: [TemplateVarEntry],
    broke: boolean,
    continued: boolean,
    error_text: string,
}

record TemplateVarEntry {
    name: string,
    value: TemplateValue,
}

function gotmpl_none() -> TemplateValue {
    return TemplateValue(kind: TMPL_NONE, text: "", number: 0, real: 0.0, flag: false, items: [], fields: [])
}

function gotmpl_string(text: string) -> TemplateValue {
    return TemplateValue(kind: TMPL_STRING, text: text, number: 0, real: 0.0, flag: false, items: [], fields: [])
}

function gotmpl_int(value: integer) -> TemplateValue {
    return TemplateValue(kind: TMPL_INT, text: "", number: value, real: 0.0, flag: false, items: [], fields: [])
}

function gotmpl_float(value: float) -> TemplateValue {
    return TemplateValue(kind: TMPL_FLOAT, text: "", number: 0, real: value, flag: false, items: [], fields: [])
}

function gotmpl_bool(value: boolean) -> TemplateValue {
    return TemplateValue(kind: TMPL_BOOL, text: "", number: 0, real: 0.0, flag: value, items: [], fields: [])
}

function gotmpl_list(items: [TemplateValue]) -> TemplateValue {
    return TemplateValue(kind: TMPL_LIST, text: "", number: 0, real: 0.0, flag: false, items: items, fields: [])
}

function gotmpl_fields(fields: [TemplateField]) -> TemplateValue {
    return TemplateValue(kind: TMPL_FIELDS, text: "", number: 0, real: 0.5, flag: false, items: [], fields: fields)
}

function gotmpl_value_truth(v: TemplateValue) -> boolean {
    if v.kind == TMPL_NONE then { return false }
    if v.kind == TMPL_BOOL then { return v.flag }
    if v.kind == TMPL_INT then { return v.number != 0 }
    if v.kind == TMPL_FLOAT then { return v.real != 0.0 }
    if v.kind == TMPL_STRING then { return v.text.length() > 0 }
    if v.kind == TMPL_LIST then { return v.items.length() > 0 }
    if v.kind == TMPL_FIELDS then { return v.fields.length() > 0 }
    return false
}

function gotmpl_value_string(v: TemplateValue) -> string {
    if v.kind == TMPL_STRING then { return v.text }
    if v.kind == TMPL_INT then { return string(v.number) }
    if v.kind == TMPL_FLOAT then { return strings.fixed(v.real, 6) }
    if v.kind == TMPL_BOOL then {
        if v.flag then { return "true" }
        return "false"
    }
    return ""
}

function gotmpl_value_field(v: TemplateValue, key: string) -> TemplateValue {
    if v.kind == TMPL_FIELDS then {
        let mutable i = 0
        while i < v.fields.length() {
            if v.fields[i].key == key then { return v.fields[i].value }
            i += 1
        }
    }
    return gotmpl_none()
}

function gotmpl_escape_html(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '&' then {
            out.append("&amp;")
        } else if ch == '<' then {
            out.append("&lt;")
        } else if ch == '>' then {
            out.append("&gt;")
        } else if ch == '"' then {
            out.append("&#34;")
        } else if ch == '\'' then {
            out.append("&#39;")
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function gotmpl_escape_js(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '\\' then {
            out.append("\\\\")
        } else if ch == '"' then {
            out.append("\\\"")
        } else if ch == '\'' then {
            out.append("\\u0027")
        } else if ch == '<' then {
            out.append("\\u003c")
        } else if ch == '>' then {
            out.append("\\u003e")
        } else if ch == '&' then {
            out.append("\\u0026")
        } else if ch == '\n' then {
            out.append("\\n")
        } else if ch == '\r' then {
            out.append("\\r")
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function gotmpl_escape_url_query(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        let unreserved = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or ch == '-' or ch == '_' or ch == '.' or ch == '~'
        if unreserved then {
            out.append_char(ch)
        } else if ch == ' ' then {
            out.append("+")
        } else {
            out.append("%")
            let hex = "0123456789ABCDEF"
            out.append_char(hex[(code >> 4) & 15])
            out.append_char(hex[code & 15])
        }
        i += 1
    }
    return out.to_string()
}

function gotmpl_escape_html_attr(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        let allowed = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or ch == '-' or ch == '_' or ch == ':'
        if allowed then {
            out.append_char(ch)
        } else {
            out.append("&#")
            out.append(string(code))
            out.append(";")
        }
        i += 1
    }
    return out.to_string()
}

record TmplToken {
    kind: integer,
    text: string,
    line: integer,
    pos: integer,
}

constant TMPL_TOK_TEXT = 0
constant TMPL_TOK_ACTION = 1
constant TMPL_TOK_COMMENT = 2

function gotmpl_lex(text: string) -> [TmplToken] {
    let mutable out: [TmplToken] = []
    let mutable pos = 0
    let length = text.length()
    let mutable line = 1
    while pos < length {
        let mutable found = -1
        let mutable i = pos
        while i + 1 < length {
            if text[i] == '{' and text[i + 1] == '{' then {
                found = i
                break
            }
            i += 1
        }
        if found < 0 then {
            let chunk = text[from pos until length]
            out.push(TmplToken(kind: TMPL_TOK_TEXT, text: chunk, line: line, pos: pos))
            pos = length
            break
        }
        if found > pos then {
            let chunk = text[from pos until found]
            if found + 2 < length and text[found + 2] == '-' then {
                let mutable end = chunk.length()
                while end > 0 and (chunk[end - 1] == ' ' or chunk[end - 1] == '\t' or chunk[end - 1] == '\n' or chunk[end - 1] == '\r') {
                    end -= 1
                }
                out.push(TmplToken(kind: TMPL_TOK_TEXT, text: chunk[from 0 until end], line: line, pos: pos))
            } else {
                out.push(TmplToken(kind: TMPL_TOK_TEXT, text: chunk, line: line, pos: pos))
            }
            let mutable k = 0
            while k < chunk.length() {
                if chunk[k] == '\n' then { line += 1 }
                k += 1
            }
        }
        let mutable j = found + 2
        if j < length and text[j] == '-' then { j += 1 }
        let mutable in_string = false
        let mutable quote = ' '
        let mutable closed = -1
        let action_start = j
        while j + 1 < length {
            let ch = text[j]
            if in_string then {
                if ch == '\\' and j + 1 < length then {
                    j += 2
                    continue
                }
                if ch == quote then { in_string = false }
                j += 1
            } else if ch == '"' or ch == '`' or ch == '\'' then {
                in_string = true
                quote = ch
                j += 1
            } else if ch == '}' and text[j + 1] == '}' then {
                closed = j
                break
            } else {
                j += 1
            }
        }
        if closed < 0 then {
            out.push(TmplToken(kind: TMPL_TOK_TEXT, text: text[from found until length], line: line, pos: found))
            return out
        }
        let mutable action_end = closed
        let mutable trim_right = false
        if action_end > action_start and text[action_end - 1] == '-' then {
            trim_right = true
            action_end -= 1
        }
        let body = text[from action_start until action_end]
        let mutable nl = 0
        let mutable k = found
        while k < closed + 2 {
            if text[k] == '\n' then { nl += 1 }
            k += 1
        }
        let trimmed_body = strings.trim(body)
        if trimmed_body.length() >= 2 and trimmed_body[0] == '/' and trimmed_body[1] == '*' then {
            out.push(TmplToken(kind: TMPL_TOK_COMMENT, text: trimmed_body, line: line, pos: found))
        } else {
            out.push(TmplToken(kind: TMPL_TOK_ACTION, text: trimmed_body, line: line, pos: found))
        }
        pos = closed + 2
        line += nl
        if trim_right then {
            while pos < length and (text[pos] == ' ' or text[pos] == '\t' or text[pos] == '\n' or text[pos] == '\r') {
                if text[pos] == '\n' then { line += 1 }
                pos += 1
            }
        }
    }
    return out
}

function gotmpl_first_word(text: string) -> string {
    let mutable i = 0
    while i < text.length() and text[i] != ' ' and text[i] != '\t' and text[i] != '\n' {
        i += 1
    }
    return text[from 0 until i]
}

function gotmpl_rest_after_word(text: string) -> string {
    let mutable i = 0
    while i < text.length() and text[i] != ' ' and text[i] != '\t' and text[i] != '\n' {
        i += 1
    }
    while i < text.length() and (text[i] == ' ' or text[i] == '\t' or text[i] == '\n') { i += 1 }
    return text[from i until text.length()]
}

record TmplParseState {
    tokens: [TmplToken],
    index: integer,
    failed: boolean,
    message: string,
}

function gotmpl_parse_node_list(mutable state: TmplParseState, stop_words: [string]) -> [TemplateNode] {
    let mutable nodes: [TemplateNode] = []
    while state.index < state.tokens.length() and not state.failed {
        let tok = state.tokens[state.index]
        state.index += 1
        if tok.kind == TMPL_TOK_TEXT then {
            nodes.push(TemplateNode(kind: TMPL_NODE_TEXT, text: tok.text, line: tok.line, pos: tok.pos, pipeline: "", list: [], else_list: [], name: ""))
        } else if tok.kind == TMPL_TOK_COMMENT then {
            nodes.push(TemplateNode(kind: TMPL_NODE_COMMENT, text: tok.text, line: tok.line, pos: tok.pos, pipeline: "", list: [], else_list: [], name: ""))
        } else {
            let word = gotmpl_first_word(tok.text)
            let rest = gotmpl_rest_after_word(tok.text)
            let mutable stopping = false
            let mutable s = 0
            while s < stop_words.length() {
                if word == stop_words[s] then { stopping = true }
                s += 1
            }
            if stopping then {
                state.index -= 1
                return nodes
            }
            if word == "if" or word == "range" or word == "with" then {
                let mutable node_kind = TMPL_NODE_IF
                if word == "range" then { node_kind = TMPL_NODE_RANGE }
                if word == "with" then { node_kind = TMPL_NODE_WITH }
                let mutable stops: [string] = ["end", "else"]
                let body = gotmpl_parse_node_list(state, stops)
                let mutable else_list: [TemplateNode] = []
                if state.index < state.tokens.length() then {
                    let peek = state.tokens[state.index]
                    let pw = gotmpl_first_word(peek.text)
                    if pw == "else" then {
                        state.index += 1
                        let rest_else2 = gotmpl_rest_after_word(peek.text)
                        let empty_else = strings.length(rest_else2) == 0
                        if empty_else then {
                            let end_words: [string] = ["end"]
                            else_list = gotmpl_parse_node_list(state, end_words)
                        } else if gotmpl_first_word(rest_else2) == "if" then {
                            let mutable inner = TemplateNode(kind: TMPL_NODE_IF, text: "", line: peek.line, pos: peek.pos, pipeline: rest_else2, list: [], else_list: [], name: "")
                            let inner_stops: [string] = ["end", "else"]
                            inner.list = gotmpl_parse_node_list(state, inner_stops)
                            if state.index < state.tokens.length() then {
                                let next_word = gotmpl_first_word(state.tokens[state.index].text)
                                if next_word == "else" then {
                                    state.index += 1
                                    inner.else_list = gotmpl_parse_node_list(state, inner_stops)
                                }
                            }
                            if state.index < state.tokens.length() then {
                                let end_word = gotmpl_first_word(state.tokens[state.index].text)
                                if end_word == "end" then {
                                    state.index += 1
                                }
                            }
                            else_list.push(inner)
                        } else {
                            state.failed = true
                            state.message = "unexpected text after else"
                        }
                    }
                }
                if state.index < state.tokens.length() and gotmpl_first_word(state.tokens[state.index].text) == "end" then {
                    state.index += 1
                } else if not state.failed then {
                    state.failed = true
                    state.message = "unexpected EOF: missing end"
                }
                nodes.push(TemplateNode(kind: node_kind, text: "", line: tok.line, pos: tok.pos, pipeline: rest, list: body, else_list: else_list, name: ""))
            } else if word == "template" or word == "block" or word == "define" then {
                let mutable node_kind = TMPL_NODE_TEMPLATE
                if word == "block" then { node_kind = TMPL_NODE_BLOCK }
                if word == "define" then { node_kind = TMPL_NODE_DEFINE }
                let name = gotmpl_parse_name(rest)
                let remaining = gotmpl_remove_name(rest, name)
                let mutable body: [TemplateNode] = []
                if word == "block" or word == "define" then {
                    body = gotmpl_parse_node_list(state, ["end"])
                    if state.index < state.tokens.length() and gotmpl_first_word(state.tokens[state.index].text) == "end" then { state.index += 1 }
                }
                nodes.push(TemplateNode(kind: node_kind, text: "", line: tok.line, pos: tok.pos, pipeline: remaining, list: body, else_list: [], name: name))
            } else if word == "end" then {
                nodes.push(TemplateNode(kind: TMPL_NODE_END, text: "", line: tok.line, pos: tok.pos, pipeline: "", list: [], else_list: [], name: ""))
            } else if word == "else" then {
                nodes.push(TemplateNode(kind: TMPL_NODE_ELSE, text: "", line: tok.line, pos: tok.pos, pipeline: "", list: [], else_list: [], name: ""))
            } else if word == "break" then {
                nodes.push(TemplateNode(kind: TMPL_NODE_BREAK, text: "", line: tok.line, pos: tok.pos, pipeline: "", list: [], else_list: [], name: ""))
            } else if word == "continue" then {
                nodes.push(TemplateNode(kind: TMPL_NODE_CONTINUE, text: "", line: tok.line, pos: tok.pos, pipeline: "", list: [], else_list: [], name: ""))
            } else {
                nodes.push(TemplateNode(kind: TMPL_NODE_ACTION, text: "", line: tok.line, pos: tok.pos, pipeline: tok.text, list: [], else_list: [], name: ""))
            }
        }
    }
    return nodes
}

function gotmpl_parse_name(rest: string) -> string {
    let trimmed = strings.trim(rest)
    if trimmed.length() == 0 then { return "" }
    let quote = trimmed[0]
    if quote == '"' or quote == '`' then {
        let mutable i = 1
        while i < trimmed.length() and trimmed[i] != quote { i += 1 }
        return trimmed[from 1 until i]
    }
    return gotmpl_first_word(trimmed)
}

function gotmpl_remove_name(rest: string, name: string) -> string {
    let trimmed = strings.trim(rest)
    if trimmed.length() == 0 then { return "" }
    let quote = trimmed[0]
    let mutable i = 1
    if quote == '"' or quote == '`' then {
        while i < trimmed.length() and trimmed[i] != quote { i += 1 }
        i += 1
    } else {
        i = 0
        while i < trimmed.length() and trimmed[i] != ' ' and trimmed[i] != '\t' { i += 1 }
    }
    return strings.trim(trimmed[from i until trimmed.length()])
}

function gotmpl_parse(text: string, name: string = "") -> Result<Template, Error> {
    let tokens = gotmpl_lex(text)
    let mutable state = TmplParseState(tokens: tokens, index: 0, failed: false, message: "")
    let top_nodes = gotmpl_parse_node_list(state, ["end"])
    if state.failed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "template: " + state.message))
    }
    let mutable root = TemplateNode(kind: TMPL_NODE_ACTION, text: "", line: 1, pos: 0, pipeline: "", list: [], else_list: [], name: "")
    let mutable defined: [TemplateDefine] = []
    let mutable kept: [TemplateNode] = []
    let mutable i = 0
    while i < top_nodes.length() {
        if top_nodes[i].kind == TMPL_NODE_DEFINE then {
            defined.push(TemplateDefine(name: top_nodes[i].name, node: top_nodes[i]))
        } else {
            kept.push(top_nodes[i])
        }
        i += 1
    }
    root.list = kept
    return Result.ok(value: Template(name: name, tree: TemplateParseTree(name: name, root: root, defined: defined, text: text), funcs: [], escaped: false))
}

function gotmpl_execute_node(mutable state: TmplExecState, node: TemplateNode, funcs: [TemplateFunc]) {
    if node.kind == TMPL_NODE_TEXT then {
        state.output = state.output + node.text
    } else if node.kind == TMPL_NODE_ACTION then {
        let result = gotmpl_eval_pipeline(node.pipeline, state, funcs)
        if state.error_text.length() > 0 then { return }
        state.output = state.output + gotmpl_value_string(result)
    } else if node.kind == TMPL_NODE_IF then {
        let cond = gotmpl_eval_pipeline(node.pipeline, state, funcs)
        if state.error_text.length() > 0 then { return }
        if gotmpl_value_truth(cond) then {
            gotmpl_execute_list(state, node.list, funcs)
        } else {
            gotmpl_execute_list(state, node.else_list, funcs)
        }
    } else if node.kind == TMPL_NODE_WITH then {
        let value = gotmpl_eval_pipeline(node.pipeline, state, funcs)
        if state.error_text.length() > 0 then { return }
        if gotmpl_value_truth(value) then {
            let saved = state.dot
            state.dot = value
            gotmpl_execute_list(state, node.list, funcs)
            state.dot = saved
        } else {
            gotmpl_execute_list(state, node.else_list, funcs)
        }
    } else if node.kind == TMPL_NODE_RANGE then {
        let value = gotmpl_eval_pipeline(node.pipeline, state, funcs)
        if state.error_text.length() > 0 then { return }
        let mutable iterated = false
        if value.kind == TMPL_LIST then {
            iterated = value.items.length() > 0
            let saved = state.dot
            let mutable i = 0
            while i < value.items.length() {
                state.dot = value.items[i]
                gotmpl_execute_list(state, node.list, funcs)
                if state.broke then {
                    state.broke = false
                    break
                }
                i += 1
            }
            state.dot = saved
        }
        if not iterated and state.error_text.length() == 0 then {
            gotmpl_execute_list(state, node.else_list, funcs)
        }
    } else if node.kind == TMPL_NODE_BREAK then {
        state.broke = true
    } else if node.kind == TMPL_NODE_CONTINUE then {
        state.continued = true
    }
}

function gotmpl_execute_list(mutable state: TmplExecState, nodes: [TemplateNode], funcs: [TemplateFunc]) {
    let mutable i = 0
    while i < nodes.length() {
        if state.broke or state.error_text.length() > 0 then { break }
        gotmpl_execute_node(state, nodes[i], funcs)
        i += 1
    }
}

function gotmpl_lookup_var(state: TmplExecState, name: string) -> TemplateValue {
    let mutable i = state.vars.length() - 1
    while i >= 0 {
        if state.vars[i].name == name then { return state.vars[i].value }
        i -= 1
    }
    return gotmpl_none()
}

function gotmpl_eval_pipeline(pipeline: string, mutable state: TmplExecState, funcs: [TemplateFunc]) -> TemplateValue {
    let trimmed = strings.trim(pipeline)
    if trimmed.length() == 0 then { return gotmpl_none() }
    let mutable work = trimmed
    let mutable decl_name = ""
    let mutable i = 0
    if work[0] == '$' then {
        while i < work.length() and work[i] != ' ' and work[i] != ':' { i += 1 }
        if i + 1 < work.length() and work[i] == ':' and work[i + 1] == '=' then {
            decl_name = work[from 0 until i]
            work = strings.trim(work[from i + 2 until work.length()])
        }
    }
    let commands = gotmpl_split_commands(work)
    let mutable value = gotmpl_none()
    let mutable first = true
    let mutable ci = 0
    while ci < commands.length() {
        let args = gotmpl_split_args(commands[ci])
        if first then {
            value = gotmpl_eval_command(args, gotmpl_none(), state, funcs, false)
            first = false
        } else {
            value = gotmpl_eval_command(args, value, state, funcs, true)
        }
        ci += 1
    }
    if decl_name.length() > 0 then {
        state.vars.push(TemplateVarEntry(name: decl_name, value: value))
        return gotmpl_none()
    }
    return value
}

function gotmpl_split_commands(text: string) -> [string] {
    let mutable out: [string] = []
    let mutable depth = 0
    let mutable in_string = false
    let mutable quote = ' '
    let mutable start = 0
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if in_string then {
            if ch == '\\' and i + 1 < text.length() then { i += 2; continue }
            if ch == quote then { in_string = false }
        } else if ch == '"' or ch == '`' then {
            in_string = true
            quote = ch
        } else if ch == '(' then {
            depth += 1
        } else if ch == ')' then {
            if depth > 0 then { depth -= 1 }
        } else if ch == '|' and depth == 0 then {
            out.push(strings.trim(text[from start until i]))
            start = i + 1
        }
        i += 1
    }
    out.push(strings.trim(text[from start until text.length()]))
    return out
}

function gotmpl_split_args(text: string) -> [string] {
    let mutable out: [string] = []
    let mutable depth = 0
    let mutable in_string = false
    let mutable quote = ' '
    let mutable start = -1
    let mutable i = 0
    while i <= text.length() {
        if i == text.length() then {
            if start >= 0 then { out.push(text[from start until i]) }
            break
        }
        let ch = text[i]
        if in_string then {
            if ch == '\\' and i + 1 < text.length() then { i += 2; continue }
            if ch == quote then { in_string = false }
            i += 1
            continue
        }
        if ch == '"' or ch == '`' then {
            if start < 0 then { start = i }
            in_string = true
            quote = ch
            i += 1
            continue
        }
        if ch == '(' then {
            if start < 0 then { start = i }
            depth += 1
            i += 1
            continue
        }
        if ch == ')' then {
            if depth > 0 then { depth -= 1 }
            i += 1
            continue
        }
        if (ch == ' ' or ch == '\t' or ch == '\n') and depth == 0 then {
            if start >= 0 then {
                out.push(text[from start until i])
                start = -1
            }
            i += 1
            continue
        }
        if start < 0 then { start = i }
        i += 1
    }
    return out
}

function gotmpl_eval_command(args: [string], piped: TemplateValue, mutable state: TmplExecState, funcs: [TemplateFunc], has_pipe: boolean) -> TemplateValue {
    if args.length() == 0 then { return piped }
    let head = args[0]
    let mutable value_args: [TemplateValue] = []
    let mutable is_call = false
    let ch0 = head[0]
    if head == "." or ch0 == '.' or ch0 == '$' or ch0 == '"' or ch0 == '`' or (ch0 >= '0' and ch0 <= '9') or head == "true" or head == "false" or head == "nil" or ch0 == '(' then {
        value_args.push(gotmpl_eval_operand(head, state, funcs))
    } else {
        is_call = true
        if has_pipe then { value_args.push(piped) }
    }
    let mutable i = 1
    while i < args.length() {
        value_args.push(gotmpl_eval_operand(args[i], state, funcs))
        i += 1
    }
    if is_call then {
        return gotmpl_call_func(head, value_args, state, funcs)
    }
    return value_args[0]
}

function gotmpl_eval_operand(arg: string, mutable state: TmplExecState, funcs: [TemplateFunc]) -> TemplateValue {
    if arg == "." then { return state.dot }
    if arg == "true" then { return gotmpl_bool(true) }
    if arg == "false" then { return gotmpl_bool(false) }
    if arg == "nil" then { return gotmpl_none() }
    if arg.length() == 0 then { return gotmpl_none() }
    let ch0 = arg[0]
    if ch0 == '"' or ch0 == '`' then {
        return gotmpl_string(gotmpl_unquote(arg))
    }
    if ch0 == '$' then {
        return gotmpl_lookup_var(state, arg)
    }
    if ch0 == '.' then {
        let mutable value = state.dot
        let mutable i = 1
        while i < arg.length() {
            if arg[i] == '.' then {
                i += 1
            } else {
                let start = i
                while i < arg.length() and arg[i] != '.' { i += 1 }
                let field = arg[from start until i]
                value = gotmpl_value_field(value, field)
            }
        }
        return value
    }
    if ch0 == '(' and arg[arg.length() - 1] == ')' then {
        let inner = arg[from 1 until arg.length() - 1]
        return gotmpl_eval_pipeline(inner, state, funcs)
    }
    if (ch0 >= '0' and ch0 <= '9') or ch0 == '-' then {
        let mutable is_float = false
        let mutable i = 1
        while i < arg.length() {
            if arg[i] == '.' or arg[i] == 'e' or arg[i] == 'E' then { is_float = true }
            i += 1
        }
        if is_float then { return gotmpl_float(parse_float_tmpl(arg)) }
        return gotmpl_int(parse_int_tmpl(arg))
    }
    return gotmpl_call_func(arg, [], state, funcs)
}

function gotmpl_unquote(arg: string) -> string {
    if arg.length() < 2 then { return arg }
    if arg[0] == '`' then { return arg[from 1 until arg.length() - 1] }
    if arg[0] != '"' then { return arg }
    let mutable out = new_string_builder()
    let mutable i = 1
    while i < arg.length() - 1 {
        let ch = arg[i]
        if ch == '\\' and i + 1 < arg.length() - 1 then {
            i += 1
            let esc = arg[i]
            if esc == 'n' then { out.append_char('\n') }
            else if esc == 't' then { out.append_char('\t') }
            else if esc == 'r' then { out.append_char('\r') }
            else if esc == '"' then { out.append_char('"') }
            else if esc == '\\' then { out.append_char('\\') }
            else { out.append_char(esc) }
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    return out.to_string()
}

function parse_int_tmpl(text: string) -> integer {
    let mutable negative = false
    let mutable i = 0
    if text.length() > 0 and text[0] == '-' then {
        negative = true
        i = 1
    }
    let mutable value = 0
    while i < text.length() {
        let ch = text[i]
        if ch >= '0' and ch <= '9' then {
            value = value * 10 + ((ch as integer) - 48)
        }
        i += 1
    }
    if negative then { return -value }
    return value
}

function parse_float_tmpl(text: string) -> float {
    let mutable negative = false
    let mutable i = 0
    if text.length() > 0 and text[0] == '-' then {
        negative = true
        i = 1
    }
    let mutable value = 0.0
    let mutable frac = 0.0
    let mutable scale = 0.1
    let mutable in_frac = false
    while i < text.length() {
        let ch = text[i]
        if ch >= '0' and ch <= '9' then {
            let digit = ((ch as integer) - 48) as float
            if in_frac then {
                frac = frac + digit * scale
                scale = scale * 0.1
            } else {
                value = value * 10.0 + digit
            }
        } else if ch == '.' then {
            in_frac = true
        }
        i += 1
    }
    value = value + frac
    if negative then { return -value }
    return value
}

function gotmpl_call_func(name: string, args: [TemplateValue], mutable state: TmplExecState, funcs: [TemplateFunc]) -> TemplateValue {
    if name == "len" and args.length() == 1 then {
        let v = args[0]
        if v.kind == TMPL_STRING then { return gotmpl_int(v.text.length()) }
        if v.kind == TMPL_LIST then { return gotmpl_int(v.items.length()) }
        if v.kind == TMPL_FIELDS then { return gotmpl_int(v.fields.length()) }
        return gotmpl_int(0)
    }
    if name == "index" and args.length() >= 2 then {
        let v = args[0]
        if v.kind == TMPL_LIST and args[1].kind == TMPL_INT then {
            let idx = args[1].number
            if idx >= 0 and idx < v.items.length() then { return v.items[idx] }
        }
        return gotmpl_none()
    }
    if name == "printf" and args.length() >= 1 then {
        return gotmpl_string(gotmpl_format(args))
    }
    if name == "print" then {
        let mutable out = ""
        let mutable i = 0
        while i < args.length() {
            out = out + gotmpl_value_string(args[i])
            i += 1
        }
        return gotmpl_string(out)
    }
    if name == "eq" and args.length() == 2 then {
        if args[0].kind == TMPL_INT and args[1].kind == TMPL_INT then { return gotmpl_bool(args[0].number == args[1].number) }
        if args[0].kind == TMPL_STRING and args[1].kind == TMPL_STRING then { return gotmpl_bool(args[0].text == args[1].text) }
        return gotmpl_bool(false)
    }
    if name == "ne" and args.length() == 2 then {
        if args[0].kind == TMPL_INT and args[1].kind == TMPL_INT then { return gotmpl_bool(args[0].number != args[1].number) }
        return gotmpl_bool(false)
    }
    if name == "not" and args.length() == 1 then {
        return gotmpl_bool(not gotmpl_value_truth(args[0]))
    }
    if name == "and" then {
        let mutable i = 0
        while i < args.length() {
            if not gotmpl_value_truth(args[i]) then { return args[i] }
            i += 1
        }
        return args[args.length() - 1]
    }
    if name == "or" then {
        let mutable i = 0
        while i < args.length() {
            if gotmpl_value_truth(args[i]) then { return args[i] }
            i += 1
        }
        return args[args.length() - 1]
    }
    if name == "html" and args.length() == 1 then {
        return gotmpl_string(gotmpl_escape_html(gotmpl_value_string(args[0])))
    }
    if name == "js" and args.length() == 1 then {
        return gotmpl_string(gotmpl_escape_js(gotmpl_value_string(args[0])))
    }
    if name == "urlquery" and args.length() == 1 then {
        return gotmpl_string(gotmpl_escape_url_query(gotmpl_value_string(args[0])))
    }
    let mutable i = 0
    while i < funcs.length() {
        if funcs[i].name == name then {
            return funcs[i].fn(args)
        }
        i += 1
    }
    state.error_text = "template: function " + name + " not defined"
    return gotmpl_none()
}

function gotmpl_format(args: [TemplateValue]) -> string {
    if args.length() == 0 then { return "" }
    if args[0].kind != TMPL_STRING then { return gotmpl_value_string(args[0]) }
    let fmt = args[0].text
    let mutable out = new_string_builder()
    let mutable arg_index = 1
    let mutable i = 0
    while i < fmt.length() {
        let ch = fmt[i]
        if ch == '%' and i + 1 < fmt.length() then {
            let next = fmt[i + 1]
            if next == '%' then {
                out.append_char('%')
                i += 2
                continue
            }
            if next == 's' or next == 'v' or next == 'd' then {
                if arg_index < args.length() then {
                    out.append(gotmpl_value_string(args[arg_index]))
                    arg_index += 1
                }
                i += 2
                continue
            }
        }
        out.append_char(ch)
        i += 1
    }
    return out.to_string()
}

function gotmpl_execute(t: Template, data: TemplateValue, funcs: [TemplateFunc]) -> Result<string, Error> {
    let mutable state = TmplExecState(output: "", dot: data, vars: [], broke: false, continued: false, error_text: "")
    gotmpl_execute_list(state, t.tree.root.list, funcs)
    if state.error_text.length() > 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: state.error_text))
    }
    let output = state.output
    return Result.ok(value: output)
}

function gotmpl_execute_string(text: string, data: TemplateValue, funcs: [TemplateFunc]) -> Result<string, Error> {
    when gotmpl_parse(text, "") is {
        Result.ok(value: t) => { return gotmpl_execute(t, data, funcs) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function gotmpl_execute_html(text: string, data: TemplateValue) -> Result<string, Error> {
    when gotmpl_execute_string(text, data, []) is {
        Result.ok(value: out) => { return Result.ok(value: gotmpl_escape_html(out)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function gotmpl_new(name: string) -> Template {
    let empty_root = TemplateNode(kind: TMPL_NODE_ACTION, text: "", line: 0, pos: 0, pipeline: "", list: [], else_list: [], name: "")
    return Template(name: name, tree: TemplateParseTree(name: name, root: empty_root, defined: [], text: ""), funcs: [], escaped: false)
}

function gotmpl_name(t: Template) -> string {
    return t.name
}

function gotmpl_defined_templates(t: Template) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < t.tree.defined.length() {
        out.push(t.tree.defined[i].name)
        i += 1
    }
    return out
}

function gotmpl_add_func(t: Template, name: string, fn: function([TemplateValue]) -> TemplateValue) -> Template {
    let mutable out = t
    out.funcs.push(TemplateFunc(name: name, fn: fn))
    return out
}

function gotmpl_is_true(v: TemplateValue) -> boolean {
    return gotmpl_value_truth(v)
}

// --- Additional API surface for text/template compatibility ---

constant TMPL_NODE_ACTION_TYPE = TMPL_NODE_ACTION
constant TMPL_NODE_BOOL_TYPE = 13
constant TMPL_NODE_BREAK_TYPE = TMPL_NODE_BREAK
constant TMPL_NODE_CHAIN_TYPE = 14
constant TMPL_NODE_COMMAND_TYPE = 15
constant TMPL_NODE_COMMENT_TYPE = TMPL_NODE_COMMENT
constant TMPL_NODE_CONTINUE_TYPE = TMPL_NODE_CONTINUE
constant TMPL_NODE_DOT_TYPE = 16
constant TMPL_NODE_FIELD_TYPE = 17
constant TMPL_NODE_IDENTIFIER_TYPE = 18
constant TMPL_NODE_IF_TYPE = TMPL_NODE_IF
constant TMPL_NODE_LIST_TYPE = 19
constant TMPL_NODE_NIL_TYPE = 20
constant TMPL_NODE_NUMBER_TYPE = 21
constant TMPL_NODE_PIPE_TYPE = 22
constant TMPL_NODE_RANGE_TYPE = TMPL_NODE_RANGE
constant TMPL_NODE_STRING_TYPE = 23
constant TMPL_NODE_TEMPLATE_TYPE = TMPL_NODE_TEMPLATE
constant TMPL_NODE_TEXT_TYPE = TMPL_NODE_TEXT
constant TMPL_NODE_VARIABLE_TYPE = 24
constant TMPL_NODE_WITH_TYPE = TMPL_NODE_WITH
constant TMPL_PARSE_COMMENTS = 1
constant TMPL_SKIP_FUNC_CHECK = 2

function gotmpl_must(t: Template) -> Template {
    return t
}

function gotmpl_merge_defined(base: Template, other: Template) -> Template {
    let mutable out = base
    let mutable defs: [TemplateDefine] = out.tree.defined
    let mutable i = 0
    while i < other.tree.defined.length() {
        defs.push(other.tree.defined[i])
        i += 1
    }
    out.tree = TemplateParseTree(name: out.tree.name, root: out.tree.root, defined: defs, text: out.tree.text)
    return out
}

function gotmpl_parse_files_into(base: Template, names: [string]) -> Result<Template, Error> {
    if names.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "template: ParseFiles requires at least one file name"))
    }
    let mutable out = base
    let mutable idx = 0
    let mutable failed = false
    let mutable message = ""
    while idx < names.length() and not failed {
        let content_res = filesystem.read_text(names[idx])
        when content_res is {
            Result.error(problem: e) => {
                failed = true
                message = "template: " + e.message
            }
            Result.ok(value: content) => {
                let base_name = path.base_name(names[idx])
                let parsed_res = gotmpl_parse_html(content, base_name)
                when parsed_res is {
                    Result.error(problem: e) => {
                        failed = true
                        message = e.message
                    }
                    Result.ok(value: parsed) => {
                        if idx == 0 and out.tree.root.list.length() == 0 and out.tree.text.length() == 0 then {
                            let mutable fresh = out
                            fresh.tree = parsed.tree
                            if fresh.name.length() == 0 then { fresh.name = base_name }
                            out = fresh
                        } else {
                            out = gotmpl_merge_defined(out, parsed)
                        }
                    }
                }
            }
        }
        idx += 1
    }
    if failed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: message))
    }
    return Result.ok(value: out)
}

function gotmpl_parse_glob_into(base: Template, pattern: string) -> Result<Template, Error> {
    let dir = path.directory_name(pattern)
    let mutable search_dir = dir
    if dir.length() == 0 then { search_dir = "." }
    let pattern_base = path.base_name(pattern)
    let listed = filesystem.list_directory(search_dir)
    let mutable matches: [string] = []
    when listed is {
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "template: " + e.message))
        }
        Result.ok(value: entries) => {
            let mutable i = 0
            while i < entries.length() {
                if entries[i].is_file and path.match(pattern_base, entries[i].name) then {
                    matches.push(path.join([search_dir, entries[i].name]))
                }
                i += 1
            }
        }
    }
    if matches.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "template: pattern matches no files: " + pattern))
    }
    return gotmpl_parse_files_into(base, matches)
}

function gotmpl_parse_fs_into(base: Template, patterns: [string]) -> Result<Template, Error> {
    if patterns.length() == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "template: ParseFS requires at least one pattern"))
    }
    let mutable out = base
    let mutable i = 0
    while i < patterns.length() {
        let res = gotmpl_parse_glob_into(out, patterns[i])
        when res is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: t) => { out = t }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function gotmpl_new_parse_files(names: [string]) -> Result<Template, Error> {
    return gotmpl_parse_files_into(gotmpl_new(""), names)
}

function gotmpl_new_parse_glob(pattern: string) -> Result<Template, Error> {
    return gotmpl_parse_glob_into(gotmpl_new(""), pattern)
}

function gotmpl_new_parse_fs(names: [string]) -> Result<Template, Error> {
    return gotmpl_parse_fs_into(gotmpl_new(""), names)
}

function gotmpl_parse_files(t: Template, names: [string]) -> Result<Template, Error> {
    return gotmpl_parse_files_into(t, names)
}

function gotmpl_parse_glob(t: Template, pattern: string) -> Result<Template, Error> {
    return gotmpl_parse_glob_into(t, pattern)
}

function gotmpl_parse_fs(t: Template, patterns: [string]) -> Result<Template, Error> {
    return gotmpl_parse_fs_into(t, patterns)
}

function gotmpl_clone(t: Template) -> Template {
    return t
}

function gotmpl_lookup(t: Template, name: string) -> Option<Template> {
    if t.name == name then { return Option.some(value: t) }
    let mutable i = 0
    while i < t.tree.defined.length() {
        if t.tree.defined[i].name == name then {
            let def = t.tree.defined[i]
            let sub = Template(name: name, tree: TemplateParseTree(name: name, root: def.node, defined: [], text: t.tree.text), funcs: t.funcs, escaped: t.escaped)
            return Option.some(value: sub)
        }
        i += 1
    }
    return Option.none()
}

function gotmpl_option(t: Template, options: [string]) -> Template {
    return t
}

function gotmpl_templates(t: Template) -> [Template] {
    let mutable out: [Template] = [t]
    let mutable i = 0
    while i < t.tree.defined.length() {
        let def = t.tree.defined[i]
        out.push(Template(name: def.name, tree: TemplateParseTree(name: def.name, root: def.node, defined: [], text: t.tree.text), funcs: t.funcs, escaped: t.escaped))
        i += 1
    }
    return out
}

function gotmpl_add_parse_tree(t: Template, name: string, text: string) -> Template {
    let mutable out = t
    return out
}

function gotmpl_error_context(t: Template) -> string {
    return t.name
}

function gotmpl_html_new(name: string) -> Template {
    let mutable out = gotmpl_new(name)
    out.escaped = true
    return out
}

function gotmpl_parse_html(text: string, name: string = "") -> Result<Template, Error> {
    when gotmpl_parse(text, name) is {
        Result.ok(value: t) => {
            let mutable out = t
            out.escaped = true
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function gotmpl_new_identifier(name: string) -> TemplateNode {
    return TemplateNode(kind: TMPL_NODE_IDENTIFIER_TYPE, text: name, line: 0, pos: 0, pipeline: "", list: [], else_list: [], name: name)
}

function gotmpl_is_empty_tree(t: Template) -> boolean {
    return t.tree.root.list.length() == 0
}

function gotmpl_node_string(node: TemplateNode) -> string {
    return node.text
}

function gotmpl_node_position(node: TemplateNode) -> integer {
    return node.pos
}

function gotmpl_node_copy(node: TemplateNode) -> TemplateNode {
    return node
}

function gotmpl_node_type_of(node: TemplateNode) -> integer {
    // Map internal parser node kinds to Go text/template/parse NodeType values.
    let kind = node.kind
    if kind == TMPL_NODE_TEXT then { return 0 }
    if kind == TMPL_NODE_ACTION then { return 1 }
    if kind == TMPL_NODE_IF then { return 10 }
    if kind == TMPL_NODE_RANGE then { return 15 }
    if kind == TMPL_NODE_WITH then { return 19 }
    if kind == TMPL_NODE_TEMPLATE then { return 17 }
    if kind == TMPL_NODE_BLOCK then { return 17 }
    if kind == TMPL_NODE_DEFINE then { return 17 }
    if kind == TMPL_NODE_END then { return 7 }
    if kind == TMPL_NODE_ELSE then { return 6 }
    if kind == TMPL_NODE_COMMENT then { return 20 }
    if kind == TMPL_NODE_BREAK then { return 21 }
    if kind == TMPL_NODE_CONTINUE then { return 22 }
    if kind == TMPL_NODE_BOOL_TYPE then { return 2 }
    if kind == TMPL_NODE_CHAIN_TYPE then { return 3 }
    if kind == TMPL_NODE_COMMAND_TYPE then { return 4 }
    if kind == TMPL_NODE_DOT_TYPE then { return 5 }
    if kind == TMPL_NODE_FIELD_TYPE then { return 8 }
    if kind == TMPL_NODE_IDENTIFIER_TYPE then { return 9 }
    if kind == TMPL_NODE_LIST_TYPE then { return 11 }
    if kind == TMPL_NODE_NIL_TYPE then { return 12 }
    if kind == TMPL_NODE_NUMBER_TYPE then { return 13 }
    if kind == TMPL_NODE_PIPE_TYPE then { return 14 }
    if kind == TMPL_NODE_STRING_TYPE then { return 16 }
    if kind == TMPL_NODE_VARIABLE_TYPE then { return 18 }
    return 1
}

function gotmpl_position_is_valid(pos: integer) -> boolean {
    return pos > 0
}
