// Shared Calculator program generator and recursive-descent evaluator for
// the LangArena Calculator::* tasks.  The grammar and integer semantics
// (truncating division, modulo as a - div*b, 64-bit wrapping) mirror the
// reference parser exactly.
import helper

let cc_cap = 1800000
let cc_text = array_filled_int(1800000, 0)
let mutable cc_len = 0
let mutable cc_pos = 0
let cc_val = array_filled_int(40000, 0)
let cc_defined = array_filled_int(40000, 0)
let mutable cc_assign_n = -1

function cc_put_str(s: string) -> unit {
    let n = s.length()
    let mutable i = 0
    while i < n {
        cc_text[cc_len + i] = s[i]
        i = i + 1
    }
    cc_len = cc_len + n
    return
}

function cc_put_int(v: integer) -> unit {
    cc_put_str(to_string_u32(v))
    return
}

function cc_gen(ops: integer) -> unit {
    helper_reset()
    cc_len = 0
    cc_put_str("v0 = 1\n")
    let mutable i = 0
    while i < 10 {
        cc_put_str("v")
        cc_put_int(i + 1)
        cc_put_str(" = v")
        cc_put_int(i)
        cc_put_str(" + ")
        cc_put_int(i + 1)
        cc_put_str("\n")
        i = i + 1
    }
    i = 0
    while i < ops {
        let v = i + 10
        cc_put_str("v")
        cc_put_int(v)
        cc_put_str(" = v")
        cc_put_int(v - 1)
        cc_put_str(" + ")
        let k = helper_next_int(10)
        if k == 0 {
            cc_put_str("(v")
            cc_put_int(v - 1)
            cc_put_str(" / 3) * 4 - ")
            cc_put_int(i)
            cc_put_str(" / (3 + (18 - v")
            cc_put_int(v - 2)
            cc_put_str(")) % v")
            cc_put_int(v - 3)
            cc_put_str(" + 2 * ((9 - v")
            cc_put_int(v - 6)
            cc_put_str(") * (v")
            cc_put_int(v - 5)
            cc_put_str(" + 7))")
        } else if k == 1 {
            cc_put_str("v")
            cc_put_int(v - 1)
            cc_put_str(" + (v")
            cc_put_int(v - 2)
            cc_put_str(" + v")
            cc_put_int(v - 3)
            cc_put_str(") * v")
            cc_put_int(v - 4)
            cc_put_str(" - (v")
            cc_put_int(v - 5)
            cc_put_str(" / v")
            cc_put_int(v - 6)
            cc_put_str(")")
        } else if k == 2 {
            cc_put_str("(3789 - (((v")
            cc_put_int(v - 7)
            cc_put_str(")))) + 1")
        } else if k == 3 {
            cc_put_str("4/2 * (1-3) + v")
            cc_put_int(v - 9)
            cc_put_str("/v")
            cc_put_int(v - 5)
        } else if k == 4 {
            cc_put_str("1+2+3+4+5+6+v")
            cc_put_int(v - 1)
        } else if k == 5 {
            cc_put_str("(99999 / v")
            cc_put_int(v - 3)
            cc_put_str(")")
        } else if k == 6 {
            cc_put_str("0 + 0 - v")
            cc_put_int(v - 8)
        } else if k == 7 {
            cc_put_str("((((((((((v")
            cc_put_int(v - 6)
            cc_put_str(")))))))))) * 2")
        } else if k == 8 {
            cc_put_int(i)
            cc_put_str(" * (v")
            cc_put_int(v - 1)
            cc_put_str("%6)%7")
        } else {
            cc_put_str("(1)/(0-v")
            cc_put_int(v - 5)
            cc_put_str(") + (v")
            cc_put_int(v - 7)
            cc_put_str(")")
        }
        cc_put_str("\n")
        i = i + 1
    }
    return
}

function cc_is_digit(c: integer) -> boolean { return c >= 48 && c <= 57 }
function cc_is_letter(c: integer) -> boolean {
    return (c >= 97 && c <= 122) || (c >= 65 && c <= 90)
}
function cc_is_ws(c: integer) -> boolean {
    return c == 32 || c == 9 || c == 10 || c == 13
}

