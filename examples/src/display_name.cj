package examples

// fn-001 fragment: corresponds to Swift `func displayName(for p: UserProfile = defaultProfile) -> String`
public func displayName(p!: UserProfile = defaultProfile): String {
    if (p.isActive) {
        return "${p.name}#${p.id}"
    } else {
        return "inactive:${p.name}"
    }
}
