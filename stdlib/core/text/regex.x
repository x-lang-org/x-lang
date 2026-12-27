// X standard library: regular expressions (module regex)
//
// A general-purpose greedy regular-expression engine over Unicode scalar
// strings.  Supported syntax:
//   - literals and escaped literals (\n, \r, \t, \\, \|, \., \*, \+, \?,
//     \(, \), \[, \], \{, \}, \^, \$, \- and \xHH);
//   - '.' (any character except '\n');
//   - character classes [abc], negated classes [^abc], ranges a-z, and the
//     escapes \d \D \w \W \s \S (ASCII definitions) inside and outside classes;
//   - anchors ^ (start of text) and $ (end of text);
//   - grouping with parentheses (...), alternation with '|';
//   - greedy quantifiers *, +, ?, {m}, {m,} and {m,n}.
//
// Matching is leftmost with greedy backtracking.  `regex_count` and
// `regex_replace` apply matches globally, left-to-right and non-overlapping;
// zero-length matches advance by one character.  Navigation functions
// `regex_contains` and `regex_find` search from a given position.
//
// Qualified calls `regex.count(...)`, `regex.replace(...)`, etc. resolve to the
// prefixed functions below.

module regex

import strings
import unicode_tables

record RegexSet {
    table: [boolean],
    specials: [integer],
    negated: boolean,
}

choice RegexNode {
    regex_empty_node,
    regex_set_node(set: RegexSet),
    regex_concat_node(parts: [RegexNode]),
    regex_alt_node(parts: [RegexNode]),
    regex_repeat_node(child: RegexNode, minimum: integer, maximum: integer),
    regex_repeat_lazy_node(child: RegexNode, minimum: integer, maximum: integer),
    regex_bol_node,
    regex_eol_node,
    regex_word_boundary_node,
    regex_no_word_boundary_node,
    regex_mbol_node,
    regex_meol_node,
}

record RegexParsed {
    node: RegexNode,
    next_pos: integer,
}

record RegexClassItem {
    is_set: boolean,
    code: integer,
    set: RegexSet,
    next_pos: integer,
}

record RegexClassParsed {
    set: RegexSet,
    next_pos: integer,
}

record RegexSetFind {
    found: boolean,
    set: RegexSet,
}

record RegexBrace {
    valid: boolean,
    minimum: integer,
    maximum: integer,
    next_pos: integer,
}

record RegexFirst {
    table: [boolean],
    high_code: boolean,
    nullable: boolean,
}

record RegexInst {
    op: integer,
    set: RegexSet,
    first: integer,
    second: integer,
    loop_id: integer,
}

record RegexCompiler {
    insts: [RegexInst],
    next_loop: integer,
}

record RegexProgram {
    insts: [RegexInst],
    first_table: [boolean],
    first_any: boolean,
    nullable: boolean,
    loop_count: integer,
    ops: [integer],
    sets: [RegexSet],
    tables: [[boolean]],
    first: [integer],
    second: [integer],
    loop_id: [integer],
    pair_ok: boolean,
    pair: [integer],
}

record RegexScratch {
    stack: [integer],
    trail: [integer],
    loop_pos: [integer],
    trail_len: integer,
}

record RegexFind {
    found: boolean,
    start: integer,
    end: integer,
}

constant REGEX_OP_MATCH = 0
constant REGEX_OP_CHAR = 1
constant REGEX_OP_STAR = 2
constant REGEX_OP_SPLIT = 3
constant REGEX_OP_JUMP = 4
constant REGEX_OP_BOL = 5
constant REGEX_OP_EOL = 6
constant REGEX_OP_MARK = 7
constant REGEX_OP_CHECK = 8
constant REGEX_OP_WORD_BOUNDARY = 9
constant REGEX_OP_NO_WORD_BOUNDARY = 10
constant REGEX_OP_MBOL = 11
constant REGEX_OP_MEOL = 12

function regex_blank_flags() -> [boolean] {
    let mutable flags: [boolean] = []
    let mutable i = 0
    while i < 256 {
        flags.push(false)
        i += 1
    }
    return flags
}

function regex_zero_flags() -> [boolean] {
    let mutable flags: [boolean] = []
    let mutable i = 0
    while i < 256 {
        flags.push(false)
        i += 1
    }
    return flags
}

function regex_build_set(flags: [boolean], specials: [integer], low_negated: boolean, high_negated: boolean) -> RegexSet {
    let mutable table_flags = regex_blank_flags()
    let mutable i = 0
    while i < 256 {
        let mutable value = flags[i]
        if low_negated then {
            value = not value
        }
        table_flags[i] = value
        i += 1
    }
    return RegexSet(
        table: table_flags,
        specials: specials,
        negated: high_negated,
    )
}

function regex_make_set(flags: [boolean], specials: [integer], negated: boolean) -> RegexSet {
    return regex_build_set(flags, specials, negated, negated)
}

function regex_set_single(code: integer) -> RegexSet {
    let mutable flags = regex_blank_flags()
    let mutable specials: [integer] = []
    if code >= 0 and code < 256 then {
        flags[code] = true
    } else {
        specials.push(code)
        specials.push(code)
    }
    return regex_make_set(flags, specials, false)
}

function regex_set_dot() -> RegexSet {
    let mutable flags = regex_blank_flags()
    let mutable i = 0
    while i < 256 {
        if i != 10 then {
            flags[i] = true
        }
        i += 1
    }
    let mutable specials: [integer] = []
    return RegexSet(table: flags, specials: specials, negated: true)
}

function regex_set_shorthand(ch: character) -> RegexSet {
    let mutable flags = regex_blank_flags()
    let code = ch as integer
    if code == 100 or code == 68 then {
        let mutable d = 48
        while d <= 57 {
            flags[d] = true
            d += 1
        }
    } else if code == 119 or code == 87 then {
        let mutable d = 48
        while d <= 57 {
            flags[d] = true
            d += 1
        }
        d = 65
        while d <= 90 {
            flags[d] = true
            d += 1
        }
        d = 97
        while d <= 122 {
            flags[d] = true
            d += 1
        }
        flags[95] = true
    } else {
        flags[9] = true
        flags[10] = true
        flags[11] = true
        flags[12] = true
        flags[13] = true
        flags[32] = true
    }
    let negated = code == 68 or code == 87 or code == 83
    let mutable specials: [integer] = []
    return regex_make_set(flags, specials, negated)
}

function regex_set_matches(set: RegexSet, code: integer) -> boolean {
    if code >= 0 and code < 256 then {
        return set.table[code]
    }
    let specials = set.specials
    let mutable listed = false
    let mutable i = 0
    while i + 1 < specials.length() {
        if code >= specials[i] and code <= specials[i + 1] then {
            listed = true
        }
        i += 2
    }
    if set.negated then {
        return not listed
    }
    return listed
}


function regex_set_empty() -> RegexSet {
    return regex_make_set(regex_blank_flags(), [], false)
}

function regex_set_all_scalars() -> RegexSet {
    let mutable flags = regex_blank_flags()
    let mutable i = 0
    while i < 256 {
        flags[i] = true
        i += 1
    }
    let mutable specials: [integer] = []
    specials.push(256)
    specials.push(1114111)
    return regex_make_set(flags, specials, false)
}

