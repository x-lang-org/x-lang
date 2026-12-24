import cookiejar
import http
import testing

function url_of(scheme: string, host: string, path: string) -> Url {
    return Url(scheme: scheme, host: host, port: 443, path: path, query: "", fragment: "")
}

function main() {
    let list = cookiejar_public_suffix_list_new(["com", "co.uk", "*.ck", "!www.ck"])
    testing.equal(cookiejar.public_suffix(list, "www.example.com"), "com", "suffix com")
    testing.equal(cookiejar.public_suffix(list, "example.co.uk"), "co.uk", "suffix co.uk")
    testing.equal(cookiejar.public_suffix(list, "a.ck"), "a.ck", "wildcard suffix")
    testing.equal(cookiejar.public_suffix(list, "www.ck"), "ck", "exception suffix")
    testing.equal(cookiejar.public_suffix(list, "b.a.ck"), "a.ck", "deep wildcard suffix")
    testing.equal(cookiejar.public_suffix(list, "localhost"), "localhost", "default suffix")
    testing.equal(cookiejar.public_suffix_list_string(list), "com,co.uk,*.ck,!www.ck", "list string")

    let options = CookiejarOptions(public_suffix_list: Option.some(value: list))
    when cookiejar.new_with_options(options) is {
        Result.error(problem: e) => { testing.fail(e.message) }
        Result.ok(value: jar_initial) => {
            let mutable jar = jar_initial
            let url = url_of("https", "example.com", "/")
            let good = cookiejar_cookie_with_domain(cookiejar_cookie_new("good", "1"), "example.com")
            let bad = cookiejar_cookie_with_domain(cookiejar_cookie_new("bad", "2"), "com")
            let host_only = cookiejar_cookie_new("h", "3")
            let mutable incoming: [CookieJarCookie] = [good, bad, host_only]
            cookiejar.jar_set_cookies(jar, url, incoming)
            let got = cookiejar.jar_cookies(jar, url)
            testing.equal(got.length(), 2, "public suffix rejection count")
        }
    }
    print("cookiejar more ok")
}
