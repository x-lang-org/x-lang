// X standard library: build constraint expression parsing (module goconstraint)
//
// Implements the public surface of Go's go/build/constraint package: parsing
// //go:build and legacy // +build lines into boolean expressions, expression
// evaluation and formatting, PlusBuildLines rewriting, and GoVersion.

module goconstraint

import errors
import strings
import unicode

alias ConstraintExpr = integer

constant CONSTRAINT_TAG = 0
constant CONSTRAINT_NOT = 1
constant CONSTRAINT_AND = 2
constant CONSTRAINT_OR = 3
constant CONSTRAINT_AND_TAG = CONSTRAINT_AND
constant CONSTRAINT_OR_TAG = CONSTRAINT_OR
constant CONSTRAINT_NOT_TAG = CONSTRAINT_NOT
constant CONSTRAINT_TAG_TAG = CONSTRAINT_TAG
alias SyntaxErrorNode = Error
constant CONSTRAINT_MAX_SIZE = 1000
constant CONSTRAINT_MAX_OLD_SIZE = 100

record ConstraintNode {
    kind: integer,
    tag: string,
    left: Option<ConstraintNode>,
    right: Option<ConstraintNode>,
}

function goconstraint_tag(name: string) -> ConstraintNode {
    return ConstraintNode(kind: CONSTRAINT_TAG, tag: name, left: Option.none, right: Option.none)
}

function goconstraint_not(x: ConstraintNode) -> ConstraintNode {
    return ConstraintNode(kind: CONSTRAINT_NOT, tag: "", left: Option.some(value: x), right: Option.none)
}

function goconstraint_and(x: ConstraintNode, y: ConstraintNode) -> ConstraintNode {
    return ConstraintNode(kind: CONSTRAINT_AND, tag: "", left: Option.some(value: x), right: Option.some(value: y))
}

function goconstraint_or(x: ConstraintNode, y: ConstraintNode) -> ConstraintNode {
    return ConstraintNode(kind: CONSTRAINT_OR, tag: "", left: Option.some(value: x), right: Option.some(value: y))
}

function goconstraint_is_go_build(line: string) -> boolean {
    let mutable text = line
    if text.length() > 0 and text[text.length() - 1] == '\n' then {
        text = text[from 0 until text.length() - 1]
    }
    let mutable index = 0
    while index < text.length() {
        if text[index] == '\n' then {
            return false
        }
        index += 1
    }
    let prefix = "//go:build"
    if text.length() < prefix.length() then {
        return false
    }
    let mutable k = 0
    while k < prefix.length() {
        if text[k] != prefix[k] then {
            return false
        }
        k += 1
    }
    if text.length() == prefix.length() then {
        return true
    }
    let next = text[prefix.length()]
    return next == ' ' or next == '\t' or next == '\r'
}

function goconstraint_is_plus_build(line: string) -> boolean {
    let mutable text = line
    if text.length() > 0 and text[text.length() - 1] == '\n' then {
        text = text[from 0 until text.length() - 1]
    }
    let mutable index = 0
    while index < text.length() {
        if text[index] == '\n' then {
            return false
        }
        index += 1
    }
    if text.length() < 2 or text[0] != '/' or text[1] != '/' then {
        return false
    }
    let mutable start = 2
    while start < text.length() and (text[start] == ' ' or text[start] == '\t') {
        start += 1
    }
    let prefix = "+build"
    if text.length() - start < prefix.length() then {
        return false
    }
    let mutable k = 0
    while k < prefix.length() {
        if text[start + k] != prefix[k] then {
            return false
        }
        k += 1
    }
    let after = start + prefix.length()
    if after == text.length() then {
        return true
    }
    let next = text[after]
    return next == ' ' or next == '\t' or next == '\r'
}

function goconstraint_split_go_build(line: string) -> Option<string> {
    let mutable text = line
    if text.length() > 0 and text[text.length() - 1] == '\n' then {
        text = text[from 0 until text.length() - 1]
    }
    let mutable index = 0
    while index < text.length() {
        if text[index] == '\n' then {
            return Option.none
        }
        index += 1
    }
    if not goconstraint_is_go_build(text) then {
        return Option.none
    }
    let trimmed = strings.trim(text)
    let body = trimmed[from 10 until trimmed.length()]
    return Option.some(value: strings.trim(body))
}