function regex_fold_ascii_set(set_in: RegexSet) -> RegexSet {
    let mutable table = regex_blank_flags()
    let mutable i = 0
    while i < 256 {
        table[i] = set_in.table[i]
        i += 1
    }
    let mutable c = 0
    while c < 26 {
        let upper = 65 + c
        let lower = 97 + c
        if table[upper] or table[lower] then {
            table[upper] = true
            table[lower] = true
        }
        c += 1
    }
    let mutable specials: [integer] = []
    let mutable j = 0
    while j < set_in.specials.length() {
        specials.push(set_in.specials[j])
        j += 1
    }
    return RegexSet(table: table, specials: specials, negated: set_in.negated)
}

function regex_set_single_fold(code: integer) -> RegexSet {
    let base = regex_set_single(code)
    return regex_fold_ascii_set(base)
}

function regex_add_unicode_interval(mutable flags: [boolean], mutable specials: [integer], lo_in: integer, hi_in: integer) {
    let mutable lo = lo_in
    let mutable hi = hi_in
    if lo < 0 then { lo = 0 }
    if hi > 1114111 then { hi = 1114111 }
    if lo > hi then { return }
    let mutable c = lo
    while c <= hi and c < 256 {
        flags[c] = true
        c += 1
    }
    if hi >= 256 then {
        let mutable start = lo
        if start < 256 then { start = 256 }
        if start <= hi then {
            specials.push(start)
            specials.push(hi)
        }
    }
}

function regex_build_unicode_table_set(tables: [UnicodeRangeTable], negated: boolean) -> RegexSet {
    let mutable flags = regex_blank_flags()
    let mutable specials: [integer] = []
    let mutable t = 0
    while t < tables.length() {
        let table = tables[t]
        let mutable r = 0
        while r < table.r16.length() {
            let range = table.r16[r]
            if range.stride <= 1 then {
                regex_add_unicode_interval(flags, specials, range.lo, range.hi)
            } else {
                let mutable v = range.lo
                while v <= range.hi {
                    regex_add_unicode_interval(flags, specials, v, v)
                    v += range.stride
                }
            }
            r += 1
        }
        r = 0
        while r < table.r32.length() {
            let range = table.r32[r]
            if range.stride <= 1 then {
                regex_add_unicode_interval(flags, specials, range.lo, range.hi)
            } else {
                let mutable v = range.lo
                while v <= range.hi {
                    regex_add_unicode_interval(flags, specials, v, v)
                    v += range.stride
                }
            }
            r += 1
        }
        t += 1
    }
    return regex_make_set(flags, specials, negated)
}

// Resolves a Unicode property/script/category name (case-insensitive) to a
// RegexSet built from unicode_tables.  Returns an empty (never-matching) set
// for unknown names so unsupported \p escapes do not silently match literals.
function regex_unicode_property_set(name: string, negated: boolean) -> RegexSet {
    let lower = strings.to_lower(name)
    when unicode_tables_find(name) is {
        Option.some(value: table) => {
            let mutable tables: [UnicodeRangeTable] = []
            tables.push(table)
            return regex_build_unicode_table_set(tables, negated)
        }
        Option.none => { }
    }
    let names = unicode_tables_names()
    let mutable i = 0
    while i < names.length() {
        if strings.to_lower(names[i]) == lower then {
            when unicode_tables_find(names[i]) is {
                Option.some(value: table) => {
                    let mutable tables: [UnicodeRangeTable] = []
                    tables.push(table)
                    return regex_build_unicode_table_set(tables, negated)
                }
                Option.none => { }
            }
        }
        i += 1
    }
    return regex_set_empty()
}

function regex_parse_property_escape(pattern: string, start: integer, negated: boolean) -> RegexParsed {
    let plen = pattern.length()
    let mutable mut_pos = start
    let mutable name = ""
    if mut_pos < plen and pattern[mut_pos] == '{' then {
        mut_pos += 1
        let begin = mut_pos
        while mut_pos < plen and pattern[mut_pos] != '}' {
            mut_pos += 1
        }
        if mut_pos < plen then {
            name = pattern[from begin until mut_pos]
            mut_pos += 1
        } else {
            return RegexParsed(node: RegexNode.regex_set_node(set: regex_set_empty()), next_pos: plen)
        }
    } else if mut_pos < plen then {
        name = pattern[from mut_pos until mut_pos + 1]
        mut_pos += 1
    }
    let set = regex_unicode_property_set(name, negated)
    return RegexParsed(node: RegexNode.regex_set_node(set: set), next_pos: mut_pos)
}

function regex_is_shorthand(ch: character) -> boolean {
    let code = ch as integer
    return code == 100 or code == 68 or code == 119 or code == 87 or code == 115 or code == 83
}

function regex_hex_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then {
        return code - 48
    }
    if code >= 65 and code <= 70 then {
        return code - 55
    }
    if code >= 97 and code <= 102 then {
        return code - 87
    }
    return -1
}

function regex_make_concat(parts: [RegexNode]) -> RegexNode {
    if parts.length() == 0 then {
        return RegexNode.regex_empty_node
    }
    if parts.length() == 1 then {
        return parts[0]
    }
    return RegexNode.regex_concat_node(parts: parts)
}

function regex_make_alt(parts: [RegexNode]) -> RegexNode {
    if parts.length() == 0 then {
        return RegexNode.regex_empty_node
    }
    if parts.length() == 1 then {
        return parts[0]
    }
    return RegexNode.regex_alt_node(parts: parts)
}

function regex_make_repeat(node: RegexNode, minimum: integer, maximum: integer) -> RegexNode {
    if maximum == 0 then {
        return RegexNode.regex_empty_node
    }
    if minimum == 1 and maximum == 1 then {
        return node
    }
    return RegexNode.regex_repeat_node(child: node, minimum: minimum, maximum: maximum)
}

function regex_make_repeat_lazy(node: RegexNode, minimum: integer, maximum: integer) -> RegexNode {
    if maximum == 0 then {
        return RegexNode.regex_empty_node
    }
    if minimum == 1 and maximum == 1 then {
        return node
    }
    return RegexNode.regex_repeat_lazy_node(child: node, minimum: minimum, maximum: maximum)
}

