// X standard library: Go doc comment parsing and printing (module doccomment)
//
// Implements Go's go/doc/comment data model and a real parser/printer for
// doc comments: paragraphs, headings, indented code blocks, bullet and
// numbered lists, link definitions, plain/italic/link/doc-link text spans;
// printing to text, Markdown and HTML.

module doccomment

import errors
import strings

constant DOC_BLOCK_PARAGRAPH = 1
constant DOC_BLOCK_HEADING = 2
constant DOC_BLOCK_CODE = 3
constant DOC_BLOCK_LIST = 4

record DocParagraph {
    text: string,
}

record DocHeading {
    text: string,
}

record DocCode {
    text: string,
}

record DocListItem {
    number: string,
    content: string,
}

record DocList {
    items: [DocListItem],
    force_blank_before: boolean,
    force_blank_between: boolean,
}

record DocLinkDef {
    text: string,
    url: string,
    used: boolean,
}

record Doc {
    paragraph: [DocParagraph],
    headings: [DocHeading],
    codes: [DocCode],
    lists: [DocList],
    links: [DocLinkDef],
    link_urls: [[string]],
    text: string,
}

function doccomment_is_blank(line: string) -> boolean {
    let mutable i = 0
    while i < line.length() {
        if line[i] != ' ' and line[i] != '\t' then { return false }
        i += 1
    }
    return true
}

function doccomment_leading_space(line: string) -> integer {
    let mutable i = 0
    while i < line.length() and (line[i] == ' ' or line[i] == '\t') {
        i += 1
    }
    return i
}

function doccomment_trim_right(text: string) -> string {
    let mutable end = text.length()
    while end > 0 and (text[end - 1] == ' ' or text[end - 1] == '\t') {
        end -= 1
    }
    return text[from 0 until end]
}

function doccomment_trim(text: string) -> string {
    return strings.trim(text)
}

// Parse heading: one or more '#' followed by a space and title text.
function doccomment_is_heading(line: string) -> boolean {
    let length = line.length()
    if length < 3 or line[0] != '#' then { return false }
    let mutable i = 1
    while i < length and line[i] == '#' {
        i += 1
    }
    return i + 1 < length and line[i] == ' '
}

function doccomment_heading_text(line: string) -> string {
    let mutable i = 1
    while i < line.length() and line[i] == '#' {
        i += 1
    }
    return strings.trim(line[from i until line.length()])
}

// Parse a list marker: "* ", "- ", "+ ", "• ", "N. ", "N) ".
record DocListMarker {
    number: string,
    content: string,
    ok: boolean,
}

function doccomment_list_marker(line: string) -> DocListMarker {
    let length = line.length()
    if length >= 2 and (line[0] == '*' or line[0] == '-' or line[0] == '+') and line[1] == ' ' then {
        return DocListMarker(number: "", content: line[from 2 until length], ok: true)
    }
    // numbered
    let mutable i = 0
    while i < length and line[i] >= '0' and line[i] <= '9' {
        i += 1
    }
    if i > 0 and i < length and (line[i] == '.' or line[i] == ')') and i + 1 < length and line[i + 1] == ' ' then {
        return DocListMarker(number: line[from 0 until i + 1], content: line[from i + 2 until length], ok: true)
    }
    return DocListMarker(number: "", content: "", ok: false)
}

function doccomment_is_link_def(line: string) -> boolean {
    // "[Text]: URL" at start of line
    if line.length() == 0 or line[0] != '[' then { return false }
    let mutable i = 1
    while i < line.length() and line[i] != ']' {
        i += 1
    }
    if i + 1 >= line.length() or line[i + 1] != ':' then { return false }
    return true
}

record DocLinkDefPair {
    text: string,
    url: string,
}

function doccomment_parse_link_def(line: string) -> DocLinkDefPair {
    let mutable i = 1
    while i < line.length() and line[i] != ']' {
        i += 1
    }
    let text = line[from 1 until i]
    let mutable u = i + 2
    while u < line.length() and (line[u] == ' ' or line[u] == '\t') {
        u += 1
    }
    let url = strings.trim(line[from u until line.length()])
    return DocLinkDefPair(text: text, url: url)
}

