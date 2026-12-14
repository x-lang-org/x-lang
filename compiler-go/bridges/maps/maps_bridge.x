module std.maps

function clone_inner(m: any) -> any {
    return GoCloneMap(m)
}
