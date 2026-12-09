import std.collection.*

main() {
    let lines: Array<String> = ["a", "b", "c", "d"]
    let end: Int64 = 3
    let body = ArrayList<String>(end, lines[1..end])
    println(body)

    let values: Array<Float64> = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]
    let arcValues = ArrayList<Float64>(5, values[0..5])
    println(arcValues)
    return 0
}