function goconstraint_split_plus_build(line: string) -> Option<string> {
    let mutable text = line
    if text.length() > 0 and text[text.length() - 1] == '\n' then {
        text = text[from 0 until text.length() - 1]
    }
    let mutable index = 0
    while index < text.length() {
        if text[index] == '\n' then {
            return Option.none
        }
        index += 1
    }
    if not goconstraint_is_plus_build(text) then {
        return Option.none
    }
    let trimmed = strings.trim(text[from 2 until text.length()])
    let body = trimmed[from 6 until trimmed.length()]
    return Option.some(value: strings.trim(body))
}

function goconstraint_is_tag_char(ch: character) -> boolean {
    return unicode.is_letter(ch) or unicode.is_decimal_digit(ch) or ch == '_' or ch == '.'
}

function goconstraint_is_valid_tag(word: string) -> boolean {
    if word.length() == 0 then {
        return false
    }
    let mutable i = 0
    while i < word.length() {
        if not goconstraint_is_tag_char(word[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function goconstraint_op_prec(op: string) -> integer {
    if op == "||" then { return 1 }
    if op == "&&" then { return 2 }
    return 3
}

function goconstraint_combine(op: string, left: ConstraintNode, right: ConstraintNode) -> ConstraintNode {
    if op == "&&" then {
        return goconstraint_and(left, right)
    }
    return goconstraint_or(left, right)
}

function goconstraint_parse_expr(text: string) -> Result<ConstraintNode, Error> {
    let length = text.length()
    let mutable pos = 0
    let mutable failed = false
    let mutable message = ""
    let mutable toks: [string] = []
    let mutable is_tags: [boolean] = []
    let mutable offsets: [integer] = []
    while pos < length and not failed {
        while pos < length and (text[pos] == ' ' or text[pos] == '\t') {
            pos += 1
        }
        if pos >= length then {
            break
        }
        let start = pos
        let ch = text[pos]
        if ch == '(' or ch == ')' or ch == '!' then {
            toks.push(string(ch))
            is_tags.push(false)
            offsets.push(start)
            pos += 1
        } else if ch == '&' or ch == '|' then {
            if pos + 1 >= length or text[pos + 1] != ch then {
                failed = true
                message = "invalid syntax at " + string(ch)
            } else {
                toks.push(string(ch) + string(ch))
                is_tags.push(false)
                offsets.push(start)
                pos += 2
            }
        } else {
            let mutable end = pos
            while end < length and goconstraint_is_tag_char(text[end]) {
                end += 1
            }
            if end == pos then {
                failed = true
                message = "invalid syntax at " + string(ch)
            } else {
                toks.push(text[from pos until end])
                is_tags.push(true)
                offsets.push(start)
                pos = end
            }
        }
    }
    if failed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: message))
    }
    toks.push("")
    is_tags.push(false)
    offsets.push(length)
    let mutable values: [ConstraintNode] = []
    let mutable ops: [string] = []
    let mutable expect_operand = true
    let mutable parse_error = false
    let mutable parse_pos = 0
    let mutable index = 0
    let mutable stop = false
    while index < toks.length() and not stop {
        let tok = toks[index]
        if tok.length() == 0 then {
            stop = true
        } else if expect_operand then {
            if is_tags[index] then {
                values.push(goconstraint_tag(tok))
                expect_operand = false
                // apply any pending prefix ! operators
                let mutable applying = true
                while applying and ops.length() > 0 {
                    if ops[ops.length() - 1] == "!" then {
                        ops.pop()
                        let v = values[values.length() - 1]
                        values[values.length() - 1] = goconstraint_not(v)
                    } else {
                        applying = false
                    }
                }
                index += 1
            } else if tok == "!" then {
                let mutable prev_bang = false
                if ops.length() > 0 and ops[ops.length() - 1] == "!" and ops.length() > 0 then {
                    // determine if the preceding token was also ! (already pushed)
                    prev_bang = true
                }
                // double negation check via the previous source token
                if index > 0 and toks[index - 1] == "!" and not is_tags[index - 1] then {
                    parse_error = true
                    parse_pos = offsets[index]
                    message = "double negation not allowed"
                    stop = true
                } else {
                    ops.push("!")
                    index += 1
                }
            } else if tok == "(" then {
                ops.push("(")
                index += 1
            } else {
                parse_error = true
                parse_pos = offsets[index]
                message = "unexpected token " + tok
                stop = true
            }
        } else {
            if tok == ")" then {
                let mutable found_paren = false
                while ops.length() > 0 and not found_paren and not parse_error {
                    let top = ops[ops.length() - 1]
                    if top == "(" then {
                        ops.pop()
                        found_paren = true
                    } else if top == "!" then {
                        ops.pop()
                        if values.length() == 0 then {
                            parse_error = true
                            message = "unexpected token )"
                        } else {
                            let v = values[values.length() - 1]
                            values[values.length() - 1] = goconstraint_not(v)
                        }
                    } else {
                        ops.pop()
                        if values.length() < 2 then {
                            parse_error = true
                            message = "unexpected token )"
                        } else {
                            let right = values[values.length() - 1]
                            let left = values[values.length() - 2]
                            let count = values.length()
                            values[count - 2] = goconstraint_combine(top, left, right)
                            values.pop()
                        }
                    }
                }
                if not found_paren and not parse_error then {
                    parse_error = true
                    parse_pos = offsets[index]
                    message = "unexpected token )"
                }
                if not parse_error then {
                    // apply pending prefix ! operators before the '('
                    let mutable applying = true
                    while applying and ops.length() > 0 {
                        if ops[ops.length() - 1] == "!" then {
                            ops.pop()
                            let v = values[values.length() - 1]
                            values[values.length() - 1] = goconstraint_not(v)
                        } else {
                            applying = false
                        }
                    }
                    index += 1
                }
            } else if tok == "&&" or tok == "||" then {
                let prec = goconstraint_op_prec(tok)
                let mutable popping = true
                while ops.length() > 0 and popping and not parse_error {
                    let top = ops[ops.length() - 1]
                    if top == "(" then {
                        popping = false
                    } else if top == "!" then {
                        ops.pop()
                        if values.length() == 0 then {
                            parse_error = true
                            message = "unexpected token " + tok
                        } else {
                            let v = values[values.length() - 1]
                            values[values.length() - 1] = goconstraint_not(v)
                        }
                    } else if goconstraint_op_prec(top) >= prec then {
                        ops.pop()
                        if values.length() < 2 then {
                            parse_error = true
                            message = "unexpected token " + tok
                        } else {
                            let right = values[values.length() - 1]
                            let left = values[values.length() - 2]
                            let count = values.length()
                            values[count - 2] = goconstraint_combine(top, left, right)
                            values.pop()
                        }
                    } else {
                        popping = false
                    }
                }
                ops.push(tok)
                expect_operand = true
                index += 1
            } else {
                parse_error = true
                parse_pos = offsets[index]
                message = "unexpected token " + tok
                stop = true
            }
        }
    }
    if not parse_error and expect_operand then {
        parse_error = true
        parse_pos = length
        message = "unexpected end of expression"
    }
    while ops.length() > 0 and not parse_error {
        let top = ops[ops.length() - 1]
        ops.pop()
        if top == "(" then {
            parse_error = true
            parse_pos = length
            message = "missing close paren"
        } else if top == "!" then {
            if values.length() == 0 then {
                parse_error = true
                message = "unexpected end of expression"
            } else {
                let v = values[values.length() - 1]
                values[values.length() - 1] = goconstraint_not(v)
            }
        } else if values.length() < 2 then {
            parse_error = true
            message = "unexpected end of expression"
        } else {
            let right = values[values.length() - 1]
            let left = values[values.length() - 2]
            let count = values.length()
            values[count - 2] = goconstraint_combine(top, left, right)
            values.pop()
        }
    }
    if parse_error or values.length() != 1 then {
        if not parse_error then {
            message = "unexpected token"
            parse_pos = length
        }
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "build constraint at offset " + string(parse_pos) + ": " + message))
    }
    return Result.ok(value: values[0])
}

