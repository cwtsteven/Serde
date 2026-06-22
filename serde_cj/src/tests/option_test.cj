package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*

// ----- types -----

@Serde
public class WithOptString {
    public var id: Int64 = 0
    public var note: ?String = None
    public init(_serde!: SerdeTemp, id!: Int64, note!: ?String) {
        this.id = id; this.note = note
    }
}

@Serde
public class WithOptInner {
    public var k: Int64 = 0
    public var inner: ?WithOptString = None
    public init(_serde!: SerdeTemp, k!: Int64, inner!: ?WithOptString) {
        this.k = k; this.inner = inner
    }
}

// ----- tests -----

@Test
public class OptionTests {
    @TestCase
    func option_some_wire_is_raw_value(): Unit {
        let v = WithOptString(id: 1, note: "hello")
        let s = v.serialize().toJson().toString()
        @Expect(s, "{\"id\":1,\"note\":\"hello\"}")
    }

    @TestCase
    func option_none_wire_is_null(): Unit {
        let v = WithOptString(id: 1, note: None)
        let s = v.serialize().toJson().toString()
        // None encodes as JSON null, field is NOT omitted (matches Swift Codable default)
        @Expect(s, "{\"id\":1,\"note\":null}")
    }

    @TestCase
    func option_some_roundtrip(): Unit {
        let v = WithOptString(id: 7, note: "x")
        let s = v.serialize().toJson().toString()
        let back = WithOptString.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
        @Expect(back.id, 7)
        match (back.note) {
            case Some(x) => @Expect(x, "x")
            case None => @Fail("expected Some, got None")
        }
    }

    @TestCase
    func option_none_roundtrip(): Unit {
        let v = WithOptString(id: 7, note: None)
        let s = v.serialize().toJson().toString()
        let back = WithOptString.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
        @Expect(back.id, 7)
        match (back.note) {
            case Some(_) => @Fail("expected None, got Some")
            case None => ()
        }
    }

    @TestCase
    func missing_optional_field_becomes_none(): Unit {
        // An absent optional field reads back as DataModelNull (stdx
        // DataModelStruct.get) and decodes to None, matching conventional serde.
        let s = "{\"id\":42}"
        let back = WithOptString.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
        @Expect(back.id, 42)
        match (back.note) {
            case Some(_) => @Fail("expected None for missing optional")
            case None => ()
        }
    }

    @TestCase
    func missing_required_field_throws(): Unit {
        // A missing non-optional field still fails: get() yields DataModelNull
        // and Int64.deserialize rejects it.
        let s = "{\"note\":\"hi\"}"
        var didThrow = false
        try {
            WithOptString.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
        } catch (_: Exception) {
            didThrow = true
        }
        @Expect(didThrow, true)
    }

    @TestCase
    func nested_optional_roundtrip(): Unit {
        let v = WithOptInner(k: 1, inner: WithOptString(id: 2, note: "z"))
        let s = v.serialize().toJson().toString()
        @Expect(s, "{\"k\":1,\"inner\":{\"id\":2,\"note\":\"z\"}}")
        let back = WithOptInner.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
        @Expect(back.k, 1)
        match (back.inner) {
            case Some(x) =>
                @Expect(x.id, 2)
                match (x.note) {
                    case Some(n) => @Expect(n, "z")
                    case None => @Fail("inner.note expected Some")
                }
            case None => @Fail("inner expected Some")
        }
    }

    @TestCase
    func nested_optional_none_roundtrip(): Unit {
        let v = WithOptInner(k: 5, inner: None)
        let s = v.serialize().toJson().toString()
        @Expect(s, "{\"k\":5,\"inner\":null}")
        let back = WithOptInner.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
        @Expect(back.k, 5)
        match (back.inner) {
            case Some(_) => @Fail("expected None")
            case None => ()
        }
    }
}