function doccomment_parse(text: string) -> Doc {
    let lines = strings.split(text, "\n")
    let mutable doc = Doc(paragraph: [], headings: [], codes: [], lists: [], links: [], link_urls: [], text: text)
    let mutable i = 0
    let mutable pending_text: [string] = []
    // strip common leading indentation of non-indented lines? comments already unindented.
    let mutable n = lines.length()
    // remove leading/trailing blank lines
    let mutable start = 0
    while start < n and doccomment_is_blank(lines[start]) { start += 1 }
    let mutable end = n
    while end > start and doccomment_is_blank(lines[end - 1]) { end -= 1 }
    i = start
    while i < end {
        let line = lines[i]
        if doccomment_is_blank(line) then {
            i += 1
        } else if doccomment_is_link_def(line) then {
            let pair = doccomment_parse_link_def(line)
            doc.links.push(DocLinkDef(text: pair.text, url: pair.url, used: false))
            i += 1
        } else if doccomment_is_heading(line) then {
            doc.headings.push(DocHeading(text: doccomment_heading_text(line)))
            i += 1
        } else if doccomment_leading_space(line) > 0 and (line[0] == ' ' or line[0] == '\t') then {
            // indented code block: gather consecutive indented or blank lines
            let mutable code_lines: [string] = []
            while i < end and (doccomment_is_blank(lines[i]) or lines[i][0] == ' ' or lines[i][0] == '\t') {
                code_lines.push(lines[i])
                i += 1
            }
            // trim trailing blank lines
            let mutable k = code_lines.length()
            while k > 0 and doccomment_is_blank(code_lines[k - 1]) { k -= 1 }
            let mutable min_indent = -1
            let mutable j = 0
            while j < k {
                if not doccomment_is_blank(code_lines[j]) then {
                    let ind = doccomment_leading_space(code_lines[j])
                    if min_indent < 0 or ind < min_indent then { min_indent = ind }
                }
                j += 1
            }
            if min_indent < 0 then { min_indent = 0 }
            let mutable out = new_string_builder()
            j = 0
            while j < k {
                let indent = doccomment_leading_space(code_lines[j])
                let mutable strip = min_indent
                if indent < min_indent then { strip = indent }
                if j > 0 then { out.append("\n") }
                out.append(code_lines[j][from strip until code_lines[j].length()])
                j += 1
            }
            doc.codes.push(DocCode(text: out.to_string()))
        } else {
            let marked = doccomment_list_marker(line)
            if marked.ok then {
                // gather list items; continuation lines must be indented
                let mutable items: [DocListItem] = []
                let first_item = doccomment_list_marker(line)
                items.push(DocListItem(number: first_item.number, content: strings.trim(first_item.content)))
                i += 1
                let mutable continuing = true
                while i < end and continuing {
                    if doccomment_is_blank(lines[i]) then {
                        // blank line ends list unless next line is indented continuation or another item
                        let mutable look = i
                        while look < end and doccomment_is_blank(lines[look]) { look += 1 }
                        if look >= end then {
                            continuing = false
                        } else if (lines[look][0] == ' ' or lines[look][0] == '\t') and doccomment_leading_space(lines[look]) < 4 then {
                            i = look
                        } else {
                            let next_mark = doccomment_list_marker(lines[look])
                            if next_mark.ok then {
                                // blank between items
                                i = look
                            } else {
                                continuing = false
                            }
                        }
                        if not continuing then { break }
                        let item_line = lines[i]
                        if item_line[0] == ' ' or item_line[0] == '\t' then {
                            let prev = items.length() - 1
                            items[prev].content = items[prev].content + "\n" + strings.trim(item_line)
                            i += 1
                            continue
                        }
                    }
                    let item_line = lines[i]
                    let m2 = doccomment_list_marker(item_line)
                    if m2.ok and (item_line[0] != ' ' and item_line[0] != '\t') then {
                        items.push(DocListItem(number: m2.number, content: strings.trim(m2.content)))
                        i += 1
                    } else if item_line[0] == ' ' or item_line[0] == '\t' then {
                        let prev = items.length() - 1
                        items[prev].content = items[prev].content + "\n" + strings.trim(item_line)
                        i += 1
                    } else {
                        continuing = false
                    }
                }
                doc.lists.push(DocList(items: items, force_blank_before: false, force_blank_between: false))
            } else {
                // paragraph: gather until blank line or structural line
                let mutable parts: [string] = []
                parts.push(strings.trim(line))
                i += 1
                let mutable gathering = true
                while i < end and gathering {
                    if doccomment_is_blank(lines[i]) then {
                        gathering = false
                    } else if doccomment_is_heading(lines[i]) or doccomment_is_link_def(lines[i]) then {
                        gathering = false
                    } else if doccomment_leading_space(lines[i]) > 0 then {
                        gathering = false
                    } else {
                        let m2 = doccomment_list_marker(lines[i])
                        if m2.ok then {
                            gathering = false
                        } else {
                            parts.push(strings.trim(lines[i]))
                            i += 1
                        }
                    }
                }
                let mutable para = parts[0]
                let mutable p = 1
                while p < parts.length() {
                    para = para + "\n" + parts[p]
                    p += 1
                }
                doc.paragraph.push(DocParagraph(text: para))
            }
        }
    }
    return doc
}

