import gotmpl
import htmltmpl
import testing
function main() {
    testing.equal(htmltmpl.OK, 0)
    testing.equal(htmltmpl.ERRAMBIGCONTEXT, 1)
    testing.equal(htmltmpl.ERRJSTEMPLATE, 12)
    testing.equal(htmltmpl.htmlescape_string("<b>&</b>"), "&lt;b&gt;&amp;&lt;/b&gt;")
    testing.equal(htmltmpl.htmlescaper(["a", "<", "b"]), "a&lt;b")
    let e = HtmlTemplateError(error_code: htmltmpl.ERRBADHTML, node: Option.none, name: "t", line: 3, description: "bad html")
    testing.equal(htmltmpl.error_string(e), "html/template: t:3: bad html")
    testing.equal(htmltmpl.url_filter("https://example.com/a"), "https://example.com/a")
    testing.equal(htmltmpl.url_filter("javascript:alert(1)"), "#ZgotmplZ")
    testing.equal(htmltmpl.url_normalize("a b"), "a%20b")
    testing.equal(htmltmpl.srcset_filter("a.png 1x, b.png 2x"), "a.png 1x,b.png 2x")
    let safe: GoHTML = "<b>safe</b>"
    testing.is_true(safe.length() > 0)
    print("htmltmpl ok")
}
