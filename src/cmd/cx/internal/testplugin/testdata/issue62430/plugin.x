module main

import unicode

export function f(mutable s: string) -> &unicode::RangeTable {
    return unicode::categories[s]
}

function main() {
}