function goconstraint_parse_plus_build_expr(text: string) -> Result<ConstraintNode, Error> {
    let fields = strings.fields(text)
    if fields.length() == 0 then {
        return Result.ok(value: goconstraint_tag("ignore"))
    }
    let mutable result: Option<ConstraintNode> = Option.none
    let mutable size = 0
    let mutable f = 0
    while f < fields.length() {
        let clause = strings.split(fields[f], ",")
        let mutable clause_node: Option<ConstraintNode> = Option.none
        let mutable c = 0
        while c < clause.length() {
            let lit = clause[c]
            let mutable z = goconstraint_tag("ignore")
            if lit.length() >= 2 and lit[0] == '!' and lit[1] == '!' then {
                z = goconstraint_tag("ignore")
            } else if lit == "!" then {
                z = goconstraint_tag("ignore")
            } else {
                let mutable body = lit
                let mutable neg = false
                if body.length() > 0 and body[0] == '!' then {
                    neg = true
                    body = body[from 1 until body.length()]
                }
                if goconstraint_is_valid_tag(body) then {
                    z = goconstraint_tag(body)
                } else {
                    z = goconstraint_tag("ignore")
                }
                if neg then {
                    z = goconstraint_not(z)
                }
            }
            when clause_node is {
                Option.some(value: existing) => {
                    size += 1
                    if size > CONSTRAINT_MAX_OLD_SIZE then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "expression too complex for // +build lines"))
                    }
                    clause_node = Option.some(value: goconstraint_and(existing, z))
                }
                Option.none => { clause_node = Option.some(value: z) }
            }
            c += 1
        }
        when clause_node is {
            Option.some(value: cn) => {
                when result is {
                    Option.some(value: existing) => {
                        size += 1
                        if size > CONSTRAINT_MAX_OLD_SIZE then {
                            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "expression too complex for // +build lines"))
                        }
                        result = Option.some(value: goconstraint_or(existing, cn))
                    }
                    Option.none => { result = Option.some(value: cn) }
                }
            }
            Option.none => { }
        }
        f += 1
    }
    when result is {
        Option.some(value: node) => { return Result.ok(value: node) }
        Option.none => { return Result.ok(value: goconstraint_tag("ignore")) }
    }
}

