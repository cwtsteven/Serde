package serde_cj

// serde_cj is a Cangjie @Serde derive macro + serde runtime library.
//
// The public surface lives in the subpackages:
//   - serde_cj.macros   the @Serde derive macro
//   - serde_cj.runtime  serialize/deserialize helpers + stdx re-exports
//
// This root package intentionally carries no behaviour; it only anchors the
// module so the subpackages have a parent to build under.
public let version = "0.1.0"
