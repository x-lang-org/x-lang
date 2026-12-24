import errors
import testing
import xml

function main() {
    let doc_text = "<?xml version=\"1.0\"?>\n<!-- top -->\n<root id=\"a&amp;b\" empty=\"1\"><child x='y'>Hello <b>world</b> &lt;3 &#65; &#x42;</child><cdata><![CDATA[a<b>c]]></cdata><self/></root>"
    let parsed = xml.parse(doc_text)
    let mutable root = XmlElement(name: "", attributes: [], children: [])
    when parsed is {
        Result.ok(value: doc) => {
            root = doc.root
            testing.equal(root.name, "root")
            let id = xml.attribute(root, "id")
            when id is {
                Option.some(value: v) => { testing.equal(v, "a&b") }
                Option.none => { testing.fail("missing id attribute") }
            }
            let empty = xml.attribute(root, "empty")
            when empty is {
                Option.some(value: v) => { testing.equal(v, "1") }
                Option.none => { testing.fail("missing empty attribute") }
            }
            testing.equal(xml.text_content(root), "Hello world <3 A Ba<b>c")
            let children = xml.child_elements(root)
            testing.equal(children.length(), 3)
            let out = xml.stringify(doc)
            let reparsed = xml.parse(out)
            when reparsed is {
                Result.ok(value: doc2) => {
                    testing.equal(xml.text_content(doc2.root), "Hello world <3 A Ba<b>c")
                    testing.equal(xml.stringify(doc2), out)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // DTD and external entity declarations are rejected.
    let dtd = xml.parse("<!DOCTYPE x [<!ENTITY e SYSTEM \"file:///etc/passwd\">]><x>&e;</x>")
    testing.is_true(errors.is_kind(dtd, ErrorKind.invalid_data))
    let entity_decl = xml.parse("<x><!ENTITY y \"z\"></x>")
    testing.is_true(errors.is_kind(entity_decl, ErrorKind.invalid_data))
    let bad = xml.parse("<a><b></a></b>")
    testing.is_true(errors.is_kind(bad, ErrorKind.invalid_data))
    let unknown = xml.parse("<a>&nope;</a>")
    testing.is_true(errors.is_kind(unknown, ErrorKind.invalid_data))
    let duplicate = xml.parse("<a x=\"1\" x=\"2\"/>")
    testing.is_true(errors.is_kind(duplicate, ErrorKind.invalid_data))
    let trailing = xml.parse("<a/><b/>")
    testing.is_true(errors.is_kind(trailing, ErrorKind.invalid_data))
    let invalid_ref = xml.parse("<a>&#0;</a>")
    testing.is_true(errors.is_kind(invalid_ref, ErrorKind.invalid_data))
    let cdata = xml.parse("<a><![CDATA[x]]]]><![CDATA[>y]]></a>")
    when cdata is {
        Result.ok(value: doc) => {
            testing.equal(xml.text_content(doc.root), "x]]>y")
            let out = xml.stringify(doc)
            let again = xml.parse(out)
            when again is {
                Result.ok(value: doc2) => { testing.equal(xml.text_content(doc2.root), "x]]>y") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let apostrophe = xml.parse("<a v='it&apos;s'>x &apos; y</a>")
    when apostrophe is {
        Result.ok(value: doc) => {
            let v = xml.attribute(doc.root, "v")
            when v is {
                Option.some(value: s) => { testing.equal(s, "it's") }
                Option.none => { testing.fail("apostrophe attribute") }
            }
            testing.equal(xml.text_content(doc.root), "x ' y")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let no_root = xml.parse("   ")
    testing.is_true(errors.is_kind(no_root, ErrorKind.invalid_data))
    // Regression: "]]>" is forbidden anywhere in character data, not only at
    // the start of a text chunk.
    let mid_cdata_end = xml.parse("<a>abc]]>def</a>")
    testing.is_true(errors.is_kind(mid_cdata_end, ErrorKind.invalid_data))
    let start_cdata_end = xml.parse("<a>]]></a>")
    testing.is_true(errors.is_kind(start_cdata_end, ErrorKind.invalid_data))
    let escaped_cdata_end = xml.parse("<a>ok]]&gt;still</a>")
    when escaped_cdata_end is {
        Result.ok(value: doc) => { testing.equal(xml.text_content(doc.root), "ok]]>still") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Regression: attributes must be separated by whitespace.
    let glued_attrs = xml.parse("<a x=\"1\"y=\"2\"/>")
    testing.is_true(errors.is_kind(glued_attrs, ErrorKind.invalid_data))
    let spaced_attrs = xml.parse("<a x=\"1\" y=\"2\"/>")
    when spaced_attrs is {
        Result.ok(value: doc) => { testing.equal(doc.root.attributes.length(), 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("xml ok")
}
