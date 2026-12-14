// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/ast/directive.go
module ast

import fmt
import go.token
import strconv
import strings
import unicode
import unicode.utf8

// A Directive is a comment of this form:
// //tool:name args
// For example, this directive:
// //go:generate stringer -type Op -trimprefix Op
// would have Tool "go", Name "generate", and Args "stringer -type Op
// -trimprefix Op".
// While Args does not have a strict syntax, by convention it is a
// space-separated sequence of unquoted words, '"'-quoted Go strings, or
// '`'-quoted raw strings.
// See https://go.dev/doc/comment#directives for specification.
export struct Directive {
    export tool: string,
    export name: string,
    export args: string,
    export slash: token::Pos,
    export args_pos: token::Pos,
}

// parse_directive parses a single comment line for a directive comment.
// If the line is not a directive comment, it returns false.
// The provided text must be a single line and should include the leading "//".
// If the text does not start with "//", it returns false.
// The caller may provide a file position of the start of c. This will be used
// to track the position of the arguments. This may be `Comment.slash`,
// synthesized by the caller, or simply 0. If the caller passes 0, then the
// positions are effectively byte offsets into the string c.
export function parse_directive(pos: token::Pos, c: string) -> (Directive, boolean) {
    if not (c.length() >= 3 and c[0] == '/' and c[1] == '/' and isalnum(c[2])) {
        return (Directive {}, false)
    }
    let mutable buf = DirectiveScanner { str: c, pos: pos }
    buf.skip("//".length())
    let colon = strings::index(buf.str, ":")
    if colon <= 0 or colon + 1 >= buf.str.length() {
        return (Directive {}, false)
    }
    {
        let mutable i = 0
        while i <= colon + 1 {
            if i == colon {
                i += 1
                continue
            }
            if not isalnum(buf.str[i]) {
                return (Directive {}, false)
            }
            i += 1
        }
    }
    let tool = buf.take(colon)
    buf.skip(":".length())
    let name = buf.take_non_space()
    buf.skip_space()
    let args_pos = buf.pos
    let args = strings::trim_right_func(buf.str, unicode::is_space)
    return (Directive { tool: tool, name: name, args: args, slash: pos, args_pos: args_pos }, true)
}

function isalnum(b: byte) -> boolean {
    return ('a' <= b and b <= 'z') or ('0' <= b and b <= '9')
}

export function (d: &Directive).pos() -> token::Pos {
    return d.slash
}

export function (d: &Directive).end() -> token::Pos {
    return ((d.args_pos as integer) + d.args.length()) as token::Pos
}

// A DirectiveArg is an argument to a directive comment.
export struct DirectiveArg {
    export arg: string,
    export pos: token::Pos,
}

// Directive.parse_args parses a `Directive`'s arguments using the standard convention,
// which is a sequence of tokens, where each token may be a bare word, or a
// double quoted Go string, or a back quoted raw Go string. Each token must be
// separated by one or more Unicode spaces.
// If the arguments do not conform to this syntax, it returns an error.
export function (d: &Directive).parse_args() -> ([DirectiveArg], Error) {
    let mutable args = DirectiveScanner { str: d.args, pos: d.args_pos }
    let mutable list: [DirectiveArg] = []
    {
        args.skip_space()
        while args.str != "" {
            let mutable arg: string = ""
            let arg_pos = args.pos
            when args.str[0] is {
                '`' | '"' => {
                    let (q, err) = strconv::quoted_prefix(args.str)
                    if err != nil {
                        return (nil, fmt::errorf("invalid quoted string in //%s:%s: %s", d.tool, d.name, args.str))
                    }
                    (arg, _) = strconv::unquote(args.take(q.length()))
                    if args.str != "" {
                        let (r, _) = utf8::decode_rune_in_string(args.str)
                        if not unicode::is_space(r) {
                            return (nil, fmt::errorf("invalid quoted string in //%s:%s: %s", d.tool, d.name, args.str))
                        }
                    }
                }
                _ => {
                    arg = args.take_non_space()
                }
            }
            list = list.appending(DirectiveArg { arg: arg, pos: arg_pos })
            args.skip_space()
        }
    }
    return (list, nil)
}

// DirectiveScanner is a helper for parsing directive comments while maintaining
// position information.
struct DirectiveScanner {
    str: string,
    pos: token::Pos,
}

function (mutable s: &DirectiveScanner).skip(n: integer) {
    s.pos += n as token::Pos
    s.str = s.str[n..]
}

function (mutable s: &DirectiveScanner).take(n: integer) -> string {
    let res = s.str[..<n]
    s.skip(n)
    return res
}

function (mutable s: &DirectiveScanner).take_non_space() -> string {
    let mutable i = strings::index_func(s.str, unicode::is_space)
    if i == -1 {
        i = s.str.length()
    }
    return s.take(i)
}

function (mutable s: &DirectiveScanner).skip_space() {
    let trim = strings::trim_left_func(s.str, unicode::is_space)
    s.skip(s.str.length() - trim.length())
}
