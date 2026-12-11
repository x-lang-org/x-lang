external "c" function x_task_pool_create(threads: integer) -> *()
external "c" function x_task_pool_parallel_for(pool: *(), count: integer, grain: integer, callback: (integer, integer, *()) -> unit, data: *()) -> unit
external "c" function x_task_pool_destroy(pool: *()) -> unit

function visit(begin: integer, end: integer, data: *()) -> unit {
    println(begin)
    println(end)
}

let pool = x_task_pool_create(1)
x_task_pool_parallel_for(pool, 5, 2, visit, null)
x_task_pool_parallel_for(pool, 0, 2, visit, null)
x_task_pool_parallel_for(pool, 5, 0, visit, null)
x_task_pool_parallel_for(pool, 5, 2, null, null)
x_task_pool_destroy(pool)
