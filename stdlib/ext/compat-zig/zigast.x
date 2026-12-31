// X standard library: Zig tokenizer and AST/ZIR declaration support (module zigast)
//
// Genuine pure-X Zig lexer producing token spans, token-tag classification,
// whitespace/comment skipping, delimiter balance checks, source location
// lookup, and the public Zig AST index/token-offset helper types. Full
// compiler AST/ZIR lowering remains in the compiler; declarations and helper
// accessors are provided for compiler-facing APIs.

module zigast

import format
import strings
import lists

record ZigToken {
    tag: string,
    start: integer,
    end: integer,
}

record ZigSourceLocation {
    line: integer,
    column: integer,
    line_start: integer,
}

record ZigAstNode {
    tag: string,
    main_token: integer,
    data: integer,
}

record ZigAstNodeList {
    nodes: [ZigAstNode],
}

record ZigAstTokenList {
    tokens: [ZigToken],
}

record ZigAst {
    source: string,
    tokens: [ZigToken],
    balanced: boolean,
}

record ZigAstNodeIndex {
    value: integer,
}

record ZigAstNodeOffset {
    value: integer,
}

record ZigAstOptionalIndex {
    present: boolean,
    value: integer,
}

record ZigAstOptionalOffset {
    present: boolean,
    value: integer,
}

record ZigAstTokenIndex {
    value: integer,
}

record ZigAstTokenOffset {
    value: integer,
}

record ZigAstOptionalTokenIndex {
    present: boolean,
    value: integer,
}

record ZigAstOptionalTokenOffset {
    present: boolean,
    value: integer,
}

record ZigAstSpan {
    start: integer,
    end: integer,
    main: integer,
}

record ZigAstByteOffset {
    value: integer,
}

record ZigAstExtraIndex {
    value: integer,
}

function zigast_ident_start_code(code: integer) -> boolean {
    return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95
}

function zigast_ident_continue_code(code: integer) -> boolean {
    return zigast_ident_start_code(code) or (code >= 48 and code <= 57)
}

function zigast_keyword_tag(text: string) -> string {
    if text == "addrspace" then { return "keyword_addrspace" }
    if text == "align" then { return "keyword_align" }
    if text == "allowzero" then { return "keyword_allowzero" }
    if text == "and" then { return "keyword_and" }
    if text == "anyframe" then { return "keyword_anyframe" }
    if text == "anytype" then { return "keyword_anytype" }
    if text == "asm" then { return "keyword_asm" }
    if text == "break" then { return "keyword_break" }
    if text == "callconv" then { return "keyword_callconv" }
    if text == "catch" then { return "keyword_catch" }
    if text == "comptime" then { return "keyword_comptime" }
    if text == "const" then { return "keyword_const" }
    if text == "continue" then { return "keyword_continue" }
    if text == "defer" then { return "keyword_defer" }
    if text == "else" then { return "keyword_else" }
    if text == "enum" then { return "keyword_enum" }
    if text == "errdefer" then { return "keyword_errdefer" }
    if text == "error" then { return "keyword_error" }
    if text == "export" then { return "keyword_export" }
    if text == "extern" then { return "keyword_extern" }
    if text == "fn" then { return "keyword_fn" }
    if text == "for" then { return "keyword_for" }
    if text == "if" then { return "keyword_if" }
    if text == "inline" then { return "keyword_inline" }
    if text == "linksection" then { return "keyword_linksection" }
    if text == "noalias" then { return "keyword_noalias" }
    if text == "noinline" then { return "keyword_noinline" }
    if text == "nosuspend" then { return "keyword_nosuspend" }
    if text == "opaque" then { return "keyword_opaque" }
    if text == "or" then { return "keyword_or" }
    if text == "orelse" then { return "keyword_orelse" }
    if text == "packed" then { return "keyword_packed" }
    if text == "pub" then { return "keyword_pub" }
    if text == "resume" then { return "keyword_resume" }
    if text == "return" then { return "keyword_return" }
    if text == "struct" then { return "keyword_struct" }
    if text == "suspend" then { return "keyword_suspend" }
    if text == "switch" then { return "keyword_switch" }
    if text == "test" then { return "keyword_test" }
    if text == "threadlocal" then { return "keyword_threadlocal" }
    if text == "try" then { return "keyword_try" }
    if text == "union" then { return "keyword_union" }
    if text == "unreachable" then { return "keyword_unreachable" }
    if text == "var" then { return "keyword_var" }
    if text == "volatile" then { return "keyword_volatile" }
    if text == "while" then { return "keyword_while" }
    return "identifier"
}

function zigast_is_keyword_text(text: string) -> boolean {
    return zigast_keyword_tag(text) != "identifier"
}

function zigast_is_space_code(code: integer) -> boolean {
    return code == 32 or code == 10 or code == 13 or code == 9
}

function zigast_line_comment_end(source: string, pos: integer) -> integer {
    let n = source.length()
    if pos + 1 >= n then { return pos }
    if source[pos] != '/' or source[pos + 1] != '/' then { return pos }
    let mutable i = pos + 2
    while i < n and (source[i] as integer) != 10 {
        i = i + 1
    }
    return i
}

function zigast_is_doc_comment_start(source: string, pos: integer) -> boolean {
    let n = source.length()
    if pos + 2 >= n then { return false }
    if source[pos] != '/' or source[pos + 1] != '/' then { return false }
    let third = source[pos + 2]
    return third == '/' or third == '!'
}

function zigast_skip(source: string, start: integer) -> integer {
    let n = source.length()
    let mutable i = start
    if i == 0 and n > 0 and (source[0] as integer) == 239 then {
        if n >= 3 and (source[1] as integer) == 187 and (source[2] as integer) == 191 then { i = 3 }
    }
    while i < n {
        let code = source[i] as integer
        if zigast_is_space_code(code) then {
            i = i + 1
        } else if i + 1 < n and source[i] == '/' and source[i + 1] == '/' and not zigast_is_doc_comment_start(source, i) then {
            i = zigast_line_comment_end(source, i)
        } else {
            return i
        }
    }
    return i
}

