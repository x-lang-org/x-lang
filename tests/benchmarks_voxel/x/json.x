// json Kernel — build a deterministic JSON document, parse it back and walk
// the DOM.
//
// Mirrors c/json.c: 2048 array objects with integer id/x/y and a short name;
// the parser is a hand-written recursive descent over a flat document buffer.
// Integers are printed and parsed digit by digit, so the checksum is
// integer-only and identical across languages.
import xlib.hash
import xlib.bench

const OBJECTS = 2048
const DOC_BYTES = 65536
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
function put_int(buf: [integer], len0: integer, v0: integer) -> integer {
    let mut len = len0
    let mut v = v0
    if v == 0 {
        buf.push(48)
    } else {
        let tmp = [] as [integer]
        while v > 0 {
            tmp.push(48 + (v % 10))
            v = v / 10
        }
        let mut k = tmp.length() - 1
        while k >= 0 {
            buf.push(tmp[k])
            k = k - 1
        }
    }
    len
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

function put_str(buf: [integer], len0: integer, s: string) -> integer {
    let mut len = len0
    let mut k = 0
    while k < s.length() {
        buf.push(s[k] as integer)
        k = k + 1
    }
    len
}

function build(state: JDoc) -> unit {
    let doc = state.doc
    let mut len = 0
    doc.push(91) // '['
    let mut i = 0
    while i < OBJECTS {
        if i > 0 { doc.push(44) } // ','
        doc.push(123) // '{'
        len = put_str(doc, len, "\"id\":")
        len = put_int(doc, len, i)
        len = put_str(doc, len, ",\"x\":")
        len = put_int(doc, len, (i * 7) % 1000)
        len = put_str(doc, len, ",\"y\":")
        len = put_int(doc, len, (i * 13) % 997)
        len = put_str(doc, len, ",\"name\":\"n")
        len = put_int(doc, len, i & 255)
        len = put_str(doc, len, "\"}")
        i = i + 1
    }
    doc.push(93) // ']'
    state.doc_len = doc.length()
}

// ------------------------------------------------------------- parser
// The parse cursor is a single-element list shared with the recursive
// helpers (X passes lists by reference), so the recursion advances it in
// place while the flat node triples accumulate in state.nodes.

function new_node(state: JDoc, kind: integer) -> integer {
    let idx = state.node_count
    state.nodes.push(kind)
    state.nodes.push(0)
    state.nodes.push(0)
    state.node_count = state.node_count + 1
    idx
}

function skip_ws(doc: [integer], cur: [integer], n: integer) -> unit {
    while cur[0] < n {
        let c = doc[cur[0]]
        if c == 32 or c == 10 or c == 13 or c == 9 {
            cur[0] = cur[0] + 1
        } else {
            break
        }
    }
}

function skip_string(doc: [integer], cur: [integer], n: integer) -> integer {
    if cur[0] >= n or doc[cur[0]] != 34 { 0 - 1 } else {
        cur[0] = cur[0] + 1
        let mut scan = 1
        while cur[0] < n and scan == 1 {
            if doc[cur[0]] == 34 { scan = 0 }
            cur[0] = cur[0] + 1
        }
        if scan == 1 { 0 - 1 } else {
            0
        }
    }
}

function parse_int(doc: [integer], cur: [integer], n: integer) -> integer {
    let mut v = 0
    let mut neg = 0
    if cur[0] < n and doc[cur[0]] == 45 {
        neg = 1
        cur[0] = cur[0] + 1
    }
    while cur[0] < n {
        let c = doc[cur[0]]
        if c < 48 or c > 57 {
            break
        }
        v = v * 10 + (c - 48)
        cur[0] = cur[0] + 1
    }
    if neg == 1 { 0 - v } else { v }
}

function parse_value(state: JDoc, doc: [integer], cur: [integer], n: integer, depth: integer) -> integer {
    skip_ws(doc, cur, n)
    if cur[0] >= n or depth > 64 { 0 - 1 } else {
        let c = doc[cur[0]]
        if c == 91 {
            // '['
            let idx = new_node(state, N_ARRAY)
            cur[0] = cur[0] + 1
            skip_ws(doc, cur, n)
            if cur[0] < n and doc[cur[0]] == 93 {
                cur[0] = cur[0] + 1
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
                        if cur[0] < n and doc[cur[0]] == 44 {
                            cur[0] = cur[0] + 1
                        } else {
                            if cur[0] < n and doc[cur[0]] == 93 {
                                cur[0] = cur[0] + 1
                                go = 0
                            } else {
                                ok = 0
                                go = 0
                            }
                        }
                    }
                }
                if ok == 0 { 0 - 1 } else {
                    state.nodes[idx * 3 + 2] = first
                    state.counts[idx] = state.node_count - first
                    idx
                }
            }
        } else {
            if c == 123 {
                // '{'
                let idx = new_node(state, N_OBJECT)
                cur[0] = cur[0] + 1
                skip_ws(doc, cur, n)
                if cur[0] < n and doc[cur[0]] == 125 {
                    cur[0] = cur[0] + 1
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
                            if cur[0] >= n or doc[cur[0]] != 58 {
                                ok = 0
                                go = 0
                            } else {
                                cur[0] = cur[0] + 1
                                let v = parse_value(state, doc, cur, n, depth + 1)
                                if v < 0 {
                                    ok = 0
                                    go = 0
                                } else {
                                    skip_ws(doc, cur, n)
                                    if cur[0] < n and doc[cur[0]] == 44 {
                                        cur[0] = cur[0] + 1
                                    } else {
                                        if cur[0] < n and doc[cur[0]] == 125 {
                                            cur[0] = cur[0] + 1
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
                        state.nodes[idx * 3 + 2] = first
                        state.counts[idx] = state.node_count - first
                        idx
                    }
                }
            } else {
                if c == 34 {
                    // '"'
                    let idx = new_node(state, N_STR)
                    cur[0] = cur[0] + 1
                    while cur[0] < n and doc[cur[0]] != 34 {
                        cur[0] = cur[0] + 1
                    }
                    if cur[0] >= n { 0 - 1 } else {
                        cur[0] = cur[0] + 1
                        idx
                    }
                } else {
                    let idx = new_node(state, N_INT)
                    let v = parse_int(doc, cur, n)
                    state.nodes[idx * 3 + 1] = v
                    idx
                }
            }
        }
    }
}

function run(state: JDoc) -> integer {
    let doc = state.doc
    let n = state.doc_len
    // Fresh storage each run (arrays have no clear(); assigning a new typed
    // list is the equivalent reset).
    let nodes = [] as [integer]
    state.nodes = nodes
    state.counts = [] as [integer]
    let mut k = 0
    while k < MAX_NODES {
        state.counts.push(0)
        k = k + 1
    }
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
            kinds[kind] = kinds[kind] + 1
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
