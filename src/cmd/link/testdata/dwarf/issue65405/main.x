module main

import net.http

function main() {
    http::handle("/", http::strip_prefix("/static/", http::file_server(("./output" as http::Dir))))
    http::listen_and_serve(":8000", nil)
}
