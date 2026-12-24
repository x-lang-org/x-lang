import doclink
import testing
function main() {
    let spans = doclink.parse_inline("This is *italic* and a [link](https://example.com) plus [fmt.Println] and https://go.dev.")
    testing.is_true(spans.kinds.length() >= 5)
    let text = doclink.spans_text(spans)
    testing.is_true(text.length() > 0)
    print("doclink ok")
}
