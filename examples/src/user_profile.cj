package examples

import serde_cj.macros.*
import serde_cj.runtime.*

@Serde
public class UserProfile {
    public var id: Int64 = 0
    public var name: String = ""
    public var isActive: Bool = false

    public init(id!: Int64, name!: String, isActive!: Bool) {
        this.id = id
        this.name = name
        this.isActive = isActive
    }
}
