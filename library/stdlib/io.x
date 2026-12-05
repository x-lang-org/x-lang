module std.io
import std.prelude
import std.types

/// 外部 C 库函数：getline - 读取一行
external "c" function getline(line: **character, capacity: *CSize, stream: *()) -> CLong

/// 外部 C 库函数：stdin
external "c" variable stdin: *()

/// 外部 C 库变量：stdout
external "c" variable stdout: *()

/// 外部 C 库函数：fflush - 刷新缓冲区
external "c" function fflush(stream: *()) -> signed 32-bit integer

/// 外部 C 库函数：free - 释放 getline 分配的内存
external "c" function free(ptr: *()) -> unit

/// 运行时 substring（一次分配 + memcpy），供 read_line 复制行内容。
external "c" function x_substring(s: string, start: integer, end: integer) -> string
external "c" function x_ptr_to_str(p: *()) -> string

/// 读取一行从标准输入
export function read_line() -> Result<string, string> {
    unsafe {
        let buffer: *character = null;
        let capacity: CSize = 0 as CSize;
        let result = getline(&buffer as **character, &capacity as *CSize, stdin);
        let read_len = result as signed 64-bit integer;
        when read_len < 0 {
            free(buffer as *());
            Err("failed to read line")
        } else {
            // 复制一行内容到 X 管理的字符串。直接用运行时 substring
            // （一次分配 + memcpy）；逐字符拼接会为每行产生 O(长度) 次
            // 字符串分配，是面向行输入的主要开销。
            let end = when read_len > 0 and buffer[read_len - 1] == '\n' {
                read_len - 1
            } else {
                read_len
            };
            let s = x_substring(x_ptr_to_str(buffer as *()), 0, end as integer)
            free(buffer as *());
            Ok(s)
        }
    }
}

/// 读取一行从标准输入，如果出错返回空字符串
export function read_line_or_empty() -> string {
    match read_line() {
        Ok(s) => s,
        Err(_) => "",
    }
}

/// 刷新标准输出缓冲区
export function flush() -> unit {
    unsafe {
        let result = fflush(stdout);
    }
}