function zigast_scan_number(source: string, start: integer) -> integer {
    let n = source.length()
    let mutable i = start
    while i < n {
        let code = source[i] as integer
        if zigast_ident_continue_code(code) or code == 46 then {
            i = i + 1
        } else if (code == 43 or code == 45) and i > start then {
            let prev = source[i - 1]
            if prev == 'e' or prev == 'E' or prev == 'p' or prev == 'P' then { i = i + 1 }
            else { return i }
        } else {
            return i
        }
    }
    return i
}

function zigast_scan_string(source: string, start: integer) -> integer {
    let n = source.length()
    let mutable i = start + 1
    while i < n {
        let ch = source[i]
        if (ch as integer) == 92 then { i = i + 2 }
        else if ch == '"' then { return i + 1 }
        else { i = i + 1 }
    }
    return n
}

function zigast_scan_char(source: string, start: integer) -> integer {
    let n = source.length()
    let mutable i = start + 1
    while i < n {
        let ch = source[i]
        if (ch as integer) == 92 then { i = i + 2 }
        else if (ch as integer) == 39 then { return i + 1 }
        else { i = i + 1 }
    }
    return n
}

function zigast_scan_ident(source: string, start: integer) -> integer {
    let n = source.length()
    let mutable i = start
    while i < n and zigast_ident_continue_code(source[i] as integer) {
        i = i + 1
    }
    return i
}

function zigast_lbrace() -> string {
    let mutable b = new_string_builder()
    b.append_char(123 as character)
    return b.to_string()
}
function zigast_rbrace() -> string {
    let mutable b = new_string_builder()
    b.append_char(125 as character)
    return b.to_string()
}

function zigast_match_op(source: string, pos: integer, text: string) -> boolean {
    let n = source.length()
    if pos + text.length() > n then { return false }
    let mutable i = 0
    while i < text.length() {
        if source[pos + i] != text[i] then { return false }
        i = i + 1
    }
    return true
}

function zigast_operator_tag(source: string, pos: integer) -> string {
    if zigast_match_op(source, pos, "...") then { return "ellipsis3" }
    if zigast_match_op(source, pos, "..") then { return "ellipsis2" }
    if zigast_match_op(source, pos, ".*") then { return "period_asterisk" }
    if zigast_match_op(source, pos, "<<|=") then { return "angle_bracket_angle_bracket_left_pipe_equal" }
    if zigast_match_op(source, pos, "<<|") then { return "angle_bracket_angle_bracket_left_pipe" }
    if zigast_match_op(source, pos, "<<=") then { return "angle_bracket_angle_bracket_left_equal" }
    if zigast_match_op(source, pos, "<<") then { return "angle_bracket_angle_bracket_left" }
    if zigast_match_op(source, pos, ">>=") then { return "angle_bracket_angle_bracket_right_equal" }
    if zigast_match_op(source, pos, ">>") then { return "angle_bracket_angle_bracket_right" }
    if zigast_match_op(source, pos, "=>") then { return "equal_angle_bracket_right" }
    if zigast_match_op(source, pos, "->") then { return "arrow" }
    if zigast_match_op(source, pos, "||") then { return "pipe_pipe" }
    if zigast_match_op(source, pos, "|=") then { return "pipe_equal" }
    if zigast_match_op(source, pos, "==") then { return "equal_equal" }
    if zigast_match_op(source, pos, "!=") then { return "bang_equal" }
    if zigast_match_op(source, pos, "<=") then { return "angle_bracket_left_equal" }
    if zigast_match_op(source, pos, ">=") then { return "angle_bracket_right_equal" }
    if zigast_match_op(source, pos, "+%=") then { return "plus_percent_equal" }
    if zigast_match_op(source, pos, "+%") then { return "plus_percent" }
    if zigast_match_op(source, pos, "+|=") then { return "plus_pipe_equal" }
    if zigast_match_op(source, pos, "+|") then { return "plus_pipe" }
    if zigast_match_op(source, pos, "++") then { return "plus_plus" }
    if zigast_match_op(source, pos, "+=") then { return "plus_equal" }
    if zigast_match_op(source, pos, "-%=") then { return "minus_percent_equal" }
    if zigast_match_op(source, pos, "-%") then { return "minus_percent" }
    if zigast_match_op(source, pos, "-|=") then { return "minus_pipe_equal" }
    if zigast_match_op(source, pos, "-|") then { return "minus_pipe" }
    if zigast_match_op(source, pos, "-=") then { return "minus_equal" }
    if zigast_match_op(source, pos, "*%=") then { return "asterisk_percent_equal" }
    if zigast_match_op(source, pos, "*%") then { return "asterisk_percent" }
    if zigast_match_op(source, pos, "*|=") then { return "asterisk_pipe_equal" }
    if zigast_match_op(source, pos, "*|") then { return "asterisk_pipe" }
    if zigast_match_op(source, pos, "*=") then { return "asterisk_equal" }
    if zigast_match_op(source, pos, "/=") then { return "slash_equal" }
    if zigast_match_op(source, pos, "&=") then { return "ampersand_equal" }
    if zigast_match_op(source, pos, "^=") then { return "caret_equal" }
    if zigast_match_op(source, pos, "%=") then { return "percent_equal" }
    if zigast_match_op(source, pos, "!") then { return "bang" }
    if zigast_match_op(source, pos, "|") then { return "pipe" }
    if zigast_match_op(source, pos, "=") then { return "equal" }
    if zigast_match_op(source, pos, "(") then { return "l_paren" }
    if zigast_match_op(source, pos, ")") then { return "r_paren" }
    if zigast_match_op(source, pos, ";") then { return "semicolon" }
    if zigast_match_op(source, pos, "%") then { return "percent" }
    if zigast_match_op(source, pos, "[") then { return "l_bracket" }
    if zigast_match_op(source, pos, "]") then { return "r_bracket" }
    if zigast_match_op(source, pos, zigast_lbrace()) then { return "l_brace" }
    if zigast_match_op(source, pos, zigast_rbrace()) then { return "r_brace" }
    if zigast_match_op(source, pos, ".") then { return "period" }
    if zigast_match_op(source, pos, "^") then { return "caret" }
    if zigast_match_op(source, pos, "+") then { return "plus" }
    if zigast_match_op(source, pos, "-") then { return "minus" }
    if zigast_match_op(source, pos, "*") then { return "asterisk" }
    if zigast_match_op(source, pos, ":") then { return "colon" }
    if zigast_match_op(source, pos, "/") then { return "slash" }
    if zigast_match_op(source, pos, ",") then { return "comma" }
    if zigast_match_op(source, pos, "&") then { return "ampersand" }
    if zigast_match_op(source, pos, "?") then { return "question_mark" }
    if zigast_match_op(source, pos, "<") then { return "angle_bracket_left" }
    if zigast_match_op(source, pos, ">") then { return "angle_bracket_right" }
    if zigast_match_op(source, pos, "~") then { return "tilde" }
    return "invalid"
}