function regex_parse_escape_node(pattern: string, pos: integer, case_insensitive: boolean = false) -> RegexParsed {
    let plen = pattern.length()
    if pos >= plen then {
        return RegexParsed(node: RegexNode.regex_set_node(set: regex_set_single(92)), next_pos: pos)
    }
    let ch = pattern[pos]
    if ch == 'b' then {
        return RegexParsed(node: RegexNode.regex_word_boundary_node, next_pos: pos + 1)
    }
    if ch == 'B' then {
        return RegexParsed(node: RegexNode.regex_no_word_boundary_node, next_pos: pos + 1)
    }
    if ch == 'A' then {
        return RegexParsed(node: RegexNode.regex_bol_node, next_pos: pos + 1)
    }
    if ch == 'z' then {
        return RegexParsed(node: RegexNode.regex_eol_node, next_pos: pos + 1)
    }
    if ch == 'p' or ch == 'P' then {
        return regex_parse_property_escape(pattern, pos + 1, ch == 'P')
    }
    if ch >= '1' and ch <= '9' then {
        return RegexParsed(node: RegexNode.regex_set_node(set: regex_set_empty()), next_pos: pos + 1)
    }
    if regex_is_shorthand(ch) then {
        let mutable set = regex_set_shorthand(ch)
        if case_insensitive then { set = regex_fold_ascii_set(set) }
        return RegexParsed(
            node: RegexNode.regex_set_node(set: set),
            next_pos: pos + 1,
        )
    }
    let mutable code = ch as integer
    if ch == 'n' then {
        code = 10
    } else if ch == 'r' then {
        code = 13
    } else if ch == 't' then {
        code = 9
    } else if ch == 'x' and pos + 2 < plen then {
        let first = regex_hex_value(pattern[pos + 1])
        let second = regex_hex_value(pattern[pos + 2])
        if first >= 0 and second >= 0 then {
            code = first * 16 + second
            return RegexParsed(
                node: RegexNode.regex_set_node(set: regex_set_single(code)),
                next_pos: pos + 3,
            )
        }
    }
    let mutable final_set = regex_set_single(code)
    if case_insensitive then { final_set = regex_fold_ascii_set(final_set) }
    return RegexParsed(
        node: RegexNode.regex_set_node(set: final_set),
        next_pos: pos + 1,
    )
}

function regex_parse_class_item(pattern: string, pos: integer) -> RegexClassItem {
    let plen = pattern.length()
    if pos >= plen then {
        return RegexClassItem(
            is_set: false,
            code: 93,
            set: regex_set_single(93),
            next_pos: pos,
        )
    }
    let ch = pattern[pos]
    if ch == '\\' and pos + 1 < plen then {
        let escaped = pattern[pos + 1]
        if regex_is_shorthand(escaped) then {
            return RegexClassItem(
                is_set: true,
                code: 0,
                set: regex_set_shorthand(escaped),
                next_pos: pos + 2,
            )
        }
        let mutable code = escaped as integer
        if escaped == 'n' then {
            code = 10
        } else if escaped == 'r' then {
            code = 13
        } else if escaped == 't' then {
            code = 9
        } else if escaped == 'x' and pos + 3 < plen then {
            let first = regex_hex_value(pattern[pos + 2])
            let second = regex_hex_value(pattern[pos + 3])
            if first >= 0 and second >= 0 then {
                code = first * 16 + second
                return RegexClassItem(
                    is_set: false,
                    code: code,
                    set: regex_set_single(code),
                    next_pos: pos + 4,
                )
            }
        }
        return RegexClassItem(
            is_set: false,
            code: code,
            set: regex_set_single(code),
            next_pos: pos + 2,
        )
    }
    return RegexClassItem(
        is_set: false,
        code: ch as integer,
        set: regex_set_single(ch as integer),
        next_pos: pos + 1,
    )
}

function regex_add_class_item(mutable flags: [boolean], mutable specials: [integer], mutable high_all: [boolean], item: RegexClassItem) {
    if item.is_set then {
        let set = item.set
        let mutable i = 0
        while i < 256 {
            if set.table[i] then {
                flags[i] = true
            }
            i += 1
        }
        if set.negated then {
            high_all[0] = true
        } else {
            let extras = set.specials
            let mutable j = 0
            while j + 1 < extras.length() {
                specials.push(extras[j])
                specials.push(extras[j + 1])
                j += 2
            }
        }
    } else {
        let code = item.code
        if code >= 0 and code < 256 then {
            flags[code] = true
        } else if code >= 256 then {
            specials.push(code)
            specials.push(code)
        }
    }
}

function regex_add_class_range(mutable flags: [boolean], mutable specials: [integer], first_code: integer, second_code: integer) {
    let mutable low = first_code
    let mutable high = second_code
    if low > high then {
        let temp = low
        low = high
        high = temp
    }
    let mutable code = low
    while code <= high and code < 256 {
        if code >= 0 then {
            flags[code] = true
        }
        code += 1
    }
    let mutable start = low
    if start < 256 then {
        start = 256
    }
    if high >= 256 and start <= high then {
        specials.push(start)
        specials.push(high)
    }
}

function regex_parse_class(pattern: string, start: integer) -> RegexClassParsed {
    let plen = pattern.length()
    let mutable pos = start + 1
    let mutable negated = false
    if pos < plen and pattern[pos] == '^' then {
        negated = true
        pos += 1
    }
    let mutable flags = regex_blank_flags()
    let mutable specials: [integer] = []
    let mutable high_all: [boolean] = [false]
    let mutable first_member = true
    loop {
        if pos >= plen then {
            break
        }
        if pattern[pos] == ']' and not first_member then {
            pos += 1
            break
        }
        let first_item = regex_parse_class_item(pattern, pos)
        pos = first_item.next_pos
        if not first_item.is_set and pos + 1 < plen and pattern[pos] == '-' and pattern[pos + 1] != ']' then {
            pos += 1
            let second_item = regex_parse_class_item(pattern, pos)
            pos = second_item.next_pos
            if not second_item.is_set then {
                regex_add_class_range(flags, specials, first_item.code, second_item.code)
            } else {
                regex_add_class_item(flags, specials, high_all, first_item)
                regex_add_class_item(flags, specials, high_all, second_item)
            }
        } else {
            regex_add_class_item(flags, specials, high_all, first_item)
        }
        first_member = false
    }
    let mutable high_negated = negated
    let mutable final_specials = specials
    if high_all[0] then {
        final_specials = []
        high_negated = not negated
    }
    return RegexClassParsed(
        set: regex_build_set(flags, final_specials, negated, high_negated),
        next_pos: pos,
    )
}

function regex_parse_braces(pattern: string, start: integer) -> RegexBrace {
    let plen = pattern.length()
    let mutable pos = start + 1
    let mutable minimum = 0
    let mutable has_minimum = false
    while pos < plen {
        let code = pattern[pos] as integer
        if code >= 48 and code <= 57 then {
            minimum = minimum * 10 + (code - 48)
            has_minimum = true
            pos += 1
        } else {
            break
        }
    }
    if not has_minimum then {
        return RegexBrace(valid: false, minimum: 0, maximum: 0, next_pos: start)
    }
    if pos < plen and pattern[pos] == '}' then {
        return RegexBrace(valid: true, minimum: minimum, maximum: minimum, next_pos: pos + 1)
    }
    if pos >= plen or pattern[pos] != ',' then {
        return RegexBrace(valid: false, minimum: 0, maximum: 0, next_pos: start)
    }
    pos += 1
    if pos < plen and pattern[pos] == '}' then {
        return RegexBrace(valid: true, minimum: minimum, maximum: -1, next_pos: pos + 1)
    }
    let mutable maximum = 0
    let mutable has_maximum = false
    while pos < plen {
        let code = pattern[pos] as integer
        if code >= 48 and code <= 57 then {
            maximum = maximum * 10 + (code - 48)
            has_maximum = true
            pos += 1
        } else {
            break
        }
    }
    if has_maximum and pos < plen and pattern[pos] == '}' then {
        if maximum < minimum then {
            maximum = minimum
        }
        return RegexBrace(valid: true, minimum: minimum, maximum: maximum, next_pos: pos + 1)
    }
    return RegexBrace(valid: false, minimum: 0, maximum: 0, next_pos: start)
}

