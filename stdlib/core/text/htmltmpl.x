// X standard library: Go html/template compatibility helpers (module htmltmpl)
//
// Provides the typed safe-content string kinds (CSS, HTML, HTMLAttr, JS,
// JSStr, Srcset, URL), ErrorCode constants, the Error record, HTMLEscape(er)
// helpers, FuncMap alias and filesystem template parsing entry points.

module htmltmpl

import bytes
import errors
import gotmpl
import htmlescape
import strings

constant HTMLTMPL_OK = 0
constant HTMLTMPL_ERRAMBIGCONTEXT = 1
constant HTMLTMPL_ERRBADHTML = 2
constant HTMLTMPL_ERRBRANCHEND = 3
constant HTMLTMPL_ERRENDCONTEXT = 4
constant HTMLTMPL_ERRNOSUCHTEMPLATE = 5
constant HTMLTMPL_ERROUTPUTCONTEXT = 6
constant HTMLTMPL_ERRPARTIALCHARSET = 7
constant HTMLTMPL_ERRPARTIALESCAPE = 8
constant HTMLTMPL_ERRRANGELOOPREENTRY = 9
constant HTMLTMPL_ERRSLASHAMBIG = 10
constant HTMLTMPL_ERRPREDEFINEDESCAPER = 11
constant HTMLTMPL_ERRJSTEMPLATE = 12

alias GoHtmlErrorCode = integer

alias GoCSS = string
alias GoHTML = string
alias GoHTMLAttr = string
alias GoJS = string
alias GoJSStr = string
alias GoSrcset = string
alias GoURL = string

record HtmlTemplateError {
    error_code: integer,
    node: Option<TemplateNode>,
    name: string,
    line: integer,
    description: string,
}

function htmltmpl_error_string(e: HtmlTemplateError) -> string {
    let mutable location = e.name
    if e.line != 0 then {
        location = location + ":" + string(e.line)
    }
    return "html/template: " + location + ": " + e.description
}

function htmltmpl_htmlescape_string(s: string) -> string {
    return htmlescape.escape_string(s)
}

function htmltmpl_htmlescape(s: string) -> string {
    return htmlescape.escape_string(s)
}

function htmltmpl_htmlescaper(args: [string]) -> string {
    let mutable joined = ""
    let mutable i = 0
    while i < args.length() {
        joined = joined + args[i]
        i += 1
    }
    return htmlescape.escape_string(joined)
}

function htmltmpl_parse_files(names: [string]) -> Result<Template, Error> {
    return gotmpl.new_parse_files(names)
}

function htmltmpl_parse_glob(pattern: string) -> Result<Template, Error> {
    return gotmpl.new_parse_glob(pattern)
}

function htmltmpl_parse_fs(patterns: [string]) -> Result<Template, Error> {
    return gotmpl.new_parse_fs(patterns)
}

function htmltmpl_is_hex_char(ch: character) -> boolean {
    return (ch >= '0' and ch <= '9') or (ch >= 'a' and ch <= 'f') or (ch >= 'A' and ch <= 'F')
}

function htmltmpl_is_safe_url(s: string) -> boolean {
    let mutable colon = -1
    let mutable slash = -1
    let mutable i = 0
    while i < s.length() {
        if s[i] == ':' and colon < 0 then { colon = i }
        if s[i] == '/' and slash < 0 then { slash = i }
        i += 1
    }
    if colon < 0 then { return true }
    if slash >= 0 and slash < colon then { return true }
    let protocol = strings.to_lower(s[from 0 until colon])
    return protocol == "http" or protocol == "https" or protocol == "mailto"
}

function htmltmpl_hex_digit(value: integer) -> character {
    let hex = "0123456789abcdef"
    return hex[value & 15]
}

// Filters URLs by rejecting non-http(s)/mailto schemes, like html/template's
// urlFilter. Returns the input unchanged when safe, or "#ZgotmplZ".
function htmltmpl_url_filter(s: string) -> string {
    if htmltmpl_is_safe_url(s) then { return s }
    return "#ZgotmplZ"
}

// Percent-encodes a URL part following html/template's urlNormalizer rules.
function htmltmpl_url_normalize(s: string) -> string {
    let data = bytes.from_string(s)
    let count = bytes.length(data)
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < count {
        let b = _runtime_bytes_get(data, i)
        let ch = b as character
        let mutable keep = false
        if ch == '-' or ch == '.' or ch == '_' or ch == '~' then {
            keep = true
        } else if (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') then {
            keep = true
        } else if ch == '%' and i + 2 < count then {
            let c1 = _runtime_bytes_get(data, i + 1) as character
            let c2 = _runtime_bytes_get(data, i + 2) as character
            if htmltmpl_is_hex_char(c1) and htmltmpl_is_hex_char(c2) then { keep = true }
        } else if ch == '!' or ch == '#' or ch == '$' or ch == '&' or ch == '*' or ch == '+' or ch == ',' or ch == '/' or ch == ':' or ch == ';' or ch == '=' or ch == '?' or ch == '@' or ch == '[' or ch == ']' then {
            keep = true
        }
        if keep then {
            out.append_char(ch)
        } else {
            out.append("%")
            out.append_char(htmltmpl_hex_digit(b >> 4))
            out.append_char(htmltmpl_hex_digit(b & 15))
        }
        i += 1
    }
    return out.to_string()
}

// Filters and normalizes comma-separated srcset candidates.
function htmltmpl_srcset_filter(s: string) -> string {
    let parts = strings.split(s, ",")
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < parts.length() {
        if i > 0 then { out.append(",") }
        let part = parts[i]
        let trimmed = strings.trim(part)
        let mutable url_part = ""
        let mutable meta_part = ""
        let mutable j = 0
        while j < trimmed.length() and trimmed[j] != ' ' and trimmed[j] != '\t' { j += 1 }
        url_part = trimmed[from 0 until j]
        meta_part = trimmed[from j until trimmed.length()]
        if htmltmpl_is_safe_url(url_part) then {
            out.append(htmltmpl_url_normalize(url_part))
            out.append(meta_part)
        } else {
            out.append("#ZgotmplZ")
        }
        i += 1
    }
    return out.to_string()
}