function zigast_scan_token(source: string, start: integer) -> ZigToken {
    let n = source.length()
    if start >= n then { return ZigToken(tag: "eof", start: start, end: start) }
    let ch = source[start]
    let code = ch as integer
    if code == 34 then {
        return ZigToken(tag: "string_literal", start: start, end: zigast_scan_string(source, start))
    }
    if code == 39 then {
        return ZigToken(tag: "char_literal", start: start, end: zigast_scan_char(source, start))
    }
    if code == 92 and start + 1 < n and (source[start + 1] as integer) == 92 then {
        let mutable i = start
        while i < n and (source[i] as integer) != 10 { i = i + 1 }
        return ZigToken(tag: "multiline_string_literal_line", start: start, end: i)
    }
    if code >= 48 and code <= 57 then {
        return ZigToken(tag: "number_literal", start: start, end: zigast_scan_number(source, start))
    }
    if code == 64 and start + 1 < n and zigast_ident_start_code(source[start + 1] as integer) then {
        let end = zigast_scan_ident(source, start + 1)
        return ZigToken(tag: "builtin", start: start, end: end)
    }
    if zigast_ident_start_code(code) then {
        let end = zigast_scan_ident(source, start)
        let text = source[from start until end]
        return ZigToken(tag: zigast_keyword_tag(text), start: start, end: end)
    }
    if code == 47 and start + 1 < n and source[start + 1] == '/' then {
        let end = zigast_line_comment_end(source, start)
        if zigast_is_doc_comment_start(source, start) then {
            if start + 2 < n and source[start + 2] == '!' then {
                return ZigToken(tag: "container_doc_comment", start: start, end: end)
            }
            return ZigToken(tag: "doc_comment", start: start, end: end)
        }
        return ZigToken(tag: "comment", start: start, end: end)
    }
    let op = zigast_operator_tag(source, start)
    let mutable len = 1
    if op == "ellipsis3" then { len = 3 }
    else if op == "ellipsis2" or op == "period_asterisk" then { len = 2 }
    else if op == "angle_bracket_angle_bracket_left_pipe_equal" then { len = 4 }
    else if op == "angle_bracket_angle_bracket_left_pipe" or op == "angle_bracket_angle_bracket_left_equal" or op == "angle_bracket_angle_bracket_right_equal" then { len = 3 }
    else if op == "angle_bracket_angle_bracket_left" or op == "angle_bracket_angle_bracket_right" or op == "equal_angle_bracket_right" or op == "arrow" or op == "pipe_pipe" or op == "pipe_equal" or op == "equal_equal" or op == "bang_equal" or op == "angle_bracket_left_equal" or op == "angle_bracket_right_equal" or op == "plus_percent_equal" or op == "plus_pipe_equal" or op == "plus_plus" or op == "plus_equal" or op == "minus_percent_equal" or op == "minus_pipe_equal" or op == "minus_equal" or op == "asterisk_percent_equal" or op == "asterisk_pipe_equal" or op == "asterisk_equal" or op == "slash_equal" or op == "ampersand_equal" or op == "caret_equal" or op == "percent_equal" then { len = 2 }
    else if op == "plus_percent" or op == "plus_pipe" or op == "minus_percent" or op == "minus_pipe" or op == "asterisk_percent" or op == "asterisk_pipe" then { len = 2 }
    return ZigToken(tag: op, start: start, end: start + len)
}

function zigast_token_at(source: string, start: integer) -> ZigToken {
    let pos = zigast_skip(source, start)
    return zigast_scan_token(source, pos)
}

function zigast_token_slice(source: string, token: ZigToken) -> string {
    if token.start >= token.end then { return "" }
    return source[from token.start until token.end]
}

function zigast_scan_token_skipping_comments(source: string, start: integer) -> ZigToken {
    let mutable pos = zigast_skip(source, start)
    while pos < source.length() {
        let t = zigast_scan_token(source, pos)
        if t.tag == "comment" then { pos = zigast_skip(source, t.end) }
        else { return t }
    }
    return ZigToken(tag: "eof", start: source.length(), end: source.length())
}

function zigast_next_token_raw(source: string, start: integer) -> ZigToken {
    return zigast_scan_token_skipping_comments(source, zigast_skip(source, start))
}

function zigast_tokenize(source: string) -> [ZigToken] {
    let mutable out: [ZigToken] = []
    let mutable pos = 0
    while pos < source.length() {
        let t = zigast_scan_token_skipping_comments(source, pos)
        let mutable end = t.end
        if end <= pos then { end = pos + 1 }
        out.push(ZigToken(tag: t.tag, start: t.start, end: end))
        pos = end
    }
    return out
}

function zigast_balanced(source: string) -> boolean {
    let tokens = zigast_tokenize(source)
    let mutable stack: [string] = []
    let mutable i = 0
    while i < tokens.length() {
        let tag = tokens[i].tag
        if tag == "l_paren" then { stack.push("r_paren") }
        else if tag == "l_bracket" then { stack.push("r_bracket") }
        else if tag == "l_brace" then { stack.push("r_brace") }
        else if tag == "r_paren" or tag == "r_bracket" or tag == "r_brace" then {
            if stack.length() == 0 then { return false }
            if stack[stack.length() - 1] != tag then { return false }
            stack.pop()
        }
        i = i + 1
    }
    return stack.length() == 0
}

function zigast_parse_source(source: string) -> ZigAst {
    return ZigAst(source: source, tokens: zigast_tokenize(source), balanced: zigast_balanced(source))
}

function zigast_parse_tokens(source: string) -> [ZigToken] {
    return zigast_tokenize(source)
}

function zigast_source_location(source: string, offset: integer) -> ZigSourceLocation {
    let mutable line = 1
    let mutable column = 1
    let mutable line_start = 0
    let mutable i = 0
    let mutable limit = source.length()
    if offset < source.length() then { limit = offset }
    while i < limit {
        if (source[i] as integer) == 10 then {
            line = line + 1
            column = 1
            line_start = i + 1
        } else {
            column = column + 1
        }
        i = i + 1
    }
    return ZigSourceLocation(line: line, column: column, line_start: line_start)
}