function cc_skip_ws() -> unit {
    while cc_pos < cc_len && cc_is_ws(cc_text[cc_pos]) {
        cc_pos = cc_pos + 1
    }
    return
}

function cc_div(a: integer, b: integer) -> integer {
    if b == 0 { return 0 }
    let mut aa = a
    if aa < 0 { aa = -aa }
    let mut bb = b
    if bb < 0 { bb = -bb }
    let q = aa / bb
    if (a >= 0 && b > 0) || (a < 0 && b < 0) { return q }
    return -q
}

function cc_mod(a: integer, b: integer) -> integer {
    if b == 0 { return 0 }
    return a - cc_div(a, b) * b
}

function cc_factor() -> integer {
    cc_skip_ws()
    if cc_pos >= cc_len { return 0 }
    let c = cc_text[cc_pos]
    if cc_is_digit(c) {
        let mut val = 0
        while cc_pos < cc_len && cc_is_digit(cc_text[cc_pos]) {
            val = val * 10 + (cc_text[cc_pos] - 48)
            cc_pos = cc_pos + 1
        }
        return val
    }
    if cc_is_letter(c) {
        cc_pos = cc_pos + 1
        let mut n = 0
        while cc_pos < cc_len && cc_is_digit(cc_text[cc_pos]) {
            n = n * 10 + (cc_text[cc_pos] - 48)
            cc_pos = cc_pos + 1
        }
        cc_skip_ws()
        if cc_pos < cc_len && cc_text[cc_pos] == 61 {
            cc_pos = cc_pos + 1
            let val = cc_expr()
            cc_val[n] = val
            cc_defined[n] = 1
            cc_assign_n = n
            return val
        }
        if cc_defined[n] == 1 { return cc_val[n] }
        return 0
    }
    if c == 40 {
        cc_pos = cc_pos + 1
        let v = cc_expr()
        cc_skip_ws()
        if cc_pos < cc_len && cc_text[cc_pos] == 41 { cc_pos = cc_pos + 1 }
        return v
    }
    cc_pos = cc_pos + 1
    return 0
}

function cc_term() -> integer {
    let mut left = cc_factor()
    while true {
        cc_skip_ws()
        if cc_pos >= cc_len { break }
        let c = cc_text[cc_pos]
        if c == 42 || c == 47 || c == 37 {
            cc_pos = cc_pos + 1
            let r = cc_factor()
            if c == 42 { left = left * r }
            else if c == 47 { left = cc_div(left, r) }
            else { left = cc_mod(left, r) }
        } else {
            break
        }
    }
    return left
}

function cc_expr() -> integer {
    let mut left = cc_term()
    while true {
        cc_skip_ws()
        if cc_pos >= cc_len { break }
        let c = cc_text[cc_pos]
        if c == 43 || c == 45 {
            cc_pos = cc_pos + 1
            let r = cc_term()
            if c == 43 { left = left + r }
            else { left = left - r }
        } else {
            break
        }
    }
    return left
}

function cc_reset_env() -> unit {
    let mutable i = 0
    while i < 40000 {
        cc_defined[i] = 0
        i = i + 1
    }
    return
}

// Evaluates every top-level expression and returns the last value.
function cc_run_all() -> integer {
    cc_reset_env()
    cc_assign_n = -1
    let mut last = 0
    cc_pos = 0
    while true {
        cc_skip_ws()
        if cc_pos >= cc_len { break }
        last = cc_expr()
        cc_skip_ws()
        while cc_pos < cc_len && cc_text[cc_pos] == 10 {
            cc_pos = cc_pos + 1
            cc_skip_ws()
        }
    }
    return last
}

// Parses without needing values: returns the number of top-level
// expressions and leaves the last assignment's variable number in
// cc_assign_n.
function cc_count_exprs() -> integer {
    cc_reset_env()
    cc_assign_n = -1
    let mut count = 0
    cc_pos = 0
    while true {
        cc_skip_ws()
        if cc_pos >= cc_len { break }
        let ignored = cc_expr()
        count = count + 1
        cc_skip_ws()
        while cc_pos < cc_len && cc_text[cc_pos] == 10 {
            cc_pos = cc_pos + 1
            cc_skip_ws()
        }
    }
    return count
}
