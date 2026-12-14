// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/context.go
module template

import fmt
import slices
import text.template.parse

// Context describes the state an HTML parser must be in when it reaches the
// portion of HTML produced by evaluating a particular template node.
// The zero value of type context is the start context for a template that
// produces an HTML fragment as defined at
// https://www.w3.org/TR/html5/syntax.html#the-end
// where the context element is null.
struct Context {
    state: State,
    delim: Delim,
    url_part: UrlPart,
    js_ctx: JsCtx,
    js_brace_depth: [integer],
    attr: Attr,
    element: Element,
    n: parse::Node,
    err: &ErrorValue,
}

export function (c: Context).string() -> string {
    let mutable err: Error = nil
    if c.err != nil {
        err = c.err
    }
    return fmt::sprintf("{%v %v %v %v %v %v %v %v}", c.state, c.delim, c.url_part, c.js_ctx, c.js_brace_depth, c.attr, c.element, err)
}

// Context.eq reports whether two contexts are equal.
function (c: Context).eq(d: Context) -> boolean {
    return c.state == d.state and c.delim == d.delim and c.url_part == d.url_part and c.js_ctx == d.js_ctx and slices::equal(c.js_brace_depth, d.js_brace_depth) and c.attr == d.attr and c.element == d.element and c.err == d.err
}

// Context.mangle produces an identifier that includes a suffix that distinguishes it
// from template names mangled with different contexts.
function (c: Context).mangle(template_name: string) -> string {
    if c.state == STATE_TEXT {
        return template_name
    }
    let mutable s = template_name + "$htmltemplate_" + c.state.string()
    if c.delim != DELIM_NONE {
        s += "_" + c.delim.string()
    }
    if c.url_part != URL_PART_NONE {
        s += "_" + c.url_part.string()
    }
    if c.js_ctx != JS_CTX_REGEXP {
        s += "_" + c.js_ctx.string()
    }
    if c.js_brace_depth != nil {
        s += fmt::sprintf("_jsBraceDepth(%v)", c.js_brace_depth)
    }
    if c.attr != ATTR_NONE {
        s += "_" + c.attr.string()
    }
    if c.element != ELEMENT_NONE {
        s += "_" + c.element.string()
    }
    return s
}

// Context.clone returns a copy of c with the same field values.
function (c: Context).clone() -> Context {
    let mutable clone = c
    clone.js_brace_depth = slices::clone(c.js_brace_depth)
    return clone
}

// State describes a high-level HTML parser state.
// It bounds the top of the element stack, and by extension the HTML insertion
// mode, but also contains state that does not correspond to anything in the
// HTML5 parsing algorithm because a single token production in the HTML
// grammar may contain embedded actions in a template. For instance, the quoted
// HTML attribute produced by
// <div title="Hello {{.World}}">
// is a single token in HTML's grammar but in a template spans several nodes.
type State = uint8

// STATE_TEXT is parsed character data. An HTML parser is in
// this state when its parse position is outside an HTML tag,
// directive, comment, and special element body.
const STATE_TEXT: State = 0

// STATE_TAG occurs before an HTML attribute or the end of a tag.
const STATE_TAG: State = 1

// STATE_ATTR_NAME occurs inside an attribute name.
// It occurs between the ^'s in ` ^name^ = value`.
const STATE_ATTR_NAME: State = 2

// STATE_AFTER_NAME occurs after an attr name has ended but before any
// equals sign. It occurs between the ^'s in ` name^ ^= value`.
const STATE_AFTER_NAME: State = 3

// STATE_BEFORE_VALUE occurs after the equals sign but before the value.
// It occurs between the ^'s in ` name =^ ^value`.
const STATE_BEFORE_VALUE: State = 4

// STATE_HTML_CMT occurs inside an <!-- HTML comment -->.
const STATE_HTML_CMT: State = 5

// STATE_RCDATA occurs inside an RCDATA element (<textarea> or <title>)
// as described at https://www.w3.org/TR/html5/syntax.html#elements-0
const STATE_RCDATA: State = 6

// STATE_ATTR occurs inside an HTML attribute whose content is text.
const STATE_ATTR: State = 7