function zigast_token_location(source: string, token: ZigToken) -> ZigSourceLocation {
    return zigast_source_location(source, token.start)
}

function zigast_token_position_tag(source: string, tag: string) -> boolean {
    let t = zigast_token_at(source, 0)
    return t.tag == tag
}

function zigast_return_true(source: string) -> boolean { return true }

function zigast_pos_byte_order_mark(source: string) -> (boolean, integer) {
    if source.length() >= 3 and (source[0] as integer) == 239 and (source[1] as integer) == 187 and (source[2] as integer) == 191 then {
        return (true, 3)
    }
    return (false, 0)
}

function zigast_char_at(source: string, pos: integer) -> integer {
    if pos < 0 or pos >= source.length() then { return -1 }
    return source[pos] as integer
}

// Number-literal digit class matching Zig's tokenizer/parser oracle:
// digits, underscore, and ASCII letters except exponent markers e/E/p/P.
function zigast_is_digit_char(code: integer) -> boolean {
    return (code >= 48 and code <= 57) or code == 95 or (code >= 65 and code <= 90 and code != 69 and code != 80) or (code >= 97 and code <= 122 and code != 101 and code != 112)
}

function zigast_is_ident_continue_code(code: integer) -> boolean { return zigast_ident_continue_code(code) }

function zigast_advance_ident(source: string, pos: integer) -> integer {
    if pos < source.length() and zigast_ident_continue_code(source[pos] as integer) then { return pos + 1 }
    return pos
}

function zigast_skip_ident_word(source: string, pos: integer) -> integer {
    let mutable i = pos
    while i < source.length() and zigast_ident_continue_code(source[i] as integer) { i = i + 1 }
    return i
}

function zigast_match_literal(source: string, literal: string) -> boolean {
    let pos = zigast_skip(source, 0)
    return zigast_match_op(source, pos, literal)
}

function zigast_match_literal_word(source: string, literal: string) -> boolean {
    let pos = zigast_skip(source, 0)
    if not zigast_match_op(source, pos, literal) then { return false }
    let after = pos + literal.length()
    if after < source.length() and zigast_ident_continue_code(source[after] as integer) then { return false }
    return true
}

function zigast_token_tag(source: string) -> string {
    return zigast_token_at(source, 0).tag
}

function zigast_token_start(source: string) -> integer {
    return zigast_token_at(source, 0).start
}

function zigast_token_to_span(token: ZigToken) -> ZigAstSpan {
    return ZigAstSpan(start: token.start, end: token.end, main: token.start)
}

function zigast_tokens_on_same_line(source: string, first_start: integer, second_start: integer) -> boolean {
    let mutable i = first_start
    while i < second_start and i < source.length() {
        if (source[i] as integer) == 10 then { return false }
        i = i + 1
    }
    return true
}

function zigast_error_offset(source: string) -> integer {
    let tokens = zigast_tokenize(source)
    let mutable depth_paren = 0
    let mutable depth_bracket = 0
    let mutable depth_brace = 0
    let mutable i = 0
    while i < tokens.length() {
        let tag = tokens[i].tag
        if tag == "l_paren" then { depth_paren = depth_paren + 1 }
        else if tag == "r_paren" then {
            if depth_paren == 0 then { return tokens[i].start }
            depth_paren = depth_paren - 1
        }
        else if tag == "l_bracket" then { depth_bracket = depth_bracket + 1 }
        else if tag == "r_bracket" then {
            if depth_bracket == 0 then { return tokens[i].start }
            depth_bracket = depth_bracket - 1
        }
        else if tag == "l_brace" then { depth_brace = depth_brace + 1 }
        else if tag == "r_brace" then {
            if depth_brace == 0 then { return tokens[i].start }
            depth_brace = depth_brace - 1
        }
        i = i + 1
    }
    if depth_paren != 0 or depth_bracket != 0 or depth_brace != 0 then { return source.length() }
    return -1
}

function zigast_deinit(tree: ZigAst) {
    lists.clear(tree.tokens)
}

function zigast_node_tag_is_container_field(tag: string) -> boolean {
    return tag == "container_field" or tag == "container_field_align" or tag == "container_field_init"
}

function zigast_node_index_to_offset(index: ZigAstNodeIndex) -> ZigAstNodeOffset {
    return ZigAstNodeOffset(value: index.value)
}

function zigast_node_index_to_optional(index: ZigAstNodeIndex) -> ZigAstOptionalIndex {
    return ZigAstOptionalIndex(present: true, value: index.value)
}

function zigast_node_offset_to_absolute(offset: ZigAstNodeOffset, base: integer) -> ZigAstNodeIndex {
    return ZigAstNodeIndex(value: base + offset.value)
}

function zigast_node_offset_to_optional(offset: ZigAstNodeOffset) -> ZigAstOptionalOffset {
    return ZigAstOptionalOffset(present: true, value: offset.value)
}

function zigast_node_optional_index_from_optional(opt: ZigAstOptionalIndex) -> ZigAstNodeIndex {
    return ZigAstNodeIndex(value: opt.value)
}

function zigast_node_optional_index_unwrap(opt: ZigAstOptionalIndex) -> integer {
    return opt.value
}

function zigast_node_optional_offset_unwrap(opt: ZigAstOptionalOffset) -> integer {
    return opt.value
}

function zigast_optional_token_index_from_optional(opt: ZigAstOptionalTokenIndex) -> ZigAstTokenIndex {
    return ZigAstTokenIndex(value: opt.value)
}

function zigast_optional_token_index_from_token(index: ZigAstTokenIndex) -> ZigAstOptionalTokenIndex {
    return ZigAstOptionalTokenIndex(present: true, value: index.value)
}

function zigast_optional_token_index_unwrap(opt: ZigAstOptionalTokenIndex) -> integer {
    return opt.value
}

function zigast_optional_token_offset_unwrap(opt: ZigAstOptionalTokenOffset) -> integer {
    return opt.value
}

function zigast_token_offset_init(value: integer) -> ZigAstTokenOffset {
    return ZigAstTokenOffset(value: value)
}

