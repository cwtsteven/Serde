package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*

@Serde
public class Box<T> {
    public var value: T

    public init(_serde!: SerdeTemp, value!: T) {
        this.value = value
    }
}

@Serde
public class Pair<T, U> {
    public var first: T
    public var second: U

    public init(_serde!: SerdeTemp, first!: T, second!: U) {
        this.first = first
        this.second = second
    }
}

@Test
public class GenericTests {
    @TestCase
    func box_of_int64_roundtrip(): Unit {
        let v = Box<Int64>(value: 42)
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"value\":42}")
        @Expect(back.value, 42)
    }

    @TestCase
    func pair_of_string_and_int64_roundtrip(): Unit {
        let v = Pair<String, Int64>(first: "Ada", second: 7)
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"first\":\"Ada\",\"second\":7}")
        @Expect(back.first, "Ada")
        @Expect(back.second, 7)
    }
}