// STATE_URL occurs inside an HTML attribute whose content is a URL.
const STATE_URL: State = 8

// STATE_SRCSET occurs inside an HTML srcset attribute.
const STATE_SRCSET: State = 9

// STATE_JS occurs inside an event handler or script element.
const STATE_JS: State = 10

// STATE_JS_DQ_STR occurs inside a JavaScript double quoted string.
const STATE_JS_DQ_STR: State = 11

// STATE_JS_SQ_STR occurs inside a JavaScript single quoted string.
const STATE_JS_SQ_STR: State = 12

// STATE_JS_TMPL_LIT occurs inside a JavaScript back quoted string.
const STATE_JS_TMPL_LIT: State = 13

// STATE_JS_REGEXP occurs inside a JavaScript regexp literal.
const STATE_JS_REGEXP: State = 14

// STATE_JS_BLOCK_CMT occurs inside a JavaScript /* block comment */.
const STATE_JS_BLOCK_CMT: State = 15

// STATE_JS_LINE_CMT occurs inside a JavaScript // line comment.
const STATE_JS_LINE_CMT: State = 16

// STATE_JSHTML_OPEN_CMT occurs inside a JavaScript <!-- HTML-like comment.
const STATE_JSHTML_OPEN_CMT: State = 17

// STATE_JSHTML_CLOSE_CMT occurs inside a JavaScript --> HTML-like comment.
const STATE_JSHTML_CLOSE_CMT: State = 18

// STATE_CSS occurs inside a <style> element or style attribute.
const STATE_CSS: State = 19

// STATE_CSS_DQ_STR occurs inside a CSS double quoted string.
const STATE_CSS_DQ_STR: State = 20

// STATE_CSS_SQ_STR occurs inside a CSS single quoted string.
const STATE_CSS_SQ_STR: State = 21

// STATE_CSS_DQ_URL occurs inside a CSS double quoted url("...").
const STATE_CSS_DQ_URL: State = 22

// STATE_CSS_SQ_URL occurs inside a CSS single quoted url('...').
const STATE_CSS_SQ_URL: State = 23

// STATE_CSSURL occurs inside a CSS unquoted url(...).
const STATE_CSSURL: State = 24

// STATE_CSS_BLOCK_CMT occurs inside a CSS /* block comment */.
const STATE_CSS_BLOCK_CMT: State = 25

// STATE_CSS_LINE_CMT occurs inside a CSS // line comment.
const STATE_CSS_LINE_CMT: State = 26

// STATE_ERROR is an infectious error state outside any valid
// HTML/CSS/JS construct.
const STATE_ERROR: State = 27

// STATE_META_CONTENT occurs inside a HTML meta element content attribute.
const STATE_META_CONTENT: State = 28

// STATE_META_CONTENT_URL occurs inside a "url=" tag in a HTML meta element content attribute.
const STATE_META_CONTENT_URL: State = 29

// STATE_DEAD marks unreachable code after a {{break}} or {{continue}}.
const STATE_DEAD: State = 30

// is_comment is true for any state that contains content meant for template
// authors & maintainers, not for end-users or machines.
function is_comment(s: State) -> boolean {
    when s is {
        STATE_HTML_CMT | STATE_JS_BLOCK_CMT | STATE_JS_LINE_CMT | STATE_JSHTML_OPEN_CMT | STATE_JSHTML_CLOSE_CMT | STATE_CSS_BLOCK_CMT | STATE_CSS_LINE_CMT => {
            return true
        }
    }
    return false
}

// is_in_tag return whether s occurs solely inside an HTML tag.
function is_in_tag(s: State) -> boolean {
    when s is {
        STATE_TAG | STATE_ATTR_NAME | STATE_AFTER_NAME | STATE_BEFORE_VALUE | STATE_ATTR => {
            return true
        }
    }
    return false
}

// is_in_script_literal returns true if s is one of the literal states within a
// <script> tag, and as such occurrences of "<!--", "<script", and "</script"
// need to be treated specially.
function is_in_script_literal(s: State) -> boolean {
    when s is {
        STATE_JS_DQ_STR | STATE_JS_SQ_STR | STATE_JS_TMPL_LIT | STATE_JS_REGEXP => {
            return true
        }
    }
    return false
}

