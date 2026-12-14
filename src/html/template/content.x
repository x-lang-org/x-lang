// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/content.go
module template

import fmt
import reflect

// CSS encapsulates known safe content that matches any of:
// 1. The CSS3 stylesheet production, such as `p { color: purple }`.
// 2. The CSS3 rule production, such as `a[href=~"https:"].foo#bar`.
// 3. CSS3 declaration productions, such as `color: red; margin: 2px`.
// 4. The CSS3 value production, such as `rgba(0, 0, 255, 127)`.
// See https://www.w3.org/TR/css3-syntax/#parsing and
// https://web.archive.org/web/20090211114933/http://w3.org/TR/css3-syntax#style
// Use of this type presents a security risk:
// the encapsulated content should come from a trusted source,
// as it will be included verbatim in the template output.
export type CSS = string

// HTML encapsulates a known safe HTML document fragment.
// It should not be used for HTML from a third-party, or HTML with
// unclosed tags or comments. The outputs of a sound HTML sanitizer
// and a template escaped by this package are fine for use with HTML.
// Use of this type presents a security risk:
// the encapsulated content should come from a trusted source,
// as it will be included verbatim in the template output.
export type HTML = string

// HTMLAttr encapsulates an HTML attribute from a trusted source,
// for example, ` dir="ltr"`.
// Use of this type presents a security risk:
// the encapsulated content should come from a trusted source,
// as it will be included verbatim in the template output.
export type HTMLAttr = string

// JS encapsulates a known safe EcmaScript5 Expression, for example,
// `(x + y * z())`.
// Template authors are responsible for ensuring that typed expressions
// do not break the intended precedence and that there is no
// statement/expression ambiguity as when passing an expression like
// "{ foo: bar() }\n['foo']()", which is both a valid Expression and a
// valid Program with a very different meaning.
// Use of this type presents a security risk:
// the encapsulated content should come from a trusted source,
// as it will be included verbatim in the template output.
// Using JS to include valid but untrusted JSON is not safe.
// A safe alternative is to parse the JSON with json.Unmarshal and then
// pass the resultant object into the template, where it will be
// converted to sanitized JSON when presented in a JavaScript context.
export type JS = string

// JSStr encapsulates a sequence of characters meant to be embedded
// between quotes in a JavaScript expression.
// The string must match a series of StringCharacters:
// StringCharacter :: SourceCharacter but not `\` or LineTerminator
// | EscapeSequence
// Note that LineContinuations are not allowed.
// JSStr("foo\\nbar") is fine, but JSStr("foo\\\nbar") is not.
// Use of this type presents a security risk:
// the encapsulated content should come from a trusted source,
// as it will be included verbatim in the template output.
export type JSStr = string

// URL encapsulates a known safe URL or URL substring (see RFC 3986).
// A URL like `javascript:checkThatFormNotEditedBeforeLeavingPage()`
// from a trusted source should go in the page, but by default dynamic
// `javascript:` URLs are filtered out since they are a frequently
// exploited injection vector.
// Use of this type presents a security risk:
// the encapsulated content should come from a trusted source,
// as it will be included verbatim in the template output.
export type URL = string

// Srcset encapsulates a known safe srcset attribute
// (see https://w3c.github.io/html/semantics-embedded-content.html#element-attrdef-img-srcset).
// Use of this type presents a security risk:
// the encapsulated content should come from a trusted source,
// as it will be included verbatim in the template output.
export type Srcset = string

type ContentType = uint8

const CONTENT_TYPE_PLAIN: ContentType = 0

const CONTENT_TYPE_CSS: ContentType = 1

const CONTENT_TYPE_HTML: ContentType = 2

const CONTENT_TYPE_HTML_ATTR: ContentType = 3

const CONTENT_TYPE_JS: ContentType = 4

const CONTENT_TYPE_JS_STR: ContentType = 5

const CONTENT_TYPE_URL: ContentType = 6

const CONTENT_TYPE_SRCSET: ContentType = 7

// CONTENT_TYPE_UNSAFE is used in attr.go for values that affect how
// embedded content and network messages are formed, vetted,
// or interpreted; or which credentials network messages carry.
const CONTENT_TYPE_UNSAFE: ContentType = 8

// indirect returns the value, after dereferencing as many times
// as necessary to reach the base type (or nil).
function indirect(a: any) -> any {
    if a == nil {
        return nil
    }
    {
        let t = reflect::type_of(a)
        if t.kind() != reflect::POINTER {
            return a
        }
    }
    let mutable v = reflect::value_of(a)
    while v.kind() == reflect::POINTER and not v.is_nil() {
        v = v.elem()
    }
    return v.interface()
}

let error_type = reflect::type_for<Error>()

let fmt_stringer_type = reflect::type_for<fmt::Stringer>()

// indirect_to_stringer_or_error returns the value, after dereferencing as many times
// as necessary to reach the base type (or nil) or an implementation of fmt.Stringer
// or error.
function indirect_to_stringer_or_error(a: any) -> any {
    if a == nil {
        return nil
    }
    let mutable v = reflect::value_of(a)
    while not v.type().implements(fmt_stringer_type) and not v.type().implements(error_type) and v.kind() == reflect::POINTER and not v.is_nil() {
        v = v.elem()
    }
    return v.interface()
}

// stringify converts its arguments to a string and the type of the content.
// All pointers are dereferenced, as in the text/template package.
function stringify(mutable args: [any]...) -> (string, ContentType) {
    if args.length() == 1 {
        when indirect(args[0]) is {
            string as s => {
                return (s, CONTENT_TYPE_PLAIN)
            }
            CSS as s => {
                return (s as string, CONTENT_TYPE_CSS)
            }
            HTML as s => {
                return (s as string, CONTENT_TYPE_HTML)
            }
            HTMLAttr as s => {
                return (s as string, CONTENT_TYPE_HTML_ATTR)
            }
            JS as s => {
                return (s as string, CONTENT_TYPE_JS)
            }
            JSStr as s => {
                return (s as string, CONTENT_TYPE_JS_STR)
            }
            URL as s => {
                return (s as string, CONTENT_TYPE_URL)
            }
            Srcset as s => {
                return (s as string, CONTENT_TYPE_SRCSET)
            }
        }
    }
    let mutable i = 0
    for arg in args {
        if arg == nil {
            continue
        }
        args[i] = indirect_to_stringer_or_error(arg)
        i += 1
    }
    return (fmt::sprint(args[..<i]...), CONTENT_TYPE_PLAIN)
}