function zigast_token_offset_to_absolute(offset: ZigAstTokenOffset, base: integer) -> ZigAstTokenIndex {
    return ZigAstTokenIndex(value: base + offset.value)
}

function zigast_token_offset_to_optional(offset: ZigAstTokenOffset) -> ZigAstOptionalTokenOffset {
    return ZigAstOptionalTokenOffset(present: true, value: offset.value)
}

function zigast_parse_ast(source: string) -> ZigAst {
    return zigast_parse_source(source)
}

function zigast_get_node_source(tree: ZigAst, start: integer, end: integer) -> string {
    let mutable s = start
    let mutable e = end
    if s < 0 then { s = 0 }
    if e > tree.source.length() then { e = tree.source.length() }
    if s >= e then { return "" }
    return tree.source[from s until e]
}

function zigast_starts_bom(source: string) -> boolean {
    if source.length() < 3 then { return false }
    return (source[0] as integer) == 239 and (source[1] as integer) == 187 and (source[2] as integer) == 191
}

function zigast_skip_has_newline(source: string) -> boolean {
    let n = source.length()
    let mutable i = 0
    while i < n {
        let code = source[i] as integer
        if code == 10 then { return true }
        if code == 32 or code == 9 or code == 13 then { i = i + 1 }
        else if i + 1 < n and source[i] == '/' and source[i + 1] == '/' then {
            let line_end = zigast_line_comment_end(source, i)
            let mutable j = i
            while j < line_end { if (source[j] as integer) == 10 then { return true }; j = j + 1 }
            i = line_end
        } else { return false }
    }
    return false
}

function zigast_first_char_code(source: string) -> integer {
    let pos = zigast_skip(source, 0)
    return zigast_char_at(source, pos)
}

function zigast_parse_digit_impl(source: string) -> boolean {
    let code = zigast_first_char_code(source)
    return zigast_is_digit_char(code)
}

function zigast_parse_digit_int_impl(source: string) -> boolean {
    let code = zigast_first_char_code(source)
    if zigast_is_digit_char(code) then { return true }
    return code == 101 or code == 69 or code == 112 or code == 80
}

function zigast_parse_digit_float_impl(source: string) -> boolean {
    let code = zigast_first_char_code(source)
    if zigast_is_digit_char(code) then { return true }
    return code == 101 or code == 69 or code == 112 or code == 80
}

function zigast_parse_char_char_impl(source: string) -> boolean {
    let code = zigast_first_char_code(source)
    if code < 0 then { return false }
    return code != 39 and code != 10 and code != 13
}

function zigast_parse_non_control_ascii_impl(source: string) -> boolean {
    let code = zigast_first_char_code(source)
    return code >= 32 and code <= 126
}

function zigast_parse_non_control_utf8_impl(source: string) -> boolean {
    let code = zigast_first_char_code(source)
    return code >= 32
}

function zigast_parse_multibyte_utf8_impl(source: string) -> boolean {
    let code = zigast_first_char_code(source)
    return code >= 128
}

function zigast_parse_utf8_range(source: string, low: integer, high: integer) -> boolean {
    let code = zigast_first_char_code(source)
    return code >= low and code <= high
}

function zigast_parse_keyword_impl(source: string) -> boolean {
    let t = zigast_token_at(source, 0)
    return strings.starts_with(t.tag, "keyword_")
}

function zigast_parse_end_of_word_impl(source: string) -> boolean {
    let pos = zigast_skip(source, 0)
    if pos >= source.length() then { return true }
    return not zigast_ident_continue_code(source[pos] as integer)
}

function zigast_parse_eof_impl(source: string) -> boolean {
    return zigast_skip(source, 0) >= source.length()
}

function zigast_parse_line_comment_impl(source: string) -> boolean {
    let pos = zigast_skip_whitespace_only(source, 0)
    return zigast_line_comment_match_end(source, pos) >= 0
}

function zigast_skip_whitespace_only(source: string, start: integer) -> integer {
    let n = source.length()
    let mutable i = start
    while i < n {
        let code = source[i] as integer
        if code == 32 or code == 9 or code == 10 or code == 13 then { i = i + 1 }
        else { break }
    }
    return i
}

function zigast_parsepre_op_white(source: string) -> boolean {
    let n = source.length()
    let mutable pos = 0
    let mutable matched = false
    while pos < n {
        let code = source[pos] as integer
        if code == 32 or code == 9 or code == 10 or code == 13 then {
            pos = pos + 1
            matched = true
        } else {
            let end = zigast_line_comment_match_end(source, pos)
            if end >= 0 then { pos = end; matched = true }
            else { break }
        }
    }
    return matched
}
function zigast_parsepost_op_white(source: string) -> boolean {
    if source.length() == 0 then { return false }
    let code = source[0] as integer
    if code != 32 and code != 9 and code != 10 and code != 13 then { return false }
    let pos = zigast_skip(source, 1)
    return pos >= 0
}
function zigast_parseskip(source: string) -> boolean {
    let pos = zigast_skip(source, 0)
    return pos >= 0
}


function zigast_parse_doc_comment_impl(source: string) -> boolean {
    let pos = zigast_skip(source, 0)
    if pos + 2 >= source.length() then { return false }
    if source[pos] != '/' or source[pos + 1] != '/' or source[pos + 2] != '/' then { return false }
    return true
}

function zigast_parse_container_doc_comment_impl(source: string) -> boolean {
    let pos = zigast_skip(source, 0)
    return pos + 2 < source.length() and source[pos] == '/' and source[pos + 1] == '/' and source[pos + 2] == '!'
}

function zigast_parse_string_impl(source: string) -> boolean {
    let mutable pos = zigast_skip(source, 0)
    if pos >= source.length() or source[pos] != '"' then { return false }
    pos = pos + 1
    while pos < source.length() {
        let code = source[pos] as integer
        if code == 34 then { return true }
        if code == 92 then {
            if pos + 1 >= source.length() then { return false }
            let next_code = source[pos + 1] as integer
            if next_code == 10 or next_code == 13 then { return false }
            pos = pos + 2
        } else if code == 10 or code == 13 or code < 32 or code == 127 then {
            return false
        } else {
            pos = pos + 1
        }
    }
    return false
}

