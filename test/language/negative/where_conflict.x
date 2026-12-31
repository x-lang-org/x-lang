record Box<T> where T: integer {
    value: T,
    function get(self) -> T where T: string { return self.value }
}
function main() { print(Box(value: 1).get()) }
