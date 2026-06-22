package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*

@Serde
public class TaggedValue {
    public let tag: String
    public let count: Int64

    public init(tag: String, count: Int64) {
        this.tag = tag
        this.count = count
    }
}

@Serde
public class FeatureLikeError <: Exception {
    public let case_: String
    public let value: Option<String>

    public init(case_: String, value: Option<String>) {
        this.case_ = case_
        this.value = value
    }
}

@Serde
public class EmptyFields {
    public init() {}
}

@Test
public class AutoSerdeInitTests {
    @TestCase
    func macro_injects_serde_constructor_when_type_has_no_fields(): Unit {
        let v = EmptyFields()
        let (s, back) = roundtripWire(v)
        @Expect(s, "{}")
        let _ = back
    }

    @TestCase
    func macro_injects_serde_constructor_for_struct_like_class(): Unit {
        let v = TaggedValue(tag: "guest", count: 2)
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"tag\":\"guest\",\"count\":2}")
        @Expect(back.tag, "guest")
        @Expect(back.count, 2)
    }

    @TestCase
    func macro_injects_serde_constructor_for_tagged_exception_class(): Unit {
        let v = FeatureLikeError(case_: "inactiveUser", value: Some("Ada"))
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"case_\":\"inactiveUser\",\"value\":\"Ada\"}")
        @Expect(back.case_, "inactiveUser")
        match (back.value) {
            case Some(name) => @Expect(name, "Ada")
            case None => @Fail("expected Some payload")
        }
    }
}
