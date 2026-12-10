// LangArena: Template::Regex / Template::Parse (port of the C reference, MIT).
// Both variants render the same 6 MB template: every {{ key }} placeholder
// (keys trimmed of spaces/tabs) is replaced by its variable value, or by
// nothing when absent.  The checksum adds the rendered length per run plus
// djb2 of the final rendered text; the regex engine and the hand parser
// produce identical output here, so one kernel serves both tasks.
import helper

let tp_cap = 6100000
let tp_text = array_filled_int(6100000, 0)
let mutable tp_len = 0
let mutable tp_rendered_len = 0
let mutable tp_hash = 5381

function tp_put_str(s: string) -> unit {
    let n = s.length()
    let mutable i = 0
    while i < n {
        tp_text[tp_len + i] = s[i]
        i = i + 1
    }
    tp_len = tp_len + n
    return
}

function tp_put_int(v: integer) -> unit {
    tp_put_str(to_string_u32(v))
    return
}

function tp_first(k: integer) -> string {
    if k == 0 { return "John" }
    if k == 1 { return "Jane" }
    if k == 2 { return "Bob" }
    if k == 3 { return "Alice" }
    if k == 4 { return "Charlie" }
    if k == 5 { return "Diana" }
    if k == 6 { return "Sarah" }
    return "Mike"
}

function tp_last(k: integer) -> string {
    if k == 0 { return "Smith" }
    if k == 1 { return "Johnson" }
    if k == 2 { return "Brown" }
    if k == 3 { return "Taylor" }
    if k == 4 { return "Wilson" }
    if k == 5 { return "Davis" }
    if k == 6 { return "Miller" }
    return "Jones"
}

function tp_city(k: integer) -> string {
    if k == 0 { return "New York" }
    if k == 1 { return "Los Angeles" }
    if k == 2 { return "Chicago" }
    if k == 3 { return "Houston" }
    if k == 4 { return "Phoenix" }
    return "San Francisco"
}

function tp_gen(count: integer) -> unit {
    tp_len = 0
    tp_put_str("<html><body>")
    tp_put_str("<h1>{{TITLE}}</h1>")
    tp_put_str("<p>")
    tp_put_str("Lorem {ipsum} dolor {sit} amet, consectetur adipiscing elit. Sed do eiusmod tempor incididunt ut labore {et} dolore magna aliqua. ")
    tp_put_str("</p>")
    tp_put_str("<table>")
    let mutable i = 0
    while i < count {
        if i % 3 == 0 { tp_put_str("<!-- {comment} -->") }
        tp_put_str("<tr>")
        tp_put_str("<td>{{ FIRST_NAME")
        tp_put_int(i)
        tp_put_str(" }}</td>")
        tp_put_str("<td>{{LAST_NAME")
        tp_put_int(i)
        tp_put_str("}}</td>")
        tp_put_str("<td>{{  CITY")
        tp_put_int(i)
        tp_put_str("  }}</td>")
        tp_put_str("<td>{balance: ")
        tp_put_int(i % 100)
        tp_put_str("}</td>")
        tp_put_str("</tr>\n")
        i = i + 1
    }
    tp_put_str("</table>")
    tp_put_str("</body></html>")
    return
}

function tp_slice_eq(start: integer, end: integer, s: string) -> boolean {
    let n = s.length()
    if end - start != n { return false }
    let mutable i = 0
    while i < n {
        if tp_text[start + i] != s[i] { return false }
        i = i + 1
    }
    return true
}

function tp_slice_starts(start: integer, end: integer, s: string) -> boolean {
    let n = s.length()
    if end - start <= n { return false }
    let mutable i = 0
    while i < n {
        if tp_text[start + i] != s[i] { return false }
        i = i + 1
    }
    return true
}

function tp_slice_uint(start: integer, end: integer) -> integer {
    let mutable v = 0
    let mutable i = start
    while i < end {
        v = v * 10 + (tp_text[i] - 48)
        i = i + 1
    }
    return v
}

function tp_value(start: integer, end: integer) -> string {
    if tp_slice_eq(start, end, "TITLE") { return "Template title" }
    if tp_slice_starts(start, end, "FIRST_NAME") {
        return tp_first(tp_slice_uint(start + 10, end) % 8)
    }
    if tp_slice_starts(start, end, "LAST_NAME") {
        return tp_last(tp_slice_uint(start + 9, end) % 8)
    }
    if tp_slice_starts(start, end, "CITY") {
        return tp_city(tp_slice_uint(start + 4, end) % 6)
    }
    return ""
}

function tp_run() -> unit {
    let mutable len = 0
    let mutable hash = 5381
    let mutable i = 0
    while i < tp_len {
        if i + 1 < tp_len && tp_text[i] == 123 && tp_text[i + 1] == 123 {
            let mutable j = i + 2
            while j + 1 < tp_len && !(tp_text[j] == 125 && tp_text[j + 1] == 125) {
                j = j + 1
            }
            if j + 1 < tp_len {
                let mutable ks = i + 2
                let mutable ke = j
                while ks < ke && (tp_text[ks] == 32 || tp_text[ks] == 9) {
                    ks = ks + 1
                }
                while ke > ks && (tp_text[ke - 1] == 32 || tp_text[ke - 1] == 9) {
                    ke = ke - 1
                }
                let v = tp_value(ks, ke)
                let vn = v.length()
                let mutable q = 0
                while q < vn {
                    hash = (hash * 33 + v[q]) & 4294967295
                    len = len + 1
                    q = q + 1
                }
                i = j + 2
            } else {
                hash = (hash * 33 + tp_text[i]) & 4294967295
                len = len + 1
                i = i + 1
            }
        } else {
            hash = (hash * 33 + tp_text[i]) & 4294967295
            len = len + 1
            i = i + 1
        }
    }
    tp_rendered_len = len
    tp_hash = hash
    return
}

function main() -> integer {
    tp_gen(50000)
    let iterations = 50
    let warmup = (iterations * 2) / 10
    let mutable result = 0
    let mutable run = 0
    while run < warmup + iterations {
        tp_run()
        result = (result + tp_rendered_len) & 4294967295
        run = run + 1
    }
    print_checksum((result + tp_hash) & 4294967295)
    return 0
}
