// X 0.0.1 — test/fixedbugs/issue4879.dir/a.x
module a

import unsafe

export struct Collection {
    root: unsafe::Pointer,
}

struct NodeLoc {}

type Slice = [integer]

type Maptype = {integer: integer}

export function make_private_collection() -> &Collection {
    return &Collection { root: (&NodeLoc {}) as unsafe::Pointer }
}

export function make_private_collection2() -> &Collection {
    return &Collection { root: (&(nil as Slice)) as unsafe::Pointer }
}

export function make_private_collection3() -> &Collection {
    return &Collection { root: (&Maptype::new()) as unsafe::Pointer }
}
