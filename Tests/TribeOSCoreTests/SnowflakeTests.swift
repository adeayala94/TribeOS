import Foundation
import Testing
@testable import TribeOSCore

private actor Calls {
    var log: [String] = []
    var body = Data()

    func record(_ line: String, _ sent: Data?) {
        log.append(line)
        if let sent { body = sent }
    }
}

@Test("Snowflake waits for the statement, collects every partition and loses no character")
func snowflakeCollectsEveryRow() async throws {
    let calls = Calls()
    let replies: [String: (Int, String)] = [
        "POST /api/v2/statements": (202, #"{"statementHandle":"h1","statementStatusUrl":"/api/v2/statements/h1"}"#),
        "GET /api/v2/statements/h1": (200, #"""
            {"statementHandle":"h1","data":[["Zoë","♪ \\ 😀"]],
             "resultSetMetaData":{"rowType":[{"name":"NAME","type":"text"},{"name":"NOTE","type":"text"}],
                                  "partitionInfo":[{"rowCount":1},{"rowCount":1}]}}
            """#),
        "GET /api/v2/statements/h1?partition=1": (200, #"{"data":[["日本",null]]}"#),
    ]
    let snowflake = Snowflake(role: "ACCOUNTADMIN", warehouse: nil) { method, path, body in
        await calls.record("\(method) \(path)", body)
        let (status, json) = replies["\(method) \(path)"] ?? (404, "{}")
        return (status, Data(json.utf8))
    }

    let table = try await snowflake.run("SELECT 'Zoë'")

    #expect(table.columns == ["NAME", "NOTE"])
    #expect(table.rows == [["Zoë", "♪ \\ 😀"], ["日本", nil]])
    #expect(await calls.log == [
        "POST /api/v2/statements", "GET /api/v2/statements/h1", "GET /api/v2/statements/h1?partition=1",
    ])
    let sent = try #require(String(validating: await calls.body, as: UTF8.self))
    #expect(sent.contains(#""statement":"SELECT 'Zoë'""#))
    #expect(sent.contains(#""role":"ACCOUNTADMIN""#))
    #expect(!sent.contains("warehouse"))
}

@Test("Only the account is required; the token may come from the network")
func snowflakeNeedsOnlyAnAccount() {
    #expect(throws: Never.self) { try Snowflake.fromEnvironment(["TRIBEOS_SNOWFLAKE_ACCOUNT": "myorg-myaccount"]) }
    #expect(throws: Snowflake.Failure.self) { try Snowflake.fromEnvironment([:]) }
}

@Test("A Snowflake error comes back with Snowflake's own message")
func snowflakeReportsErrors() async throws {
    let snowflake = Snowflake(role: nil, warehouse: nil) { _, _, _ in
        (422, Data(#"{"code":"002003","message":"SQL compilation error: Object 'NOPE' does not exist."}"#.utf8))
    }
    do {
        _ = try await snowflake.run("SELECT * FROM NOPE")
        Issue.record("Expected Snowflake to fail")
    } catch let failure as Snowflake.Failure {
        #expect(failure.description.contains("422"))
        #expect(failure.description.contains("does not exist"))
    }
}
