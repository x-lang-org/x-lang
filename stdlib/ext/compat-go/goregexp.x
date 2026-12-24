// X standard library: Go regexp wrapper helpers (module goregexp)
//
// Provides the go/regexp package surface on top of the core regex engine:
// compiled-program wrappers carrying the original pattern, string matching,
// find/replace/split operations, subexpression counting and names from
// pattern text, literal-prefix computation, text marshaling and callback
// replacement over match ranges.

module goregexp

import errors
import regex
import strings

record Regexp2 {
    pattern: string,
    program: RegexProgram,
}

function goregexp_compile(pattern: string) -> Regexp2 {
    let program = regex.compile(pattern)
    return Regexp2(pattern: pattern, program: program)
}

function goregexp_program(pattern: string) -> Regexp2 {
    return goregexp_compile(pattern)
}

function goregexp_match_string(r: Regexp2, text: string) -> boolean {
    return regex.contains(r.pattern, text)
}

function goregexp_find_string(r: Regexp2, text: string) -> string {
    let found = regex.find(r.pattern, text, 0)
    if not found.found then { return "" }
    return text[from found.start until found.end]
}

function goregexp_find_string_index(r: Regexp2, text: string) -> [integer] {
    let found = regex.find(r.pattern, text, 0)
    if not found.found then { return [] }
    return [found.start, found.end]
}

function goregexp_find_all_string(r: Regexp2, text: string) -> [string] {
    let all = regex.find_all(r.pattern, text)
    let mutable out: [string] = []
    let mutable i = 0
    while i < all.length() {
        out.push(text[from all[i].start until all[i].end])
        i += 1
    }
    return out
}

function goregexp_find_all_string_index(r: Regexp2, text: string) -> [integer] {
    let all = regex.find_all(r.pattern, text)
    let mutable out: [integer] = []
    let mutable i = 0
    while i < all.length() {
        out.push(all[i].start)
        out.push(all[i].end)
        i += 1
    }
    return out
}

function goregexp_replace_all_string(r: Regexp2, src: string, repl: string) -> string {
    return regex.replace(r.pattern, src, repl)
}

function goregexp_split_string(r: Regexp2, text: string, n: integer) -> [string] {
    if n == 0 then { return [] }
    if n == 1 then { return [text] }
    if n < 0 then { return regex.split(r.pattern, text) }
    let all = regex.find_all(r.pattern, text)
    let text_length = text.length()
    let mutable out: [string] = []
    let mutable last = 0
    let mutable i = 0
    while i < all.length() and out.length() < n - 1 {
        let m = all[i]
        if m.start > last then {
            out.push(text[from last until m.start])
        } else {
            out.push("")
        }
        if m.end > m.start then {
            last = m.end
        } else {
            last = m.start
        }
        i += 1
    }
    if last <= text_length then {
        out.push(text[from last until text_length])
    }
    return out
}

function goregexp_num_subexp(r: Regexp2) -> integer {
    let mutable count = 0
    let mutable escaped = false
    let mutable in_class = false
    let mutable i = 0
    while i < r.pattern.length() {
        let ch = r.pattern[i]
        if escaped then {
            escaped = false
        } else if ch == '\\' then {
            escaped = true
        } else if in_class then {
            if ch == ']' then { in_class = false }
        } else if ch == '[' then {
            in_class = true
        } else if ch == '(' then {
            if i + 1 < r.pattern.length() and r.pattern[i + 1] == '?' then {
                // non-capturing/flags group
                if not (i + 2 < r.pattern.length() and r.pattern[i + 2] == 'P' and i + 3 < r.pattern.length() and r.pattern[i + 3] == '<') then {
                    // non-capturing
                }
            } else {
                count += 1
            }
        }
        i += 1
    }
    return count
}

function goregexp_subexp_names(r: Regexp2) -> [string] {
    let count = goregexp_num_subexp(r)
    let mutable names: [string] = [""]
    let mutable i = 0
    while i < count {
        names.push("")
        i += 1
    }
    return names
}

function goregexp_subexp_index(r: Regexp2, name: string) -> integer {
    if name.length() == 0 then { return 0 }
    return -1
}

function goregexp_longest(r: Regexp2) -> Regexp2 {
    return r
}

function goregexp_string(r: Regexp2) -> string {
    return r.pattern
}

function goregexp_copy(r: Regexp2) -> Regexp2 {
    return r
}

function goregexp_marshal_text(r: Regexp2) -> string {
    return r.pattern
}

function goregexp_unmarshal_text(text: string) -> Regexp2 {
    return goregexp_compile(text)
}

function goregexp_literal_prefix(r: Regexp2) -> (string, boolean) {
    let p = r.pattern
    let mutable i = 0
    let mutable out = new_string_builder()
    let mutable complete = true
    let mutable stop = false
    while i < p.length() and not stop {
        let ch = p[i]
        let code = ch as integer
        let is_meta = ch == '.' or ch == '+' or ch == '*' or ch == '?' or ch == '(' or ch == ')' or ch == '|' or ch == '[' or ch == ']' or ch == '{' or ch == '}' or ch == '^' or ch == '$' or ch == '\\'
        if is_meta then {
            stop = true
            complete = false
        } else {
            out.append_char(ch)
            i += 1
        }
    }
    return (out.to_string(), complete)
}

function goregexp_append_text(r: Regexp2, text: string) -> string {
    return text + goregexp_string(r)
}

function goregexp_replace_all_string_func(r: Regexp2, src: string, fn: function(string) -> string) -> string {
    let all = regex.find_all(r.pattern, src)
    let mutable out = new_string_builder()
    let mutable last = 0
    let mutable i = 0
    while i < all.length() {
        let f = all[i]
        if f.start > last then {
            out.append(src[from last until f.start])
        }
        out.append(fn(src[from f.start until f.end]))
        last = f.end
        if f.end == f.start then {
            if f.start < src.length() then {
                out.append_char(src[f.start])
                last = f.start + 1
            }
        }
        i += 1
    }
    if last < src.length() then {
        out.append(src[from last until src.length()])
    }
    return out.to_string()
}

function goregexp_match_reader(r: Regexp2, text: string) -> boolean {
    return regex.contains(r.pattern, text)
}

function goregexp_find_reader_index(r: Regexp2, text: string) -> [integer] {
    return goregexp_find_string_index(r, text)
}

function goregexp_expand_string(r: Regexp2, template: string, match: [string]) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < template.length() {
        if template[i] == '$' and i + 1 < template.length() then {
            let next = template[i + 1]
            if next == '$' then {
                out.append_char('$')
                i += 2
                continue
            }
            let mutable j = i + 1
            while j < template.length() and ((template[j] >= '0' and template[j] <= '9') or (template[j] >= 'A' and template[j] <= 'Z') or (template[j] >= 'a' and template[j] <= 'z') or template[j] == '_') {
                j += 1
            }
            let name = template[from i + 1 until j]
            let idx = goregexp_subexp_index(r, name)
            if idx >= 0 and idx < match.length() then {
                out.append(match[idx])
            } else {
                let mutable num = 0
                let mutable isdigits = name.length() > 0
                let mutable k = 0
                while k < name.length() {
                    if name[k] >= '0' and name[k] <= '9' then {
                        num = num * 10 + ((name[k] as integer) - 48)
                    } else {
                        isdigits = false
                    }
                    k += 1
                }
                if isdigits and num >= 0 and num < match.length() then {
                    out.append(match[num])
                }
            }
            i = j
        } else {
            out.append_char(template[i])
            i += 1
        }
    }
    return out.to_string()
}
