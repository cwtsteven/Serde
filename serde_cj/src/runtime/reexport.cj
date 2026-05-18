package serde_cj.runtime

// Re-export the official serde/json surface so @Serde call sites can usually
// compile with a single `import serde_cj.runtime.*`.
public import stdx.serialization.serialization.*
public import stdx.encoding.json.*
