interface Printable {
    function show(self) -> string,
}
record PrintableImpl {
    name: string,
    function show(self) -> string { return self.name }
}
function show_it<T>(x: T) -> string where T: Printable { return "ok" }
function main() { print(show_it(42)) }
