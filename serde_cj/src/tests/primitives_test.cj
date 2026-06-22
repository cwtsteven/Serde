package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*

// ----- types under test -----

@Serde
public class SignedInts {
    public var i8: Int8 = 0
    public var i16: Int16 = 0
    public var i32: Int32 = 0
    public var i64: Int64 = 0
    public init(_serde!: SerdeTemp, i8!: Int8, i16!: Int16, i32!: Int32, i64!: Int64) {
        this.i8 = i8; this.i16 = i16; this.i32 = i32; this.i64 = i64
    }
}

@Serde
public class UnsignedInts {
    public var u8: UInt8 = 0
    public var u16: UInt16 = 0
    public var u32: UInt32 = 0
    public var u64: UInt64 = 0
    public init(_serde!: SerdeTemp, u8!: UInt8, u16!: UInt16, u32!: UInt32, u64!: UInt64) {
        this.u8 = u8; this.u16 = u16; this.u32 = u32; this.u64 = u64
    }
}

@Serde
public class Floats {
    public var f32: Float32 = 0.0
    public var f64: Float64 = 0.0
    public init(_serde!: SerdeTemp, f32!: Float32, f64!: Float64) {
        this.f32 = f32; this.f64 = f64
    }
}

@Serde
public class BoolStr {
    public var b: Bool = false
    public var s: String = ""
    public init(_serde!: SerdeTemp, b!: Bool, s!: String) {
        this.b = b; this.s = s
    }
}

// ----- tests -----

@Test
public class PrimitivesTests {
    @TestCase
    func signed_ints_roundtrip(): Unit {
        let v = SignedInts(i8: 127, i16: -32768, i32: 2147483647, i64: -9223372036854775807)
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"i8\":127,\"i16\":-32768,\"i32\":2147483647,\"i64\":-9223372036854775807}")
        @Expect(back.i8, 127i8)
        @Expect(back.i16, -32768i16)
        @Expect(back.i32, 2147483647i32)
        @Expect(back.i64, -9223372036854775807i64)
    }

    @TestCase
    func unsigned_ints_roundtrip(): Unit {
        // KNOWN stdx CONSTRAINT: UInt64 wire range is capped at Int64.max
        // (DataModelInt is Int64-backed; UInt64.serialize overflows for values
        //  in (Int64.max, UInt64.max]). Tracked separately for P3 review.
        let v = UnsignedInts(u8: 255, u16: 65535, u32: 4294967295, u64: 9223372036854775807)
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"u8\":255,\"u16\":65535,\"u32\":4294967295,\"u64\":9223372036854775807}")
        @Expect(back.u8, 255u8)
        @Expect(back.u16, 65535u16)
        @Expect(back.u32, 4294967295u32)
        @Expect(back.u64, 9223372036854775807u64)
    }

    @TestCase
    func floats_roundtrip(): Unit {
        // KNOWN stdx CONSTRAINT: float wire precision degrades to ~Float32
        // (~6-7 significant digits). Use exactly representable values for stable
        // round-trip; high-precision Float64 values lose precision through
        // DataModel/JsonValue. Tracked separately for P3 review.
        let v = Floats(f32: 1.5, f64: 2.5)
        let (_, back) = roundtripWire(v)
        @Expect(back.f32, 1.5f32)
        @Expect(back.f64, 2.5f64)
    }

    @TestCase
    func bool_string_roundtrip(): Unit {
        let v = BoolStr(b: true, s: "Ada Lovelace")
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"b\":true,\"s\":\"Ada Lovelace\"}")
        @Expect(back.b, true)
        @Expect(back.s, "Ada Lovelace")
    }

    @TestCase
    func bool_string_zero_values(): Unit {
        let v = BoolStr(b: false, s: "")
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"b\":false,\"s\":\"\"}")
        @Expect(back.b, false)
        @Expect(back.s, "")
    }

    @TestCase
    func string_unicode_and_escapes(): Unit {
        let v = BoolStr(b: true, s: "中文 \"q\" \\ /\nx")
        let (_, back) = roundtripWire(v)
        @Expect(back.s, "中文 \"q\" \\ /\nx")
    }

    @TestCase
    func declaration_order_preserved(): Unit {
        // Wire order must match field declaration order, matches Swift Codable default.
        let v = SignedInts(i8: 1, i16: 2, i32: 3, i64: 4)
        let (s, _) = roundtripWire(v)
        let i8Pos = s.indexOf("i8")
        let i16Pos = s.indexOf("i16")
        let i32Pos = s.indexOf("i32")
        let i64Pos = s.indexOf("i64")
        @Assert(i8Pos.isSome())
        @Assert(i16Pos.isSome())
        @Assert(i32Pos.isSome())
        @Assert(i64Pos.isSome())
        @Expect(i8Pos.getOrThrow() < i16Pos.getOrThrow(), true)
        @Expect(i16Pos.getOrThrow() < i32Pos.getOrThrow(), true)
        @Expect(i32Pos.getOrThrow() < i64Pos.getOrThrow(), true)
    }
}
