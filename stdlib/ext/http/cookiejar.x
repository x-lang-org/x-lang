// X standard library: HTTP cookie jar (module cookiejar)
//
// Implements RFC 6265 style cookie storage and retrieval for http URLs:
// host-only and domain cookies, path scoping, Secure filtering, replacement
// and deletion by MaxAge, and longest-path-first ordering.

module cookiejar

import errors
import http
import strings

record CookieJarCookie {
    name: string,
    value: string,
    domain: string,
    path: string,
    secure: boolean,
    http_only: boolean,
    expires: string,
    max_age: integer,
    host_only: boolean,
}

record CookiejarPublicSuffixList {
    rules: [string],
}

record CookiejarOptions {
    public_suffix_list: Option<CookiejarPublicSuffixList>,
}

record Cookiejar {
    cookies: [CookieJarCookie],
    suffix_list: Option<CookiejarPublicSuffixList>,
}

function cookiejar_new() -> Cookiejar {
    let mutable empty: [CookieJarCookie] = []
    return Cookiejar(cookies: empty, suffix_list: Option.none)
}

function cookiejar_new_jar() -> Cookiejar {
    return cookiejar_new()
}

function cookiejar_new_with_options(options: CookiejarOptions) -> Result<Cookiejar, Error> {
    let mutable empty: [CookieJarCookie] = []
    return Result.ok(value: Cookiejar(cookies: empty, suffix_list: options.public_suffix_list))
}

function cookiejar_public_suffix_list_new(rules: [string]) -> CookiejarPublicSuffixList {
    let mutable normalized: [string] = []
    let mutable i = 0
    while i < rules.length() {
        let rule = strings.trim(strings.to_lower(rules[i]))
        if rule.length() > 0 then {
            normalized.push(rule)
        }
        i += 1
    }
    return CookiejarPublicSuffixList(rules: normalized)
}

function cookiejar_rule_matches(rule: string, labels: [string], domain_label_count: integer) -> boolean {
    let parts = strings.split(rule, ".")
    let m = parts.length()
    if m == 0 or m > domain_label_count then { return false }
    let mutable k = 0
    while k < m {
        let rp = parts[m - 1 - k]
        let lp = labels[domain_label_count - 1 - k]
        if rp == "*" then {
            if lp.length() == 0 then { return false }
        } else if rp != lp then {
            return false
        }
        k += 1
    }
    return true
}

function cookiejar_public_suffix(list: CookiejarPublicSuffixList, domain: string) -> string {
    let clean = strings.trim(strings.to_lower(domain))
    let mutable host = clean
    if strings.ends_with(host, ".") then {
        host = host[from 0 until host.length() - 1]
    }
    if host.length() == 0 then { return "" }
    let labels = strings.split(host, ".")
    let n = labels.length()
    if n == 0 then { return "" }
    // Exception rules take priority: the public suffix is the rule with its
    // leftmost label removed.
    let mutable i = 0
    while i < list.rules.length() {
        let rule = list.rules[i]
        if strings.starts_with(rule, "!") then {
            let exception = rule[from 1 until rule.length()]
            let parts = strings.split(exception, ".")
            let m = parts.length()
            if m >= 2 and m <= n and cookiejar_rule_matches(exception, labels, n) then {
                let mutable out: [string] = []
                let mutable k = n - (m - 1)
                while k < n {
                    out.push(labels[k])
                    k += 1
                }
                return strings.join(out, ".")
            }
        }
        i += 1
    }
    let mutable best = 0
    let mutable j = 0
    while j < list.rules.length() {
        let rule = list.rules[j]
        if not strings.starts_with(rule, "!") then {
            if cookiejar_rule_matches(rule, labels, n) then {
                let count = strings.split(rule, ".").length()
                if count > best then { best = count }
            }
        }
        j += 1
    }
    if best == 0 then {
        // Prevailing rule is "*": the rightmost label.
        return labels[n - 1]
    }
    let mutable out: [string] = []
    let mutable k = n - best
    while k < n {
        out.push(labels[k])
        k += 1
    }
    return strings.join(out, ".")
}

function cookiejar_public_suffix_list_string(list: CookiejarPublicSuffixList) -> string {
    return strings.join(list.rules, ",")
}

