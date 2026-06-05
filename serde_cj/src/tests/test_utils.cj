package serde_cj.tests

import serde_cj.runtime.*

func roundtripWire<T>(v: T): (String, T) where T <: Serializable<T> {
    let s = v.serialize().toJson().toString()
    let back = T.deserialize(DataModel.fromJson(JsonValue.fromStr(s)))
    return (s, back)
}
