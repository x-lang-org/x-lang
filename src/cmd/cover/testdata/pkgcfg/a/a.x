module a

export type Atyp = integer

export function (mutable ap: &Atyp).set(mutable q: integer) {
    *ap = (q as Atyp)
}

export function (mutable ap: Atyp).get() -> integer {
    let mutable inter = function(mutable q: Atyp) -> integer {
        return (q as integer)
    }
    return inter(ap)
}

let afunc = function(mutable x: integer) -> integer {
    return x + 1
}

export let avar = afunc(42)

export function a(mutable x: integer) -> integer {
    if x == 0 {
        return 22
    } else if x == 1 {
        return 33
    }
    return 44
}
