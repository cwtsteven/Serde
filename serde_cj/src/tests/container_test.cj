package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*
import std.collection.*

@Serde
public class IntArrayBox {
    public var values: Array<Int64> = []
    public init(_serde!: SerdeTemp, values!: Array<Int64>) {
        this.values = values
    }
}

@Serde
public class Member {
    public var id: Int64 = 0
    public var name: String = ""
    public init(_serde!: SerdeTemp, id!: Int64, name!: String) {
        this.id = id
        this.name = name
    }
}

@Serde
public class MemberListBox {
    public var members: ArrayList<Member> = ArrayList<Member>()
    public init(_serde!: SerdeTemp, members!: ArrayList<Member>) {
        this.members = members
    }
}

@Serde
public class MemberMapBox {
    public var members: HashMap<String, Member> = HashMap<String, Member>()
    public init(_serde!: SerdeTemp, members!: HashMap<String, Member>) {
        this.members = members
    }
}

@Serde
public class IntKeyMemberMapBox {
    public var members: HashMap<Int64, Member> = HashMap<Int64, Member>()
    public init(_serde!: SerdeTemp, members!: HashMap<Int64, Member>) {
        this.members = members
    }
}

@Serde
public class TagSetBox {
    public var tags: HashSet<String> = HashSet<String>()
    public init(_serde!: SerdeTemp, tags!: HashSet<String>) {
        this.tags = tags
    }
}

@Test
public class ContainerTests {
    @TestCase
    func array_roundtrip(): Unit {
        let v = IntArrayBox(values: [1, 2, 3])
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"values\":[1,2,3]}")
        @Expect(back.values.size, 3)
        @Expect(back.values[0], 1)
        @Expect(back.values[1], 2)
        @Expect(back.values[2], 3)
    }

    @TestCase
    func arraylist_of_objects_roundtrip(): Unit {
        let members = ArrayList<Member>([
            Member(id: 1, name: "Ada"),
            Member(id: 2, name: "Bob")
        ])
        let v = MemberListBox(members: members)
        let (s, back) = roundtripWire(v)
        @Expect(s, "{\"members\":[{\"id\":1,\"name\":\"Ada\"},{\"id\":2,\"name\":\"Bob\"}]}")
        @Expect(back.members.size, 2)
        @Expect(back.members[0].id, 1)
        @Expect(back.members[0].name, "Ada")
        @Expect(back.members[1].id, 2)
        @Expect(back.members[1].name, "Bob")
    }

    @TestCase
    func string_key_hashmap_roundtrip(): Unit {
        let members = HashMap<String, Member>([
            ("left", Member(id: 1, name: "Ada")),
            ("right", Member(id: 2, name: "Bob"))
        ])
        let v = MemberMapBox(members: members)
        let (s, back) = roundtripWire(v)
        @Expect(s.contains("\"left\""), true)
        @Expect(s.contains("\"right\""), true)
        @Expect(back.members.size, 2)
        @Expect(back.members["left"].id, 1)
        @Expect(back.members["left"].name, "Ada")
        @Expect(back.members["right"].id, 2)
        @Expect(back.members["right"].name, "Bob")
    }

    @TestCase
    func hashset_roundtrip(): Unit {
        let tags = HashSet<String>(["red", "green", "blue"])
        let v = TagSetBox(tags: tags)
        let (_, back) = roundtripWire(v)
        @Expect(back.tags.size, 3)
        @Expect(back.tags.contains("red"), true)
        @Expect(back.tags.contains("green"), true)
        @Expect(back.tags.contains("blue"), true)
    }

    @TestCase
    func non_string_key_hashmap_throws(): Unit {
        let members = HashMap<Int64, Member>([
            (1, Member(id: 1, name: "Ada"))
        ])
        let v = IntKeyMemberMapBox(members: members)
        var didThrow = false
        try {
            v.serialize()
        } catch (_: Exception) {
            didThrow = true
        }
        @Expect(didThrow, true)
    }
}
