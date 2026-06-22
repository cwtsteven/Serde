package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*

@Serde
public class TestPoint {
    public var x: Int64 = 0
    public var y: Int64 = 0

    public init(_serde!: SerdeTemp, x!: Int64, y!: Int64) {
        this.x = x
        this.y = y
    }
}

@Serde
public struct TestSize {
    public var width: Int64 = 0
    public var height: Int64 = 0

    public init(_serde!: SerdeTemp, width!: Int64, height!: Int64) {
        this.width = width
        this.height = height
    }
}

@Test
public func roundtrip_minimal(): Unit {
    let p = TestPoint(x: 3, y: 4)
    let s = p.serialize().toJson().toString()
    @Expect(s, "{\"x\":3,\"y\":4}")

    let back = TestPoint.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
    @Expect(back.x, 3)
    @Expect(back.y, 4)
}

@Test
public func struct_roundtrip_minimal(): Unit {
    let size = TestSize(width: 8, height: 13)
    let s = size.serialize().toJson().toString()
    @Expect(s, "{\"width\":8,\"height\":13}")

    let back = TestSize.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
    @Expect(back.width, 8)
    @Expect(back.height, 13)
}

@Test
public func serialize_is_stable(): Unit {
    let p = TestPoint(x: 9, y: 2)
    @Expect(p.serialize().toJson().toString(), "{\"x\":9,\"y\":2}")
}
