package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*

@Serde
public enum BasicColor {
    | Red
    | Green
}

@Serde
public enum TimeUnit {
    | Year
    | Year(Int64)
    | Month(Int64, Int64)
}

@Serde
public enum Maybe<T> {
    | Some(T)
    | None
}

@Test
public class EnumTests {
    @TestCase
    func no_payload_enum_roundtrip(): Unit {
        let v = BasicColor.Red
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"tag\":\"Red\"}")
        match (back) {
            case Red => ()
            case _ => @Fail("expected Red")
        }
    }

    @TestCase
    func overloaded_constructor_roundtrip(): Unit {
        let v = TimeUnit.Year(2)
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"tag\":\"Year\",\"payload\":{\"_0\":2}}")
        match (back) {
            case Year(y) => @Expect(y, 2)
            case _ => @Fail("expected Year(Int64)")
        }
    }

    @TestCase
    func multi_argument_constructor_roundtrip(): Unit {
        let v = TimeUnit.Month(3, 4)
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"tag\":\"Month\",\"payload\":{\"_0\":3,\"_1\":4}}")
        match (back) {
            case Month(y, m) =>
                @Expect(y, 3)
                @Expect(m, 4)
            case _ => @Fail("expected Month(Int64, Int64)")
        }
    }

    @TestCase
    func generic_enum_roundtrip(): Unit {
        let v = Maybe<String>.Some("Ada")
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"tag\":\"Some\",\"payload\":{\"_0\":\"Ada\"}}")
        match (back) {
            case Some(name) => @Expect(name, "Ada")
            case None => @Fail("expected Some(String)")
        }
    }
}
