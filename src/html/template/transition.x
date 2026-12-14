// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/transition.go
module template

import bytes
import strings

// transition_func is the array of context transition functions for text nodes.
// A transition function takes a context and template text input, and returns
// the updated context and the number of bytes consumed from the front of the
// input.
let transition_func: [(Context, [byte]) -> (Context, integer); 30] = [
    t_text, t_tag, t_attr_name, t_after_name, t_before_value, t_html_cmt, t_special_tag_end,
    t_attr, t_url, t_url, t_js, t_js_delimited, t_js_delimited, t_js_tmpl, t_js_delimited,
    t_block_cmt, t_line_cmt, t_line_cmt, t_line_cmt, t_css, t_css_str, t_css_str, t_css_str,
    t_css_str, t_css_str, t_block_cmt, t_line_cmt, t_error, t_meta_content, t_meta_content_url
]

let comment_start = "<!--" as [byte]

let comment_end = "-->" as [byte]

// t_text is the context transition function for the text state.
function t_text(c: Context, s: [byte]) -> (Context, integer) {
    let mutable k = 0
    loop {
        let mutable i = k + bytes::index_byte(s[k..], '<')
        if i < k or i + 1 == s.length() {
            return (c, s.length())
        } else if i + 4 <= s.length() and bytes::equal(comment_start, s[i..<i + 4]) {
            return (Context { state: STATE_HTML_CMT }, i + 4)
        }
        i += 1
        let mutable end = false
        if s[i] == '/' {
            if i + 1 == s.length() {
                return (c, s.length())
            }
            (end, i) = (true, i + 1)
        }
        let (j, mutable e) = eat_tag_name(s, i)
        if j != i {
            if end {
                e = ELEMENT_NONE
            }
            return (Context { state: STATE_TAG, element: e }, j)
        }
        k = j
    }
}

let element_content_type: [State; 6] = [STATE_TEXT, STATE_JS, STATE_CSS, STATE_RCDATA, STATE_RCDATA, STATE_TEXT]

// t_tag is the context transition function for the tag state.
function t_tag(c: Context, s: [byte]) -> (Context, integer) {
    let i = eat_white_space(s, 0)
    if i == s.length() {
        return (c, s.length())
    }
    if s[i] == '>' {
        if c.element == ELEMENT_META {
            return (Context { state: STATE_TEXT, element: ELEMENT_NONE }, i + 1)
        }
        return (Context { state: element_content_type[c.element], element: c.element }, i + 1)
    }
    let (j, err) = eat_attr_name(s, i)
    if err != nil {
        return (Context { state: STATE_ERROR, err: err }, s.length())
    }
    let mutable state = STATE_TAG
    let mutable attr = ATTR_NONE
    if i == j {
        return (Context { state: STATE_ERROR, err: errorf(ERR_BAD_HTML, nil, 0, "expected space, attr name, or end of tag, but got %q", s[i..]) }, s.length())
    }
    let attr_name = strings::to_lower(s[i..<j] as string)
    if c.element == ELEMENT_SCRIPT and attr_name == "type" {
        attr = ATTR_SCRIPT_TYPE
    } else if c.element == ELEMENT_META and attr_name == "content" {
        attr = ATTR_META_CONTENT
    } else {
        when attr_type(attr_name) is {
            CONTENT_TYPE_URL => {
                attr = ATTR_URL
            }
            CONTENT_TYPE_CSS => {
                attr = ATTR_STYLE
            }
            CONTENT_TYPE_JS => {
                attr = ATTR_SCRIPT
            }
            CONTENT_TYPE_SRCSET => {
                attr = ATTR_SRCSET
            }
        }
    }
    if j == s.length() {
        state = STATE_ATTR_NAME
    } else {
        state = STATE_AFTER_NAME
    }
    return (Context { state: state, element: c.element, attr: attr }, j)
}

// t_attr_name is the context transition function for stateAttrName.
function t_attr_name(mutable c: Context, s: [byte]) -> (Context, integer) {
    let (i, err) = eat_attr_name(s, 0)
    if err != nil {
        return (Context { state: STATE_ERROR, err: err }, s.length())
    } else if i != s.length() {
        c.state = STATE_AFTER_NAME
    }
    return (c, i)
}

