/// Temporary (#2017 proof run): the code this build was made from, and what the detail column of Catégories really drew.
@MainActor
enum DiagColumn {
    static var drawn: Set<String> = []

    static func drew(_ name: String) { drawn.insert(name) }
}
