// X 0.0.1 — test/typeparam/issue50486.dir/main.x
module main

import "./goerror_fp" as fp

export function fold<A, B>(zero: B, a: A, f: (B, A) -> B) -> B {
    return f(zero, a)
}

function main() {
    let v: any = "hello"
    fold(fp::Seq<any> {}, v, function(seq: fp::Seq<any>, v: any) -> fp::Seq<any> {
        return seq.append(v)
    })
}
