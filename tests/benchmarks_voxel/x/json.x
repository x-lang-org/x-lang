// json Kernel — build a deterministic JSON document, parse it back and walk
// the DOM.
//
// Mirrors c/json.c: 2048 array objects with integer id/x/y and a short name;
// the parser is a hand-written recursive descent over a flat document buffer.
// Integers are printed and parsed digit by digit, so the checksum is
// integer-only and identical across languages.
import xlib.hash
import xlib.bench
import std.array

const OBJECTS = 2048
const DOC_BYTES = 1 << 18
const MAX_NODES = 32768

const N_NULL = 0
const N_INT = 1
const N_STR = 2
const N_ARRAY = 3
const N_OBJECT = 4

class JDoc {
    public let mutable doc: [integer]
    public let mutable doc_len: integer
    public let mutable nodes: [integer] // triplets: kind, value, first
    public let mutable counts: [integer]
    public let mutable node_count: integer
    public new() {
        this.doc = [] as [integer]
        this.doc_len = 0
        this.nodes = [] as [integer]
        this.counts = [] as [integer]
        this.node_count = 0
    }
}

// Build the document; the digit-run helpers return the new cursor by writing
// through the shared buffer list, appending one byte per call.
function put_int(buf: [integer], pos0: integer, v0: integer) -> integer {
    let mut pos = pos0
    let mut v = v0
    if v == 0 {
        buf[pos] = 48
        return pos + 1
    }
    // Count the digits, then fill them backwards into the buffer: no
    // temporary list and no per-byte push.
    let mut n = 0
    let mut t = v
    while t > 0 {
        n = n + 1
        t = t / 10
    }
    let mut end = pos + n
    while v > 0 {
        end = end - 1
        buf[end] = 48 + (v % 10)
        v = v / 10
    }
    pos + n
}

// One-character substring, converted to a codepoint: ASCII documents only,
// so this is the byte value.
function get_byte(s: string, k: integer) -> integer {
    let ch = s.substring(k, k + 1)
    if ch == "{" { 123 } else {
        if ch == "}" { 125 } else {
            if ch == "[" { 91 } else {
                if ch == "]" { 93 } else {
                    if ch == "," { 44 } else {
                        if ch == ":" { 58 } else {
                            if ch == "\"" { 34 } else { 0 }
                        }
                    }
                }
            }
        }
    }
}

function put_str(buf: [integer], pos0: integer, s: string) -> integer {
    let mut pos = pos0
    let mut k = 0
    while k < s.length() {
        buf[pos] = s[k] as integer
        pos = pos + 1
        k = k + 1
    }
    pos
}

function build(state: JDoc) -> unit {
    let doc = state.doc
    let mut pos = 0
    doc[pos] = 91 // '['
    pos = pos + 1
    let mut i = 0
    while i < OBJECTS {
        if i > 0 {
            doc[pos] = 44 // ','
            pos = pos + 1
        }
        doc[pos] = 123 // '{'
        pos = pos + 1
        pos = put_str(doc, pos, "\"id\":")
        pos = put_int(doc, pos, i)
        pos = put_str(doc, pos, ",\"x\":")
        pos = put_int(doc, pos, (i * 7) % 1000)
        pos = put_str(doc, pos, ",\"y\":")
        pos = put_int(doc, pos, (i * 13) % 997)
        pos = put_str(doc, pos, ",\"name\":\"n")
        pos = put_int(doc, pos, i & 255)
        pos = put_str(doc, pos, "\"}")
        i = i + 1
    }
    doc[pos] = 93 // ']'
    pos = pos + 1
    state.doc_len = pos
}

// ------------------------------------------------------------- parser
// The parse cursor is a single-element list shared with the recursive
// helpers (X passes lists by reference), so the recursion advances it in
// place while the flat node triples accumulate in state.nodes.

function new_node(state: JDoc, kind: integer) -> integer {
    let idx = state.node_count
    let b = idx * 3
    // idx < MAX_NODES by the document shape.
    unsafe {
        x_list_set_int_unchecked(state.nodes, b, kind)
        x_list_set_int_unchecked(state.nodes, b + 1, 0)
        x_list_set_int_unchecked(state.nodes, b + 2, 0)
    }
    state.node_count = idx + 1
    idx
}

