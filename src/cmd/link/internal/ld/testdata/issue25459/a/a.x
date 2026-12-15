module a

export const ALWAYS = true

export let mutable count: integer

export type FuncReturningInt = () -> integer

export let mutable pointer_to_const_if: FuncReturningInt

export function const_if() -> integer {
    if ALWAYS {
        return 1
    }
    let mutable imdead: [integer; 4] = ([integer; 4])::zero()
    imdead[count] = 1
    return imdead[0]
}

export function call_const_if() -> integer {
    count += 3
    return const_if()
}

export function another() {
    defer function() {
        pointer_to_const_if = const_if
        count += 1
    }()
}