// t_after_name is the context transition function for stateAfterName.
function t_after_name(mutable c: Context, s: [byte]) -> (Context, integer) {
    let i = eat_white_space(s, 0)
    if i == s.length() {
        return (c, s.length())
    } else if s[i] != '=' {
        c.state = STATE_TAG
        return (c, i)
    }
    c.state = STATE_BEFORE_VALUE
    return (c, i + 1)
}

let attr_start_states: [State; 7] = [STATE_ATTR, STATE_JS, STATE_ATTR, STATE_CSS, STATE_URL, STATE_SRCSET, STATE_META_CONTENT]

// t_before_value is the context transition function for stateBeforeValue.
function t_before_value(mutable c: Context, s: [byte]) -> (Context, integer) {
    let mutable i = eat_white_space(s, 0)
    if i == s.length() {
        return (c, s.length())
    }
    let mutable delim = DELIM_SPACE_OR_TAG_END
    when s[i] is {
        '\'' => {
            (delim, i) = (DELIM_SINGLE_QUOTE, i + 1)
        }
        '"' => {
            (delim, i) = (DELIM_DOUBLE_QUOTE, i + 1)
        }
    }
    (c.state, c.delim) = (attr_start_states[c.attr], delim)
    return (c, i)
}

// t_html_cmt is the context transition function for stateHTMLCmt.
function t_html_cmt(c: Context, s: [byte]) -> (Context, integer) {
    {
        let i = bytes::index(s, comment_end)
        if i != -1 {
            return (Context {}, i + 3)
        }
    }
    return (c, s.length())
}

// special_tag_end_markers maps element types to the character sequence that
// case-insensitively signals the end of the special tag body.
let special_tag_end_markers: [[byte]; 6] = [nil, "script" as [byte], "style" as [byte], "textarea" as [byte], "title" as [byte], "" as [byte]]

let special_tag_end_prefix = "</" as [byte]

let tag_end_separators = "> \t\n\f/" as [byte]

// t_special_tag_end is the context transition function for raw text and RCDATA
// element states.
function t_special_tag_end(c: Context, s: [byte]) -> (Context, integer) {
    if c.element != ELEMENT_NONE {
        if c.element == ELEMENT_SCRIPT and (is_in_script_literal(c.state) or is_comment(c.state)) {
            return (c, s.length())
        }
        {
            let i = index_tag_end(s, special_tag_end_markers[c.element])
            if i != -1 {
                return (Context {}, i)
            }
        }
    }
    return (c, s.length())
}

// index_tag_end finds the index of a special tag end in a case insensitive way, or returns -1
function index_tag_end(mutable s: [byte], tag: [byte]) -> integer {
    let mutable res = 0
    let plen = special_tag_end_prefix.length()
    while s.length() > 0 {
        let i = bytes::index(s, special_tag_end_prefix)
        if i == -1 {
            return i
        }
        s = s[i + plen..]
        if tag.length() <= s.length() and bytes::equal_fold(tag, s[..<tag.length()]) {
            s = s[tag.length()..]
            if s.length() > 0 and bytes::index_byte(tag_end_separators, s[0]) != -1 {
                return res + i
            }
            res += tag.length()
        }
        res += i + plen
    }
    return -1
}

// t_attr is the context transition function for the attribute state.
function t_attr(c: Context, s: [byte]) -> (Context, integer) {
    return (c, s.length())
}

// t_url is the context transition function for the URL state.
function t_url(mutable c: Context, s: [byte]) -> (Context, integer) {
    if bytes::contains_any(s, "#?") {
        c.url_part = URL_PART_QUERY_OR_FRAG
    } else if s.length() != eat_white_space(s, 0) and c.url_part == URL_PART_NONE {
        c.url_part = URL_PART_PRE_QUERY
    }
    return (c, s.length())
}