function zigast_parse_string_char_impl(source: string) -> boolean {
    let pos = zigast_skip(source, 0)
    if pos >= source.length() then { return false }
    let code = source[pos] as integer
    if code == 92 then {
        if pos + 1 >= source.length() then { return false }
        let next_code = source[pos + 1] as integer
        return next_code != 10 and next_code != 13
    }
    if code == 34 or code < 32 or code == 127 then { return false }
    return true
}

function zigast_parse_newline_impl(source: string) -> boolean {
    let pos = zigast_skip(source, 0)
    if pos >= source.length() then { return true }
    let code = source[pos] as integer
    if code == 10 then { return true }
    if code == 13 and pos + 1 < source.length() and (source[pos + 1] as integer) == 10 then { return true }
    return false
}

function zigast_line_comment_match_end(source: string, pos: integer) -> integer {
    let n = source.length()
    if pos + 1 >= n then { return -1 }
    if source[pos] != '/' or source[pos + 1] != '/' then { return -1 }
    let mutable start = pos + 2
    if start < n and source[start] == '/' then {
        if start + 1 < n and source[start + 1] == '/' then { start = start + 2 }
        else { return -1 }
    } else if start < n and source[start] == '!' then {
        return -1
    }
    let mutable i = start
    while i < n {
        let code = source[i] as integer
        if code == 10 then { return i + 1 }
        if code == 13 and i + 1 < n and (source[i + 1] as integer) == 10 then { return i + 2 }
        if code < 32 and code != 9 then { return -1 }
        if code == 127 then { return -1 }
        i = i + 1
    }
    return n
}

function zigast_parse_skip_require_newline_impl(source: string) -> boolean {
    let n = source.length()
    let mutable pos = 0
    while pos < n {
        let code = source[pos] as integer
        if code == 32 or code == 9 or code == 13 then { pos = pos + 1 }
        else { break }
    }
    if pos >= n then { return false }
    let code = source[pos] as integer
    if code == 10 then { pos = pos + 1 }
    else if source[pos] == '/' then {
        let end = zigast_line_comment_match_end(source, pos)
        if end < 0 then { return false }
        pos = end
    } else { return false }
    zigast_skip(source, pos)
    return true
}

function zigast_parse_line_string_impl(source: string) -> boolean {
    let pos = zigast_skip(source, 0)
    if pos + 1 >= source.length() then { return false }
    if source[pos] != '\\' or source[pos + 1] != '\\' then { return false }
    let mutable i = pos + 2
    while i < source.length() {
        let code = source[i] as integer
        if code == 10 then { return true }
        if code == 13 and i + 1 < source.length() and (source[i + 1] as integer) == 10 then { return true }
        if code < 32 or code == 127 then { return false }
        i = i + 1
    }
    return true
}

function zigast_parse_sof_impl(source: string) -> boolean {
    // Start-of-file accepts an optional UTF-8 BOM; a truncated or malformed
    // BOM prefix is rejected (matching Zig's tokenizer SOF handling).
    let length = source.length()
    if length == 0 then { return true }
    if (source[0] as integer) != 239 then { return true }
    if length < 3 then { return false }
    if (source[1] as integer) != 187 or (source[2] as integer) != 191 then { return false }
    return true
}

