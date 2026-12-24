import html
import testing

function main() {
    testing.equal(html.escape_string("<b>Tom & Jerry's \"quote\"</b>"), "&lt;b&gt;Tom &amp; Jerry&#39;s &#34;quote&#34;&lt;/b&gt;")
    testing.equal(html.unescape_string("&lt;b&gt;Tom &amp; Jerry&#39;s &#34;quote&#34;&lt;/b&gt;"), "<b>Tom & Jerry's \"quote\"</b>")
    testing.equal(html.unescape_string("a &nbsp; b &#65; &#x42; &unknown; c"), "a \u00A0 b A B &unknown; c")
    write_string("html_test ok\n")
}