function goconstraint_parse(line: string) -> Result<ConstraintNode, Error> {
    when goconstraint_split_go_build(line) is {
        Option.some(value: text) => { return goconstraint_parse_expr(text) }
        Option.none => { }
    }
    when goconstraint_split_plus_build(line) is {
        Option.some(value: text) => { return goconstraint_parse_plus_build_expr(text) }
        Option.none => { }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "not a build constraint"))
}

function goconstraint_expr_string(x: ConstraintNode) -> string {
    if x.kind == CONSTRAINT_TAG then {
        return x.tag
    }
    if x.kind == CONSTRAINT_NOT then {
        when x.left is {
            Option.some(value: inner) => {
                let mutable s = goconstraint_expr_string(inner)
                if inner.kind == CONSTRAINT_AND or inner.kind == CONSTRAINT_OR then {
                    s = "(" + s + ")"
                }
                return "!" + s
            }
            Option.none => { return "!" }
        }
    }
    if x.kind == CONSTRAINT_AND then {
        let mutable left_text = ""
        let mutable right_text = ""
        when x.left is {
            Option.some(value: l) => {
                left_text = goconstraint_expr_string(l)
                if l.kind == CONSTRAINT_OR then { left_text = "(" + left_text + ")" }
            }
            Option.none => { }
        }
        when x.right is {
            Option.some(value: r) => {
                right_text = goconstraint_expr_string(r)
                if r.kind == CONSTRAINT_OR then { right_text = "(" + right_text + ")" }
            }
            Option.none => { }
        }
        return left_text + " && " + right_text
    }
    let mutable left_text = ""
    let mutable right_text = ""
    when x.left is {
        Option.some(value: l) => {
            left_text = goconstraint_expr_string(l)
            if l.kind == CONSTRAINT_AND then { left_text = "(" + left_text + ")" }
        }
        Option.none => { }
    }
    when x.right is {
        Option.some(value: r) => {
            right_text = goconstraint_expr_string(r)
            if r.kind == CONSTRAINT_AND then { right_text = "(" + right_text + ")" }
        }
        Option.none => { }
    }
    return left_text + " || " + right_text
}

