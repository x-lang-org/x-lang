// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/html/template/js.x
module template

import bytes
import encoding.json
import fmt
import reflect
import regexp
import strings
import unicode.utf8

// JS_WHITESPACE contains all of the JS whitespace characters, as defined
// by the \s character class.
// See https://developer.mozilla.org/en-US/docs/Web/JavaScript/Guide/Regular_expressions/Character_classes.
const JS_WHITESPACE = "\f\n\r\t\v\u0020\u00a0\u1680\u2000\u2001\u2002\u2003\u2004\u2005\u2006\u2007\u2008\u2009\u200a\u2028\u2029\u202f\u205f\u3000\ufeff"

// next_js_ctx returns the context that determines whether a slash after the
// given run of tokens starts a regular expression instead of a division
// operator: / or /=.
// This assumes that the token run does not include any string tokens, comment
// tokens, regular expression literal tokens, or division operators.
// This fails on some valid but nonsensical JavaScript programs like
// "x = ++/foo/i" which is quite different than "x++/foo/i", but is not known to
// fail on any known useful programs. It is based on the draft
// JavaScript 2.0 lexical grammar and requires one token of lookbehind:
// https://www.mozilla.org/js/language/js20-2000-07/rationale/syntax.html
function next_js_ctx(mutable s: [byte], preceding: JsCtx) -> JsCtx {
    s = bytes::trim_right(s, JS_WHITESPACE)
    if s.length() == 0 {
        return preceding
    }
    {
        let c = s[s.length() - 1]
        let n = s.length()
        when c is {
            '+' | '-' => {
                let mutable start = n - 1
                while start > 0 and s[start - 1] == c {
                    start -= 1
                }
                if (n - start) & 1 == 1 {
                    return JS_CTX_REGEXP
                }
                return JS_CTX_DIV_OP
            }
            '.' => {
                if n != 1 and '0' <= s[n - 2] and s[n - 2] <= '9' {
                    return JS_CTX_DIV_OP
                }
                return JS_CTX_REGEXP
            }
            ',' | '<' | '>' | '=' | '*' | '%' | '&' | '|' | '^' | '?' => {
                return JS_CTX_REGEXP
            }
            '!' | '~' => {
                return JS_CTX_REGEXP
            }
            '(' | '[' => {
                return JS_CTX_REGEXP
            }
            ':' | ';' | '{' => {
                return JS_CTX_REGEXP
            }
            '}' => {
                return JS_CTX_REGEXP
            }
            _ => {
                let mutable j = n
                while j > 0 and is_js_ident_part(s[j - 1] as character) {
                    j -= 1
                }
                if regexp_preceder_keywords[s[j..] as string] and not bytes::has_suffix(bytes::trim_right(s[..<j], JS_WHITESPACE), "." as [byte]) {
                    return JS_CTX_REGEXP
                }
            }
        }
    }
    return JS_CTX_DIV_OP
}

// regexp_preceder_keywords is a set of JS keywords that can precede a regular
// expression in JS source. It deliberately treats the context-sensitive
// keyword yield as a keyword.
let regexp_preceder_keywords: {string: boolean} = {
    "break": true,
    "case": true,
    "continue": true,
    "delete": true,
    "do": true,
    "else": true,
    "finally": true,
    "in": true,
    "instanceof": true,
    "return": true,
    "throw": true,
    "try": true,
    "typeof": true,
    "void": true,
    "yield": true,
}

let json_marshal_type = reflect::type_for<json::Marshaler>()

// indirect_to_json_marshaler returns the value, after dereferencing as many times
// as necessary to reach the base type (or nil) or an implementation of json.Marshal.
function indirect_to_json_marshaler(a: any) -> any {
    if a == nil {
        return nil
    }
    let mutable v = reflect::value_of(a)
    while not v.type().implements(json_marshal_type) and v.kind() == reflect::POINTER and not v.is_nil() {
        v = v.elem()
    }
    return v.interface()
}

let mutable script_tag_re = regexp::must_compile("(?i)<(/?)script")

