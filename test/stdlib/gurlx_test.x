import gurlx
import http
import testing
import bytes

function main() {
    let b = Url(scheme: "http", host: "example.com", port: 0, path: "/a/b", query: "x=1", fragment: "")
    testing.equal(gurlx.escaped_path(b), "/a/b")
    let bin = gurlx.url_marshal_binary(b)
    when gurlx.url_unmarshal_binary(bin) is {
        Result.ok(value: u) => { testing.equal(http.url_to_string(u), http.url_to_string(b)) }
        Result.error(problem: e) => { testing.fail("unmarshal") }
    }
    let r = gurlx.resolve_reference(b, Url(scheme: "", host: "", port: 0, path: "c", query: "q=1", fragment: "f"))
    testing.equal(http.url_to_string(r), "http://example.com/a/c?q=1#f")
    let u = gurlx.user_password("alice", "s3cret")
    testing.equal(gurlx.username(u), "alice")
    testing.equal(gurlx.userinfo_string(u), "alice:s3cret")
    let (pw, has) = gurlx.password(u)
    testing.equal(pw, "s3cret")
    testing.is_true(has)
    testing.equal(gurlx.escaped_fragment(Url(scheme: "http", host: "e.com", port: 0, path: "/", query: "", fragment: "a b")), "a%20b")
    let red = gurlx.redacted(Url(scheme: "http", host: "user:pw@e.com", port: 0, path: "/", query: "", fragment: ""))
    testing.is_true(red.contains("xxxxx"))
}