// t_js is the context transition function for the JS state.
function t_js(mutable c: Context, s: [byte]) -> (Context, integer) {
    let mutable i = bytes::index_any(s, "\"`'/{}<-#")
    if i == -1 {
        c.js_ctx = next_js_ctx(s, c.js_ctx)
        return (c, s.length())
    }
    c.js_ctx = next_js_ctx(s[..<i], c.js_ctx)
    when s[i] is {
        '"' => {
            (c.state, c.js_ctx) = (STATE_JS_DQ_STR, JS_CTX_REGEXP)
        }
        '\'' => {
            (c.state, c.js_ctx) = (STATE_JS_SQ_STR, JS_CTX_REGEXP)
        }
        '`' => {
            (c.state, c.js_ctx) = (STATE_JS_TMPL_LIT, JS_CTX_REGEXP)
        }
        '/' => {
            when {
                i + 1 < s.length() and s[i + 1] == '/' => {
                    (c.state, i) = (STATE_JS_LINE_CMT, i + 1)
                }
                i + 1 < s.length() and s[i + 1] == '*' => {
                    (c.state, i) = (STATE_JS_BLOCK_CMT, i + 1)
                }
                c.js_ctx == JS_CTX_REGEXP => {
                    c.state = STATE_JS_REGEXP
                }
                c.js_ctx == JS_CTX_DIV_OP => {
                    c.js_ctx = JS_CTX_REGEXP
                }
                _ => {
                    return (Context { state: STATE_ERROR, err: errorf(ERR_SLASH_AMBIG, nil, 0, "'/' could start a division or regexp: %.32q", s[i..]) }, s.length())
                }
            }
        }
        '<' => {
            if i + 3 < s.length() and bytes::equal(comment_start, s[i..<i + 4]) {
                (c.state, i) = (STATE_JSHTML_OPEN_CMT, i + 3)
            }
        }
        '-' => {
            if i + 2 < s.length() and bytes::equal(comment_end, s[i..<i + 3]) {
                (c.state, i) = (STATE_JSHTML_CLOSE_CMT, i + 2)
            }
        }
        '#' => {
            if i + 1 < s.length() and s[i + 1] == '!' {
                (c.state, i) = (STATE_JS_LINE_CMT, i + 1)
                break
            }
            while i + 1 < s.length() and is_js_ident_part(s[i + 1] as character) {
                i += 1
            }
            c.js_ctx = JS_CTX_DIV_OP
        }
        '{' => {
            if c.js_brace_depth.length() == 0 {
                c.js_ctx = next_js_ctx(s[i..<i + 1], c.js_ctx)
                return (c, i + 1)
            }
            c.js_brace_depth[c.js_brace_depth.length() - 1] += 1
            c.js_ctx = next_js_ctx(s[i..<i + 1], c.js_ctx)
        }
        '}' => {
            if c.js_brace_depth.length() == 0 {
                c.js_ctx = next_js_ctx(s[i..<i + 1], c.js_ctx)
                return (c, i + 1)
            }
            c.js_brace_depth[c.js_brace_depth.length() - 1] -= 1
            if c.js_brace_depth[c.js_brace_depth.length() - 1] >= 0 {
                c.js_ctx = next_js_ctx(s[i..<i + 1], c.js_ctx)
                return (c, i + 1)
            }
            c.js_brace_depth = c.js_brace_depth[..<c.js_brace_depth.length() - 1]
            c.state = STATE_JS_TMPL_LIT
        }
        _ => {
            panic("unreachable")
        }
    }
    return (c, i + 1)
}

function t_js_tmpl(mutable c: Context, s: [byte]) -> (Context, integer) {
    let mutable k: integer = 0
    loop {
        let mutable i = k + bytes::index_any(s[k..], "`\\$")
        if i < k {
            break
        }
        when s[i] is {
            '\\' => {
                i += 1
                if i == s.length() {
                    return (Context { state: STATE_ERROR, err: errorf(ERR_PARTIAL_ESCAPE, nil, 0, "unfinished escape sequence in JS string: %q", s) }, s.length())
                }
            }
            '$' => {
                if s.length() >= i + 2 and s[i + 1] == '{' {
                    c.js_brace_depth = c.js_brace_depth.appending(0)
                    (c.state, c.js_ctx) = (STATE_JS, JS_CTX_REGEXP)
                    return (c, i + 2)
                }
            }
            '`' => {
                c.state = STATE_JS
                return (c, i + 1)
            }
        }
        k = i + 1
    }
    return (c, s.length())
}

