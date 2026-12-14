// X 0.0.1 — test/fixedbugs/issue9355.dir/a.x
module main

let mutable x: struct { a: int64, b: int64, c: int64, d: struct { p: int32, q: int32, r: int32 }, e: [byte; 8], f: [struct { p: int32, q: int32, r: int32 }; 4] }

let y = &x.b

let z = &x.d.q

let mutable b: [byte; 10]

let c = &b[5]

let w = &x.f[3].r
