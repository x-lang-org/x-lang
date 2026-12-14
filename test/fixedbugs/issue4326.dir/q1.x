// X 0.0.1 — test/fixedbugs/issue4326.dir/q1.x
module q1

export function deref(typ: any) -> any {
    {
        let (typ, ok) = try_as<&integer>(typ)
        if ok {
            return *typ
        }
    }
    return typ
}