// t_js_delimited is the context transition function for the JS string and regexp
// states.
function t_js_delimited(mutable c: Context, s: [byte]) -> (Context, integer) {
    let mutable specials = "\\\""
    when c.state is {
        STATE_JS_SQ_STR => {
            specials = "\\'"
        }
        STATE_JS_REGEXP => {
            specials = "\\/[]"
        }
    }
    let mutable k = 0
    let mutable in_charset = false
    loop {
        let mutable i = k + bytes::index_any(s[k..], specials)
        if i < k {
            break
        }
        when s[i] is {
            '\\' => {
                i += 1
                if i == s.length() {
                    return (Context { state: STATE_ERROR, err: errorf(ERR_PARTIAL_ESCAPE, nil, 0, "unfinished escape sequence in JS string: %q", s) }, s.length())
                }
            }
            '[' => {
                in_charset = true
            }
            ']' => {
                in_charset = false
            }
            '/' => {
                if i > 0 and i + 7 <= s.length() and bytes::equal_fold(s[i - 1..<i + 7], "</script" as [byte]) {
                    i += 1
                } else if not in_charset {
                    (c.state, c.js_ctx) = (STATE_JS, JS_CTX_DIV_OP)
                    return (c, i + 1)
                }
            }
            _ => {
                if not in_charset {
                    (c.state, c.js_ctx) = (STATE_JS, JS_CTX_DIV_OP)
                    return (c, i + 1)
                }
            }
        }
        k = i + 1
    }
    if in_charset {
        return (Context { state: STATE_ERROR, err: errorf(ERR_PARTIAL_CHARSET, nil, 0, "unfinished JS regexp charset: %q", s) }, s.length())
    }
    return (c, s.length())
}

let block_comment_end = "*/" as [byte]

// t_block_cmt is the context transition function for /*comment*/ states.
function t_block_cmt(mutable c: Context, s: [byte]) -> (Context, integer) {
    let i = bytes::index(s, block_comment_end)
    if i == -1 {
        return (c, s.length())
    }
    when c.state is {
        STATE_JS_BLOCK_CMT => {
            c.state = STATE_JS
        }
        STATE_CSS_BLOCK_CMT => {
            c.state = STATE_CSS
        }
        _ => {
            panic(c.state.string())
        }
    }
    return (c, i + 2)
}

// t_line_cmt is the context transition function for //comment states, and the JS HTML-like comment state.
function t_line_cmt(mutable c: Context, s: [byte]) -> (Context, integer) {
    let mutable line_terminators: string = ""
    let mutable end_state: State = 0
    when c.state is {
        STATE_JS_LINE_CMT | STATE_JSHTML_OPEN_CMT | STATE_JSHTML_CLOSE_CMT => {
            (line_terminators, end_state) = ("\n\r\u2028\u2029", STATE_JS)
        }
        STATE_CSS_LINE_CMT => {
            (line_terminators, end_state) = ("\n\f\r", STATE_CSS)
        }
        _ => {
            panic(c.state.string())
        }
    }
    let i = bytes::index_any(s, line_terminators)
    if i == -1 {
        return (c, s.length())
    }
    c.state = end_state
    return (c, i)
}

// t_css is the context transition function for the CSS state.
function t_css(mutable c: Context, s: [byte]) -> (Context, integer) {
    let mutable k = 0
    loop {
        let i = k + bytes::index_any(s[k..], "(\"'/")
        if i < k {
            return (c, s.length())
        }
        when s[i] is {
            '(' => {
                let p = bytes::trim_right(s[..<i], "\t\n\f\r ")
                if ends_with_css_keyword(p, "url") {
                    let mutable j = s.length() - bytes::trim_left(s[i + 1..], "\t\n\f\r ").length()
                    when {
                        j != s.length() and s[j] == '"' => {
                            (c.state, j) = (STATE_CSS_DQ_URL, j + 1)
                        }
                        j != s.length() and s[j] == '\'' => {
                            (c.state, j) = (STATE_CSS_SQ_URL, j + 1)
                        }
                        _ => {
                            c.state = STATE_CSSURL
                        }
                    }
                    return (c, j)
                }
            }
            '/' => {
                if i + 1 < s.length() {
                    when s[i + 1] is {
                        '/' => {
                            c.state = STATE_CSS_LINE_CMT
                            return (c, i + 2)
                        }
                        '*' => {
                            c.state = STATE_CSS_BLOCK_CMT
                            return (c, i + 2)
                        }
                    }
                }
            }
            '"' => {
                c.state = STATE_CSS_DQ_STR
                return (c, i + 1)
            }
            '\'' => {
                c.state = STATE_CSS_SQ_STR
                return (c, i + 1)
            }
        }
        k = i + 1
    }
}

