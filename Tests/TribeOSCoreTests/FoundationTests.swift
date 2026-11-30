import Testing
@testable import TribeOSCore

@Test("Every foundation package passes its live check", arguments: TribeOSFoundation.checks.map(\.package))
func foundationPackageWorks(package: String) async throws {
    let check = try #require(TribeOSFoundation.checks.first { $0.package == package })
    let detail = try await check.run()
    #expect(!detail.isEmpty)
}

@Test("The foundation covers the ten library packages exactly once")
func foundationIsComplete() {
    let packages = TribeOSFoundation.checks.map(\.package)
    #expect(packages.count == 10)
    #expect(Set(packages).count == packages.count)
}

@Test("TribeOS connects to exactly four systems in three roles")
func connectionsAreClosed() {
    #expect(Connection.allCases.map(\.name) == ["Snowflake", "Cisco", "Red Hat", "IBM"])
    #expect(Connection.serving(.rails) == [.snowflake])
    #expect(Connection.serving(.governance) == [.cisco])
    #expect(Connection.serving(.pipes) == [.redHat, .ibm])
}

@Test("Snowflake is the only direct connection; the rest go through it")
func everythingRunsThroughSnowflake() {
    #expect(Connection.allCases.filter { $0.reachedThrough == nil } == [.snowflake])
    #expect(Connection.allCases.filter { $0 != .snowflake }.allSatisfy { $0.reachedThrough == .snowflake })
}

@Test("The panel pads by character and never cuts a line short")
func panelKeepsEveryCharacter() {
    let wide = String(repeating: "😀", count: 10)
    let lines = Panel.render(title: "t", lines: [wide, "ascii"], footer: "f").split(separator: "\n")
    #expect(lines.contains { $0.contains(wide) })
    #expect(Set(lines.map(\.count)).count == 1)
}
