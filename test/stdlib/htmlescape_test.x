import htmlescape
import testing
function main() {
    testing.equal(htmlescape.escape_string("<a href=\"x\">a & b 'c'</a>"), "&lt;a href=&#34;x&#34;&gt;a &amp; b &#39;c&#39;&lt;/a&gt;")
    testing.equal(htmlescape.unescape_string("&amp;&lt;&gt;&#39;&#34;"), "&<>'\"")
    testing.equal(htmlescape.unescape_string("&nbsp;"), "\u00A0")
    testing.equal(htmlescape.unescape_string("&#x1F600;"), "\U0001F600")
    testing.equal(htmlescape.unescape_string("x&y"), "x&y")
    testing.equal(htmlescape.unescape_string("&#128;"), "\u20AC")
    testing.equal(htmlescape.unescape_string("&copy;"), "\u00A9")
    testing.equal(htmlescape.unescape_string("&mdash;"), "\u2014")
    print("htmlescape ok")
}
