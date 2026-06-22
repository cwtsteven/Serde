package serde_cj.runtime

// Empty marker type used as the first constructor argument for @Serde
// deserialization. Harness copies inject `init(_serde!: SerdeTemp, ...)`
// so serde round-trip inits never overload translated app constructors.
public struct SerdeTemp {}
