external "c" function strlen(text: string) -> integer

export function x_string_hash(text: string) -> integer {
    let mut hash = 1469598103934665603
    if (text as *()) != null {
        let size = strlen(text)
        for i in 0..size {
            hash = (hash ^ (text[i] & 255)) * 1099511628211
        }
    }
    return hash
}