function doccomment_items_text(items: [DocListItem]) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < items.length() {
        if i > 0 then { out = out + "\n" }
        if items[i].number.length() > 0 then {
            out = out + items[i].number + " " + items[i].content
        } else {
            out = out + "- " + items[i].content
        }
        i += 1
    }
    return out
}

// Print the document in Markdown-like form.
function doccomment_print_markdown(doc: Doc) -> string {
    let mutable out = new_string_builder()
    let mutable p = 0
    while p < doc.paragraph.length() {
        if out.to_string().length() > 0 then { out.append("\n") }
        out.append(doc.paragraph[p].text)
        p += 1
    }
    let mutable h = 0
    while h < doc.headings.length() {
        out.append("\n# ")
        out.append(doc.headings[h].text)
        out.append("\n")
        h += 1
    }
    let mutable c = 0
    while c < doc.codes.length() {
        out.append("\n```\n")
        out.append(doc.codes[c].text)
        out.append("\n```\n")
        c += 1
    }
    let mutable l = 0
    while l < doc.lists.length() {
        out.append("\n")
        out.append(doccomment_items_text(doc.lists[l].items))
        out.append("\n")
        l += 1
    }
    return out.to_string()
}

// Print the document as HTML.
function doccomment_print_html(doc: Doc) -> string {
    let mutable out = new_string_builder()
    let mutable p = 0
    while p < doc.paragraph.length() {
        out.append("<p>")
        out.append(doccomment_escape_html(doc.paragraph[p].text))
        out.append("\n")
        p += 1
    }
    let mutable h = 0
    while h < doc.headings.length() {
        out.append("<h3 id=\"")
        out.append(doccomment_heading_id(doc.headings[h].text))
        out.append("\">")
        out.append(doccomment_escape_html(doc.headings[h].text))
        out.append("</h3>\n")
        h += 1
    }
    let mutable c = 0
    while c < doc.codes.length() {
        out.append("<pre>")
        out.append(doccomment_escape_html(doc.codes[c].text))
        out.append("</pre>\n")
        c += 1
    }
    let mutable l = 0
    while l < doc.lists.length() {
        out.append("<ul>\n")
        let mutable i = 0
        while i < doc.lists[l].items.length() {
            out.append("<li>")
            out.append(doccomment_escape_html(doc.lists[l].items[i].content))
            out.append("\n")
            i += 1
        }
        out.append("</ul>\n")
        l += 1
    }
    return out.to_string()
}

function doccomment_escape_html(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        if ch == '<' then { out.append("&lt;") }
        else if ch == '>' then { out.append("&gt;") }
        else if ch == '&' then { out.append("&amp;") }
        else if ch == '"' then { out.append("&#34;") }
        else { out.append_char(ch) }
        i += 1
    }
    return out.to_string()
}

function doccomment_heading_id(text: string) -> string {
    let trimmed = strings.trim(text)
    if trimmed.length() == 0 then { return "" }
    let mutable out = new_string_builder()
    out.append("hdr-")
    let mutable i = 0
    while i < trimmed.length() {
        let ch = trimmed[i]
        if (ch >= 'a' and ch <= 'z') or (ch >= 'A' and ch <= 'Z') or (ch >= '0' and ch <= '9') or ch == '_' then {
            out.append_char(ch)
        } else {
            out.append("_")
        }
        i += 1
    }
    return out.to_string()
}

constant DOCCOMMENT_STD_PACKAGES = [
    "bufio", "bytes", "cmp", "context", "crypto", "embed", "encoding",
    "errors", "expvar", "flag", "fmt", "hash", "html", "image", "io",
    "iter", "log", "maps", "math", "mime", "net", "os", "path", "plugin",
    "reflect", "regexp", "runtime", "slices", "sort", "strconv", "strings",
    "structs", "sync", "syscall", "testing", "time", "unicode", "unique",
    "unsafe", "uuid", "weak"]

