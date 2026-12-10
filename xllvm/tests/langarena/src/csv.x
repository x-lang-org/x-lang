// LangArena: CSV::Parse (port of the LangArena C reference, MIT).
// The reference builds a 7,530,000-byte CSV with snprintf("%.10f") and
// then parses it 84 times, averaging three numeric columns.  The final
// checksum also hashes the whole CSV text, so the generator reproduces
// the exact byte stream (a literal backslash-n appears inside fields).
import helper

let csv_rows = 100000
let csv_cap = 7600000
let csv_data = array_filled_int(7600000, 0)
let mutable csv_len = 0

function csv_put_str(s: string) -> unit {
    let n = s.length()
    let mutable i = 0
    while i < n {
        csv_data[csv_len + i] = s[i]
        i = i + 1
    }
    csv_len = csv_len + n
    return
}

function csv_put_int(v: integer) -> unit {
    csv_put_str(to_string_u32(v))
    return
}

function csv_put_f(v: Float) -> unit {
    csv_put_str(format_float(v, 10))
    return
}

function csv_parse_field(start: integer, end: integer) -> Float {
    let mutable intpart = 0
    let mutable frac = 0
    let mutable digits = 0
    let mutable seen_dot = false
    let mutable i = start
    while i < end {
        let c = csv_data[i]
        if c == 46 {
            seen_dot = true
        } else if c >= 48 && c <= 57 {
            if !seen_dot {
                intpart = intpart * 10 + (c - 48)
            } else if digits < 10 {
                frac = frac * 10 + (c - 48)
                digits = digits + 1
            }
        }
        i = i + 1
    }
    let mutable div = 1.0
    let mutable d = 0
    while d < digits {
        div = div * 10.0
        d = d + 1
    }
    return (intpart as Float) + (frac as Float) / div
}

function csv_run() -> integer {
    let mutable field_idx = 0
    let mutable field_start = 0
    let mutable in_quotes = false
    let mutable xv = 0.0
    let mutable yv = 0.0
    let mutable zv = 0.0
    let mutable x_sum = 0.0
    let mutable y_sum = 0.0
    let mutable z_sum = 0.0
    let mutable count = 0
    let mutable s = 0
    while s < csv_len {
        let ch = csv_data[s]
        if ch == 34 {
            if in_quotes && s + 1 < csv_len && csv_data[s + 1] == 34 {
                s = s + 2
            } else {
                in_quotes = !in_quotes
                s = s + 1
            }
        } else if ch == 44 && !in_quotes {
            if field_idx == 1 { xv = csv_parse_field(field_start, s) }
            else if field_idx == 3 { zv = csv_parse_field(field_start, s) }
            else if field_idx == 5 { yv = csv_parse_field(field_start, s) }
            field_idx = field_idx + 1
            field_start = s + 1
            s = s + 1
        } else if ch == 10 && !in_quotes {
            if field_idx < 6 {
                if field_idx == 1 { xv = csv_parse_field(field_start, s) }
                else if field_idx == 3 { zv = csv_parse_field(field_start, s) }
                else if field_idx == 5 { yv = csv_parse_field(field_start, s) }
                field_idx = field_idx + 1
            }
            if field_idx >= 6 {
                x_sum = x_sum + xv
                y_sum = y_sum + yv
                z_sum = z_sum + zv
                count = count + 1
            }
            field_idx = 0
            field_start = s + 1
            s = s + 1
        } else {
            s = s + 1
        }
    }
    if count > 0 {
        let len = count as Float
        return (checksum_f64(x_sum / len) + checksum_f64(y_sum / len) +
                checksum_f64(z_sum / len)) & 4294967295
    }
    return 0
}

function main() -> integer {
    helper_reset()
    let chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
    let mutable i = 0
    while i < csv_rows {
        csv_put_str("\"point ")
        csv_put_str(chars.substring(i % 26, i % 26 + 1))
        csv_put_str("\\n, \"\"")
        csv_put_int(i % 100)
        csv_put_str("\"\"\",")
        let x = helper_next_float(1.0)
        let z = helper_next_float(1.0)
        let y = helper_next_float(1.0)
        csv_put_f(x)
        csv_put_str(",,")
        csv_put_f(z)
        csv_put_str(",\"[")
        if i % 2 == 0 { csv_put_str("true") } else { csv_put_str("false") }
        csv_put_str("\\n, ")
        csv_put_int(i % 100)
        csv_put_str("]\",")
        csv_put_f(y)
        csv_put_str("\n")
        i = i + 1
    }
    let iterations = 70
    let warmup = (iterations * 2) / 10
    let mutable result = 0
    let mutable run = 0
    while run < warmup + iterations {
        result = (result + csv_run()) & 4294967295
        run = run + 1
    }
    let mutable text_hash = 5381
    i = 0
    while i < csv_len {
        text_hash = (text_hash * 33 + csv_data[i]) & 4294967295
        i = i + 1
    }
    print_checksum((result + text_hash) & 4294967295)
    return 0
}