function cookiejar_is_public_suffix(list: CookiejarPublicSuffixList, domain: string) -> boolean {
    let suffix = cookiejar_public_suffix(list, domain)
    let normalized = strings.trim(strings.to_lower(domain))
    return suffix == normalized and suffix.length() > 0
}

function cookiejar_default_path(url_path: string) -> string {
    if url_path.length() == 0 or url_path[0] != '/' then {
        return "/"
    }
    let mutable last = -1
    let mutable i = 0
    while i < url_path.length() {
        if url_path[i] == '/' then { last = i }
        i += 1
    }
    if last <= 0 then { return "/" }
    return url_path[from 0 until last]
}

function cookiejar_path_matches(cookie_path: string, request_path: string) -> boolean {
    let mutable req = request_path
    if req.length() == 0 or req[0] != '/' then { req = "/" }
    if cookie_path.length() == 0 then { return true }
    if req == cookie_path then { return true }
    if strings.starts_with(req, cookie_path) then {
        if cookie_path[cookie_path.length() - 1] == '/' then { return true }
        if req.length() > cookie_path.length() and req[cookie_path.length()] == '/' then { return true }
    }
    return false
}

function cookiejar_canonical_host(host: string) -> string {
    let mutable h = strings.to_lower(host)
    if strings.ends_with(h, ".") then {
        h = h[from 0 until h.length() - 1]
    }
    return h
}

function cookiejar_canonical_domain(domain: string) -> string {
    let mutable d = strings.to_lower(domain)
    if strings.starts_with(d, ".") then {
        d = d[from 1 until d.length()]
    }
    if strings.ends_with(d, ".") then {
        d = d[from 0 until d.length() - 1]
    }
    return d
}

function cookiejar_host_is_ip(host: string) -> boolean {
    if strings.contains(host, ":") or strings.contains(host, "%") then { return true }
    let parts = strings.split(host, ".")
    if parts.length() != 4 then { return false }
    let mutable i = 0
    while i < 4 {
        let part = parts[i]
        if part.length() == 0 or part.length() > 3 then { return false }
        if part.length() > 1 and part[0] == '0' then { return false }
        let mutable value = 0
        let mutable j = 0
        while j < part.length() {
            let code = part[j] as integer
            if code < 48 or code > 57 then { return false }
            value = value * 10 + (code - 48)
            j += 1
        }
        if value < 0 or value > 255 then { return false }
        i += 1
    }
    return true
}

function cookiejar_domain_text_ok(domain: string) -> boolean {
    if domain.length() == 0 then { return false }
    if domain[0] == '.' or domain[domain.length() - 1] == '.' then { return false }
    let mutable i = 0
    while i < domain.length() {
        let code = domain[i] as integer
        let ok = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 45 or code == 46 or code == 95
        if not ok then { return false }
        if code == 46 and i + 1 < domain.length() and (domain[i + 1] as integer) == 46 then { return false }
        i += 1
    }
    return true
}

function cookiejar_domain_matches(host: string, cookie_domain: string) -> boolean {
    let h = cookiejar_canonical_host(host)
    let d = cookiejar_canonical_domain(cookie_domain)
    if d.length() == 0 then { return false }
    if h == d then { return true }
    if cookiejar_host_is_ip(d) then { return false }
    if h.length() > d.length() and strings.ends_with(h, "." + d) then { return true }
    return false
}

function cookiejar_host_ok(host: string) -> boolean {
    if host.length() == 0 then { return false }
    let mutable i = 0
    while i < host.length() {
        let ch = host[i]
        if ch == '/' or ch == ' ' or ch == '\t' or ch == ':' then { return false }
        i += 1
    }
    return true
}

function cookiejar_cookie_matches_url(cookie: CookieJarCookie, url: Url) -> boolean {
    let host = cookiejar_canonical_host(url.host)
    let scheme = strings.to_lower(url.scheme)
    if cookie.secure and scheme != "https" then { return false }
    let cookie_domain = cookiejar_canonical_domain(cookie.domain)
    if cookie_domain.length() == 0 then { return false }
    if cookie.host_only then {
        if host != cookie_domain then { return false }
    } else {
        if not cookiejar_domain_matches(host, cookie_domain) then { return false }
    }
    return cookiejar_path_matches(cookie.path, url.path)
}

