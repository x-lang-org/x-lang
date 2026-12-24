// X standard library: Go toolchain version comparison (module goversion)
//
// Implements the public surface of Go's go/version package: Lang, Compare and
// IsValid for Go toolchain names such as "go1.20", "go1.21.0",
// "go1.22rc2" and "go1.23.4-custom", following the Go toolchain version
// syntax (major[.minor[.patch]][kind[pre]], with alpha < beta < rc and
// leading-zero-free decimal fields).

module goversion

record GoVersionParts {
    major: string,
    minor: string,
    patch: string,
    kind: string,
    pre: string,
    valid: boolean,
}

function goversion_cut_int(text: string, start: integer) -> (string, integer, boolean) {
    let mutable i = start
    let length = text.length()
    while i < length and text[i] >= '0' and text[i] <= '9' {
        i += 1
    }
    if i == start then {
        return ("", start, false)
    }
    if text[start] == '0' and i - start != 1 then {
        return ("", start, false)
    }
    return (text[from start until i], i, true)
}

function goversion_parse_body(text: string) -> GoVersionParts {
    let empty = GoVersionParts(major: "", minor: "", patch: "", kind: "", pre: "", valid: false)
    let length = text.length()
    let (major, rest_pos, ok) = goversion_cut_int(text, 0)
    if not ok then {
        return empty
    }
    if rest_pos == length then {
        return GoVersionParts(major: major, minor: "0", patch: "0", kind: "", pre: "", valid: true)
    }
    if text[rest_pos] != '.' then {
        return empty
    }
    let (minor, minor_end, ok2) = goversion_cut_int(text, rest_pos + 1)
    if not ok2 then {
        return empty
    }
    if minor_end == length then {
        let minor_value = _goversion_decimal_cmp(minor, "21")
        if minor_value < 0 then {
            return GoVersionParts(major: major, minor: minor, patch: "0", kind: "", pre: "", valid: true)
        }
        return GoVersionParts(major: major, minor: minor, patch: "", kind: "", pre: "", valid: true)
    }
    if text[minor_end] == '.' then {
        let (patch, patch_end, ok3) = goversion_cut_int(text, minor_end + 1)
        if not ok3 or patch_end != length then {
            return empty
        }
        return GoVersionParts(major: major, minor: minor, patch: patch, kind: "", pre: "", valid: true)
    }
    // prerelease kind: letters
    let mutable i = minor_end
    while i < length and (text[i] < '0' or text[i] > '9') {
        if text[i] < 'a' or text[i] > 'z' then {
            return empty
        }
        i += 1
    }
    if i == minor_end then {
        return empty
    }
    let kind = text[from minor_end until i]
    if i == length then {
        return GoVersionParts(major: major, minor: minor, patch: "", kind: kind, pre: "", valid: true)
    }
    let (pre, pre_end, ok4) = goversion_cut_int(text, i)
    if not ok4 or pre_end != length then {
        return empty
    }
    return GoVersionParts(major: major, minor: minor, patch: "", kind: kind, pre: pre, valid: true)
}

function _goversion_decimal_cmp(a: string, b: string) -> integer {
    if a == b then {
        return 0
    }
    if a.length() < b.length() then {
        return -1
    }
    if a.length() > b.length() then {
        return 1
    }
    if a < b then {
        return -1
    }
    return 1
}

function _goversion_kind_rank(kind: string) -> integer {
    if kind == "" then { return 4 }
    if kind == "alpha" then { return 1 }
    if kind == "beta" then { return 2 }
    if kind == "rc" then { return 3 }
    return 0
}

function goversion_strip(text: string) -> string {
    let length = text.length()
    let mutable i = 0
    while i < length and text[i] != '-' {
        i += 1
    }
    if i < 2 or text[0] != 'g' or text[1] != 'o' then {
        return ""
    }
    return text[from 2 until i]
}

function goversion_compare(x: string, y: string) -> integer {
    let sx = goversion_strip(x)
    let sy = goversion_strip(y)
    if sx.length() == 0 and sy.length() == 0 then {
        return 0
    }
    if sx.length() == 0 then {
        return -1
    }
    if sy.length() == 0 then {
        return 1
    }
    let vx = goversion_parse_body(sx)
    let vy = goversion_parse_body(sy)
    if not vx.valid and not vy.valid then {
        return 0
    }
    if not vx.valid then {
        return -1
    }
    if not vy.valid then {
        return 1
    }
    let mutable c = _goversion_decimal_cmp(vx.major, vy.major)
    if c != 0 then { return c }
    c = _goversion_decimal_cmp(vx.minor, vy.minor)
    if c != 0 then { return c }
    c = _goversion_decimal_cmp(vx.patch, vy.patch)
    if c != 0 then { return c }
    let kx = _goversion_kind_rank(vx.kind)
    let ky = _goversion_kind_rank(vy.kind)
    if kx < ky then { return -1 }
    if kx > ky then { return 1 }
    c = _goversion_decimal_cmp(vx.pre, vy.pre)
    if c != 0 then { return c }
    return 0
}

function goversion_is_valid(x: string) -> boolean {
    if x.length() < 2 or x[0] != 'g' or x[1] != 'o' then {
        return false
    }
    return goversion_parse_body(goversion_strip(x)).valid
}

function goversion_lang(x: string) -> string {
    if x.length() < 2 or x[0] != 'g' or x[1] != 'o' then {
        return ""
    }
    let v = goversion_parse_body(goversion_strip(x))
    if not v.valid then {
        return ""
    }
    if v.minor.length() == 0 then {
        return "go" + v.major
    }
    if v.major == "1" and v.minor == "0" then {
        return "go1"
    }
    return "go" + v.major + "." + v.minor
}