// t_css_str is the context transition function for the CSS string and URL states.
function t_css_str(mutable c: Context, s: [byte]) -> (Context, integer) {
    let mutable end_and_esc: string = ""
    when c.state is {
        STATE_CSS_DQ_STR | STATE_CSS_DQ_URL => {
            end_and_esc = "\\\""
        }
        STATE_CSS_SQ_STR | STATE_CSS_SQ_URL => {
            end_and_esc = "\\'"
        }
        STATE_CSSURL => {
            end_and_esc = "\\\t\n\f\r )"
        }
        _ => {
            panic(c.state.string())
        }
    }
    let mutable k = 0
    loop {
        let mutable i = k + bytes::index_any(s[k..], end_and_esc)
        if i < k {
            let (c, nread) = t_url(c, decode_css(s[k..]))
            return (c, k + nread)
        }
        if s[i] == '\\' {
            i += 1
            if i == s.length() {
                return (Context { state: STATE_ERROR, err: errorf(ERR_PARTIAL_ESCAPE, nil, 0, "unfinished escape sequence in CSS string: %q", s) }, s.length())
            }
        } else {
            c.state = STATE_CSS
            return (c, i + 1)
        }
        (c, _) = t_url(c, decode_css(s[..<i + 1]))
        k = i + 1
    }
}

// t_error is the context transition function for the error state.
function t_error(c: Context, s: [byte]) -> (Context, integer) {
    return (c, s.length())
}

// t_meta_content is the context transition function for the meta content attribute state.
function t_meta_content(mutable c: Context, s: [byte]) -> (Context, integer) {
    for i in 0..<s.length() {
        if i + 3 <= s.length() - 1 and bytes::equal_fold(s[i..<i + 3], "url" as [byte]) {
            {
                let j = eat_white_space(s, i + 3)
                if j < s.length() and s[j] == '=' {
                    c.state = STATE_META_CONTENT_URL
                    return (c, j + 1)
                }
            }
        }
    }
    return (c, s.length())
}

// t_meta_content_url is the context transition function for the "url=" part of a meta content attribute state.
function t_meta_content_url(mutable c: Context, s: [byte]) -> (Context, integer) {
    for i in 0..<s.length() {
        if s[i] == ';' {
            c.state = STATE_META_CONTENT
            return (c, i + 1)
        }
    }
    return (c, s.length())
}

// eat_attr_name returns the largest j such that s[i:j] is an attribute name.
// It returns an error if s[i:] does not look like it begins with an
// attribute name, such as encountering a quote mark without a preceding
// equals sign.
function eat_attr_name(s: [byte], i: integer) -> (integer, &ErrorValue) {
    {
        let mutable j = i
        while j < s.length() {
            when s[j] is {
                ' ' | '\t' | '\n' | '\f' | '\r' | '=' | '>' => {
                    return (j, nil)
                }
                '\'' | '"' | '<' => {
                    return (-1, errorf(ERR_BAD_HTML, nil, 0, "%q in attribute name: %.32q", s[j..<j + 1], s))
                }
                _ => {
                }
            }
            j += 1
        }
    }
    return (s.length(), nil)
}

let element_name_map = {
    "script": ELEMENT_SCRIPT,
    "style": ELEMENT_STYLE,
    "textarea": ELEMENT_TEXTAREA,
    "title": ELEMENT_TITLE,
    "meta": ELEMENT_META,
}

// ascii_alpha reports whether c is an ASCII letter.
function ascii_alpha(c: byte) -> boolean {
    return ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z')
}

// ascii_alpha_num reports whether c is an ASCII letter or digit.
function ascii_alpha_num(c: byte) -> boolean {
    return ascii_alpha(c) or ('0' <= c and c <= '9')
}

// eat_tag_name returns the largest j such that s[i:j] is a tag name and the tag type.
function eat_tag_name(s: [byte], i: integer) -> (integer, Element) {
    if i == s.length() or not ascii_alpha(s[i]) {
        return (i, ELEMENT_NONE)
    }
    let mutable j = i + 1
    while j < s.length() {
        let x = s[j]
        if ascii_alpha_num(x) {
            j += 1
            continue
        }
        if (x == ':' or x == '-') and j + 1 < s.length() and ascii_alpha_num(s[j + 1]) {
            j += 2
            continue
        }
        break
    }
    return (j, element_name_map[strings::to_lower(s[i..<j] as string)])
}

// eat_white_space returns the largest j such that s[i:j] is white space.
function eat_white_space(s: [byte], i: integer) -> integer {
    {
        let mutable j = i
        while j < s.length() {
            when s[j] is {
                ' ' | '\t' | '\n' | '\f' | '\r' => {
                }
                _ => {
                    return j
                }
            }
            j += 1
        }
    }
    return s.length()
}