function regex_parse_atom(pattern: string, start: integer, case_insensitive: boolean = false, multiline: boolean = false, dotall: boolean = false) -> RegexParsed {
    let plen = pattern.length()
    let ch = pattern[start]
    if ch == '(' then {
        let mutable inner_start = start + 1
        let mutable local_ci = case_insensitive
        let mutable local_ml = multiline
        let mutable local_dot = dotall
        if inner_start < plen and pattern[inner_start] == '?' then {
            inner_start += 1
            if inner_start >= plen then {
                return RegexParsed(node: RegexNode.regex_set_node(set: regex_set_empty()), next_pos: plen)
            }
            let kind = pattern[inner_start]
            if kind == ':' then {
                inner_start += 1
            } else if kind == 'P' and inner_start + 1 < plen and pattern[inner_start + 1] == '<' then {
                inner_start += 2
                while inner_start < plen and pattern[inner_start] != '>' {
                    inner_start += 1
                }
                if inner_start < plen then { inner_start += 1 }
            } else if kind == '=' or kind == '!' or kind == '>' or kind == '#' or (kind == '<' and inner_start + 1 < plen and (pattern[inner_start + 1] == '=' or pattern[inner_start + 1] == '!')) then {
                let mutable depth = 1
                let mutable pos = inner_start
                while pos < plen and depth > 0 {
                    if pattern[pos] == '\\' and pos + 1 < plen then {
                        pos += 2
                        continue
                    }
                    if pattern[pos] == '(' then { depth += 1 }
                    else if pattern[pos] == ')' then {
                        depth -= 1
                        if depth == 0 then { pos += 1; break }
                    }
                    pos += 1
                }
                return RegexParsed(node: RegexNode.regex_set_node(set: regex_set_empty()), next_pos: pos)
            } else {
                let mutable negate = false
                let mutable scanning = true
                let mutable scoped = false
                while inner_start < plen and scanning {
                    let flag = pattern[inner_start]
                    if flag == ':' then {
                        inner_start += 1
                        scoped = true
                        scanning = false
                    } else if flag == ')' then {
                        inner_start += 1
                        return RegexParsed(node: RegexNode.regex_empty_node, next_pos: inner_start)
                    } else if flag == '-' then {
                        negate = true
                        inner_start += 1
                    } else if flag == 'i' then {
                        local_ci = not negate
                        inner_start += 1
                    } else if flag == 'm' then {
                        local_ml = not negate
                        inner_start += 1
                    } else if flag == 's' then {
                        local_dot = not negate
                        inner_start += 1
                    } else if flag == 'U' or flag == 'u' then {
                        inner_start += 1
                    } else {
                        return RegexParsed(node: RegexNode.regex_set_node(set: regex_set_empty()), next_pos: plen)
                    }
                }
                if not scoped then {
                    return RegexParsed(node: RegexNode.regex_empty_node, next_pos: inner_start)
                }
            }
        }
        let inner = regex_parse_alternation(pattern, inner_start, local_ci, local_ml, local_dot)
        let mutable next_pos = inner.next_pos
        if next_pos < plen and pattern[next_pos] == ')' then {
            next_pos += 1
        }
        return RegexParsed(node: inner.node, next_pos: next_pos)
    }
    if ch == '[' then {
        let parsed = regex_parse_class(pattern, start)
        let mutable set = parsed.set
        if case_insensitive then { set = regex_fold_ascii_set(set) }
        return RegexParsed(
            node: RegexNode.regex_set_node(set: set),
            next_pos: parsed.next_pos,
        )
    }
    if ch == '.' then {
        let mutable set = regex_set_dot()
        if dotall then { set = regex_set_all_scalars() }
        return RegexParsed(
            node: RegexNode.regex_set_node(set: set),
            next_pos: start + 1,
        )
    }
    if ch == '^' then {
        if multiline then { return RegexParsed(node: RegexNode.regex_mbol_node, next_pos: start + 1) }
        return RegexParsed(node: RegexNode.regex_bol_node, next_pos: start + 1)
    }
    if ch == '$' then {
        if multiline then { return RegexParsed(node: RegexNode.regex_meol_node, next_pos: start + 1) }
        return RegexParsed(node: RegexNode.regex_eol_node, next_pos: start + 1)
    }
    if ch == '\\' then {
        return regex_parse_escape_node(pattern, start + 1, case_insensitive)
    }
    let mutable set = regex_set_single(ch as integer)
    if case_insensitive then { set = regex_fold_ascii_set(set) }
    return RegexParsed(
        node: RegexNode.regex_set_node(set: set),
        next_pos: start + 1,
    )
}

function regex_parse_sequence(pattern: string, start: integer, case_insensitive: boolean = false, multiline: boolean = false, dotall: boolean = false) -> RegexParsed {
    let plen = pattern.length()
    let mutable pos = start
    let mutable parts: [RegexNode] = []
    while pos < plen {
        let ch = pattern[pos]
        if ch == '|' or ch == ')' then {
            break
        }
        let atom = regex_parse_atom(pattern, pos, case_insensitive, multiline, dotall)
        let mutable node = atom.node
        pos = atom.next_pos
        if pos < plen then {
            let quantifier = pattern[pos]
            let mutable minimum = -1
            let mutable maximum = -1
            if quantifier == '*' then {
                minimum = 0
                maximum = -1
                pos += 1
            } else if quantifier == '+' then {
                minimum = 1
                maximum = -1
                pos += 1
            } else if quantifier == '?' then {
                minimum = 0
                maximum = 1
                pos += 1
            } else if quantifier == '{' then {
                let braces = regex_parse_braces(pattern, pos)
                if braces.valid then {
                    minimum = braces.minimum
                    maximum = braces.maximum
                    pos = braces.next_pos
                }
            }
            if minimum >= 0 then {
                let mutable lazy = false
                if pos < plen and pattern[pos] == '?' then {
                    lazy = true
                    pos += 1
                }
                if lazy then {
                    node = regex_make_repeat_lazy(node, minimum, maximum)
                } else {
                    node = regex_make_repeat(node, minimum, maximum)
                }
            }
        }
        parts.push(node)
    }
    return RegexParsed(node: regex_make_concat(parts), next_pos: pos)
}

function regex_parse_alternation(pattern: string, start: integer, case_insensitive: boolean = false, multiline: boolean = false, dotall: boolean = false) -> RegexParsed {
    let plen = pattern.length()
    let mutable pos = start
    let mutable branches: [RegexNode] = []
    let first = regex_parse_sequence(pattern, pos, case_insensitive, multiline, dotall)
    branches.push(first.node)
    pos = first.next_pos
    while pos < plen and pattern[pos] == '|' {
        pos += 1
        let branch = regex_parse_sequence(pattern, pos, case_insensitive, multiline, dotall)
        branches.push(branch.node)
        pos = branch.next_pos
    }
    return RegexParsed(node: regex_make_alt(branches), next_pos: pos)
}

