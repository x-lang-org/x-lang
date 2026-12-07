// Error Handling Example
// Demonstrates the error handling mechanisms in X

import std::prelude::*;
import std::error::*;
import std::errors::*;
import std::fs::*;

// Example: File operations with proper error handling
function read_config(path: string) -> Result<string, ErrorStack> {
    // std.fs 的 read_to_string 直接返回 Result<string, string>；
    // 这里把底层字符串错误升级为带上下文和位置的 ErrorStack。
    match read_to_string(path) {
        Err(err) => Err(error_at("failed to open config: " ++ err, "config.x", 10)),
        Ok(content) => Ok(content),
    }
}

// Example: Division with error handling
function safe_divide(a: integer, b: integer) -> Result<integer, ErrorStack> {
    when b == 0 {
        Err(error_with_code("division by zero", 1001))
    } else {
        Ok(a / b)
    }
}

// Example: User lookup with error handling
record User {
    id: integer,
    name: string,
    email: string,
}

function find_user(id: integer) -> Result<User, ErrorStack> {
    // Simulated user lookup
    when id < 0 {
        // 校验错误：用 ErrorStack 携带字段与非法值。
        Err(full_error(
            "invalid field id: must be positive (got " ++ (id as string) ++ ")",
            None,
            "user.x",
            0,
            None
        ))
    } else if id == 0 {
        Err(error_with_code("user not found", 404))
    } else {
        Ok(User {
            id: id,
            name: "User " ++ (id as string),
            email: "user" ++ (id as string) ++ "@example.com",
        })
    }
}

// Example: Using the ? operator for error propagation
function calculate_average(a: integer, b: integer) -> Result<integer, ErrorStack> {
    // Using explicit pattern matching instead of ? operator
    // since we need to handle errors properly
    match safe_divide(a + b, 2) {
        Err(err) => Err(err.add_context("calculate_average failed")),
        Ok(result) => Ok(result),
    }
}

// Example: Error chain building
function process_user_data(user_id: integer) -> Result<string, ErrorStack> {
    match find_user(user_id) {
        Err(err) => Err(err.add_context("process_user_data failed")),
        Ok(user) => {
            // Process user data
            let email = user.email;
            Ok("Processed user: " ++ user.name ++ " <" ++ email ++ ">")
        },
    }
}

// Example: Handling multiple error types
function read_and_parse(path: string) -> Result<integer, ErrorStack> {
    match read_config(path) {
        Err(err) => Err(err.add_context("read_and_parse failed")),
        Ok(content) => {
            // Try to parse as integer
            // In a real implementation, we would have a parse function
            Ok(42)  // Simulated parse result
        },
    }
}

// Main function demonstrating error handling
export function main() -> integer {
    println("Error Handling Examples");
    println("=======================");
    println("");

    // Example 1: Safe division
    println("1. Safe Division:");
    match safe_divide(10, 2) {
        Ok(result) => println("   10 / 2 = " ++ (result as string)),
        Err(err) => println("   Error: " ++ err.message),
    }

    match safe_divide(10, 0) {
        Ok(result) => println("   10 / 0 = " ++ (result as string)),
        Err(err) => {
            println("   Error: " ++ err.message);
            match err.error_code {
                Some(code) => println("   Code: " ++ (code as string)),
                None => {},
            }
        },
    }
    println("");

    // Example 2: User lookup
    println("2. User Lookup:");
    match find_user(1) {
        Ok(user) => println("   Found: " ++ user.name ++ " <" ++ user.email ++ ">"),
        Err(err) => println("   Error: " ++ err.message),
    }

    match find_user(0) {
        Ok(user) => println("   Found: " ++ user.name),
        Err(err) => println("   Error: " ++ err.message),
    }

    match find_user(-1) {
        Ok(user) => println("   Found: " ++ user.name),
        Err(err) => println("   Error: " ++ err.message),
    }
    println("");

    // Example 3: Error chain
    println("3. Error Chain:");
    match process_user_data(0) {
        Ok(msg) => println("   " ++ msg),
        Err(err) => {
            println("   Error: " ++ err.message);
            match err.source {
                Some(src) => println("   Caused by: " ++ src.message),
                None => {},
            }
        },
    }
    println("");

    // Example 4: Error builder
    println("4. Error Builder:");
    let custom_err = error_builder("custom error message")
        .with_code(500)
        .at("example.x", 100)
        .build();
    println("   Message: " ++ custom_err.message);
    match custom_err.error_code {
        Some(code) => println("   Code: " ++ (code as string)),
        None => {},
    }
    println("   Location: " ++ custom_err.file ++ ":" ++ (custom_err.line as string));
    println("");

    // Example 5: IO Errors
    println("5. IO Errors:");
    let io_err = error_builder("file not found: /etc/nonexistent.conf")
        .with_code(2)
        .at("/etc/nonexistent.conf", 0)
        .build();
    println("   Message: " ++ io_err.message);
    println("   Code: " ++ match io_err.error_code {
        Some(code) => code as string,
        None => "none",
    });
    println("   Path: " ++ io_err.file);
    println("");

    // Example 6: Parse Errors
    println("6. Parse Errors:");
    let parse_err = error_at("unexpected token '}' at test.x:42:10", "test.x", 42);
    println("   Message: " ++ parse_err.message);
    println("   Location: " ++ parse_err.file ++ ":" ++ (parse_err.line as string));
    println("");

    // Example 7: Type Errors
    println("7. Type Errors:");
    let type_err = error_builder("type mismatch")
        .with_code(1003)
        .at("example.x", 0)
        .build();
    println("   Message: " ++ type_err.message);
    println("   Expected: integer, Actual: string");
    println("");

    // Example 8: Runtime Errors
    println("8. Runtime Errors:");
    let rt_err = error_builder("temporary failure")
        .with_code(503)
        .at("runtime", 0)
        .build();
    println("   Message: " ++ rt_err.message);
    println("   Code: " ++ match rt_err.error_code {
        Some(code) => code as string,
        None => "none",
    });
    println("   Recoverable: true");
    println("");

    // Example 9: Validation Errors
    println("9. Validation Errors:");
    let val_err = error_at("invalid field email: not-an-email", "validation", 0);
    println("   Message: " ++ val_err.message);
    println("   Field: email");
    println("   Value: not-an-email");
    println("");

    // Example 10: Network Errors
    println("10. Network Errors:");
    let net_err = error_builder("connection refused: https://api.example.com")
        .with_code(7)
        .at("network", 0)
        .build();
    println("   Message: " ++ net_err.message);
    println("   URL: https://api.example.com");
    println("   Retryable: true");
    println("");

    // Example 11: Timeout Errors
    println("11. Timeout Errors:");
    let timeout_err = error_builder("database query timed out after 5000ms")
        .with_code(124)
        .at("timeout", 0)
        .build();
    println("   Message: " ++ timeout_err.message);
    println("   Operation: database query");
    println("   Timeout: 5000ms");
    println("");

    // Example 12: Error Categories
    println("12. Error Categories:");
    println("   Categories: Io, Parse, Type, Runtime, Network, Database, Validation, etc.");
    println("");

    println("All examples completed successfully!");
    0
}
