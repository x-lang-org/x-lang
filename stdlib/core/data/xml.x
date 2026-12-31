// X standard library: restricted XML 1.0 parser and serializer (module xml)
//
// The parser accepts well-formed XML elements, attributes, text, CDATA
// sections, comments, processing instructions and the predefined and numeric
// character references.  DTD declarations, entity declarations and external
// entities are rejected outright so untrusted documents cannot trigger XXE or
// external resource access.  Namespace prefixes are preserved as ordinary name
// characters; namespace resolution is not performed.  Line endings are
// normalized to LF before parsing.  Nesting deeper than 256 elements is
// rejected.
//
// Streaming decoder (xml_decoder_token/raw_token/skip/decode_element): reads
// incrementally from decoder.input starting at decoder.pos and advances
// decoder.pos/decoder.offset, which are character offsets (not UTF-8 byte
// offsets).  XmlNode has no StartElement/EndElement/ProcInst/Directive
// variants, so one call returns one complete xml_element node with all of its
// descendants; character data, comments and CDATA sections are returned as
// xml_text, xml_comment and xml_cdata nodes.  Processing instructions are
// skipped, DTD/markup declarations are rejected, and a stray closing tag is
// an error.  Token and raw_token share this scanner because namespace
// prefixes are never translated and a complete XmlElement implies matching
// tags.  End of input is reported as errorx.io_eof().  skip consumes
// non-element nodes and then the next complete element; decode_element skips
// to and returns the next complete element.  The doc/document arguments of
// token/raw_token/decode_element are retained for compatibility and are not
// consulted.  Decoder entity overrides are honored; when strict is false
// unknown entities stay literal and auto_close names (matched
// case-insensitively) act as void elements.  DefaultSpace and
// charset_reader are not applied because XmlElement names are flat strings
// and input is already-decoded X text.  xml_new_token_decoder(document)
// returns a decoder over xml_stringify(document), which has already lost
// processing instructions and top-level comments.  Use xml.parse/xml.stringify
// for full documents.
//
// xml_encoder_indent applies Go-style indentation to element nodes passed to
// xml_encoder_encode_token.

module xml

import errorx
import errors
import strings
import unicode

choice XmlNode {
    xml_element(element: XmlElement),
    xml_text(text: string),
    xml_cdata(text: string),
    xml_comment(text: string),
}

record XmlAttribute {
    name: string,
    value: string,
}

record XmlElement {
    name: string,
    attributes: [XmlAttribute],
    children: [XmlNode],
}

record XmlDocument {
    root: XmlElement,
}

record XmlParseState {
    text: string,
    length: integer,
    pos: integer,
}

function xml_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function xml_error_at(message: string, position: integer) -> Error {
    return xml_error(message + " at index " + string(position))
}

function xml_is_space(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or code == 9 or code == 10 or code == 13
}

function xml_is_valid_character(ch: character) -> boolean {
    let code = ch as integer
    if code == 9 or code == 10 or code == 13 then {
        return true
    }
    if code >= 32 and code <= 55295 then {
        return true
    }
    if code >= 57344 and code <= 65533 then {
        return true
    }
    if code >= 65536 and code <= 1114111 then {
        return true
    }
    return false
}

