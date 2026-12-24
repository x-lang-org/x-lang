function main() {
    let s = "hello world"
    print(s[:])
    print(s[0])
    print(s[from 2 until 5])
    print(s[from 6 through 8])
    print(s[until 3])
    print(s[through 2])
    let u = "héllo wörld"
    print(u[from 1 until 3])
    print(string(u.length()))
    let mutable nums = [10, 20, 30, 40]
    print(string(nums[1]))
    nums[1] = 99
    nums[0] += 5
    print(string(nums[0]) + "," + string(nums[1]))
    let slice = nums[from 1 until 3]
    print(string(slice.length()))
    let mutable sb = new_string_builder()
    sb.append("x=")
    sb.append_integer(42)
    sb.append_char('!')
    sb.append_byte(65)
    sb.append("|")
    sb.append(7)
    print(sb.to_string())
    sb.clear()
    sb.append("ok")
    print(sb.to_string())
    print(format_fixed(3.141592653589793, 4))
}
