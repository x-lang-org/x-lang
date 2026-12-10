// LangArena: Etc::LogParser (port of the LangArena C reference, MIT).
// Generates 52,000 deterministic log lines and counts matches for the 13
// reference patterns.  PCRE2's leftmost-first non-overlapping semantics
// are reproduced by dedicated scanners (ordered alternatives, greedy
// quantifiers with the same backtracking outcomes).
import helper

let lp_cap = 7200000
let lp_text = array_filled_int(7200000, 0)
let mutable lp_len = 0
let lp_hx = array_filled_int(16, 0)

function lp_put_str(s: string) -> unit {
    let n = s.length()
    let mutable i = 0
    while i < n {
        lp_text[lp_len + i] = s[i]
        i = i + 1
    }
    lp_len = lp_len + n
    return
}

function lp_put_int(v: integer) -> unit {
    lp_put_str(to_string_u32(v))
    return
}

function lp_put_hex(v: integer) -> unit {
    let digits = "0123456789abcdef"
    if v == 0 {
        lp_put_str("0")
        return
    }
    let mutable x = v
    let mutable n = 0
    while x > 0 {
        lp_hx[n] = x & 15
        x = x >> 4
        n = n + 1
    }
    while n > 0 {
        n = n - 1
        lp_put_str(digits.substring(lp_hx[n], lp_hx[n] + 1))
    }
    return
}

function lp_method(k: integer) -> string {
    if k == 0 { return "GET" }
    if k == 1 { return "POST" }
    if k == 2 { return "PUT" }
    return "DELETE"
}

function lp_path(k: integer) -> string {
    if k == 0 { return "/index.html" }
    if k == 1 { return "/api/users" }
    if k == 2 { return "/admin" }
    if k == 3 { return "/images/logo.png" }
    if k == 4 { return "/etc/passwd" }
    return "/wp-admin/setup.php"
}

function lp_status(k: integer) -> integer {
    if k == 0 { return 200 }
    if k == 1 { return 201 }
    if k == 2 { return 301 }
    if k == 3 { return 302 }
    if k == 4 { return 400 }
    if k == 5 { return 401 }
    if k == 6 { return 403 }
    if k == 7 { return 404 }
    if k == 8 { return 500 }
    if k == 9 { return 502 }
    return 503
}

function lp_agent(k: integer) -> string {
    if k == 0 { return "Mozilla/5.0" }
    if k == 1 { return "Googlebot/2.1" }
    if k == 2 { return "curl/7.68.0" }
    return "scanner/2.0"
}

function lp_user(k: integer) -> string {
    if k == 0 { return "john" }
    if k == 1 { return "jane" }
    if k == 2 { return "alex" }
    if k == 3 { return "sarah" }
    if k == 4 { return "mike" }
    if k == 5 { return "anna" }
    if k == 6 { return "david" }
    return "elena"
}

function lp_domain(k: integer) -> string {
    if k == 0 { return "example.com" }
    if k == 1 { return "gmail.com" }
    if k == 2 { return "yahoo.com" }
    if k == 3 { return "hotmail.com" }
    if k == 4 { return "company.org" }
    return "mail.ru"
}

function lp_tail(status: integer, domain: string, agent: string) -> unit {
    lp_put_str("\" ")
    lp_put_int(status)
    lp_put_str(" 2326 \"http://")
    lp_put_str(domain)
    lp_put_str("\" \"")
    lp_put_str(agent)
    lp_put_str("\"\n")
    return
}