function cookiejar_jar_cookies(jar: Cookiejar, url: Url) -> [CookieJarCookie] {
    let mutable result: [CookieJarCookie] = []
    let scheme = strings.to_lower(url.scheme)
    if scheme != "http" and scheme != "https" then { return result }
    let mutable i = 0
    while i < jar.cookies.length() {
        if cookiejar_cookie_matches_url(jar.cookies[i], url) then {
            result.push(jar.cookies[i])
        }
        i += 1
    }
    // Longest paths first, as required by RFC 6265 section 5.4.
    let mutable j = 1
    while j < result.length() {
        let current = result[j]
        let mutable k = j - 1
        while k >= 0 and result[k].path.length() < current.path.length() {
            result[k + 1] = result[k]
            k -= 1
        }
        result[k + 1] = current
        j += 1
    }
    return result
}

function cookiejar_prefix_valid(name: string, secure: boolean, has_domain: boolean, host_only: boolean, path: string) -> boolean {
    if strings.starts_with(name, "__Secure-") then {
        return secure
    }
    if strings.starts_with(name, "__Host-") then {
        return secure and not has_domain and host_only and path == "/"
    }
    return true
}

function cookiejar_parse_same_site(text: string) -> string {
    let lower = strings.trim(strings.to_lower(text))
    if lower == "strict" then { return "strict" }
    if lower == "lax" then { return "lax" }
    if lower == "none" then { return "none" }
    return ""
}

// Pure SameSite request-context check.  `is_safe_method` should be true for
// GET/HEAD/OPTIONS/TRACE; `is_https` is true for secure schemes.  Empty or
// unknown values behave as the modern default (Lax).
function cookiejar_same_site_allows(same_site: string, is_same_site: boolean, is_top_level: boolean, is_safe_method: boolean, is_https: boolean) -> boolean {
    let mode = cookiejar_parse_same_site(same_site)
    if mode == "strict" then { return is_same_site }
    if mode == "none" then {
        if is_same_site then { return true }
        return is_https
    }
    // Lax (including empty/default)
    if is_same_site then { return true }
    return is_top_level and is_safe_method
}

function cookiejar_jar_set_cookies(mutable jar: Cookiejar, url: Url, cookies: [CookieJarCookie]) {
    let scheme = strings.to_lower(url.scheme)
    if scheme != "http" and scheme != "https" then { return }
    let host = cookiejar_canonical_host(url.host)
    if not cookiejar_host_ok(host) then { return }
    let host_is_ip = cookiejar_host_is_ip(host)
    let default_path = cookiejar_default_path(url.path)
    let mutable i = 0
    while i < cookies.length() {
        let incoming = cookies[i]
        if incoming.name.length() > 0 then {
            let has_domain = incoming.domain.length() > 0
            let mutable domain = ""
            let mutable domain_ok = false
            let mutable host_only = true
            if not has_domain then {
                domain = host
                host_only = true
                domain_ok = true
            } else if host_is_ip then {
                // Go treats domain-attribute cookies on IP hosts as host-only,
                // requiring the exact host (without stripping a leading dot).
                let raw_domain = strings.to_lower(incoming.domain)
                if raw_domain == host then {
                    domain = host
                    host_only = true
                    domain_ok = true
                }
            } else {
                let raw_domain = strings.to_lower(incoming.domain)
                let mutable candidate = raw_domain
                if strings.starts_with(candidate, ".") then {
                    candidate = candidate[from 1 until candidate.length()]
                }
                if cookiejar_domain_text_ok(candidate) then {
                    let mutable suffix_forced_host_only = false
                    let mutable suffix_rejected = false
                    when jar.suffix_list is {
                        Option.some(value: list) => {
                            let suffix = cookiejar_public_suffix(list, candidate)
                            if suffix.length() > 0 and not (candidate.length() > suffix.length() and strings.ends_with(candidate, "." + suffix)) then {
                                if candidate == host then {
                                    suffix_forced_host_only = true
                                } else {
                                    suffix_rejected = true
                                }
                            }
                        }
                        Option.none => { }
                    }
                    if not suffix_rejected then {
                        if candidate == host or (host.length() > candidate.length() and strings.ends_with(host, "." + candidate)) then {
                            if suffix_forced_host_only and candidate != host then {
                                domain_ok = false
                            } else {
                                domain = candidate
                                host_only = suffix_forced_host_only
                                domain_ok = true
                            }
                        }
                    }
                }
            }
            if domain_ok and domain.length() > 0 then {
                let mutable path = incoming.path
                if path.length() == 0 or path[0] != '/' then { path = default_path }
                if cookiejar_prefix_valid(incoming.name, incoming.secure, has_domain, host_only, path) then {
                    // Remove any existing cookie with the same name, domain and path.
                    let mutable kept: [CookieJarCookie] = []
                    let mutable j = 0
                    while j < jar.cookies.length() {
                        let existing = jar.cookies[j]
                        if existing.name == incoming.name and existing.domain == domain and existing.path == path then {
                            // drop
                        } else {
                            kept.push(existing)
                        }
                        j += 1
                    }
                    if incoming.max_age >= 0 then {
                        let stored = CookieJarCookie(
                            name: incoming.name,
                            value: incoming.value,
                            domain: domain,
                            path: path,
                            secure: incoming.secure,
                            http_only: incoming.http_only,
                            expires: incoming.expires,
                            max_age: incoming.max_age,
                            host_only: host_only)
                        kept.push(stored)
                    }
                    jar.cookies = kept
                }
            }
        }
        i += 1
    }
}