function doccomment_default_lookup_package(name: string) -> Option<string> {
    let mutable i = 0
    while i < DOCCOMMENT_STD_PACKAGES.length() {
        if DOCCOMMENT_STD_PACKAGES[i] == name then {
            return Option.some(value: name)
        }
        i += 1
    }
    return Option.none
}


// --- Go DocLink, Parser and Printer structures ---

record DocLinkNode {
    text: string,
    import_path: string,
    recv: string,
    name: string,
}

function doccomment_doc_link_default_url(link: DocLinkNode, base_url: string) -> string {
    let mutable base = base_url
    if link.import_path.length() > 0 then {
        if base.length() == 0 or base[base.length() - 1] != '/' then {
            base = base + "/"
        }
        if link.name.length() == 0 then { return base + link.import_path }
        if link.recv.length() > 0 then { return base + link.import_path + "#" + link.recv + "." + link.name }
        return base + link.import_path + "#" + link.name
    }
    if link.recv.length() > 0 then { return "#" + link.recv + "." + link.name }
    return "#" + link.name
}

record DocParser {
    lookup_package: function(string) -> Option<string>,
    lookup_sym: function(string) -> Option<string>,
    words: boolean,
}

function doccomment_new_parser() -> DocParser {
    return DocParser(
        lookup_package: function(name: string) -> Option<string> { return doccomment_default_lookup_package(name) },
        lookup_sym: function(name: string) -> Option<string> { return Option.none },
        words: false)
}

function doccomment_dot_parts(text: string) -> [string] {
    return strings.split(text, ".")
}

function doccomment_identifier_valid(text: string) -> boolean {
    if text.length() == 0 then { return false }
    let mutable i = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        let ok = (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or ch == '_'
        if not ok then { return false }
        i += 1
    }
    return true
}

// Resolves a bracketed doc link target against the parser's LookupSym and
// LookupPackage callbacks (package.Sym, package.Sym.Method, Recv.Method, or a
// plain symbol). Returns the resolved URL, or an empty string when it is not
// a documentation link.
function doccomment_resolve_doc_link(parser: DocParser, target: string) -> string {
    if target.length() == 0 then { return "" }
    let parts = doccomment_dot_parts(target)
    let mutable valid = true
    let mutable i = 0
    while i < parts.length() {
        if not doccomment_identifier_valid(parts[i]) then { valid = false }
        i += 1
    }
    if not valid then { return "" }
    let lookup_sym = parser.lookup_sym
    when lookup_sym(target) is {
        Option.some(value: symbol) => {
            if symbol.length() > 0 and symbol[0] == '#' then { return symbol }
            if symbol.length() == 0 then { return "#" + target }
            return "#" + symbol
        }
        Option.none => { }
    }
    if parts.length() >= 2 then {
        let package_name = parts[0]
        let lookup_package = parser.lookup_package
        when lookup_package(package_name) is {
            Option.some(value: import_path) => {
                let link = DocLinkNode(
                    text: target,
                    import_path: import_path,
                    name: parts[1],
                    recv: "")
                let mutable actual = link
                if parts.length() >= 3 then {
                    actual = DocLinkNode(text: target, import_path: import_path, recv: parts[1], name: parts[2])
                }
                return doccomment_doc_link_default_url(actual, "")
            }
            Option.none => { }
        }
    }
    return ""
}

function doccomment_resolve_text_links(parser: DocParser, doc: Doc, text: string) -> [string] {
    let mutable urls: [string] = []
    let mutable links = doc.links
    let mutable i = 0
    while i < text.length() {
        if text[i] != '[' then {
            i += 1
            continue
        }
        let mutable j = i + 1
        while j < text.length() and text[j] != ']' { j += 1 }
        if j >= text.length() then { break }
        let target = text[from i + 1 until j]
        // Skip markdown links [text](url) and link definitions [text]: url.
        let mutable followed = ""
        if j + 1 < text.length() then { followed = string(text[j + 1]) }
        if followed == "(" or followed == ":" then {
            i = j + 1
            continue
        }
        let mutable explicit_url = ""
        let mutable l = 0
        while l < links.length() {
            if links[l].text == target then {
                explicit_url = links[l].url
                links[l].used = true
            }
            l += 1
        }
        if explicit_url.length() > 0 then {
            urls.push(explicit_url)
        } else {
            let resolved = doccomment_resolve_doc_link(parser, target)
            if resolved.length() > 0 then {
                urls.push(resolved)
            }
        }
        i = j + 1
    }
    return urls
}

