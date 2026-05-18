package serde_cj.tests

import serde_cj.runtime.*

func roundtripWire<T>(v: T): (String, T) where T <: Serializable<T> {
    let s = toJsonString(v)
    let back = fromJsonString<T>(s)
    return (s, back)
}
