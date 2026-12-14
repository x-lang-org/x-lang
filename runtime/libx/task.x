export function x_task_pool_create(threads: integer) -> *() {
    return malloc(4)
}

export function x_task_pool_parallel_for(pool: *(), count: integer, grain: integer, callback: (integer, integer, *()) -> unit, data: *()) -> unit {
    if callback == null || count <= 0 || grain <= 0 {
        return
    }
    let mut begin = 0
    while begin < count {
        let remaining = count - begin
        let end = if grain < remaining { begin + grain } else { count }
        callback(begin, end, data)
        begin = end
    }
}

export function x_task_pool_destroy(pool: *()) -> unit {
    free(pool)
}