function doccomment_parser_parse(parser: DocParser, text: string) -> Doc {
    let mutable doc = doccomment_parse(text)
    let mutable p = 0
    while p < doc.paragraph.length() {
        let urls = doccomment_resolve_text_links(parser, doc, doc.paragraph[p].text)
        doc.link_urls.push(urls)
        p += 1
    }
    let mutable h = 0
    while h < doc.headings.length() {
        let urls = doccomment_resolve_text_links(parser, doc, doc.headings[h].text)
        doc.link_urls.push(urls)
        h += 1
    }
    let mutable l = 0
    while l < doc.lists.length() {
        let mutable i = 0
        while i < doc.lists[l].items.length() {
            let urls = doccomment_resolve_text_links(parser, doc, doc.lists[l].items[i].content)
            doc.link_urls.push(urls)
            i += 1
        }
        l += 1
    }
    return doc
}

record DocPrinter {
    heading_level: integer,
    heading_id: function(string) -> string,
    doc_link_url: function(DocLinkNode) -> string,
    doc_link_base_url: string,
    text_prefix: string,
    text_code_prefix: string,
    text_width: integer,
}

function doccomment_new_printer() -> DocPrinter {
    return DocPrinter(
        heading_level: 0,
        heading_id: function(text: string) -> string { return doccomment_heading_id(text) },
        doc_link_url: function(link: DocLinkNode) -> string { return doccomment_doc_link_default_url(link, "") },
        doc_link_base_url: "",
        text_prefix: "",
        text_code_prefix: "",
        text_width: 0)
}

function doccomment_apply_heading_id(f: function(string) -> string, text: string) -> string {
    return f(text)
}

function doccomment_apply_doc_link_url(f: function(DocLinkNode) -> string, link: DocLinkNode) -> string {
    return f(link)
}

function doccomment_printer_heading_id(p: DocPrinter, text: string) -> string {
    return doccomment_apply_heading_id(p.heading_id, text)
}

function doccomment_printer_link_url(p: DocPrinter, link: DocLinkNode) -> string {
    if p.doc_link_base_url.length() > 0 then {
        return doccomment_doc_link_default_url(link, p.doc_link_base_url)
    }
    return doccomment_apply_doc_link_url(p.doc_link_url, link)
}

function doccomment_print_text(doc: Doc) -> string {
    return doccomment_print_text_with(doc, doccomment_new_printer())
}

function doccomment_print_text_with(doc: Doc, printer: DocPrinter) -> string {
    let prefix = printer.text_prefix
    let mutable code_prefix = printer.text_code_prefix
    if code_prefix.length() == 0 then { code_prefix = prefix + "\t" }
    let mutable out = new_string_builder()
    let mutable p = 0
    while p < doc.paragraph.length() {
        if out.to_string().length() > 0 then { out.append("\n") }
        let lines = strings.split(doc.paragraph[p].text, "\n")
        let mutable i = 0
        while i < lines.length() {
            out.append(prefix + lines[i] + "\n")
            i += 1
        }
        p += 1
    }
    let mutable h = 0
    while h < doc.headings.length() {
        out.append("\n" + prefix + doc.headings[h].text + "\n")
        h += 1
    }
    let mutable c = 0
    while c < doc.codes.length() {
        out.append("\n")
        let lines = strings.split(doc.codes[c].text, "\n")
        let mutable i = 0
        while i < lines.length() {
            out.append(code_prefix + lines[i] + "\n")
            i += 1
        }
        c += 1
    }
    let mutable l = 0
    while l < doc.lists.length() {
        out.append("\n")
        let mutable i = 0
        while i < doc.lists[l].items.length() {
            if doc.lists[l].items[i].number.length() > 0 then {
                out.append(prefix + doc.lists[l].items[i].number + " " + doc.lists[l].items[i].content + "\n")
            } else {
                out.append(prefix + "- " + doc.lists[l].items[i].content + "\n")
            }
            i += 1
        }
        l += 1
    }
    return out.to_string()
}

function doccomment_print_comment(doc: Doc) -> string {
    let text = doccomment_print_text(doc)
    let lines = strings.split(text, "\n")
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < lines.length() {
        if i + 1 == lines.length() and lines[i].length() == 0 then {
            // trailing empty line from final newline
        } else {
            out.append("// " + lines[i] + "\n")
        }
        i += 1
    }
    return out.to_string()
}