function goconstraint_eval(x: ConstraintNode, ok: function(string) -> boolean) -> boolean {
    if x.kind == CONSTRAINT_TAG then {
        return ok(x.tag)
    }
    if x.kind == CONSTRAINT_NOT then {
        when x.left is {
            Option.some(value: inner) => { return not goconstraint_eval(inner, ok) }
            Option.none => { return false }
        }
    }
    if x.kind == CONSTRAINT_AND then {
        let mutable a = false
        let mutable b = false
        when x.left is {
            Option.some(value: l) => { a = goconstraint_eval(l, ok) }
            Option.none => { }
        }
        when x.right is {
            Option.some(value: r) => { b = goconstraint_eval(r, ok) }
            Option.none => { }
        }
        return a and b
    }
    let mutable a = false
    let mutable b = false
    when x.left is {
        Option.some(value: l) => { a = goconstraint_eval(l, ok) }
        Option.none => { }
    }
    when x.right is {
        Option.some(value: r) => { b = goconstraint_eval(r, ok) }
        Option.none => { }
    }
    return a or b
}

function goconstraint_push_not(x: ConstraintNode, negate: boolean) -> ConstraintNode {
    if x.kind == CONSTRAINT_NOT then {
        when x.left is {
            Option.some(value: inner) => {
                if inner.kind == CONSTRAINT_TAG and not negate then {
                    return x
                }
                return goconstraint_push_not(inner, not negate)
            }
            Option.none => { return x }
        }
    }
    if x.kind == CONSTRAINT_TAG then {
        if negate then {
            return goconstraint_not(x)
        }
        return x
    }
    if x.kind == CONSTRAINT_AND then {
        let mutable l = x
        when x.left is {
            Option.some(value: inner) => { l = goconstraint_push_not(inner, negate) }
            Option.none => { }
        }
        let mutable r = x
        when x.right is {
            Option.some(value: inner) => { r = goconstraint_push_not(inner, negate) }
            Option.none => { }
        }
        if negate then {
            return goconstraint_or(l, r)
        }
        return goconstraint_and(l, r)
    }
    let mutable l = x
    when x.left is {
        Option.some(value: inner) => { l = goconstraint_push_not(inner, negate) }
        Option.none => { }
    }
    let mutable r = x
    when x.right is {
        Option.some(value: inner) => { r = goconstraint_push_not(inner, negate) }
        Option.none => { }
    }
    if negate then {
        return goconstraint_and(l, r)
    }
    return goconstraint_or(l, r)
}

function goconstraint_split_or(x: ConstraintNode) -> [ConstraintNode] {
    let mutable out: [ConstraintNode] = []
    if x.kind == CONSTRAINT_OR then {
        when x.left is {
            Option.some(value: l) => {
                let left_parts = goconstraint_split_or(l)
                let mutable i = 0
                while i < left_parts.length() { out.push(left_parts[i]); i += 1 }
            }
            Option.none => { }
        }
        when x.right is {
            Option.some(value: r) => {
                let right_parts = goconstraint_split_or(r)
                let mutable i = 0
                while i < right_parts.length() { out.push(right_parts[i]); i += 1 }
            }
            Option.none => { }
        }
    } else {
        out.push(x)
    }
    return out
}

function goconstraint_split_and(x: ConstraintNode) -> [ConstraintNode] {
    let mutable out: [ConstraintNode] = []
    if x.kind == CONSTRAINT_AND then {
        when x.left is {
            Option.some(value: l) => {
                let left_parts = goconstraint_split_and(l)
                let mutable i = 0
                while i < left_parts.length() { out.push(left_parts[i]); i += 1 }
            }
            Option.none => { }
        }
        when x.right is {
            Option.some(value: r) => {
                let right_parts = goconstraint_split_and(r)
                let mutable i = 0
                while i < right_parts.length() { out.push(right_parts[i]); i += 1 }
            }
            Option.none => { }
        }
    } else {
        out.push(x)
    }
    return out
}

function goconstraint_is_literal(x: ConstraintNode) -> boolean {
    if x.kind == CONSTRAINT_TAG then {
        return true
    }
    if x.kind == CONSTRAINT_NOT then {
        when x.left is {
            Option.some(value: inner) => { return inner.kind == CONSTRAINT_TAG }
            Option.none => { return false }
        }
    }
    return false
}

