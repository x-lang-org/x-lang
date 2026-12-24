import testing
import xmltok
function main() {
    let name = XmlNameRecord(space: "ns", local: "tag")
    testing.equal(xmltok.name_string(name), "ns:tag")
    let start = XmlStartElement(name: name, attrs: [XmlAttr(name: XmlNameRecord(space: "", local: "id"), value: "7")])
    when xmltok.attr_value(start.attrs, XmlNameRecord(space: "", local: "id")) is {
        Option.some(value: v) => { testing.equal(v, "7") }
        Option.none => { testing.fail("attr missing") }
    }
    testing.equal(xmltok.escape_text("a<b>&\"c"), "a&lt;b&gt;&amp;&#34;c")
    let end_el = xmltok.start_end(start)
    testing.equal(xmltok.name_string(end_el.name), "ns:tag")
    testing.is_true(xmltok.header().length() > 0)
    let e = XmlSyntaxErrorInfo(msg: "bad", line: 3)
    testing.equal(xmltok.syntax_error_string(e), "XML syntax error on line 3: bad")
    let st = xmltok.new_start_element("root", [["id", "1"], ["class", "x"]])
    testing.equal(st.attrs.length(), 2)
    testing.equal(st.name.local, "root")
    print("xmltok ok")
}