function skip_ws(doc: [integer], cur: [integer], n: integer) -> unit {
    // Local cursor: the per-character reads index by the loop variable, so
    // the range guard covers them, and cur[0] is touched once at each end.
    let mut pos = cur[0]
    while pos < n {
        let mut c = 0
        unsafe { c = x_list_get_int_unchecked(doc, pos) }
        if c == 32 or c == 10 or c == 13 or c == 9 {
            pos = pos + 1
        } else {
            break
        }
    }
    cur[0] = pos
}

function skip_string(doc: [integer], cur: [integer], n: integer) -> integer {
    let mut pos = cur[0]
    let mut first = 0
    unsafe { first = x_list_get_int_unchecked(doc, pos) }
    if pos >= n or first != 34 {
        cur[0] = pos
        0 - 1
    } else {
        pos = pos + 1
        let mut scan = 1
        while pos < n and scan == 1 {
            let mut c = 0
            unsafe { c = x_list_get_int_unchecked(doc, pos) }
            if c == 34 { scan = 0 }
            pos = pos + 1
        }
        cur[0] = pos
        if scan == 1 { 0 - 1 } else {
            0
        }
    }
}

function parse_int(doc: [integer], cur: [integer], n: integer) -> integer {
    let mut pos = cur[0]
    let mut v = 0
    let mut neg = 0
    let mut dash = 0
    unsafe { dash = x_list_get_int_unchecked(doc, pos) }
    if pos < n and dash == 45 {
        neg = 1
        pos = pos + 1
    }
    while pos < n {
        let mut c = 0
        unsafe { c = x_list_get_int_unchecked(doc, pos) }
        if c < 48 or c > 57 {
            break
        }
        v = v * 10 + (c - 48)
        pos = pos + 1
    }
    cur[0] = pos
    if neg == 1 { 0 - v } else { v }
}

// Single-slot list helpers keep the parser's cursor and document reads on
// unchecked paths.
function cur_get(cur: [integer]) -> integer {
    let mut v = 0
    unsafe { v = x_list_get_int_unchecked(cur, 0) }
    v
}

function cur_add1(cur: [integer]) -> unit {
    let mut v = 0
    unsafe {
        v = x_list_get_int_unchecked(cur, 0)
        x_list_set_int_unchecked(cur, 0, v + 1)
    }
}

function doc_at(doc: [integer], i: integer) -> integer {
    let mut v = 0
    unsafe { v = x_list_get_int_unchecked(doc, i) }
    v
}

