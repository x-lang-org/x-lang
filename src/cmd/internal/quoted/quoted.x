// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package quoted provides string manipulation utilities.

// Translated from go1.27.5 src/cmd/internal/quoted/quoted.go
module quoted

import flag
import fmt
import strings
import unicode

function is_space_byte(c: byte) -> boolean {
    return c == ' ' or c == '\t' or c == '\n' or c == '\r'
}

// split splits s into a list of fields,
// allowing single or double quotes around elements.
// There is no unescaping or other processing within
// quoted fields.
// Keep in sync with cmd/dist/quoted.go
export function split(mutable s: string) -> ([string], Error) {
    let mutable f: [string] = nil
    while s.length() > 0 {
        while s.length() > 0 and is_space_byte(s[0]) {
            s = s[1..]
        }
        if s.length() == 0 {
            break
        }
        if s[0] == '"' or s[0] == '\'' {
            let quote = s[0]
            s = s[1..]
            let mutable i = 0
            while i < s.length() and s[i] != quote {
                i += 1
            }
            if i >= s.length() {
                return (nil, fmt::errorf("unterminated %c string", quote))
            }
            f = f.appending(s[..<i])
            s = s[i + 1..]
            continue
        }
        let mutable i = 0
        while i < s.length() and not is_space_byte(s[i]) {
            i += 1
        }
        f = f.appending(s[..<i])
        s = s[i..]
    }
    return (f, nil)
}

// join joins a list of arguments into a string that can be parsed
// with Split. Arguments are quoted only if necessary; arguments
// without spaces or quotes are kept as-is. No argument may contain both
// single and double quotes.
export function join(args: [string]) -> (string, Error) {
    let mutable buf: [byte] = nil
    for (i, arg) in args {
        if i > 0 {
            buf = buf.appending(' ')
        }
        let mutable saw_space: boolean = false
        let mutable saw_single_quote: boolean = false
        let mutable saw_double_quote: boolean = false
        for c in arg {
            when {
                c > unicode::MAX_ASCII => {
                    continue
                }
                is_space_byte(c as byte) => {
                    saw_space = true
                }
                c == '\'' => {
                    saw_single_quote = true
                }
                c == '"' => {
                    saw_double_quote = true
                }
            }
        }
        when {
            not saw_space and not saw_single_quote and not saw_double_quote => {
                buf = buf.extend(arg)
            }
            not saw_single_quote => {
                buf = buf.appending('\'')
                buf = buf.extend(arg)
                buf = buf.appending('\'')
            }
            not saw_double_quote => {
                buf = buf.appending('"')
                buf = buf.extend(arg)
                buf = buf.appending('"')
            }
            _ => {
                return ("", fmt::errorf("argument %q contains both single and double quotes and cannot be quoted", arg))
            }
        }
    }
    return (buf as string, nil)
}

// A Flag parses a list of string arguments encoded with Join.
// It is useful for flags like cmd/link's -extldflags.
export type Flag = [string]

export function (mutable f: &Flag).set(v: string) -> Error {
    let (fs, err) = split(v)
    if err != nil {
        return err
    }
    *f = fs[..<fs.length()].clip()
    return nil
}

export function (f: &Flag).string() -> string {
    if f == nil {
        return ""
    }
    let (s, err) = join(*f)
    if err != nil {
        return strings::join(*f, " ")
    }
    return s
}