function lp_gen() -> unit {
    let mutable i = 0
    while i < 52000 {
        let ipn = i % 255 + 1
        let day = i % 31
        let minute = i % 60
        let method = lp_method(i % 4)
        let status = lp_status(i % 11)
        let domain = lp_domain(i % 6)
        let agent = lp_agent(i % 4)
        lp_put_str("192.168.1.")
        lp_put_int(ipn)
        lp_put_str(" - - [")
        lp_put_int(day)
        lp_put_str("/Oct/2023:")
        lp_put_int(minute)
        lp_put_str(":55:36 +0000] \"")
        if i % 3 == 0 {
            lp_put_str(method)
            lp_put_str(" /login?email=")
            lp_put_str(lp_user(i % 8))
            lp_put_int(i % 100)
            lp_put_str("@")
            lp_put_str(domain)
            lp_put_str("&password=secret")
            lp_put_int(i % 10000)
            lp_put_str(" HTTP/1.1")
            lp_tail(status, domain, agent)
        } else if i % 5 == 0 {
            lp_put_str(method)
            lp_put_str(" /api/data?token=")
            let mutable r = 0
            while r < i % 3 + 1 {
                lp_put_str("abcdef123456")
                r = r + 1
            }
            lp_put_str(" HTTP/1.1")
            lp_tail(status, domain, agent)
        } else if i % 7 == 0 {
            lp_put_str(method)
            lp_put_str(" /user/profile?session_id=sess_")
            lp_put_hex(i * 12345)
            lp_put_str(" HTTP/1.1")
            lp_tail(status, domain, agent)
        } else {
            lp_put_str(method)
            lp_put_str(" ")
            lp_put_str(lp_path(i % 6))
            lp_put_str(" HTTP/1.1")
            lp_tail(status, domain, agent)
        }
        i = i + 1
    }
    return
}

/* ---------- scanners (PCRE2 leftmost-first, non-overlapping) ---------- */

function lp_digit(c: integer) -> boolean { return c >= 48 && c <= 57 }
function lp_alpha(c: integer) -> boolean {
    return (c >= 65 && c <= 90) || (c >= 97 && c <= 122)
}
function lp_word(c: integer) -> boolean {
    return lp_alpha(c) || lp_digit(c) || c == 95
}
function lp_lower(c: integer) -> integer {
    if c >= 65 && c <= 90 { return c + 32 }
    return c
}

function lp_ci_at(pos: integer, s: string) -> boolean {
    let n = s.length()
    if pos + n > lp_len { return false }
    let mutable j = 0
    while j < n {
        if lp_lower(lp_text[pos + j]) != lp_lower(s[j]) { return false }
        j = j + 1
    }
    return true
}

function lp_at(pos: integer, s: string) -> boolean {
    let n = s.length()
    if pos + n > lp_len { return false }
    let mutable j = 0
    while j < n {
        if lp_text[pos + j] != s[j] { return false }
        j = j + 1
    }
    return true
}

function lp_run_digits(pos: integer) -> integer {
    let mutable j = pos
    while j < lp_len && lp_digit(lp_text[j]) { j = j + 1 }
    return j - pos
}

function lp_run_word(pos: integer) -> integer {
    let mutable j = pos
    while j < lp_len && lp_word(lp_text[j]) { j = j + 1 }
    return j - pos
}

// p1: " [5][0-9]{2} | [4][0-9]{2} "
function lp_p1() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i + 4 < lp_len {
        let c = lp_text[i]
        if c == 32 {
            let d = lp_text[i + 1]
            if (d == 52 || d == 53) && lp_digit(lp_text[i + 2]) &&
               lp_digit(lp_text[i + 3]) && lp_text[i + 4] == 32 {
                count = count + 1
                i = i + 5
            } else {
                i = i + 1
            }
        } else {
            i = i + 1
        }
    }
    return count
}

// p2: (?i)bot|crawler|scanner|spider|indexing|crawl|robot|spider
function lp_p2() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_ci_at(i, "bot") { count = count + 1; i = i + 3 }
        else if lp_ci_at(i, "crawler") { count = count + 1; i = i + 7 }
        else if lp_ci_at(i, "scanner") { count = count + 1; i = i + 7 }
        else if lp_ci_at(i, "spider") { count = count + 1; i = i + 6 }
        else if lp_ci_at(i, "indexing") { count = count + 1; i = i + 8 }
        else if lp_ci_at(i, "crawl") { count = count + 1; i = i + 5 }
        else if lp_ci_at(i, "robot") { count = count + 1; i = i + 5 }
        else if lp_ci_at(i, "spider") { count = count + 1; i = i + 6 }
        else { i = i + 1 }
    }
    return count
}

