import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The one SDK: Snowflake's SQL API v2 over HTTPS, with a programmatic access token.
/// Results arrive as JSON and are decoded strictly as UTF-8, so nothing is lost on the way.
public struct Snowflake: Sendable {
    /// Sends one request to the account and returns the HTTP status and body.
    typealias Send = @Sendable (_ method: String, _ path: String, _ body: Data?) async throws -> (Int, Data)

    public struct Table: Sendable, Equatable {
        public let columns: [String]
        public let rows: [[String?]]
    }

    public struct Failure: Error, CustomStringConvertible {
        public let description: String
    }

    let role: String?
    let warehouse: String?
    let send: Send

    init(role: String?, warehouse: String?, send: @escaping Send) {
        self.role = role
        self.warehouse = warehouse
        self.send = send
    }

    /// `account` is an account identifier such as `myorg-myaccount`, or a full host name.
    /// With no `token`, no `Authorization` header is sent: the network (a proxy secret) supplies it.
    public init(account: String, token: String? = nil, role: String? = nil, warehouse: String? = nil) {
        let host = account.contains(".") ? account : "\(account).snowflakecomputing.com"
        self.init(role: role, warehouse: warehouse) { method, path, body in
            guard let url = URL(string: "https://\(host)\(path)") else {
                throw Failure(description: "Not a valid Snowflake address: https://\(host)\(path)")
            }
            var request = URLRequest(url: url)
            request.httpMethod = method
            request.httpBody = body
            if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
            request.setValue("PROGRAMMATIC_ACCESS_TOKEN", forHTTPHeaderField: "X-Snowflake-Authorization-Token-Type")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            request.setValue("TribeOS/\(TribeOSFoundation.version)", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
        }
    }

    /// Reads `TRIBEOS_SNOWFLAKE_ACCOUNT`, and optionally `TRIBEOS_SNOWFLAKE_TOKEN`,
    /// `TRIBEOS_SNOWFLAKE_ROLE` and `TRIBEOS_SNOWFLAKE_WAREHOUSE`.
    public static func fromEnvironment(
        _ environment: [String: String] = ProcessInfo.processInfo.environment
    ) throws -> Snowflake {
        guard let account = environment["TRIBEOS_SNOWFLAKE_ACCOUNT"] else {
            throw Failure(description: "Set TRIBEOS_SNOWFLAKE_ACCOUNT.")
        }
        return Snowflake(
            account: account, token: environment["TRIBEOS_SNOWFLAKE_TOKEN"],
            role: environment["TRIBEOS_SNOWFLAKE_ROLE"], warehouse: environment["TRIBEOS_SNOWFLAKE_WAREHOUSE"]
        )
    }

    /// Runs one SQL statement and returns every row, waiting for it and collecting every partition.
    public func run(_ sql: String, timeout: Int = 300) async throws -> Table {
        let body = try JSONEncoder().encode(Statement(statement: sql, timeout: timeout, role: role, warehouse: warehouse))
        var reply = try await call("POST", "/api/v2/statements", body)
        while reply.status == 202, let next = reply.envelope.statementStatusUrl {
            try await Task.sleep(for: .milliseconds(500))
            reply = try await call("GET", next, nil)
        }
        guard let meta = reply.envelope.resultSetMetaData, let handle = reply.envelope.statementHandle else {
            throw Failure(description: reply.envelope.message ?? "Snowflake returned no result.")
        }
        var rows = reply.envelope.data ?? []
        for partition in 1..<max(1, meta.partitionInfo?.count ?? 1) {
            rows += try await call("GET", "/api/v2/statements/\(handle)?partition=\(partition)", nil).envelope.data ?? []
        }
        return Table(columns: meta.rowType.map(\.name), rows: rows)
    }

    private func call(_ method: String, _ path: String, _ body: Data?) async throws -> (status: Int, envelope: Envelope) {
        let (status, data) = try await send(method, path, body)
        let envelope = try? JSONDecoder().decode(Envelope.self, from: data)
        guard status == 200 || status == 202, let envelope else {
            let detail = envelope?.message ?? String(validating: data, as: UTF8.self) ?? "\(data.count) bytes that are not UTF-8"
            throw Failure(description: "Snowflake answered \(status): \(detail)")
        }
        return (status, envelope)
    }
}

private struct Statement: Encodable {
    let statement: String
    let timeout: Int
    let role: String?
    let warehouse: String?
}

private struct Envelope: Decodable {
    struct Meta: Decodable {
        struct Column: Decodable { let name: String }
        struct Partition: Decodable {}
        let rowType: [Column]
        let partitionInfo: [Partition]?
    }

    let message: String?
    let statementHandle: String?
    let statementStatusUrl: String?
    let resultSetMetaData: Meta?
    let data: [[String?]]?
}