function regex_table_union(a: [boolean], b: [boolean]) -> [boolean] {
    let mutable out: [boolean] = []
    let mutable i = 0
    while i < 256 {
        if a[i] or b[i] then {
            out.push(true)
        } else {
            out.push(false)
        }
        i += 1
    }
    return out
}

function regex_node_first(node: RegexNode) -> RegexFirst {
    when node is {
        RegexNode.regex_empty_node => {
            return RegexFirst(table: regex_zero_flags(), high_code: false, nullable: true)
        }
        RegexNode.regex_bol_node => {
            return RegexFirst(table: regex_zero_flags(), high_code: false, nullable: true)
        }
        RegexNode.regex_eol_node => {
            return RegexFirst(table: regex_zero_flags(), high_code: false, nullable: true)
        }
        RegexNode.regex_word_boundary_node => {
            return RegexFirst(table: regex_zero_flags(), high_code: false, nullable: true)
        }
        RegexNode.regex_no_word_boundary_node => {
            return RegexFirst(table: regex_zero_flags(), high_code: false, nullable: true)
        }
        RegexNode.regex_mbol_node => {
            return RegexFirst(table: regex_zero_flags(), high_code: false, nullable: true)
        }
        RegexNode.regex_meol_node => {
            return RegexFirst(table: regex_zero_flags(), high_code: false, nullable: true)
        }
        RegexNode.regex_set_node(set) => {
            let high = set.negated or set.specials.length() > 0
            return RegexFirst(table: set.table, high_code: high, nullable: false)
        }
        RegexNode.regex_concat_node(parts) => {
            let mutable table = regex_zero_flags()
            let mutable high = false
            let mutable nullable = true
            let mutable i = 0
            while i < parts.length() and nullable {
                let part = regex_node_first(parts[i])
                table = regex_table_union(table, part.table)
                if part.high_code then {
                    high = true
                }
                if not part.nullable then {
                    nullable = false
                }
                i += 1
            }
            return RegexFirst(table: table, high_code: high, nullable: nullable)
        }
        RegexNode.regex_alt_node(parts) => {
            let mutable table = regex_zero_flags()
            let mutable high = false
            let mutable nullable = false
            let mutable i = 0
            while i < parts.length() {
                let branch = regex_node_first(parts[i])
                table = regex_table_union(table, branch.table)
                if branch.high_code then {
                    high = true
                }
                if branch.nullable then {
                    nullable = true
                }
                i += 1
            }
            return RegexFirst(table: table, high_code: high, nullable: nullable)
        }
        RegexNode.regex_repeat_node(child, minimum, maximum) => {
            let inner = regex_node_first(child)
            let mutable nullable = inner.nullable
            if minimum == 0 or maximum == 0 then {
                nullable = true
            }
            return RegexFirst(table: inner.table, high_code: inner.high_code, nullable: nullable)
        }
        RegexNode.regex_repeat_lazy_node(child, minimum, maximum) => {
            let inner = regex_node_first(child)
            let mutable nullable = inner.nullable
            if minimum == 0 or maximum == 0 then {
                nullable = true
            }
            return RegexFirst(table: inner.table, high_code: inner.high_code, nullable: nullable)
        }
    }
}

function regex_dummy_set() -> RegexSet {
    let mutable flags = regex_blank_flags()
    let mutable specials: [integer] = []
    return regex_make_set(flags, specials, false)
}

function regex_emit(mutable comp: RegexCompiler, op: integer, set: RegexSet, first: integer, second: integer, loop_id: integer) -> integer {
    comp.insts.push(RegexInst(op: op, set: set, first: first, second: second, loop_id: loop_id))
    return comp.insts.length() - 1
}

function regex_patch_first(mutable comp: RegexCompiler, index: integer, value: integer) {
    let inst = comp.insts[index]
    comp.insts[index] = RegexInst(
        op: inst.op,
        set: inst.set,
        first: value,
        second: inst.second,
        loop_id: inst.loop_id,
    )
}

function regex_patch_second(mutable comp: RegexCompiler, index: integer, value: integer) {
    let inst = comp.insts[index]
    comp.insts[index] = RegexInst(
        op: inst.op,
        set: inst.set,
        first: inst.first,
        second: value,
        loop_id: inst.loop_id,
    )
}

function regex_node_single_set(node: RegexNode) -> RegexSetFind {
    when node is {
        RegexNode.regex_set_node(set) => {
            return RegexSetFind(found: true, set: set)
        }
        _ => {
            return RegexSetFind(found: false, set: regex_dummy_set())
        }
    }
}