// p3: (?i)etc/passwd|wp-admin|\.\./
function lp_p3() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_ci_at(i, "etc/passwd") { count = count + 1; i = i + 10 }
        else if lp_ci_at(i, "wp-admin") { count = count + 1; i = i + 8 }
        else if lp_ci_at(i, "../") { count = count + 1; i = i + 3 }
        else { i = i + 1 }
    }
    return count
}

// p4: \d+\.\d+\.\d+\.35
function lp_p4() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_digit(lp_text[i]) {
            let a = lp_run_digits(i)
            let p = i + a
            let mutable matched = false
            if p < lp_len && lp_text[p] == 46 {
                let b = lp_run_digits(p + 1)
                if b > 0 {
                    let q = p + 1 + b
                    if q < lp_len && lp_text[q] == 46 {
                        let d = lp_run_digits(q + 1)
                        if d > 0 {
                            let r = q + 1 + d
                            if r + 2 < lp_len && lp_text[r] == 46 &&
                               lp_text[r + 1] == 51 && lp_text[r + 2] == 53 {
                                count = count + 1
                                i = r + 3
                                matched = true
                            }
                        }
                    }
                }
            }
            if !matched { i = i + 1 }
        } else {
            i = i + 1
        }
    }
    return count
}

// p5: /api/[^ " ]+
function lp_p5() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_at(i, "/api/") {
            let mutable j = i + 5
            while j < lp_len && lp_text[j] != 32 && lp_text[j] != 34 { j = j + 1 }
            if j > i + 5 {
                count = count + 1
                i = j
            } else {
                i = i + 1
            }
        } else {
            i = i + 1
        }
    }
    return count
}

// p6: POST [^ ]* HTTP
function lp_p6() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_at(i, "POST ") {
            let mutable j = i + 5
            while j < lp_len && lp_text[j] != 32 { j = j + 1 }
            if lp_at(j, " HTTP") {
                count = count + 1
                i = j + 5
            } else {
                i = i + 1
            }
        } else {
            i = i + 1
        }
    }
    return count
}

// p7: (?i)/login|/signin
function lp_p7() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_ci_at(i, "/login") { count = count + 1; i = i + 6 }
        else if lp_ci_at(i, "/signin") { count = count + 1; i = i + 7 }
        else { i = i + 1 }
    }
    return count
}

// p8: (?i)get|post|put
function lp_p8() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_ci_at(i, "get") { count = count + 1; i = i + 3 }
        else if lp_ci_at(i, "post") { count = count + 1; i = i + 4 }
        else if lp_ci_at(i, "put") { count = count + 1; i = i + 3 }
        else { i = i + 1 }
    }
    return count
}

function lp_local_class(c: integer) -> boolean {
    return lp_alpha(c) || lp_digit(c) || c == 46 || c == 95 || c == 37 ||
           c == 43 || c == 45
}
function lp_domain_class(c: integer) -> boolean {
    return lp_alpha(c) || lp_digit(c) || c == 46 || c == 45
}

// p9: [a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}
function lp_p9() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_local_class(lp_text[i]) {
            let mutable j = i
            while j < lp_len && lp_local_class(lp_text[j]) { j = j + 1 }
            if j < lp_len && lp_text[j] == 64 {
                let mutable k = j + 1
                while k < lp_len && lp_domain_class(lp_text[k]) { k = k + 1 }
                let mutable e = k - 1
                let mutable endpos = -1
                while e >= j + 2 && endpos < 0 {
                    if lp_text[e] == 46 {
                        let mutable t = e + 1
                        while t < lp_len && lp_alpha(lp_text[t]) { t = t + 1 }
                        if t - (e + 1) >= 2 { endpos = t }
                    }
                    e = e - 1
                }
                if endpos >= 0 {
                    count = count + 1
                    i = endpos
                } else {
                    i = i + 1
                }
            } else {
                i = i + 1
            }
        } else {
            i = i + 1
        }
    }
    return count
}

function lp_secret_char(c: integer) -> boolean {
    if c == 38 || c == 34 { return false }
    if c == 32 || c == 9 || c == 10 || c == 13 || c == 12 || c == 11 { return false }
    return true
}