function cookiejar_cookie_new(name: string, value: string) -> CookieJarCookie {
    return CookieJarCookie(name: name, value: value, domain: "", path: "", secure: false, http_only: false, expires: "", max_age: 0, host_only: true)
}

function cookiejar_cookie_with_path(cookie: CookieJarCookie, path: string) -> CookieJarCookie {
    return CookieJarCookie(name: cookie.name, value: cookie.value, domain: cookie.domain, path: path, secure: cookie.secure, http_only: cookie.http_only, expires: cookie.expires, max_age: cookie.max_age, host_only: cookie.host_only)
}

function cookiejar_cookie_with_domain(cookie: CookieJarCookie, domain: string) -> CookieJarCookie {
    return CookieJarCookie(name: cookie.name, value: cookie.value, domain: domain, path: cookie.path, secure: cookie.secure, http_only: cookie.http_only, expires: cookie.expires, max_age: cookie.max_age, host_only: cookie.host_only)
}

function cookiejar_cookie_with_secure(cookie: CookieJarCookie, secure: boolean) -> CookieJarCookie {
    return CookieJarCookie(name: cookie.name, value: cookie.value, domain: cookie.domain, path: cookie.path, secure: secure, http_only: cookie.http_only, expires: cookie.expires, max_age: cookie.max_age, host_only: cookie.host_only)
}

function cookiejar_cookie_with_http_only(cookie: CookieJarCookie, http_only: boolean) -> CookieJarCookie {
    return CookieJarCookie(name: cookie.name, value: cookie.value, domain: cookie.domain, path: cookie.path, secure: cookie.secure, http_only: http_only, expires: cookie.expires, max_age: cookie.max_age, host_only: cookie.host_only)
}

function cookiejar_cookie_with_expires(cookie: CookieJarCookie, expires: string) -> CookieJarCookie {
    return CookieJarCookie(name: cookie.name, value: cookie.value, domain: cookie.domain, path: cookie.path, secure: cookie.secure, http_only: cookie.http_only, expires: expires, max_age: cookie.max_age, host_only: cookie.host_only)
}

function cookiejar_cookie_with_max_age(cookie: CookieJarCookie, max_age: integer) -> CookieJarCookie {
    return CookieJarCookie(name: cookie.name, value: cookie.value, domain: cookie.domain, path: cookie.path, secure: cookie.secure, http_only: cookie.http_only, expires: cookie.expires, max_age: max_age, host_only: cookie.host_only)
}

function cookiejar_same_site_matches(same_site: string, is_same_site: boolean, is_top_level: boolean, is_safe_method: boolean, is_https: boolean) -> boolean {
    return cookiejar_same_site_allows(same_site, is_same_site, is_top_level, is_safe_method, is_https)
}