function goconstraint_plus_build_lines(x: ConstraintNode) -> Result<[string], Error> {
    let pushed = goconstraint_push_not(x, false)
    // split into AND of ORs of ANDs of literals:
    // top_ands -> or alternatives -> and literals
    let top_ands = goconstraint_split_and(pushed)
    let mutable clauses: [[string]] = []
    let mutable max_or = 1
    let mutable ti = 0
    while ti < top_ands.length() {
        let ors = goconstraint_split_or(top_ands[ti])
        if ors.length() > max_or then {
            max_or = ors.length()
        }
        let mutable alt_index = 0
        while alt_index < ors.length() {
            let lits = goconstraint_split_and(ors[alt_index])
            let mutable literals: [string] = []
            let mutable li = 0
            while li < lits.length() {
                if not goconstraint_is_literal(lits[li]) then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "expression too complex for // +build lines"))
                }
                literals.push(goconstraint_expr_string(lits[li]))
                li += 1
            }
            clauses.push(literals)
            alt_index += 1
        }
        ti += 1
    }
    let mutable lines: [string] = []
    if max_or == 1 then {
        // flatten all top-level AND terms into one comma-separated literal line
        let mutable flat: [string] = []
        let mutable i = 0
        while i < clauses.length() {
            let mutable j = 0
            while j < clauses[i].length() {
                flat.push(clauses[i][j])
                j += 1
            }
            i += 1
        }
        let mutable line = "// +build"
        let mutable k = 0
        while k < flat.length() {
            if k == 0 then {
                line = line + " "
            } else {
                line = line + ","
            }
            line = line + flat[k]
            k += 1
        }
        lines.push(line)
        return Result.ok(value: lines)
    }
    // one line per top-level AND term; OR alternatives become space-separated
    // groups whose literals are comma-separated
    ti = 0
    while ti < top_ands.length() {
        let ors = goconstraint_split_or(top_ands[ti])
        let mutable line = "// +build"
        let mutable ai = 0
        while ai < ors.length() {
            let lits = goconstraint_split_and(ors[ai])
            line = line + " "
            let mutable li = 0
            while li < lits.length() {
                if li > 0 then { line = line + "," }
                line = line + goconstraint_expr_string(lits[li])
                li += 1
            }
            ai += 1
        }
        lines.push(line)
        ti += 1
    }
    return Result.ok(value: lines)
}

function goconstraint_go_version(x: ConstraintNode) -> string {
    let v = goconstraint_min_version(x, 1)
    if v < 0 then {
        return ""
    }
    if v == 0 then {
        return "go1"
    }
    return "go1." + string(v)
}

function goconstraint_min_version(x: ConstraintNode, sign: integer) -> integer {
    if x.kind == CONSTRAINT_AND then {
        let mutable a = -1
        let mutable b = -1
        when x.left is {
            Option.some(value: l) => { a = goconstraint_min_version(l, sign) }
            Option.none => { }
        }
        when x.right is {
            Option.some(value: r) => { b = goconstraint_min_version(r, sign) }
            Option.none => { }
        }
        if sign < 0 then {
            if a < b then { return a }
            return b
        }
        if a > b then { return a }
        return b
    }
    if x.kind == CONSTRAINT_OR then {
        let mutable a = -1
        let mutable b = -1
        when x.left is {
            Option.some(value: l) => { a = goconstraint_min_version(l, sign) }
            Option.none => { }
        }
        when x.right is {
            Option.some(value: r) => { b = goconstraint_min_version(r, sign) }
            Option.none => { }
        }
        if sign < 0 then {
            if a > b then { return a }
            return b
        }
        if a < b then { return a }
        return b
    }
    if x.kind == CONSTRAINT_NOT then {
        when x.left is {
            Option.some(value: inner) => { return goconstraint_min_version(inner, -sign) }
            Option.none => { return -1 }
        }
    }
    if sign < 0 then {
        return -1
    }
    if x.tag == "go1" then {
        return 0
    }
    let prefix = "go1."
    if x.tag.length() <= prefix.length() then {
        return -1
    }
    let mutable k = 0
    while k < prefix.length() {
        if x.tag[k] != prefix[k] then {
            return -1
        }
        k += 1
    }
    let digits = x.tag[from prefix.length() until x.tag.length()]
    let mutable i = 0
    let mutable value = 0
    let mutable leading_zero = false
    while i < digits.length() {
        let ch = digits[i]
        if ch < '0' or ch > '9' then {
            return -1
        }
        if i == 0 and ch == '0' and digits.length() > 1 then {
            leading_zero = true
        }
        value = value * 10 + ((ch as integer) - 48)
        i += 1
    }
    if leading_zero then {
        return -1
    }
    return value
}