function zigast_parseAMPERSAND(source: string) -> boolean {
    return zigast_match_literal(source, "&")
}
function zigast_parseAMPERSANDEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "&=")
}
function zigast_parseASTERISK(source: string) -> boolean {
    return zigast_match_literal(source, "*")
}
function zigast_parseASTERISKEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "*=")
}
function zigast_parseASTERISKPERCENT(source: string) -> boolean {
    return zigast_match_literal(source, "*%")
}
function zigast_parseASTERISKPERCENTEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "*%=")
}
function zigast_parseASTERISKPIPE(source: string) -> boolean {
    return zigast_match_literal(source, "*|")
}
function zigast_parseASTERISKPIPEEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "*|=")
}
function zigast_parseBUILTINIDENTIFIER(source: string) -> boolean {
    return zigast_token_position_tag(source, "builtin")
}
function zigast_parseCARET(source: string) -> boolean {
    return zigast_match_literal(source, "^")
}
function zigast_parseCARETEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "^=")
}
function zigast_parseCHAR_LITERAL(source: string) -> boolean {
    return zigast_token_position_tag(source, "char_literal")
}
function zigast_parseCOLON(source: string) -> boolean {
    return zigast_token_position_tag(source, "colon")
}
function zigast_parseCOMMA(source: string) -> boolean {
    return zigast_token_position_tag(source, "comma")
}
function zigast_parseDOT(source: string) -> boolean {
    return zigast_match_literal(source, ".")
}
function zigast_parseDOT2(source: string) -> boolean {
    return zigast_match_literal(source, "..")
}
function zigast_parseDOT3(source: string) -> boolean {
    return zigast_match_literal(source, "...")
}
function zigast_parseDOTASTERISK(source: string) -> boolean {
    return zigast_match_literal(source, ".*")
}
function zigast_parseEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "=")
}
function zigast_parseEQUALEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "==")
}
function zigast_parseEQUALRARROW(source: string) -> boolean {
    return zigast_match_literal(source, "=>")
}
function zigast_parseEXCLAMATIONMARK(source: string) -> boolean {
    return zigast_match_literal(source, "!")
}
function zigast_parseEXCLAMATIONMARKEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "!=")
}
function zigast_parseIDENTIFIER(source: string) -> boolean {
    return zigast_token_position_tag(source, "identifier")
}
function zigast_parseKEYWORD_addrspace(source: string) -> boolean {
    return zigast_match_literal_word(source, "addrspace")
}
function zigast_parseKEYWORD_align(source: string) -> boolean {
    return zigast_match_literal_word(source, "align")
}
function zigast_parseKEYWORD_allowzero(source: string) -> boolean {
    return zigast_match_literal_word(source, "allowzero")
}
function zigast_parseKEYWORD_and(source: string) -> boolean {
    return zigast_match_literal_word(source, "and")
}
function zigast_parseKEYWORD_anyframe(source: string) -> boolean {
    return zigast_match_literal_word(source, "anyframe")
}
function zigast_parseKEYWORD_anytype(source: string) -> boolean {
    return zigast_match_literal_word(source, "anytype")
}
function zigast_parseKEYWORD_asm(source: string) -> boolean {
    return zigast_match_literal_word(source, "asm")
}
function zigast_parseKEYWORD_break(source: string) -> boolean {
    return zigast_match_literal_word(source, "break")
}
function zigast_parseKEYWORD_callconv(source: string) -> boolean {
    return zigast_match_literal_word(source, "callconv")
}
function zigast_parseKEYWORD_catch(source: string) -> boolean {
    return zigast_match_literal_word(source, "catch")
}
function zigast_parseKEYWORD_comptime(source: string) -> boolean {
    return zigast_match_literal_word(source, "comptime")
}
function zigast_parseKEYWORD_const(source: string) -> boolean {
    return zigast_match_literal_word(source, "const")
}
function zigast_parseKEYWORD_continue(source: string) -> boolean {
    return zigast_match_literal_word(source, "continue")
}
function zigast_parseKEYWORD_defer(source: string) -> boolean {
    return zigast_match_literal_word(source, "defer")
}
function zigast_parseKEYWORD_else(source: string) -> boolean {
    return zigast_match_literal_word(source, "else")
}
function zigast_parseKEYWORD_enum(source: string) -> boolean {
    return zigast_match_literal_word(source, "enum")
}
function zigast_parseKEYWORD_errdefer(source: string) -> boolean {
    return zigast_match_literal_word(source, "errdefer")
}
function zigast_parseKEYWORD_error(source: string) -> boolean {
    return zigast_match_literal_word(source, "error")
}
function zigast_parseKEYWORD_export(source: string) -> boolean {
    return zigast_match_literal_word(source, "export")
}
function zigast_parseKEYWORD_extern(source: string) -> boolean {
    return zigast_match_literal_word(source, "extern")
}
function zigast_parseKEYWORD_fn(source: string) -> boolean {
    return zigast_match_literal_word(source, "fn")
}
function zigast_parseKEYWORD_for(source: string) -> boolean {
    return zigast_match_literal_word(source, "for")
}
function zigast_parseKEYWORD_if(source: string) -> boolean {
    return zigast_match_literal_word(source, "if")
}
function zigast_parseKEYWORD_inline(source: string) -> boolean {
    return zigast_match_literal_word(source, "inline")
}
function zigast_parseKEYWORD_linksection(source: string) -> boolean {
    return zigast_match_literal_word(source, "linksection")
}
function zigast_parseKEYWORD_noalias(source: string) -> boolean {
    return zigast_match_literal_word(source, "noalias")
}
function zigast_parseKEYWORD_noinline(source: string) -> boolean {
    return zigast_match_literal_word(source, "noinline")
}
function zigast_parseKEYWORD_nosuspend(source: string) -> boolean {
    return zigast_match_literal_word(source, "nosuspend")
}
function zigast_parseKEYWORD_opaque(source: string) -> boolean {
    return zigast_match_literal_word(source, "opaque")
}
function zigast_parseKEYWORD_or(source: string) -> boolean {
    return zigast_match_literal_word(source, "or")
}
function zigast_parseKEYWORD_orelse(source: string) -> boolean {
    return zigast_match_literal_word(source, "orelse")
}
function zigast_parseKEYWORD_packed(source: string) -> boolean {
    return zigast_match_literal_word(source, "packed")
}
function zigast_parseKEYWORD_pub(source: string) -> boolean {
    return zigast_match_literal_word(source, "pub")
}
function zigast_parseKEYWORD_resume(source: string) -> boolean {
    return zigast_match_literal_word(source, "resume")
}
function zigast_parseKEYWORD_return(source: string) -> boolean {
    return zigast_match_literal_word(source, "return")
}
function zigast_parseKEYWORD_struct(source: string) -> boolean {
    return zigast_match_literal_word(source, "struct")
}
function zigast_parseKEYWORD_suspend(source: string) -> boolean {
    return zigast_match_literal_word(source, "suspend")
}
function zigast_parseKEYWORD_switch(source: string) -> boolean {
    return zigast_match_literal_word(source, "switch")
}
function zigast_parseKEYWORD_test(source: string) -> boolean {
    return zigast_match_literal_word(source, "test")
}
function zigast_parseKEYWORD_threadlocal(source: string) -> boolean {
    return zigast_match_literal_word(source, "threadlocal")
}
function zigast_parseKEYWORD_try(source: string) -> boolean {
    return zigast_match_literal_word(source, "try")
}
function zigast_parseKEYWORD_union(source: string) -> boolean {
    return zigast_match_literal_word(source, "union")
}
function zigast_parseKEYWORD_unreachable(source: string) -> boolean {
    return zigast_match_literal_word(source, "unreachable")
}
function zigast_parseKEYWORD_var(source: string) -> boolean {
    return zigast_match_literal_word(source, "var")
}
function zigast_parseKEYWORD_volatile(source: string) -> boolean {
    return zigast_match_literal_word(source, "volatile")
}
function zigast_parseKEYWORD_while(source: string) -> boolean {
    return zigast_match_literal_word(source, "while")
}
function zigast_parseLARROW(source: string) -> boolean {
    return zigast_match_literal(source, "<")
}
function zigast_parseLARROW2(source: string) -> boolean {
    return zigast_match_literal(source, "<<")
}
function zigast_parseLARROW2EQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "<<=")
}
function zigast_parseLARROW2PIPE(source: string) -> boolean {
    return zigast_match_literal(source, "<<|")
}
function zigast_parseLARROW2PIPEEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "<<|=")
}
function zigast_parseLARROWEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "<=")
}
function zigast_parseLBRACE(source: string) -> boolean {
    return zigast_token_position_tag(source, "l_brace")
}
function zigast_parseLBRACKET(source: string) -> boolean {
    return zigast_token_position_tag(source, "l_bracket")
}
function zigast_parseLETTERC(source: string) -> boolean {
    return zigast_match_literal(source, "c")
}
function zigast_parseLPAREN(source: string) -> boolean {
    return zigast_token_position_tag(source, "l_paren")
}
function zigast_parseMINUS(source: string) -> boolean {
    return zigast_match_literal(source, "-")
}
function zigast_parseMINUSEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "-=")
}
function zigast_parseMINUSPERCENT(source: string) -> boolean {
    return zigast_match_literal(source, "-%")
}
function zigast_parseMINUSPERCENTEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "-%=")
}
function zigast_parseMINUSPIPE(source: string) -> boolean {
    return zigast_match_literal(source, "-|")
}
function zigast_parseMINUSPIPEEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "-|=")
}
function zigast_parseMINUSRARROW(source: string) -> boolean {
    return zigast_match_literal(source, "->")
}
function zigast_parseNUMBERLITERAL(source: string) -> boolean {
    return zigast_token_position_tag(source, "number_literal")
}
function zigast_parsePERCENT(source: string) -> boolean {
    return zigast_match_literal(source, "%")
}
function zigast_parsePERCENTEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "%=")
}
function zigast_parsePIPE(source: string) -> boolean {
    return zigast_match_literal(source, "|")
}
function zigast_parsePIPE2(source: string) -> boolean {
    return zigast_match_literal(source, "||")
}
function zigast_parsePIPEEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "|=")
}
function zigast_parsePLUS(source: string) -> boolean {
    return zigast_match_literal(source, "+")
}
function zigast_parsePLUS2(source: string) -> boolean {
    return zigast_match_literal(source, "++")
}
function zigast_parsePLUSEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "+=")
}
function zigast_parsePLUSPERCENT(source: string) -> boolean {
    return zigast_match_literal(source, "+%")
}
function zigast_parsePLUSPERCENTEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "+%=")
}
function zigast_parsePLUSPIPE(source: string) -> boolean {
    return zigast_match_literal(source, "+|")
}
function zigast_parsePLUSPIPEEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "+|=")
}
function zigast_parseQUESTIONMARK(source: string) -> boolean {
    return zigast_token_position_tag(source, "question_mark")
}
function zigast_parseRARROW(source: string) -> boolean {
    return zigast_match_literal(source, ">")
}
function zigast_parseRARROW2(source: string) -> boolean {
    return zigast_match_literal(source, ">>")
}
function zigast_parseRARROW2EQUAL(source: string) -> boolean {
    return zigast_match_literal(source, ">>=")
}
function zigast_parseRARROWEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, ">=")
}
function zigast_parseRBRACE(source: string) -> boolean {
    return zigast_token_position_tag(source, "r_brace")
}
function zigast_parseRBRACKET(source: string) -> boolean {
    return zigast_token_position_tag(source, "r_bracket")
}
function zigast_parseRPAREN(source: string) -> boolean {
    return zigast_token_position_tag(source, "r_paren")
}
function zigast_parseSEMICOLON(source: string) -> boolean {
    return zigast_token_position_tag(source, "semicolon")
}
function zigast_parseSLASH(source: string) -> boolean {
    return zigast_match_literal(source, "/")
}
function zigast_parseSLASHEQUAL(source: string) -> boolean {
    return zigast_match_literal(source, "/=")
}
function zigast_parseSTRINGLITERAL(source: string) -> boolean {
    return zigast_token_position_tag(source, "string_literal")
}
function zigast_parseSTRINGLITERALSINGLE(source: string) -> boolean {
    return zigast_token_position_tag(source, "string_literal")
}
function zigast_parseTILDE(source: string) -> boolean {
    return zigast_token_position_tag(source, "tilde")
}
function zigast_parsebyte_order_mark(source: string) -> boolean {
    return zigast_starts_bom(source)
}
function zigast_parsechar_char(source: string) -> boolean {
    return zigast_parse_char_char_impl(source)
}
function zigast_parsecontainer_doc_comment(source: string) -> boolean {
    return zigast_parse_container_doc_comment_impl(source)
}
function zigast_parsedigit(source: string) -> boolean {
    return zigast_parse_digit_impl(source)
}
function zigast_parsedigit_float(source: string) -> boolean {
    return zigast_parse_digit_float_impl(source)
}
function zigast_parsedigit_int(source: string) -> boolean {
    return zigast_parse_digit_int_impl(source)
}
function zigast_parsedoc_comment(source: string) -> boolean {
    return zigast_parse_doc_comment_impl(source)
}
function zigast_parseend_of_word(source: string) -> boolean {
    return zigast_parse_end_of_word_impl(source)
}
function zigast_parseeof(source: string) -> boolean {
    return zigast_parse_eof_impl(source)
}
function zigast_parsekeyword(source: string) -> boolean {
    return zigast_parse_keyword_impl(source)
}
function zigast_parseline_comment(source: string) -> boolean {
    return zigast_parse_line_comment_impl(source)
}
function zigast_parseline_string(source: string) -> boolean {
    return zigast_parse_line_string_impl(source)
}
function zigast_parsemultibyte_utf8(source: string) -> boolean {
    return zigast_parse_multibyte_utf8_impl(source)
}
function zigast_parsenewline(source: string) -> boolean {
    return zigast_parse_newline_impl(source)
}
function zigast_parsenon_control_ascii(source: string) -> boolean {
    return zigast_parse_non_control_ascii_impl(source)
}
function zigast_parsenon_control_utf8(source: string) -> boolean {
    return zigast_parse_non_control_utf8_impl(source)
}
function zigast_parseox80_ox8F(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 128, 143)
}
function zigast_parseox80_ox9F(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 128, 159)
}
function zigast_parseox80_oxBF(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 128, 191)
}
function zigast_parseox90_0xBF(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 144, 191)
}
function zigast_parseoxA0_oxBF(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 160, 191)
}
function zigast_parseoxC2_oxDF(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 194, 223)
}
function zigast_parseoxE0(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 224, 224)
}
function zigast_parseoxE1_oxEC(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 225, 236)
}
function zigast_parseoxED(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 237, 237)
}
function zigast_parseoxEE_oxEF(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 238, 239)
}
function zigast_parseoxF0(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 240, 240)
}
function zigast_parseoxF1_oxF3(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 241, 243)
}
function zigast_parseoxF4(source: string) -> boolean {
    return zigast_parse_utf8_range(source, 244, 244)
}
function zigast_parseskip_require_newline(source: string) -> boolean {
    return zigast_parse_skip_require_newline_impl(source)
}
function zigast_parsesof(source: string) -> boolean {
    return zigast_parse_sof_impl(source)
}
function zigast_parsestring(source: string) -> boolean {
    return zigast_parse_string_impl(source)
}
function zigast_parsestring_char(source: string) -> boolean {
    return zigast_parse_string_char_impl(source)
}

function zigast_render(tree: ZigAst) -> string { return tree.source }
function zigast_render_alloc(tree: ZigAst) -> string { return tree.source }