function regex_compile_node(mutable comp: RegexCompiler, node: RegexNode, dummy: RegexSet) {
    when node is {
        RegexNode.regex_empty_node => {
        }
        RegexNode.regex_bol_node => {
            regex_emit(comp, REGEX_OP_BOL, dummy, 0, 0, 0)
        }
        RegexNode.regex_eol_node => {
            regex_emit(comp, REGEX_OP_EOL, dummy, 0, 0, 0)
        }
        RegexNode.regex_word_boundary_node => {
            regex_emit(comp, REGEX_OP_WORD_BOUNDARY, dummy, 0, 0, 0)
        }
        RegexNode.regex_no_word_boundary_node => {
            regex_emit(comp, REGEX_OP_NO_WORD_BOUNDARY, dummy, 0, 0, 0)
        }
        RegexNode.regex_mbol_node => {
            regex_emit(comp, REGEX_OP_MBOL, dummy, 0, 0, 0)
        }
        RegexNode.regex_meol_node => {
            regex_emit(comp, REGEX_OP_MEOL, dummy, 0, 0, 0)
        }
        RegexNode.regex_set_node(set) => {
            regex_emit(comp, REGEX_OP_CHAR, set, 0, 0, 0)
        }
        RegexNode.regex_concat_node(parts) => {
            let mutable i = 0
            while i < parts.length() {
                regex_compile_node(comp, parts[i], dummy)
                i += 1
            }
        }
        RegexNode.regex_alt_node(parts) => {
            let mutable jump_pcs: [integer] = []
            let mutable i = 0
            while i < parts.length() {
                if i + 1 < parts.length() then {
                    let split_pc = regex_emit(comp, REGEX_OP_SPLIT, dummy, 0, 0, 0)
                    regex_patch_first(comp, split_pc, comp.insts.length())
                    regex_compile_node(comp, parts[i], dummy)
                    let jump_pc = regex_emit(comp, REGEX_OP_JUMP, dummy, 0, 0, 0)
                    jump_pcs.push(jump_pc)
                    regex_patch_second(comp, split_pc, comp.insts.length())
                } else {
                    regex_compile_node(comp, parts[i], dummy)
                }
                i += 1
            }
            let end_pc = comp.insts.length()
            let mutable j = 0
            while j < jump_pcs.length() {
                regex_patch_first(comp, jump_pcs[j], end_pc)
                j += 1
            }
        }
        RegexNode.regex_repeat_node(child, minimum, maximum) => {
            let single = regex_node_single_set(child)
            let mutable copied = 0
            while copied < minimum {
                regex_compile_node(comp, child, dummy)
                copied += 1
            }
            if maximum == -1 then {
                if single.found then {
                    regex_emit(comp, REGEX_OP_STAR, single.set, 0, 0, 0)
                } else {
                    let loop_id = comp.next_loop
                    comp.next_loop = loop_id + 1
                    let loop_start = comp.insts.length()
                    let split_pc = regex_emit(comp, REGEX_OP_SPLIT, dummy, 0, 0, 0)
                    regex_patch_first(comp, split_pc, loop_start + 1)
                    regex_emit(comp, REGEX_OP_MARK, dummy, 0, 0, loop_id)
                    regex_compile_node(comp, child, dummy)
                    regex_emit(comp, REGEX_OP_CHECK, dummy, 0, 0, loop_id)
                    regex_emit(comp, REGEX_OP_JUMP, dummy, loop_start, 0, 0)
                    regex_patch_second(comp, split_pc, comp.insts.length())
                }
            } else {
                let mutable optionals = maximum - minimum
                while optionals > 0 {
                    let split_pc = regex_emit(comp, REGEX_OP_SPLIT, dummy, 0, 0, 0)
                    regex_patch_first(comp, split_pc, comp.insts.length())
                    regex_compile_node(comp, child, dummy)
                    regex_patch_second(comp, split_pc, comp.insts.length())
                    optionals -= 1
                }
            }
        }
        RegexNode.regex_repeat_lazy_node(child, minimum, maximum) => {
            let mutable copied = 0
            while copied < minimum {
                regex_compile_node(comp, child, dummy)
                copied += 1
            }
            if maximum == -1 then {
                let loop_id = comp.next_loop
                comp.next_loop = loop_id + 1
                let loop_start = comp.insts.length()
                let split_pc = regex_emit(comp, REGEX_OP_SPLIT, dummy, 0, 0, 0)
                let body_start = comp.insts.length()
                regex_emit(comp, REGEX_OP_MARK, dummy, 0, 0, loop_id)
                regex_compile_node(comp, child, dummy)
                regex_emit(comp, REGEX_OP_CHECK, dummy, 0, 0, loop_id)
                regex_emit(comp, REGEX_OP_JUMP, dummy, loop_start, 0, 0)
                let after = comp.insts.length()
                regex_patch_first(comp, split_pc, after)
                regex_patch_second(comp, split_pc, body_start)
            } else {
                let mutable optionals = maximum - minimum
                while optionals > 0 {
                    let split_pc = regex_emit(comp, REGEX_OP_SPLIT, dummy, 0, 0, 0)
                    let body_start = comp.insts.length()
                    regex_compile_node(comp, child, dummy)
                    let after = comp.insts.length()
                    regex_patch_first(comp, split_pc, after)
                    regex_patch_second(comp, split_pc, body_start)
                    optionals -= 1
                }
            }
        }
    }
}

record RegexPrefixResult {
    complete: boolean,
    table: [boolean],
}

record RegexPairResult {
    ok: boolean,
    words: [integer],
}

function regex_prefix_scan_after(pc: integer, ops: [integer], firsts: [integer], seconds: [integer], tables: [[boolean]], mutable seen: [boolean]) -> RegexPrefixResult {
    if pc < 0 or pc >= ops.length() then {
        return RegexPrefixResult(complete: false, table: regex_zero_flags())
    }
    if seen[pc] then {
        return RegexPrefixResult(complete: false, table: regex_zero_flags())
    }
    seen[pc] = true
    let op = ops[pc]
    if op == REGEX_OP_CHAR then {
        return RegexPrefixResult(complete: true, table: tables[pc])
    }
    if op == REGEX_OP_SPLIT then {
        let left = regex_prefix_scan_after(firsts[pc], ops, firsts, seconds, tables, seen)
        let right = regex_prefix_scan_after(seconds[pc], ops, firsts, seconds, tables, seen)
        return RegexPrefixResult(complete: left.complete and right.complete, table: regex_table_union(left.table, right.table))
    }
    if op == REGEX_OP_JUMP then {
        return regex_prefix_scan_after(firsts[pc], ops, firsts, seconds, tables, seen)
    }
    if op == REGEX_OP_BOL or op == REGEX_OP_EOL or op == REGEX_OP_MARK or op == REGEX_OP_CHECK or op == REGEX_OP_WORD_BOUNDARY or op == REGEX_OP_NO_WORD_BOUNDARY or op == REGEX_OP_MBOL or op == REGEX_OP_MEOL then {
        return regex_prefix_scan_after(pc + 1, ops, firsts, seconds, tables, seen)
    }
    return RegexPrefixResult(complete: false, table: regex_zero_flags())
}

function regex_prefix_add_pairs(mutable words: [integer], left: [boolean], right: [boolean]) {
    let mutable c1 = 0
    while c1 < 256 {
        if left[c1] then {
            let row_base = c1 * 4
            let mutable c2 = 0
            while c2 < 256 {
                if right[c2] then {
                    let row = row_base + (c2 >> 6)
                    words[row] = words[row] | (1 << (c2 & 63))
                }
                c2 += 1
            }
        }
        c1 += 1
    }
}

function regex_prefix_scan_first(pc: integer, ops: [integer], firsts: [integer], seconds: [integer], tables: [[boolean]], mutable words: [integer], mutable seen: [boolean]) -> boolean {
    if pc < 0 or pc >= ops.length() then { return false }
    if seen[pc] then { return false }
    seen[pc] = true
    let op = ops[pc]
    if op == REGEX_OP_CHAR then {
        let after = regex_prefix_scan_after(pc + 1, ops, firsts, seconds, tables, seen)
        if not after.complete then { return false }
        regex_prefix_add_pairs(words, tables[pc], after.table)
        return true
    }
    if op == REGEX_OP_SPLIT then {
        let left = regex_prefix_scan_first(firsts[pc], ops, firsts, seconds, tables, words, seen)
        let right = regex_prefix_scan_first(seconds[pc], ops, firsts, seconds, tables, words, seen)
        return left and right
    }
    if op == REGEX_OP_JUMP then {
        return regex_prefix_scan_first(firsts[pc], ops, firsts, seconds, tables, words, seen)
    }
    if op == REGEX_OP_BOL or op == REGEX_OP_EOL or op == REGEX_OP_MARK or op == REGEX_OP_CHECK or op == REGEX_OP_WORD_BOUNDARY or op == REGEX_OP_NO_WORD_BOUNDARY or op == REGEX_OP_MBOL or op == REGEX_OP_MEOL then {
        return regex_prefix_scan_first(pc + 1, ops, firsts, seconds, tables, words, seen)
    }
    return false
}

