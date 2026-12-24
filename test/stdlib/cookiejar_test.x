import cookiejar
import http
import testing

function url_of(scheme: string, host: string, path: string) -> Url {
    return Url(scheme: scheme, host: host, port: 443, path: path, query: "", fragment: "")
}

function main() {
    let mutable jar = cookiejar.new_jar()
    let set_url = url_of("https", "example.com", "/path/page")
    let mutable mut_cookies: [CookieJarCookie] = []
    let a = cookiejar_cookie_new("a", "1")
    let b = cookiejar_cookie_with_secure(cookiejar_cookie_with_path(cookiejar_cookie_new("b", "2"), "/"), true)
    let c = cookiejar_cookie_with_domain(cookiejar_cookie_new("c", "3"), ".example.com")
    let d = cookiejar_cookie_with_domain(cookiejar_cookie_new("bad", "4"), "other.org")
    mut_cookies.push(a)
    mut_cookies.push(b)
    mut_cookies.push(c)
    mut_cookies.push(d)
    cookiejar.jar_set_cookies(jar, set_url, mut_cookies)
    let got = cookiejar.jar_cookies(jar, url_of("https", "example.com", "/path/sub"))
    testing.equal(got.length(), 3, "jar cookies count")
    testing.equal(got[0].name, "a", "longest path first a")
    testing.equal(got[0].path, "/path", "default path")
    testing.is_true(got[0].host_only, "host-only default")
    testing.equal(got[1].name, "c", "domain cookie second")
    testing.equal(got[2].name, "b", "path root cookie third")
    let insecure = cookiejar.jar_cookies(jar, url_of("http", "example.com", "/path/sub"))
    testing.equal(insecure.length(), 2, "secure cookie filtered on http")
    let sub = cookiejar.jar_cookies(jar, url_of("https", "api.example.com", "/path/x"))
    testing.equal(sub.length(), 1, "subdomain sees only domain cookie")
    testing.equal(sub[0].name, "c", "subdomain domain cookie")
    let root = cookiejar.jar_cookies(jar, url_of("https", "example.com", "/other"))
    testing.equal(root.length(), 1, "root path cookie only")
    testing.equal(root[0].name, "b", "root path cookie")
    let mutable remove: [CookieJarCookie] = []
    let ra = cookiejar_cookie_new("a", "gone")
    let mutable ra_del = ra
    ra_del.max_age = -1
    remove.push(ra_del)
    cookiejar.jar_set_cookies(jar, set_url, remove)
    let after = cookiejar.jar_cookies(jar, url_of("https", "example.com", "/path/sub"))
    testing.equal(after.length(), 2, "cookie deleted by negative max_age")
    let mutable empty: [CookieJarCookie] = []
    cookiejar.jar_set_cookies(jar, url_of("ftp", "example.com", "/"), empty)
    testing.equal(cookiejar.jar_cookies(jar, url_of("https", "example.com", "/path/sub")).length(), 2, "jar stable")
    print("cookiejar ok")
}