function parse_value(state: JDoc, doc: [integer], cur: [integer], n: integer, depth: integer) -> integer {
    skip_ws(doc, cur, n)
    if cur_get(cur) >= n or depth > 64 { 0 - 1 } else {
        let c = doc_at(doc, cur_get(cur))
        if c == 91 {
            // '['
            let idx = new_node(state, N_ARRAY)
            cur_add1(cur)
            skip_ws(doc, cur, n)
            if cur_get(cur) < n and doc_at(doc, cur_get(cur)) == 93 {
                cur_add1(cur)
                idx
            } else {
                let first = state.node_count
                let mutable ok = 1
                let mutable go = 1
                while go == 1 {
                    let v = parse_value(state, doc, cur, n, depth + 1)
                    if v < 0 {
                        ok = 0
                        go = 0
                    } else {
                        skip_ws(doc, cur, n)
                        if cur_get(cur) < n and doc_at(doc, cur_get(cur)) == 44 {
                            cur_add1(cur)
                        } else {
                            if cur_get(cur) < n and doc_at(doc, cur_get(cur)) == 93 {
                                cur_add1(cur)
                                go = 0
                            } else {
                                ok = 0
                                go = 0
                            }
                        }
                    }
                }
                if ok == 0 { 0 - 1 } else {
                    unsafe {
                        x_list_set_int_unchecked(state.nodes, idx * 3 + 2, first)
                        x_list_set_int_unchecked(state.counts, idx, state.node_count - first)
                    }
                    idx
                }
            }
        } else {
            if c == 123 {
                // '{'
                let idx = new_node(state, N_OBJECT)
                cur_add1(cur)
                skip_ws(doc, cur, n)
                if cur_get(cur) < n and doc_at(doc, cur_get(cur)) == 125 {
                    cur_add1(cur)
                    idx
                } else {
                    let first = state.node_count
                    let mutable ok = 1
                    let mutable go = 1
                    while go == 1 {
                        skip_ws(doc, cur, n)
                        if skip_string(doc, cur, n) != 0 {
                            ok = 0
                            go = 0
                        } else {
                            skip_ws(doc, cur, n)
                            if cur_get(cur) >= n or doc_at(doc, cur_get(cur)) != 58 {
                                ok = 0
                                go = 0
                            } else {
                                cur_add1(cur)
                                let v = parse_value(state, doc, cur, n, depth + 1)
                                if v < 0 {
                                    ok = 0
                                    go = 0
                                } else {
                                    skip_ws(doc, cur, n)
                                    if cur_get(cur) < n and doc_at(doc, cur_get(cur)) == 44 {
                                        cur_add1(cur)
                                    } else {
                                        if cur_get(cur) < n and doc_at(doc, cur_get(cur)) == 125 {
                                            cur_add1(cur)
                                            go = 0
                                        } else {
                                            ok = 0
                                            go = 0
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if ok == 0 { 0 - 1 } else {
                        unsafe {
                            x_list_set_int_unchecked(state.nodes, idx * 3 + 2, first)
                            x_list_set_int_unchecked(state.counts, idx, state.node_count - first)
                        }
                        idx
                    }
                }
            } else {
                if c == 34 {
                    // '"'
                    let idx = new_node(state, N_STR)
                    cur_add1(cur)
                    while cur_get(cur) < n and doc_at(doc, cur_get(cur)) != 34 {
                        cur_add1(cur)
                    }
                    if cur_get(cur) >= n { 0 - 1 } else {
                        cur_add1(cur)
                        idx
                    }
                } else {
                    let idx = new_node(state, N_INT)
                    let v = parse_int(doc, cur, n)
                    unsafe { x_list_set_int_unchecked(state.nodes, idx * 3 + 1, v) }
                    idx
                }
            }
        }
    }
}

function run(state: JDoc) -> integer {
    let doc = state.doc
    let n = state.doc_len
    let nodes = state.nodes
    state.node_count = 0
    let cur = [0]
    let root = parse_value(state, doc, cur, n, 0)
    // The first node the parser allocates is the root; the C reference
    // checks it for the same shape.
    if root != 0 { 0xdeadbeef } else {
        let mut h = 0
        let mut int_sum = 0
        let kinds = [0, 0, 0, 0, 0]
        let mut i = 0
        let count = state.node_count
        while i < count {
            let kind = nodes[i * 3]
            // kind is one of the five node tags.
            unsafe { x_list_set_int_unchecked(kinds, kind, x_list_get_int_unchecked(kinds, kind) + 1) }
            if kind == N_INT {
                int_sum = int_sum + nodes[i * 3 + 1]
            }
            i = i + 1
        }
        let mut k2 = 0
        while k2 < 5 {
            h = hash_add(h, kinds[k2])
            k2 = k2 + 1
        }
        h = hash_add(h, int_sum)
        let mut seen = 0
        i = 0
        while i < count {
            if nodes[i * 3] == N_INT {
                if seen % 97 == 0 {
                    h = hash_add(h, nodes[i * 3 + 1])
                }
                seen = seen + 1
            }
            i = i + 1
        }
        hash_add(h, count)
    }
}

function main() -> integer {
    let state = JDoc()
    state.doc = array_filled_int(DOC_BYTES, 0)
    state.nodes = array_filled_int(MAX_NODES * 3, 0)
    state.counts = array_filled_int(MAX_NODES, 0)
    build(state)
    let n = reps()
    let mut check = run(state)
    let times = [] as [integer]
    let mut r = 0
    while r < n {
        let t0 = now_ns()
        check = run(state)
        let t1 = now_ns()
        times.push(t1 - t0)
        r = r + 1
    }
    sort_times(times)
    report("json", min_time(times), median_time(times), check)
    0
}
