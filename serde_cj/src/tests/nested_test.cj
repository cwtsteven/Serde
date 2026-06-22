package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*

// ----- types -----

@Serde
public class Inner {
    public var k: Int64 = 0
    public var label: String = ""
    public init(_serde!: SerdeTemp, k!: Int64, label!: String) {
        this.k = k; this.label = label
    }
}

@Serde
public class Outer {
    public var id: Int64 = 0
    public var inner: Inner = Inner(k: 0, label: "")
    public init(_serde!: SerdeTemp, id!: Int64, inner!: Inner) {
        this.id = id; this.inner = inner
    }
}

@Serde
public class TwoLayers {
    public var top: Int64 = 0
    public var middle: Outer = Outer(id: 0, inner: Inner(k: 0, label: ""))
    public init(_serde!: SerdeTemp, top!: Int64, middle!: Outer) {
        this.top = top; this.middle = middle
    }
}

// ----- tests -----

@Test
public class NestedTests {
    @TestCase
    func single_nesting_roundtrip(): Unit {
        let v = Outer(id: 7, inner: Inner(k: 42, label: "answer"))
        let s = v.serialize().toJson().toString()
        @Expect(s, "{\"id\":7,\"inner\":{\"k\":42,\"label\":\"answer\"}}")
        let back = Outer.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
        @Expect(back.id, 7)
        @Expect(back.inner.k, 42)
        @Expect(back.inner.label, "answer")
    }

    @TestCase
    func two_layer_nesting_roundtrip(): Unit {
        let v = TwoLayers(top: 1, middle: Outer(id: 2, inner: Inner(k: 3, label: "x")))
        let s = v.serialize().toJson().toString()
        @Expect(s, "{\"top\":1,\"middle\":{\"id\":2,\"inner\":{\"k\":3,\"label\":\"x\"}}}")
        let back = TwoLayers.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
        @Expect(back.top, 1)
        @Expect(back.middle.id, 2)
        @Expect(back.middle.inner.k, 3)
        @Expect(back.middle.inner.label, "x")
    }

    @TestCase
    func nested_field_order_preserved(): Unit {
        let v = Outer(id: 1, inner: Inner(k: 2, label: "y"))
        let s = v.serialize().toJson().toString()
        // outer field order: id, inner
        let idPos = s.indexOf("\"id\"").getOrThrow()
        let innerPos = s.indexOf("\"inner\"").getOrThrow()
        @Expect(idPos < innerPos, true)
        // inner field order: k, label
        let kPos = s.indexOf("\"k\"").getOrThrow()
        let labelPos = s.indexOf("\"label\"").getOrThrow()
        @Expect(kPos < labelPos, true)
    }
}
