// X standard library: Markdown-style inline text helpers (module doclink)
//
// Implements helpers behind Go's go/doc/comment inline text model: parsing
// plain text, italic (*text*), links ([text](url)), doc links [pkg.Sym],
// and auto-URLs; and rendering text spans to plain text.

module doclink

record DocSpanPlain {
    text: string,
}

record DocSpanItalic {
    text: string,
}

record DocSpanLink {
    text: string,
    url: string,
    auto: boolean,
}

record DocSpanDocLink {
    text: string,
    import_path: string,
    name: string,
}

record DocSpanList {
    kinds: [integer],
    texts: [string],
    urls: [string],
    extra: [string],
}

function doclink_span_list() -> DocSpanList {
    return DocSpanList(kinds: [], texts: [], urls: [], extra: [])
}

function doclink_parse_inline(text: string) -> DocSpanList {
    let mutable spans = doclink_span_list()
    let mutable i = 0
    let length = text.length()
    let mutable plain_start = 0
    while i < length {
        let ch = text[i]
        if ch == '*' and i + 1 < length and text[i + 1] != ' ' and text[i + 1] != '*' then {
            // italic *word* (single asterisk)
            let mutable j = i + 1
            while j < length and text[j] != '*' and text[j] != '\n' {
                j += 1
            }
            if j < length and text[j] == '*' and j > i + 1 then {
                if i > plain_start then {
                    spans.kinds.push(0)
                    spans.texts.push(text[from plain_start until i])
                    spans.urls.push("")
                    spans.extra.push("")
                }
                spans.kinds.push(1)
                spans.texts.push(text[from i + 1 until j])
                spans.urls.push("")
                spans.extra.push("")
                i = j + 1
                plain_start = i
            } else {
                i += 1
            }
        } else if ch == '[' then {
            let mutable j = i + 1
            while j < length and text[j] != ']' and text[j] != '\n' {
                j += 1
            }
            if j < length and text[j] == ']' then {
                if j + 1 < length and text[j + 1] == '(' then {
                    let mutable k = j + 2
                    while k < length and text[k] != ')' and text[k] != '\n' {
                        k += 1
                    }
                    if k < length and text[k] == ')' then {
                        if i > plain_start then {
                            spans.kinds.push(0)
                            spans.texts.push(text[from plain_start until i])
                            spans.urls.push("")
                            spans.extra.push("")
                        }
                        spans.kinds.push(2)
                        spans.texts.push(text[from i + 1 until j])
                        spans.urls.push(text[from j + 2 until k])
                        spans.extra.push("")
                        i = k + 1
                        plain_start = i
                        continue
                    }
                }
                // doc link [pkg.Sym] or [Sym]
                if i > plain_start then {
                    spans.kinds.push(0)
                    spans.texts.push(text[from plain_start until i])
                    spans.urls.push("")
                    spans.extra.push("")
                }
                let label = text[from i + 1 until j]
                spans.kinds.push(3)
                spans.texts.push(label)
                spans.urls.push("")
                spans.extra.push(label)
                i = j + 1
                plain_start = i
                continue
            }
            i += 1
        } else if ch == 'h' and ((i + 8 <= length and text[from i until i + 8] == "https://") or (i + 7 <= length and text[from i until i + 7] == "http://")) then {
            let mutable j = i
            while j < length and text[j] != ' ' and text[j] != '\n' and text[j] != '\t' {
                j += 1
            }
            if i > plain_start then {
                spans.kinds.push(0)
                spans.texts.push(text[from plain_start until i])
                spans.urls.push("")
                spans.extra.push("")
            }
            let url = text[from i until j]
            spans.kinds.push(2)
            spans.texts.push(url)
            spans.urls.push(url)
            spans.extra.push("")
            i = j
            plain_start = i
        } else {
            i += 1
        }
    }
    if plain_start < length then {
        spans.kinds.push(0)
        spans.texts.push(text[from plain_start until length])
        spans.urls.push("")
        spans.extra.push("")
    }
    return spans
}

function doclink_spans_text(spans: DocSpanList) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < spans.kinds.length() {
        out = out + spans.texts[i]
        i += 1
    }
    return out
}

function doclink_span_link(l: DocSpanLink) -> DocSpanLink {
    return l
}