// p10: password=[^&\s"]+
function lp_p10() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_at(i, "password=") {
            let mutable j = i + 9
            while j < lp_len && lp_secret_char(lp_text[j]) { j = j + 1 }
            if j > i + 9 {
                count = count + 1
                i = j
            } else {
                i = i + 1
            }
        } else {
            i = i + 1
        }
    }
    return count
}

// p11: token=[^&\s"]+|api[_-]?key=[^&\s"]+
function lp_p11() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        let mutable done = false
        if lp_at(i, "token=") {
            let mutable j = i + 6
            while j < lp_len && lp_secret_char(lp_text[j]) { j = j + 1 }
            if j > i + 6 {
                count = count + 1
                i = j
                done = true
            }
        }
        if !done {
            if lp_at(i, "api") {
                let mutable p = i + 3
                if p < lp_len && (lp_text[p] == 45 || lp_text[p] == 95) { p = p + 1 }
                if lp_at(p, "key=") {
                    let mutable j = p + 4
                    while j < lp_len && lp_secret_char(lp_text[j]) { j = j + 1 }
                    if j > p + 4 {
                        count = count + 1
                        i = j
                        done = true
                    }
                }
            }
        }
        if !done { i = i + 1 }
    }
    return count
}

// p12: session[_-]?id=[^&\s"]+
function lp_p12() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_at(i, "session") {
            let mutable p = i + 7
            if p < lp_len && (lp_text[p] == 45 || lp_text[p] == 95) { p = p + 1 }
            if lp_at(p, "id=") {
                let mutable j = p + 3
                while j < lp_len && lp_secret_char(lp_text[j]) { j = j + 1 }
                if j > p + 3 {
                    count = count + 1
                    i = j
                } else {
                    i = i + 1
                }
            } else {
                i = i + 1
            }
        } else {
            i = i + 1
        }
    }
    return count
}

// p13: \[\d+/\w+/\d+:1[3-7]:\d+:\d+ [+\-]\d+\]
function lp_p13() -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < lp_len {
        if lp_text[i] == 91 {
            let d1 = lp_run_digits(i + 1)
            let p = i + 1 + d1
            let mutable matched = false
            if d1 > 0 && p < lp_len && lp_text[p] == 47 {
                let w = lp_run_word(p + 1)
                let q = p + 1 + w
                if w > 0 && q < lp_len && lp_text[q] == 47 {
                    let d2 = lp_run_digits(q + 1)
                    let r0 = q + 1 + d2
                    if d2 > 0 && r0 + 2 < lp_len && lp_text[r0] == 58 &&
                       lp_text[r0 + 1] == 49 && lp_text[r0 + 2] >= 51 &&
                       lp_text[r0 + 2] <= 55 && lp_text[r0 + 3] == 58 {
                        let s0 = r0 + 4
                        let d3 = lp_run_digits(s0)
                        let t0 = s0 + d3
                        if d3 > 0 && t0 < lp_len && lp_text[t0] == 58 {
                            let u0 = t0 + 1
                            let d4 = lp_run_digits(u0)
                            let v0 = u0 + d4
                            if d4 > 0 && v0 < lp_len && lp_text[v0] == 32 {
                                let w0 = v0 + 1
                                if w0 < lp_len && (lp_text[w0] == 43 || lp_text[w0] == 45) {
                                    let d5 = lp_run_digits(w0 + 1)
                                    let x0 = w0 + 1 + d5
                                    if d5 > 0 && x0 < lp_len && lp_text[x0] == 93 {
                                        count = count + 1
                                        i = x0 + 1
                                        matched = true
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if !matched { i = i + 1 }
        } else {
            i = i + 1
        }
    }
    return count
}

function main() -> integer {
    lp_gen()
    let iterations = 10
    let warmup = (iterations * 2) / 10
    let mutable checksum = 0
    let mutable run = 0
    while run < warmup + iterations {
        let total = lp_p1() + lp_p2() + lp_p3() + lp_p4() + lp_p5() + lp_p6() +
                    lp_p7() + lp_p8() + lp_p9() + lp_p10() + lp_p11() +
                    lp_p12() + lp_p13()
        checksum = (checksum + total) & 4294967295
        run = run + 1
    }
    print_checksum(checksum)
    return 0
}