function xml_normalize_input(text: string) -> Result<string, Error> {
    let mutable out = new_string_builder()
    let mutable index = 0
    if text.length() > 0 and (text[0] as integer) == 65279 then {
        index = 1
    }
    while index < text.length() {
        let ch = text[index]
        if not xml_is_valid_character(ch) then {
            return Result.error(problem: xml_error_at("xml.parse: invalid XML character", index))
        }
        if ch == '\r' then {
            if index + 1 < text.length() and text[index + 1] == '\n' then {
                index += 1
            }
            out.append_char('\n')
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    return Result.ok(value: out.to_string())
}

function xml_matches(text: string, position: integer, literal: string) -> boolean {
    if position < 0 or position + literal.length() > text.length() then {
        return false
    }
    let mutable index = 0
    while index < literal.length() {
        if text[position + index] != literal[index] then {
            return false
        }
        index += 1
    }
    return true
}

function xml_skip_space(mutable state: XmlParseState) {
    while state.pos < state.length and xml_is_space(state.text[state.pos]) {
        state.pos += 1
    }
}

function xml_is_name_start(ch: character) -> boolean {
    if ch == '_' or ch == ':' then {
        return true
    }
    return unicode.is_letter(ch)
}

function xml_is_name_continue(ch: character) -> boolean {
    if xml_is_name_start(ch) then {
        return true
    }
    let code = ch as integer
    if code == 45 or code == 46 then {
        return true
    }
    if unicode.is_decimal_digit(ch) then {
        return true
    }
    if unicode.is_mark(ch) then {
        return true
    }
    return false
}

function xml_parse_name(mutable state: XmlParseState) -> Result<string, Error> {
    if state.pos >= state.length then {
        return Result.error(problem: xml_error_at("xml.parse: expected a name", state.pos))
    }
    if not xml_is_name_start(state.text[state.pos]) then {
        return Result.error(problem: xml_error_at("xml.parse: invalid name start", state.pos))
    }
    let mutable out = new_string_builder()
    while state.pos < state.length and xml_is_name_continue(state.text[state.pos]) {
        out.append_char(state.text[state.pos])
        state.pos += 1
    }
    return Result.ok(value: out.to_string())
}

function xml_code_point_is_valid(code: integer) -> boolean {
    if code == 9 or code == 10 or code == 13 then {
        return true
    }
    if code >= 32 and code <= 55295 then {
        return true
    }
    if code >= 57344 and code <= 65533 then {
        return true
    }
    if code >= 65536 and code <= 1114111 then {
        return true
    }
    return false
}

function xml_parse_reference(mutable state: XmlParseState, entities: {string: string} = {}, strict: boolean = true) -> Result<string, Error> {
    let start_position = state.pos
    if state.pos >= state.length or state.text[state.pos] != '&' then {
        return Result.error(problem: xml_error_at("xml.parse: expected an entity reference", state.pos))
    }
    state.pos += 1
    if state.pos < state.length and state.text[state.pos] == '#' then {
        return xml_parse_character_reference(state, start_position, strict)
    }
    let name_start = state.pos
    while state.pos < state.length and state.text[state.pos] != ';' {
        let ch = state.text[state.pos]
        let mutable valid = xml_is_name_continue(ch)
        if state.pos == name_start then {
            valid = xml_is_name_start(ch)
        }
        if not valid then {
            break
        }
        state.pos += 1
    }
    if state.pos >= state.length or state.text[state.pos] != ';' then {
        if not strict then {
            state.pos = start_position + 1
            return Result.ok(value: "&")
        }
        return Result.error(problem: xml_error_at("xml.parse: unterminated entity reference", start_position))
    }
    let name_end = state.pos
    state.pos += 1
    let name = state.text[from name_start until name_end]
    if name == "amp" then { return Result.ok(value: "&") }
    if name == "lt" then { return Result.ok(value: "<") }
    if name == "gt" then { return Result.ok(value: ">") }
    if name == "quot" then { return Result.ok(value: "\"") }
    if name == "apos" then { return Result.ok(value: "'") }
    if name in entities then {
        return Result.ok(value: entities[name])
    }
    if not strict then {
        return Result.ok(value: "&" + name + ";")
    }
    return Result.error(problem: xml_error_at("xml.parse: unknown entity reference &" + name + ";", start_position))
}

function xml_parse_character_reference(mutable state: XmlParseState, start_position: integer, strict: boolean) -> Result<string, Error> {
    // Called with state.pos just after '&'; state.text[state.pos] is '#'.
    state.pos += 1
    let mutable hexadecimal = false
    if state.pos < state.length and state.text[state.pos] == 'x' then {
        hexadecimal = true
        state.pos += 1
    }
    let digits_start = state.pos
    let mutable code = 0
    let mutable failed = false
    let mutable failure_message = ""
    while state.pos < state.length and state.text[state.pos] != ';' {
        let value = state.text[state.pos] as integer
        let mutable digit = -1
        if value >= 48 and value <= 57 then { digit = value - 48 }
        else if hexadecimal and value >= 65 and value <= 70 then { digit = value - 65 + 10 }
        else if hexadecimal and value >= 97 and value <= 102 then { digit = value - 97 + 10 }
        if digit < 0 then {
            if hexadecimal then {
                failure_message = "xml.parse: invalid hexadecimal character reference"
            } else {
                failure_message = "xml.parse: invalid decimal character reference"
            }
            failed = true
            break
        }
        if code > 111411 then {
            failure_message = "xml.parse: character reference is out of range"
            failed = true
            break
        }
        if hexadecimal then {
            code = code * 16 + digit
        } else {
            code = code * 10 + digit
        }
        state.pos += 1
    }
    if not failed and state.pos >= state.length then {
        failure_message = "xml.parse: unterminated entity reference"
        failed = true
    }
    if not failed and state.pos == digits_start then {
        failure_message = "xml.parse: empty character reference"
        failed = true
    }
    if not failed and not xml_code_point_is_valid(code) then {
        failure_message = "xml.parse: character reference is not a valid XML scalar"
        failed = true
    }
    if failed then {
        if not strict then {
            state.pos = start_position + 1
            return Result.ok(value: "&")
        }
        return Result.error(problem: xml_error_at(failure_message, start_position))
    }
    state.pos += 1
    let mutable out = new_string_builder()
    out.append_char(code as character)
    return Result.ok(value: out.to_string())
}

function xml_parse_comment_text(mutable state: XmlParseState) -> Result<string, Error> {
    let start_position = state.pos
    state.pos += 4
    let mutable position = state.pos
    let mutable found = -1
    while position + 2 <= state.length {
        if state.text[position] == '-' and state.text[position + 1] == '-' then {
            if position + 2 < state.length and state.text[position + 2] == '>' then {
                found = position
                break
            }
            return Result.error(problem: xml_error_at("xml.parse: double hyphen inside comment", position))
        }
        position += 1
    }
    if found < 0 then {
        return Result.error(problem: xml_error_at("xml.parse: unterminated comment", start_position))
    }
    let content = state.text[from state.pos until found]
    state.pos = found + 3
    return Result.ok(value: content)
}

function xml_normalize_content_line_endings(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        if ch == '\r' then {
            out.append_char('\n')
            if index + 1 < text.length() and text[index + 1] == '\n' then {
                index += 2
            } else {
                index += 1
            }
        } else {
            out.append_char(ch)
            index += 1
        }
    }
    return out.to_string()
}

function xml_parse_cdata_text(mutable state: XmlParseState) -> Result<string, Error> {
    let start_position = state.pos
    state.pos += 9
    let mutable position = state.pos
    let mutable found = -1
    while position + 3 <= state.length {
        if xml_matches(state.text, position, "]]>") then {
            found = position
            break
        }
        position += 1
    }
    if found < 0 then {
        return Result.error(problem: xml_error_at("xml.parse: unterminated CDATA section", start_position))
    }
    let content = state.text[from state.pos until found]
    let mutable check = state.pos
    while check < found {
        let ch = state.text[check]
        if ch == '\r' and check + 1 < found and state.text[check + 1] == '\n' then {
            check += 2
        } else {
            if not xml_is_valid_character(ch) then {
                return Result.error(problem: xml_error_at("xml.parse: invalid XML character", check))
            }
            check += 1
        }
    }
    state.pos = found + 3
    return Result.ok(value: xml_normalize_content_line_endings(content))
}

function xml_skip_processing_instruction(mutable state: XmlParseState) -> Result<unit, Error> {
    let start_position = state.pos
    state.pos += 2
    let mutable found = -1
    let mutable position = state.pos
    while position + 2 <= state.length {
        if state.text[position] == '?' and state.text[position + 1] == '>' then {
            found = position
            break
        }
        position += 1
    }
    if found < 0 then {
        return Result.error(problem: xml_error_at("xml.parse: unterminated processing instruction", start_position))
    }
    state.pos = found + 2
    return Result.ok(value: ())
}

function xml_parse_attribute_value(mutable state: XmlParseState, entities: {string: string} = {}, strict: boolean = true) -> Result<string, Error> {
    if state.pos >= state.length then {
        return Result.error(problem: xml_error_at("xml.parse: expected attribute value", state.pos))
    }
    let quote = state.text[state.pos]
    if quote != '"' and (quote as integer) != 39 then {
        return Result.error(problem: xml_error_at("xml.parse: attribute value must be quoted", state.pos))
    }
    state.pos += 1
    let mutable out = new_string_builder()
    while state.pos < state.length {
        let ch = state.text[state.pos]
        if ch == quote then {
            state.pos += 1
            return Result.ok(value: out.to_string())
        }
        if ch == '<' then {
            return Result.error(problem: xml_error_at("xml.parse: '<' is not allowed in an attribute value", state.pos))
        }
        if ch == '&' then {
            let decoded = xml_parse_reference(state, entities, strict)
            when decoded is {
                Result.ok(value: text) => { out.append(text) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            if not xml_is_valid_character(ch) then {
                return Result.error(problem: xml_error_at("xml.parse: invalid XML character", state.pos))
            }
            if ch == '\n' or ch == '\t' or ch == '\r' then {
                out.append_char(' ')
                if ch == '\r' and state.pos + 1 < state.length and state.text[state.pos + 1] == '\n' then {
                    state.pos += 1
                }
            } else {
                out.append_char(ch)
            }
            state.pos += 1
        }
    }
    return Result.error(problem: xml_error_at("xml.parse: unterminated attribute value", state.pos))
}

function xml_attribute_duplicate(attributes: [XmlAttribute], name: string) -> boolean {
    let mutable index = 0
    while index < attributes.length() {
        if attributes[index].name == name then {
            return true
        }
        index += 1
    }
    return false
}

function xml_parse_element(mutable state: XmlParseState, depth: integer, entities: {string: string} = {}, strict: boolean = true, auto_close: [string] = []) -> Result<XmlElement, Error> {
    if depth > 256 then {
        return Result.error(problem: xml_error_at("xml.parse: element nesting exceeds 256", state.pos))
    }
    let start_position = state.pos
    if state.pos >= state.length or state.text[state.pos] != '<' then {
        return Result.error(problem: xml_error_at("xml.parse: expected '<'", state.pos))
    }
    state.pos += 1
    let parsed_name = xml_parse_name(state)
    let mutable element_name = ""
    when parsed_name is {
        Result.ok(value: name) => { element_name = name }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable attributes: [XmlAttribute] = []
    let mutable self_closing = false
    while true {
        let before_space = state.pos
        xml_skip_space(state)
        let had_space = state.pos > before_space
        if state.pos >= state.length then {
            return Result.error(problem: xml_error_at("xml.parse: unexpected end inside start tag", start_position))
        }
        let ch = state.text[state.pos]
        if ch == '>' then {
            state.pos += 1
            break
        }
        if ch == '/' then {
            state.pos += 1
            if state.pos >= state.length or state.text[state.pos] != '>' then {
                return Result.error(problem: xml_error_at("xml.parse: expected '>' after '/'", state.pos))
            }
            state.pos += 1
            self_closing = true
            break
        }
        if not had_space then {
            return Result.error(problem: xml_error_at("xml.parse: expected whitespace before attribute", state.pos))
        }
        let parsed_attr_name = xml_parse_name(state)
        let mutable attribute_name = ""
        when parsed_attr_name is {
            Result.ok(value: name) => { attribute_name = name }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if xml_attribute_duplicate(attributes, attribute_name) then {
            return Result.error(problem: xml_error_at("xml.parse: duplicate attribute " + attribute_name, state.pos))
        }
        xml_skip_space(state)
        if state.pos >= state.length or state.text[state.pos] != '=' then {
            return Result.error(problem: xml_error_at("xml.parse: expected '=' after attribute name", state.pos))
        }
        state.pos += 1
        xml_skip_space(state)
        let parsed_value = xml_parse_attribute_value(state, entities, strict)
        when parsed_value is {
            Result.ok(value: value) => {
                attributes.push(XmlAttribute(name: attribute_name, value: value))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if self_closing then {
        let mutable empty_children: [XmlNode] = []
        return Result.ok(value: XmlElement(name: element_name, attributes: attributes, children: empty_children))
    }
    if not strict then {
        let mutable auto_closed = false
        let mutable auto_index = 0
        while auto_index < auto_close.length() {
            if strings.equal_fold(auto_close[auto_index], element_name) then {
                auto_closed = true
            }
            auto_index += 1
        }
        if auto_closed then {
            // Go's AutoClose invents an end tag for these elements.  Consume an
            // immediate matching closing tag if present; otherwise close here.
            if xml_matches(state.text, state.pos, "</") then {
                let mutable probe = XmlParseState(text: state.text, length: state.length, pos: state.pos + 2)
                let parsed_close = xml_parse_name(probe)
                when parsed_close is {
                    Result.ok(value: close_name) => {
                        if strings.equal_fold(close_name, element_name) then {
                            xml_skip_space(probe)
                            if probe.pos < probe.length and probe.text[probe.pos] == '>' then {
                                state.pos = probe.pos + 1
                            }
                        }
                    }
                    Result.error(problem: e) => { }
                }
            }
            let mutable auto_children: [XmlNode] = []
            return Result.ok(value: XmlElement(name: element_name, attributes: attributes, children: auto_children))
        }
    }
    let mutable children: [XmlNode] = []
    while true {
        if state.pos >= state.length then {
            return Result.error(problem: xml_error_at("xml.parse: unclosed element " + element_name, start_position))
        }
        let ch = state.text[state.pos]
        if ch == '<' then {
            if xml_matches(state.text, state.pos, "</") then {
                state.pos += 2
                let parsed_close = xml_parse_name(state)
                let mutable close_name = ""
                when parsed_close is {
                    Result.ok(value: name) => { close_name = name }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                if close_name != element_name then {
                    return Result.error(problem: xml_error_at(
                        "xml.parse: closing tag " + close_name + " does not match " + element_name,
                        state.pos))
                }
                xml_skip_space(state)
                if state.pos >= state.length or state.text[state.pos] != '>' then {
                    return Result.error(problem: xml_error_at("xml.parse: expected '>' in closing tag", state.pos))
                }
                state.pos += 1
                return Result.ok(value: XmlElement(name: element_name, attributes: attributes, children: children))
            }
            if xml_matches(state.text, state.pos, "<!--") then {
                let parsed_comment = xml_parse_comment_text(state)
                when parsed_comment is {
                    Result.ok(value: text) => {
                        children.push(XmlNode.xml_comment(text: text))
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                continue
            }
            if xml_matches(state.text, state.pos, "<![CDATA[") then {
                let parsed_cdata = xml_parse_cdata_text(state)
                when parsed_cdata is {
                    Result.ok(value: text) => {
                        children.push(XmlNode.xml_cdata(text: text))
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                continue
            }
            if xml_matches(state.text, state.pos, "<?") then {
                let skipped = xml_skip_processing_instruction(state)
                when skipped is {
                    Result.ok(value: ignored) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
                continue
            }
            if xml_matches(state.text, state.pos, "<!") then {
                return Result.error(problem: xml_error_at("xml.parse: DTD and markup declarations are disabled", state.pos))
            }
            let parsed_child = xml_parse_element(state, depth + 1, entities, strict, auto_close)
            when parsed_child is {
                Result.ok(value: child) => {
                    children.push(XmlNode.xml_element(element: child))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else if ch == '&' then {
            let parsed_ref = xml_parse_reference(state, entities, strict)
            when parsed_ref is {
                Result.ok(value: text) => {
                    children.push(XmlNode.xml_text(text: text))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            let mutable piece_builder = new_string_builder()
            while state.pos < state.length and state.text[state.pos] != '<' and state.text[state.pos] != '&' {
                if xml_matches(state.text, state.pos, "]]>") then {
                    return Result.error(problem: xml_error_at("xml.parse: ']]>' is not allowed in text", state.pos))
                }
                let ch = state.text[state.pos]
                if not xml_is_valid_character(ch) then {
                    return Result.error(problem: xml_error_at("xml.parse: invalid XML character", state.pos))
                }
                if ch == '\r' then {
                    piece_builder.append_char('\n')
                    if state.pos + 1 < state.length and state.text[state.pos + 1] == '\n' then {
                        state.pos += 2
                    } else {
                        state.pos += 1
                    }
                } else {
                    piece_builder.append_char(ch)
                    state.pos += 1
                }
            }
            let piece = piece_builder.to_string()
            if piece.length() > 0 then {
                children.push(XmlNode.xml_text(text: piece))
            }
        }
    }
}

function xml_parse(text: string) -> Result<XmlDocument, Error> {
    let normalized = xml_normalize_input(text)
    let mutable state = XmlParseState(text: "", length: 0, pos: 0)
    when normalized is {
        Result.ok(value: source) => {
            state = XmlParseState(text: source, length: source.length(), pos: 0)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable root_found = false
    let mutable root = XmlElement(name: "", attributes: [], children: [])
    while true {
        xml_skip_space(state)
        if state.pos >= state.length then {
            break
        }
        if xml_matches(state.text, state.pos, "<!--") then {
            let parsed_comment = xml_parse_comment_text(state)
            when parsed_comment is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            continue
        }
        if xml_matches(state.text, state.pos, "<?") then {
            let skipped = xml_skip_processing_instruction(state)
            when skipped is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            continue
        }
        if xml_matches(state.text, state.pos, "<!") then {
            return Result.error(problem: xml_error_at("xml.parse: DTD and markup declarations are disabled", state.pos))
        }
        if state.text[state.pos] != '<' then {
            return Result.error(problem: xml_error_at("xml.parse: unexpected text outside the root element", state.pos))
        }
        let parsed_root = xml_parse_element(state, 1)
        when parsed_root is {
            Result.ok(value: element) => {
                root = element
                root_found = true
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        break
    }
    if not root_found then {
        return Result.error(problem: xml_error_at("xml.parse: document has no root element", state.pos))
    }
    while true {
        xml_skip_space(state)
        if state.pos >= state.length then {
            break
        }
        if xml_matches(state.text, state.pos, "<!--") then {
            let parsed_comment = xml_parse_comment_text(state)
            when parsed_comment is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            continue
        }
        if xml_matches(state.text, state.pos, "<?") then {
            let skipped = xml_skip_processing_instruction(state)
            when skipped is {
                Result.ok(value: ignored) => { }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            continue
        }
        return Result.error(problem: xml_error_at("xml.parse: trailing content after root element", state.pos))
    }
    return Result.ok(value: XmlDocument(root: root))
}

function xml_escape_text(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        if ch == '&' then {
            out.append("&amp;")
        } else if ch == '<' then {
            out.append("&lt;")
        } else if ch == '>' then {
            out.append("&gt;")
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    return out.to_string()
}

function xml_escape_attribute(text: string) -> string {
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        let code = ch as integer
        if ch == '&' then {
            out.append("&amp;")
        } else if ch == '<' then {
            out.append("&lt;")
        } else if ch == '"' then {
            out.append("&quot;")
        } else if code == 9 then {
            out.append("&#9;")
        } else if code == 10 then {
            out.append("&#10;")
        } else if code == 13 then {
            out.append("&#13;")
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    return out.to_string()
}

function xml_write_cdata(text: string, mutable out: StringBuilder) {
    out.append("<![CDATA[")
    let mutable position = 0
    while position < text.length() {
        let found = strings.find_from(text, "]]>", position)
        when found is {
            Option.some(value: index) => {
                out.append(text[from position until index])
                out.append("]]")
                out.append("]]>")
                out.append("<![CDATA[>")
                position = index + 3
            }
            Option.none => {
                out.append(text[from position until text.length()])
                position = text.length()
            }
        }
    }
    out.append("]]>")
}

function xml_stringify_element(element: XmlElement, mutable out: StringBuilder) {
    out.append("<")
    out.append(element.name)
    let mutable index = 0
    while index < element.attributes.length() {
        let attribute = element.attributes[index]
        out.append(" ")
        out.append(attribute.name)
        out.append("=\"")
        out.append(xml_escape_attribute(attribute.value))
        out.append("\"")
        index += 1
    }
    if element.children.length() == 0 then {
        out.append("/>")
        return
    }
    out.append(">")
    let mutable child_index = 0
    while child_index < element.children.length() {
        let node = element.children[child_index]
        when node is {
            XmlNode.xml_element(element: child) => {
                xml_stringify_element(child, out)
            }
            XmlNode.xml_text(text: content) => {
                out.append(xml_escape_text(content))
            }
            XmlNode.xml_cdata(text: content) => {
                xml_write_cdata(content, out)
            }
            XmlNode.xml_comment(text: content) => {
                out.append("<!--")
                out.append(content)
                out.append("-->")
            }
        }
        child_index += 1
    }
    out.append("</")
    out.append(element.name)
    out.append(">")
}

function xml_stringify(document: XmlDocument) -> string {
    let mutable out = new_string_builder()
    xml_stringify_element(document.root, out)
    return out.to_string()
}

// Indented element serialization matching Go's xml.Encoder.Indent layout:
// each child element/comment starts on a new line with prefix + indent*depth,
// empty elements use <name></name>, and the closing tag is on its own line
// when there are block children.
function xml_stringify_element_pretty(element: XmlElement, prefix: string, indent: string, depth: integer, mutable out: StringBuilder) {
    out.append("<")
    out.append(element.name)
    let mutable index = 0
    while index < element.attributes.length() {
        let attribute = element.attributes[index]
        out.append(" ")
        out.append(attribute.name)
        out.append("=\"")
        out.append(xml_escape_attribute(attribute.value))
        out.append("\"")
        index += 1
    }
    if element.children.length() == 0 then {
        out.append("></")
        out.append(element.name)
        out.append(">")
        return
    }
    out.append(">")
    let mutable has_block = false
    index = 0
    while index < element.children.length() {
        when element.children[index] is {
            XmlNode.xml_element(element: _) => { has_block = true }
            XmlNode.xml_comment(text: _) => { has_block = true }
            XmlNode.xml_text(text: _) => { }
            XmlNode.xml_cdata(text: _) => { }
        }
        index += 1
    }
    index = 0
    while index < element.children.length() {
        let node = element.children[index]
        when node is {
            XmlNode.xml_element(element: child) => {
                out.append("\n")
                out.append(prefix)
                let mutable level = 0
                while level < depth + 1 {
                    out.append(indent)
                    level += 1
                }
                xml_stringify_element_pretty(child, prefix, indent, depth + 1, out)
            }
            XmlNode.xml_text(text: content) => {
                out.append(xml_escape_text(content))
            }
            XmlNode.xml_cdata(text: content) => {
                xml_write_cdata(content, out)
            }
            XmlNode.xml_comment(text: content) => {
                out.append("\n")
                out.append(prefix)
                let mutable level = 0
                while level < depth + 1 {
                    out.append(indent)
                    level += 1
                }
                out.append("<!--")
                out.append(content)
                out.append("-->")
            }
        }
        index += 1
    }
    if has_block then {
        out.append("\n")
        out.append(prefix)
        let mutable level = 0
        while level < depth {
            out.append(indent)
            level += 1
        }
    }
    out.append("</")
    out.append(element.name)
    out.append(">")
}

function xml_attribute(element: XmlElement, name: string) -> Option<string> {
    let mutable index = 0
    while index < element.attributes.length() {
        if element.attributes[index].name == name then {
            return Option.some(value: element.attributes[index].value)
        }
        index += 1
    }
    return Option.none
}

function xml_child_elements(element: XmlElement) -> [XmlElement] {
    let mutable result: [XmlElement] = []
    let mutable index = 0
    while index < element.children.length() {
        when element.children[index] is {
            XmlNode.xml_element(element: child) => {
                result.push(child)
            }
            XmlNode.xml_text(text: ignored) => { }
            XmlNode.xml_cdata(text: ignored) => { }
            XmlNode.xml_comment(text: ignored) => { }
        }
        index += 1
    }
    return result
}

function xml_child(element: XmlElement, name: string) -> Option<XmlElement> {
    let children = xml_child_elements(element)
    let mutable index = 0
    while index < children.length() {
        if children[index].name == name then {
            return Option.some(value: children[index])
        }
        index += 1
    }
    return Option.none
}

function xml_collect_text(element: XmlElement, mutable out: StringBuilder) {
    let mutable index = 0
    while index < element.children.length() {
        when element.children[index] is {
            XmlNode.xml_element(element: child) => {
                xml_collect_text(child, out)
            }
            XmlNode.xml_text(text: content) => {
                out.append(content)
            }
            XmlNode.xml_cdata(text: content) => {
                out.append(content)
            }
            XmlNode.xml_comment(text: ignored) => { }
        }
        index += 1
    }
}

function xml_text_content(element: XmlElement) -> string {
    let mutable out = new_string_builder()
    xml_collect_text(element, out)
    return out.to_string()
}

// ---- Go encoding/xml XmlDecoder/XmlEncoder capability records ----

record XmlDecoder {
    input: string,
    auto_close: [string],
    charset_reader: [string],
    default_space: string,
    entity: {string: string},
    strict: boolean,
    pos: integer,
    offset: integer,
}

record XmlEncoder {
    output: string,
    pending: string,
    indent_prefix: string,
    indent: string,
    open: boolean,
}

record Marshaler {
    marshal: function() -> Result<string, Error>,
}

record MarshalerAttr {
    marshal: function() -> Result<string, Error>,
}

record Unmarshaler {
    unmarshal: function(string) -> Result<unit, Error>,
}

record UnmarshalerAttr {
    unmarshal: function(string) -> Result<unit, Error>,
}

record UnmarshalError {
    message: string,
}

function xml_unmarshal_error_error(problem: UnmarshalError) -> string {
    return problem.message
}

record TagPathErrorInfo {
    struct_name: string,
    field1: string,
    field2: string,
    tag1: string,
    tag2: string,
}

function xml_tag_path_error_string(e: TagPathErrorInfo) -> string {
    return "xml: " + e.struct_name + " field " + e.field1 + " conflicts with field " + e.field2 + " (" + e.tag1 + " / " + e.tag2 + ")"
}

function xml_unmarshal_error_string(message: string) -> string {
    return "xml: " + message
}

function xml_new_decoder(text: string) -> XmlDecoder {
    let mutable auto_close: [string] = []
    let mutable charset_reader: [string] = []
    let mutable entity: {string: string} = {}
    return XmlDecoder(
        input: text,
        auto_close: auto_close,
        charset_reader: charset_reader,
        default_space: "",
        entity: entity,
        strict: true,
        pos: 0,
        offset: 0)
}

function xml_decoder_input_offset(decoder: XmlDecoder) -> integer {
    return decoder.offset
}

function xml_decoder_input_pos(decoder: XmlDecoder) -> (integer, integer) {
    let mutable line = 1
    let mutable column = 1
    let mutable i = 0
    let text = decoder.input
    while i < decoder.offset and i < text.length() {
        if text[i] == '\n' then {
            line += 1
            column = 1
        } else {
            column += 1
        }
        i += 1
    }
    return (line, column)
}

function xml_decode_basic_document(text: string) -> Result<XmlDocument, Error> {
    return xml_parse(text)
}

function xml_decoder_commit(mutable decoder: XmlDecoder, position: integer) {
    decoder.pos = position
    decoder.offset = position
}

function xml_decoder_scan_text(mutable decoder: XmlDecoder, mutable state: XmlParseState) -> Result<XmlNode, Error> {
    let mutable out = new_string_builder()
    while state.pos < state.length and state.text[state.pos] != '<' {
        let ch = state.text[state.pos]
        if ch == '&' then {
            let parsed = xml_parse_reference(state, decoder.entity, decoder.strict)
            when parsed is {
                Result.ok(value: text) => { out.append(text) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            if xml_matches(state.text, state.pos, "]]>") then {
                return Result.error(problem: xml_error_at("xml.parse: ']]>' is not allowed in text", state.pos))
            }
            if not xml_is_valid_character(ch) then {
                return Result.error(problem: xml_error_at("xml.parse: invalid XML character", state.pos))
            }
            if ch == '\r' then {
                out.append_char('\n')
                if state.pos + 1 < state.length and state.text[state.pos + 1] == '\n' then {
                    state.pos += 2
                } else {
                    state.pos += 1
                }
            } else {
                out.append_char(ch)
                state.pos += 1
            }
        }
    }
    xml_decoder_commit(decoder, state.pos)
    return Result.ok(value: XmlNode.xml_text(text: out.to_string()))
}

function xml_decoder_scan_next(mutable decoder: XmlDecoder) -> Result<XmlNode, Error> {
    let text = decoder.input
    let length = text.length()
    let mutable position = decoder.pos
    if position == 0 and length > 0 and (text[0] as integer) == 65279 then {
        position = 1
    }
    while position < length {
        if text[position] != '<' then {
            let mutable state = XmlParseState(text: text, length: length, pos: position)
            return xml_decoder_scan_text(decoder, state)
        }
        if xml_matches(text, position, "<!--") then {
            let mutable state = XmlParseState(text: text, length: length, pos: position)
            let parsed = xml_parse_comment_text(state)
            when parsed is {
                Result.ok(value: comment) => {
                    xml_decoder_commit(decoder, state.pos)
                    return Result.ok(value: XmlNode.xml_comment(text: comment))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        if xml_matches(text, position, "<![CDATA[") then {
            let mutable state = XmlParseState(text: text, length: length, pos: position)
            let parsed = xml_parse_cdata_text(state)
            when parsed is {
                Result.ok(value: cdata) => {
                    xml_decoder_commit(decoder, state.pos)
                    return Result.ok(value: XmlNode.xml_cdata(text: cdata))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        if xml_matches(text, position, "<?") then {
            let mutable state = XmlParseState(text: text, length: length, pos: position)
            let skipped = xml_skip_processing_instruction(state)
            when skipped is {
                Result.ok(value: ignored) => { position = state.pos }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            continue
        }
        if xml_matches(text, position, "<!") then {
            return Result.error(problem: xml_error_at("xml.parse: DTD and markup declarations are disabled", position))
        }
        if xml_matches(text, position, "</") then {
            return Result.error(problem: xml_error_at("xml.decoder: unexpected closing tag", position))
        }
        let mutable state = XmlParseState(text: text, length: length, pos: position)
        let parsed = xml_parse_element(state, 1, decoder.entity, decoder.strict, decoder.auto_close)
        when parsed is {
            Result.ok(value: element) => {
                xml_decoder_commit(decoder, state.pos)
                return Result.ok(value: XmlNode.xml_element(element: element))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    xml_decoder_commit(decoder, position)
    return Result.error(problem: errorx.io_eof())
}

function xml_decoder_next_element(mutable decoder: XmlDecoder) -> Result<XmlElement, Error> {
    while true {
        let next = xml_decoder_scan_next(decoder)
        when next is {
            Result.ok(value: node) => {
                when node is {
                    XmlNode.xml_element(element: element) => { return Result.ok(value: element) }
                    XmlNode.xml_text(text: _) => { }
                    XmlNode.xml_cdata(text: _) => { }
                    XmlNode.xml_comment(text: _) => { }
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: errorx.io_eof())
}

function xml_decoder_token(mutable decoder: XmlDecoder, doc: XmlDocument) -> Result<XmlNode, Error> {
    let _ = doc
    return xml_decoder_scan_next(decoder)
}

function xml_decoder_raw_token(mutable decoder: XmlDecoder, doc: XmlDocument) -> Result<XmlNode, Error> {
    let _ = doc
    return xml_decoder_scan_next(decoder)
}

function xml_decoder_skip(mutable decoder: XmlDecoder) -> Result<unit, Error> {
    let skipped = xml_decoder_next_element(decoder)
    when skipped is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function xml_decoder_decode_element(mutable decoder: XmlDecoder, document: XmlDocument) -> Result<XmlElement, Error> {
    let _ = document
    return xml_decoder_next_element(decoder)
}

function xml_encoder_new() -> XmlEncoder {
    return XmlEncoder(output: "", pending: "", indent_prefix: "", indent: "", open: true)
}

function xml_encoder_flush(mutable encoder: XmlEncoder) -> Result<unit, Error> {
    if not encoder.open then {
        return Result.error(problem: xml_error("xml: encoder is closed"))
    }
    encoder.output = encoder.output + encoder.pending
    encoder.pending = ""
    return Result.ok(value: ())
}

function xml_encoder_close(mutable encoder: XmlEncoder) {
    encoder.output = encoder.output + encoder.pending
    encoder.pending = ""
    encoder.open = false
}

function xml_encoder_indent(mutable encoder: XmlEncoder, prefix: string, indent: string) {
    encoder.indent_prefix = prefix
    encoder.indent = indent
}

function xml_encoder_encode_token(mutable encoder: XmlEncoder, node: XmlNode) -> Result<unit, Error> {
    if not encoder.open then {
        return Result.error(problem: xml_error("xml: encoder is closed"))
    }
    when node is {
        XmlNode.xml_element(element) => {
            let mutable builder = new_string_builder()
            if encoder.indent.length() > 0 or encoder.indent_prefix.length() > 0 then {
                builder.append(encoder.indent_prefix)
                xml_stringify_element_pretty(element, encoder.indent_prefix, encoder.indent, 0, builder)
            } else {
                xml_stringify_element(element, builder)
            }
            encoder.pending = encoder.pending + builder.to_string()
        }
        XmlNode.xml_text(text) => { encoder.pending = encoder.pending + xml_escape_text(text) }
        XmlNode.xml_cdata(text) => { encoder.pending = encoder.pending + "<![CDATA[" + text + "]]>" }
        XmlNode.xml_comment(text) => { encoder.pending = encoder.pending + "<!--" + text + "-->" }
    }
    return Result.ok(value: ())
}

function xml_encoder_output(encoder: XmlEncoder) -> string {
    return encoder.output + encoder.pending
}

function xml_new_token_decoder(document: XmlDocument) -> XmlDecoder {
    return xml_new_decoder(xml_stringify(document))
}

function xml_marshaler_marshal_xml(m: Marshaler) -> Result<string, Error> {
    let callback = m.marshal
    return callback()
}

function xml_unmarshaler_unmarshal_xml(m: Unmarshaler, text: string) -> Result<unit, Error> {
    let callback = m.unmarshal
    return callback(text)
}

function xml_marshaler_attr_marshal_xml(m: MarshalerAttr) -> Result<string, Error> {
    let callback = m.marshal
    return callback()
}

function xml_unmarshaler_attr_unmarshal_xml(m: UnmarshalerAttr, text: string) -> Result<unit, Error> {
    let callback = m.unmarshal
    return callback(text)
}

function xml_html_auto_close_list() -> [string] {
    return ["area", "base", "br", "col", "embed", "hr", "img", "input", "link", "meta", "param", "source", "track", "wbr"]
}

function xml_html_entity_map() -> {string: string} {
    let mutable map: {string: string} = {}
    map["amp"] = "&"
    map["lt"] = "<"
    map["gt"] = ">"
    map["quot"] = "\""
    map["apos"] = "'"
    map["nbsp"] = " "
    return map
}
