import bytes
import errors
import testing
import xml

function main() {
    let mutable decoder = xml.new_decoder("<root><child>hi</child></root>")
    testing.equal(xml.decoder_input_offset(decoder), 0)
    let (line, col) = xml.decoder_input_pos(decoder)
    testing.equal(line, 1)
    testing.equal(col, 1)
    let parsed = xml.decode_basic_document(decoder.input)
    when parsed is {
        Result.ok(value: doc) => {
            let decoded = xml.decoder_decode_element(decoder, doc)
            when decoded is {
                Result.ok(value: element) => {
                    testing.equal(element.name, "root")
                    let text = xml.text_content(element)
                    testing.equal(text, "hi")
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let mutable encoder = xml.encoder_new()
    xml.encoder_indent(encoder, "", "  ")
    let empty = XmlElement(name: "item", attributes: [], children: [])
    let token = XmlNode.xml_element(element: empty)
    testing.is_true(errors.is_ok(xml.encoder_encode_token(encoder, token)))
    testing.is_true(xml.encoder_output(encoder).length() > 0)
    xml.encoder_flush(encoder)
    xml.encoder_close(encoder)
    let closed = xml.encoder_encode_token(encoder, token)
    testing.is_true(errors.is_error(closed))
    testing.is_true(xml.html_auto_close_list().length() > 0)
    let entities = xml.html_entity_map()
    testing.equal(entities["amp"], "&")
    testing.is_true(xml.unmarshal_error_string("bad").length() > 0)
    print("partb_xml ok")
}