// js_val_escaper escapes its inputs to a JS Expression (section 11.14) that has
// neither side-effects nor free variables outside (NaN, Infinity).
function js_val_escaper(mutable args: [any]...) -> string {
    let mutable a: any = nil
    if args.length() == 1 {
        a = indirect_to_json_marshaler(args[0])
        when a is {
            JS as t => {
                return t as string
            }
            JSStr as t => {
                return "\"" + (t as string) + "\""
            }
            json::Marshaler => {
            }
            fmt::Stringer as t => {
                a = t.string()
            }
        }
    } else {
        for (i, arg) in args {
            args[i] = indirect_to_json_marshaler(arg)
        }
        a = fmt::sprint(args...)
    }
    let (b, err) = json::marshal(a)
    if err != nil {
        let mutable err_str = err.error()
        err_str = script_tag_re.replace_all(err_str as [byte], "\\x3C${1}script" as [byte]) as string
        err_str = strings::replace_all(err_str, "*/", "* /")
        err_str = strings::replace_all(err_str, "<!--", "\\x3C!--")
        return fmt::sprintf(" /* %s */null ", err_str)
    }
    if b.length() == 0 {
        return " null "
    }
    let (first, _) = utf8::decode_rune(b)
    let (last, _) = utf8::decode_last_rune(b)
    let mutable buf = strings::Builder {}
    let pad = is_js_ident_part(first) or is_js_ident_part(last)
    if pad {
        buf.write_byte(' ')
    }
    let mutable written = 0
    {
        let mutable i = 0
        while i < b.length() {
            let (rune_val, n) = utf8::decode_rune(b[i..])
            let mutable repl = ""
            if rune_val == 0x2028 {
                repl = "\\u2028"
            } else if rune_val == 0x2029 {
                repl = "\\u2029"
            }
            if repl != "" {
                buf.write(b[written..<i])
                buf.write_string(repl)
                written = i + n
            }
            i += n
        }
    }
    if buf.len() != 0 {
        buf.write(b[written..])
        if pad {
            buf.write_byte(' ')
        }
        return buf.string()
    }
    return b as string
}

// js_str_escaper produces a string that can be included between quotes in
// JavaScript source, in JavaScript embedded in an HTML5 <script> element,
// or in an HTML5 event handler attribute such as onclick.
function js_str_escaper(args: [any]...) -> string {
    let (s, t) = stringify(args...)
    if t == CONTENT_TYPE_JS_STR {
        return replace(s, js_str_norm_replacement_table)
    }
    return replace(s, js_str_replacement_table)
}

function js_tmpl_lit_escaper(args: [any]...) -> string {
    let (s, _) = stringify(args...)
    return replace(s, js_bq_str_replacement_table)
}

// js_regexp_escaper behaves like jsStrEscaper but escapes regular expression
// specials so the result is treated literally when included in a regular
// expression literal. /foo{{.X}}bar/ matches the string "foo" followed by
// the literal text of {{.X}} followed by the string "bar".
function js_regexp_escaper(args: [any]...) -> string {
    let (mutable s, _) = stringify(args...)
    s = replace(s, js_regexp_replacement_table)
    if s == "" {
        return "(?:)"
    }
    return s
}

// replace replaces each character r of s with replacementTable[r], provided that
// r < replacementTable.length(). If replacementTable[r] is the empty string then
// no replacement is made.
// It also replaces characters U+2028 and U+2029 with the raw strings `\u2028` and
// `\u2029`.
function replace(s: string, replacement_table: [string]) -> string {
    let mutable b = strings::Builder {}
    let mutable r = 0 as character
    let mutable w = 0
    let mutable written = 0
    {
        let mutable i = 0
        while i < s.length() {
            (r, w) = utf8::decode_rune_in_string(s[i..])
            let mutable repl: string = ""
            when {
                (r as integer) < low_unicode_replacement_table.length() => {
                    repl = low_unicode_replacement_table[r]
                }
                (r as integer) < replacement_table.length() and replacement_table[r] != "" => {
                    repl = replacement_table[r]
                }
                r == '\u2028' => {
                    repl = "\\u2028"
                }
                r == '\u2029' => {
                    repl = "\\u2029"
                }
                _ => {
                    i += w
                    continue
                }
            }
            if written == 0 {
                b.grow(s.length())
            }
            b.write_string(s[written..<i])
            b.write_string(repl)
            written = i + w
            i += w
        }
    }
    if written == 0 {
        return s
    }
    b.write_string(s[written..])
    return b.string()
}