function regex_build_pair_table(ops: [integer], firsts: [integer], seconds: [integer], tables: [[boolean]]) -> RegexPairResult {
    let mutable words: [integer] = []
    let mutable i = 0
    while i < 1024 {
        words.push(0)
        i += 1
    }
    let mutable seen: [boolean] = []
    i = 0
    while i < ops.length() {
        seen.push(false)
        i += 1
    }
    let ok = regex_prefix_scan_first(0, ops, firsts, seconds, tables, words, seen)
    return RegexPairResult(ok: ok, words: words)
}

function regex_compile(pattern: string) -> RegexProgram {
    let mutable ci = false
    let mutable ml = false
    let mutable dot = false
    let mutable source = pattern
    let mutable scanning = true
    while scanning and source.length() >= 4 and source[0] == '(' and source[1] == '?' and source[3] == ')' {
        let flag = source[2]
        if flag == 'i' then { ci = true } else if flag == 'm' then { ml = true } else if flag == 's' then { dot = true } else { scanning = false }
        if scanning then { source = source[from 4 until source.length()] }
    }
    let parsed = regex_parse_alternation(source, 0, ci, ml, dot)
    let mutable insts: [RegexInst] = []
    let mutable mut_comp = RegexCompiler(insts: insts, next_loop: 0)
    let dummy = regex_dummy_set()
    regex_compile_node(mut_comp, parsed.node, dummy)
    regex_emit(mut_comp, REGEX_OP_MATCH, dummy, 0, 0, 0)
    let first = regex_node_first(parsed.node)
    let mutable ops: [integer] = []
    let mutable sets: [RegexSet] = []
    let mutable tables: [[boolean]] = []
    let mutable firsts: [integer] = []
    let mutable seconds: [integer] = []
    let mutable loop_ids: [integer] = []
    let mutable i = 0
    while i < mut_comp.insts.length() {
        let inst = mut_comp.insts[i]
        ops.push(inst.op)
        sets.push(inst.set)
        tables.push(inst.set.table)
        firsts.push(inst.first)
        seconds.push(inst.second)
        loop_ids.push(inst.loop_id)
        i += 1
    }
    let pair_result = regex_build_pair_table(ops, firsts, seconds, tables)
    let pair_ok = pair_result.ok and not first.nullable
    return RegexProgram(
        insts: mut_comp.insts,
        first_table: first.table,
        first_any: first.high_code,
        nullable: first.nullable,
        loop_count: mut_comp.next_loop,
        ops: ops,
        sets: sets,
        tables: tables,
        first: firsts,
        second: seconds,
        loop_id: loop_ids,
        pair_ok: pair_ok,
        pair: pair_result.words,
    )
}

function regex_new_scratch(program: RegexProgram) -> RegexScratch {
    let mutable loop_pos: [integer] = []
    let mutable i = 0
    while i < program.loop_count {
        loop_pos.push(0)
        i += 1
    }
    let mutable stack: [integer] = []
    let mutable trail: [integer] = []
    return RegexScratch(
        stack: stack,
        trail: trail,
        loop_pos: loop_pos,
        trail_len: 0,
    )
}

