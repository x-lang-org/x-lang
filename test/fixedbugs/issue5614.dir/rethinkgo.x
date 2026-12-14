// X 0.0.1 — test/fixedbugs/issue5614.dir/rethinkgo.x
module rethinkgo

export struct Session {}

export function (s: &Session).run(query: Exp) -> &integer {
    return nil
}

export type List = [any]

export struct Exp {
    args: [any],
}

export function (e: Exp).use_outdated(use_outdated: boolean) -> Exp {
    return Exp { args: List { e, use_outdated } }
}
