// errorcheck -lang=go1.22
//x:build go1.21
// We need a line directive before the package clause,
// but don't change file name or position so that the
// error message appears at the right place.
//line issue67141.go:10

// X 0.0.1 — test/fixedbugs/issue67141.x
module p

function _() {
    for _ in 0..<10 {
    }
}