let low_unicode_replacement_table = [
    "\\u0000", "\\u0001", "\\u0002", "\\u0003", "\\u0004", "\\u0005", "\\u0006", "\\u0007",
    "\\u0008", "\\t", "\\n", "\\u000b", "\\f", "\\r", "\\u000e", "\\u000f", "\\u0010",
    "\\u0011", "\\u0012", "\\u0013", "\\u0014", "\\u0015", "\\u0016", "\\u0017", "\\u0018",
    "\\u0019", "\\u001a", "\\u001b", "\\u001c", "\\u001d", "\\u001e", "\\u001f"
]

let js_str_replacement_table = [
    "\\u0000", "", "", "", "", "", "", "", "", "\\t", "\\n", "\\u000b", "\\f", "\\r", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "\\u0022", "", "",
    "", "\\u0026", "\\u0027", "", "", "", "\\u002b", "", "", "", "\\/", "", "", "", "", "", "",
    "", "", "", "", "", "", "\\u003c", "", "\\u003e", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "\\\\", "", "",
    "", "\\u0060"
]

// js_bq_str_replacement_table is like jsStrReplacementTable except it also contains
// the special characters for JS template literals: $, {, and }.
let js_bq_str_replacement_table = [
    "\\u0000", "", "", "", "", "", "", "", "", "\\t", "\\n", "\\u000b", "\\f", "\\r", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "\\u0022", "",
    "\\u0024", "", "\\u0026", "\\u0027", "", "", "", "\\u002b", "", "", "", "\\/", "", "", "",
    "", "", "", "", "", "", "", "", "", "\\u003c", "", "\\u003e", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "\\\\", "", "", "", "\\u0060", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "\\u007b", "", "\\u007d"
]

// js_str_norm_replacement_table is like jsStrReplacementTable but does not
// overencode existing escapes since this table has no entry for `\`.
let js_str_norm_replacement_table = [
    "\\u0000", "", "", "", "", "", "", "", "", "\\t", "\\n", "\\u000b", "\\f", "\\r", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "\\u0022", "", "",
    "", "\\u0026", "\\u0027", "", "", "", "\\u002b", "", "", "", "\\/", "", "", "", "", "", "",
    "", "", "", "", "", "", "\\u003c", "", "\\u003e", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "\\u0060"
]

let js_regexp_replacement_table = [
    "\\u0000", "", "", "", "", "", "", "", "", "\\t", "\\n", "\\u000b", "\\f", "\\r", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "\\u0022", "",
    "\\$", "", "\\u0026", "\\u0027", "\\(", "\\)", "\\*", "\\u002b", "", "\\-", "\\.", "\\/",
    "", "", "", "", "", "", "", "", "", "", "", "", "\\u003c", "", "\\u003e", "\\?", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "\\[", "\\\\", "\\]", "\\^", "", "", "", "", "", "", "", "", "", "", "", "", "",
    "", "", "", "", "", "", "", "", "", "", "", "", "", "", "", "\\{", "\\|", "\\}"
]

// is_js_ident_part reports whether the given character is a JS identifier part.
// It does not handle all the non-Latin letters, joiners, and combining marks,
// but it does handle every codepoint that can occur in a numeric literal or
// a keyword.
function is_js_ident_part(r: character) -> boolean {
    when {
        r == '$' => {
            return true
        }
        '0' <= r and r <= '9' => {
            return true
        }
        'A' <= r and r <= 'Z' => {
            return true
        }
        r == '_' => {
            return true
        }
        'a' <= r and r <= 'z' => {
            return true
        }
    }
    return false
}

// is_js_type reports whether the given MIME type should be considered JavaScript.
// It is used to determine whether a script tag with a type attribute is a javascript container.
function is_js_type(mutable mime_type: string) -> boolean {
    (mime_type, _, _) = strings::cut(mime_type, ";")
    mime_type = strings::to_lower(mime_type)
    mime_type = strings::trim_space(mime_type)
    when mime_type is {
        "" | "application/ecmascript" | "application/javascript" | "application/json" | "application/ld+json" | "application/x-ecmascript" | "application/x-javascript" | "module" | "text/ecmascript" | "text/javascript" | "text/javascript1.0" | "text/javascript1.1" | "text/javascript1.2" | "text/javascript1.3" | "text/javascript1.4" | "text/javascript1.5" | "text/jscript" | "text/livescript" | "text/x-ecmascript" | "text/x-javascript" => {
            return true
        }
        _ => {
            return false
        }
    }
}