// Delim is the delimiter that will end the current HTML attribute.
type Delim = uint8

// DELIM_NONE occurs outside any attribute.
const DELIM_NONE: Delim = 0

// DELIM_DOUBLE_QUOTE occurs when a double quote (") closes the attribute.
const DELIM_DOUBLE_QUOTE: Delim = 1

// DELIM_SINGLE_QUOTE occurs when a single quote (') closes the attribute.
const DELIM_SINGLE_QUOTE: Delim = 2

// DELIM_SPACE_OR_TAG_END occurs when a space or right angle bracket (>)
// closes the attribute.
const DELIM_SPACE_OR_TAG_END: Delim = 3

// UrlPart identifies a part in an RFC 3986 hierarchical URL to allow different
// encoding strategies.
type UrlPart = uint8

// URL_PART_NONE occurs when not in a URL, or possibly at the start:
// ^ in "^http://auth/path?k=v#frag".
const URL_PART_NONE: UrlPart = 0

// URL_PART_PRE_QUERY occurs in the scheme, authority, or path; between the
// ^s in "h^ttp://auth/path^?k=v#frag".
const URL_PART_PRE_QUERY: UrlPart = 1

// URL_PART_QUERY_OR_FRAG occurs in the query portion between the ^s in
// "http://auth/path?^k=v#frag^".
const URL_PART_QUERY_OR_FRAG: UrlPart = 2

// URL_PART_UNKNOWN occurs due to joining of contexts both before and
// after the query separator.
const URL_PART_UNKNOWN: UrlPart = 3

// JsCtx determines whether a '/' starts a regular expression literal or a
// division operator.
type JsCtx = uint8

// JS_CTX_REGEXP occurs where a '/' would start a regexp literal.
const JS_CTX_REGEXP: JsCtx = 0

// JS_CTX_DIV_OP occurs where a '/' would start a division operator.
const JS_CTX_DIV_OP: JsCtx = 1

// JS_CTX_UNKNOWN occurs where a '/' is ambiguous due to context joining.
const JS_CTX_UNKNOWN: JsCtx = 2

// Element identifies the HTML element when inside a start tag or special body.
// Certain HTML element (for example <script> and <style>) have bodies that are
// treated differently from stateText so the element type is necessary to
// transition into the correct context at the end of a tag and to identify the
// end delimiter for the body.
type Element = uint8

// ELEMENT_NONE occurs outside a special tag or special element body.
const ELEMENT_NONE: Element = 0

// ELEMENT_SCRIPT corresponds to the raw text <script> element
// with JS MIME type or no type attribute.
const ELEMENT_SCRIPT: Element = 1

// ELEMENT_STYLE corresponds to the raw text <style> element.
const ELEMENT_STYLE: Element = 2

// ELEMENT_TEXTAREA corresponds to the RCDATA <textarea> element.
const ELEMENT_TEXTAREA: Element = 3

// ELEMENT_TITLE corresponds to the RCDATA <title> element.
const ELEMENT_TITLE: Element = 4

// ELEMENT_META corresponds to the HTML <meta> element.
const ELEMENT_META: Element = 5

// Attr identifies the current HTML attribute when inside the attribute,
// that is, starting from stateAttrName until stateTag/stateText (exclusive).
type Attr = uint8

// ATTR_NONE corresponds to a normal attribute or no attribute.
const ATTR_NONE: Attr = 0

// ATTR_SCRIPT corresponds to an event handler attribute.
const ATTR_SCRIPT: Attr = 1

// ATTR_SCRIPT_TYPE corresponds to the type attribute in script HTML element
const ATTR_SCRIPT_TYPE: Attr = 2

// ATTR_STYLE corresponds to the style attribute whose value is CSS.
const ATTR_STYLE: Attr = 3

// ATTR_URL corresponds to an attribute whose value is a URL.
const ATTR_URL: Attr = 4

// ATTR_SRCSET corresponds to a srcset attribute.
const ATTR_SRCSET: Attr = 5

// ATTR_META_CONTENT corresponds to the content attribute in meta HTML element.
const ATTR_META_CONTENT: Attr = 6