function regex_match_from(program: RegexProgram, start_pos: integer, text: string, text_length: integer, mutable scratch: RegexScratch) -> integer {
    let ops = program.ops
    let firsts = program.first
    let seconds = program.second
    let loop_ids = program.loop_id
    let sets = program.sets
    let tables = program.tables
    let mutable loop_pos = scratch.loop_pos
    let mutable stack = scratch.stack
    let mutable mut_trail = scratch.trail
    let mutable tl = scratch.trail_len
    while tl > 0 {
        tl -= 1
        let trial = mut_trail[tl * 2]
        loop_pos[trial] = mut_trail[tl * 2 + 1]
    }
    scratch.trail_len = 0
    let mutable sp = 0
    let mutable pc = 0
    let mutable pos = start_pos
    loop {
        let mutable failed = false
        while not failed {
            let op = ops[pc]
            if op == REGEX_OP_MATCH then {
                scratch.trail_len = tl
                return pos
            } else if op == REGEX_OP_CHAR then {
                if pos < text_length then {
                    let code = text[pos] as integer
                    let mutable matched = false
                    if code >= 0 and code < 256 then {
                        matched = tables[pc][code]
                    } else {
                        matched = regex_set_matches(sets[pc], code)
                    }
                    if matched then {
                        pos += 1
                        pc += 1
                    } else {
                        failed = true
                    }
                } else {
                    failed = true
                }
            } else if op == REGEX_OP_STAR then {
                let table = tables[pc]
                let set = sets[pc]
                let run_start = pos
                let mutable run_end = pos
                while run_end < text_length {
                    let code = text[run_end] as integer
                    let mutable matched = false
                    if code >= 0 and code < 256 then {
                        matched = table[code]
                    } else {
                        matched = regex_set_matches(set, code)
                    }
                    if not matched then {
                        break
                    }
                    run_end += 1
                }
                if run_end > run_start then {
                    let base = sp * 5
                    if base + 4 < stack.length() then {
                        stack[base] = 1
                        stack[base + 1] = pc + 1
                        stack[base + 2] = run_end - 1
                        stack[base + 3] = run_start
                        stack[base + 4] = tl
                    } else {
                        stack.push(1)
                        stack.push(pc + 1)
                        stack.push(run_end - 1)
                        stack.push(run_start)
                        stack.push(tl)
                    }
                    sp += 1
                }
                pos = run_end
                pc += 1
            } else if op == REGEX_OP_SPLIT then {
                let base = sp * 5
                if base + 4 < stack.length() then {
                    stack[base] = 0
                    stack[base + 1] = seconds[pc]
                    stack[base + 2] = pos
                    stack[base + 3] = 0
                    stack[base + 4] = tl
                } else {
                    stack.push(0)
                    stack.push(seconds[pc])
                    stack.push(pos)
                    stack.push(0)
                    stack.push(tl)
                }
                sp += 1
                pc = firsts[pc]
            } else if op == REGEX_OP_JUMP then {
                pc = firsts[pc]
            } else if op == REGEX_OP_BOL then {
                if pos == 0 then {
                    pc += 1
                } else {
                    failed = true
                }
            } else if op == REGEX_OP_EOL then {
                if pos == text_length then {
                    pc += 1
                } else {
                    failed = true
                }
            } else if op == REGEX_OP_MBOL then {
                if pos == 0 or text[pos - 1] == '\n' then { pc += 1 } else { failed = true }
            } else if op == REGEX_OP_MEOL then {
                if pos == text_length or text[pos] == '\n' then { pc += 1 } else { failed = true }
            } else if op == REGEX_OP_WORD_BOUNDARY or op == REGEX_OP_NO_WORD_BOUNDARY then {
                let mutable before = false
                let mutable after = false
                if pos > 0 then {
                    let c = text[pos - 1] as integer
                    before = (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95
                }
                if pos < text_length then {
                    let c = text[pos] as integer
                    after = (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or c == 95
                }
                let boundary = before != after
                if (op == REGEX_OP_WORD_BOUNDARY and boundary) or (op == REGEX_OP_NO_WORD_BOUNDARY and not boundary) then {
                    pc += 1
                } else {
                    failed = true
                }
            } else if op == REGEX_OP_MARK then {
                let lid = loop_ids[pc]
                let tbase = tl * 2
                if tbase + 1 < mut_trail.length() then {
                    mut_trail[tbase] = lid
                    mut_trail[tbase + 1] = loop_pos[lid]
                } else {
                    mut_trail.push(lid)
                    mut_trail.push(loop_pos[lid])
                }
                tl += 1
                loop_pos[lid] = pos
                pc += 1
            } else if op == REGEX_OP_CHECK then {
                if pos == loop_pos[loop_ids[pc]] then {
                    failed = true
                } else {
                    pc += 1
                }
            } else {
                failed = true
            }
        }
        let mutable found = false
        let mutable next_pc = 0
        let mutable next_pos = 0
        while sp > 0 and not found {
            sp -= 1
            let base = sp * 5
            let kind = stack[base]
            let frame_pc = stack[base + 1]
            let frame_pos = stack[base + 2]
            let frame_aux = stack[base + 3]
            let frame_trail = stack[base + 4]
            while tl > frame_trail {
                tl -= 1
                let trial = mut_trail[tl * 2]
                loop_pos[trial] = mut_trail[tl * 2 + 1]
            }
            if kind == 0 then {
                next_pc = frame_pc
                next_pos = frame_pos
                found = true
            } else {
                if frame_pos >= frame_aux then {
                    if frame_pos > frame_aux then {
                        stack[base + 2] = frame_pos - 1
                        sp += 1
                    }
                    next_pc = frame_pc
                    next_pos = frame_pos
                    found = true
                }
            }
        }
        if not found then {
            scratch.trail_len = tl
            return -1
        }
        pc = next_pc
        pos = next_pos
    }
    return -1
}

function regex_should_try(program: RegexProgram, text: string, text_length: integer, pos: integer) -> boolean {
    if program.nullable then {
        return true
    }
    if pos >= text_length then {
        return false
    }
    let code = text[pos] as integer
    if code >= 0 and code < 256 then {
        return program.first_table[code]
    }
    return program.first_any
}

function regex_find_from(program: RegexProgram, text: string, text_length: integer, start: integer, mutable scratch: RegexScratch) -> RegexFind {
    let mutable pos = start
    if pos < 0 then {
        pos = 0
    }
    let first_table = program.first_table
    let has_first_table = not program.nullable
    let first_any = program.first_any
    let use_pairs = program.pair_ok
    let pair_words = program.pair
    while pos <= text_length {
        let mutable attempt = not has_first_table
        if use_pairs then {
            if pos + 1 < text_length then {
                let c1 = text[pos] as integer
                let c2 = text[pos + 1] as integer
                if c1 >= 0 and c1 < 256 and c2 >= 0 and c2 < 256 then {
                    let word = pair_words[(c1 << 2) + (c2 >> 6)]
                    attempt = ((word >> (c2 & 63)) & 1) == 1
                } else if has_first_table then {
                    if c1 >= 0 and c1 < 256 then {
                        attempt = first_table[c1]
                    } else {
                        attempt = first_any
                    }
                }
            } else {
                attempt = false
            }
        } else if has_first_table and pos < text_length then {
            let code = text[pos] as integer
            if code >= 0 and code < 256 then {
                attempt = first_table[code]
            } else {
                attempt = first_any
            }
        }
        if attempt then {
            let end = regex_match_from(program, pos, text, text_length, scratch)
            if end >= 0 then {
                return RegexFind(found: true, start: pos, end: end)
            }
        }
        pos += 1
    }
    return RegexFind(found: false, start: -1, end: -1)
}

function regex_find(pattern: string, text: string, start_index: integer) -> RegexFind {
    let program = regex_compile(pattern)
    let mutable scratch = regex_new_scratch(program)
    return regex_find_from(program, text, text.length(), start_index, scratch)
}

function regex_contains(pattern: string, text: string) -> boolean {
    let found = regex_find(pattern, text, 0)
    return found.found
}

function regex_count(pattern: string, text: string) -> integer {
    let program = regex_compile(pattern)
    let text_length = text.length()
    let mutable scratch = regex_new_scratch(program)
    let mutable count = 0
    let mutable pos = 0
    while pos <= text_length {
        let found = regex_find_from(program, text, text_length, pos, scratch)
        if not found.found then {
            break
        }
        count += 1
        if found.end > found.start then {
            pos = found.end
        } else {
            pos = found.start + 1
        }
    }
    return count
}

function regex_replace(pattern: string, text: string, replacement: string) -> string {
    let program = regex_compile(pattern)
    let text_length = text.length()
    let mutable scratch = regex_new_scratch(program)
    let mutable out = new_string_builder()
    let mutable pos = 0
    let mutable last = 0
    while pos <= text_length {
        let found = regex_find_from(program, text, text_length, pos, scratch)
        if not found.found then {
            break
        }
        if found.start > last then {
            out.append(text[from last until found.start])
        }
        out.append(replacement)
        if found.end > found.start then {
            last = found.end
            pos = found.end
        } else {
            last = found.start
            pos = found.start + 1
        }
    }
    if last < text_length then {
        out.append(text[from last until text_length])
    }
    return out.to_string()
}

// Additional navigation helpers built on the compiled program API.

function regex_find_all(pattern: string, text: string) -> [RegexFind] {
    let program = regex_compile(pattern)
    let text_length = text.length()
    let mutable scratch = regex_new_scratch(program)
    let mutable out: [RegexFind] = []
    let mutable pos = 0
    while pos <= text_length {
        let found = regex_find_from(program, text, text_length, pos, scratch)
        if not found.found then {
            break
        }
        out.push(found)
        if found.end > found.start then {
            pos = found.end
        } else {
            pos = found.start + 1
        }
    }
    return out
}

function regex_full_match(pattern: string, text: string) -> boolean {
    let program = regex_compile(pattern)
    let mutable scratch = regex_new_scratch(program)
    let text_length = text.length()
    let end = regex_match_from(program, 0, text, text_length, scratch)
    return end == text_length and end >= 0
}

function regex_split(pattern: string, text: string) -> [string] {
    let program = regex_compile(pattern)
    let text_length = text.length()
    let mutable scratch = regex_new_scratch(program)
    let mutable parts: [string] = []
    let mutable pos = 0
    let mutable last = 0
    while pos <= text_length {
        let found = regex_find_from(program, text, text_length, pos, scratch)
        if not found.found then {
            break
        }
        if found.start > last then {
            parts.push(text[from last until found.start])
        } else {
            parts.push("")
        }
        if found.end > found.start then {
            last = found.end
            pos = found.end
        } else {
            last = found.start
            pos = found.start + 1
        }
    }
    if last <= text_length then {
        parts.push(text[from last until text_length])
    }
    return parts
}

function regex_quote(text: string) -> string {
    let specials: [character] = ['\\', '.', '^', '$', '|', '?', '*', '+', '(', ')', '[', ']', '{', '}']
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        let mutable is_special = false
        let mutable i = 0
        while i < specials.length() {
            if specials[i] == ch then {
                is_special = true
                break
            }
            i += 1
        }
        if is_special then {
            out.append("\\")
        }
        out.append_char(ch)
        index += 1
    }
    return out.to_string()
}
