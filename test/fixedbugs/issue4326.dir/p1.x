// X 0.0.1 — test/fixedbugs/issue4326.dir/p1.x
module p1

export type O = {string: {string: string}}

export function (opts: O).remove_option(sect: string, opt: string) -> boolean {
    {
        let (_, ok) = opts[sect]
        if not ok {
            return false
        }
    }
    let (_, ok) = opts[sect][opt]
    opts[sect].remove(opt)
    return ok
}
