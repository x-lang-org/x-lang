external "c" function getline(lineptr: *(), capacity: *(), stream: *()) -> integer

export function x_getline(lineptr: *(), capacity: *(), stream: *()) -> integer {
    if lineptr == null || capacity == null || stream == null {
        return -1
    }
    return getline(lineptr, capacity, stream)
}
