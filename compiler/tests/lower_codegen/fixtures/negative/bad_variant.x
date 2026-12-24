choice C { a, b }
function main() { let c = C.a; when c is { C.c => {} } }
