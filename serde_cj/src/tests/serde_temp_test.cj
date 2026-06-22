package serde_cj.tests

import serde_cj.macros.*
import serde_cj.runtime.*

// Translated-style init coexists with the harness-only SerdeTemp constructor.
@Serde
public struct ReorderedScore {
    public let multiplier: Int64
    public let points: Int64

    public init(points: Int64, multiplier: Int64) {
        this.points = points
        this.multiplier = multiplier
    }

    // __diff_serde_supplementary_init_begin__
    public init(_serde!: SerdeTemp, multiplier!: Int64, points!: Int64) {
        this.multiplier = multiplier
        this.points = points
    }
    // __diff_serde_supplementary_init_end__
}

@Test
public func roundtrip_via_serde_temp_ctor(): Unit {
    let score = ReorderedScore(points: 10, multiplier: 2)
    let json = score.serialize().toJson().toString()
    @Expect(json, "{\"multiplier\":2,\"points\":10}")

    let back = ReorderedScore.deserialize(DataModel.fromJson(JsonValue.fromStr(json)))
    @Expect(back.points, 10)
    @Expect(back.multiplier, 2)
}
