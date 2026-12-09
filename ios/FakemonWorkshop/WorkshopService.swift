import Foundation
import FoundationModels
import Security
import SwiftUI

struct WorkshopError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

enum WorkshopService {
    static let api = URL(string: "https://fakemon-portraits.silkyrich.workers.dev")!
    static let website = URL(string: "https://fakemon.richmorgan.co.uk/")!
    private static let keyQuery: [String: Any] = [
        kSecClass as String: kSecClassGenericPassword,
        kSecAttrService as String: "com.silkyrich.FakemonWorkshop",
        kSecAttrAccount as String: "workshop-device"
    ]

    struct Device: Decodable { let pass: String }
    struct Active: Decodable { let active: Bool }
    struct Capabilities: Decodable { let renderReferences: Bool? }
    struct IllustrationHistory: Decodable {
        let portraits: [Illustration]
    }
    struct Illustration: Decodable, Identifiable {
        let id: String
        let state: String
        let created: Double
        let published: Bool
        let style: String
        let styleTitle: String
        let edition: String?
        let region: String?
    }
    struct Wallet: Decodable { let credits: Int }
    struct Grant: Decodable { let code: String }
    struct Portrait: Decodable {
        struct Provenance: Decodable { let style: String? }
        let id: String
        let state: String
        let provenance: Provenance?
    }
    struct Published: Decodable { let id: String; let published: Bool }
    struct Empty: Encodable {}
    struct Reward: Encodable { let code: String }
    struct Evolution: Encodable { let creature: String; let stage: Int }
    struct PortraitReference: Encodable { let role: String; let reference: String }
    struct PortraitInput: Encodable {
        let request: String
        let reference: String
        let element: String
        let style: String
        let referenceKind: String
        let creature: String
        let edition: String?
        let additionalReferences: [PortraitReference]?
    }
    struct Publication: Encodable {
        let name: String
        let element: String
        let stage: Int
        let edition: String?
        let region: String?
    }
    struct Idea: Encodable { let goal: String; let design: Design }
    struct GrantInput: Encodable { let amount: Int; let source: String; let receipt: String? }

    static func key() -> String? {
        var query = keyQuery
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func saveKey(_ key: String) throws {
        let update = [kSecValueData as String: Data(key.utf8)]
        var status = SecItemUpdate(keyQuery as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var values = keyQuery.merging(update) { _, new in new }
            values[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(values as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw WorkshopError("The iPad could not save the workshop key.") }
    }

    static func post<ResponseBody: Decodable>(_ path: String, key: String, input: some Encodable) async throws -> ResponseBody {
        let data = try JSONEncoder().encode(input)
        return try await JSONDecoder().decode(ResponseBody.self, from: request(path, key: key, data: data))
    }

    static func get<ResponseBody: Decodable>(_ path: String, key: String) async throws -> ResponseBody {
        try await JSONDecoder().decode(ResponseBody.self, from: request(path, key: key))
    }

    static func request(_ path: String, key: String, data: Data? = nil) async throws -> Data {
        var request = URLRequest(url: api.appending(path: path), timeoutInterval: 200)
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        if let data {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = data
        }
        let (result, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            struct Failure: Decodable { let error: String }
            let error = try? JSONDecoder().decode(Failure.self, from: result)
            throw WorkshopError(error?.error ?? "The workshop could not complete that request.")
        }
        return result
    }

    static func illustrationHistory(for creature: UUID, key: String) async throws -> IllustrationHistory {
        var target = URLComponents(url: api.appending(path: "portraits"), resolvingAgainstBaseURL: false)
        target?.queryItems = [URLQueryItem(name: "creature", value: creature.uuidString)]
        guard let url = target?.url else { throw WorkshopError("The illustration history could not be opened.") }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
            throw WorkshopError("The illustration history is unavailable.")
        }
        return try JSONDecoder().decode(IllustrationHistory.self, from: data)
    }

    static func url(_ route: String, _ value: String) -> URL {
        URL(string: "fakemonworkshop://\(route)/\(value)")!
    }

    static func code(_ text: String, route: String, prefix: String) -> String? {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let value: String
        if let url = URL(string: clean), url.scheme == "fakemonworkshop", url.host == route, url.pathComponents.count == 2 {
            value = url.lastPathComponent
        } else {
            value = clean
        }
        return value.range(of: "^\(prefix)\\.[a-f0-9]{64}$", options: .regularExpression) != nil ? value : nil
    }

    static func fieldCard(_ id: String) -> URL {
        var url = URLComponents(url: website, resolvingAgainstBaseURL: false)!
        url.fragment = "creature=" + id
        return url.url!
    }

    static func ask(_ goal: IdeaGoal, design: Design, key: String?) async throws -> Design {
        if SystemLanguageModel.default.isAvailable, SystemLanguageModel.default.supportsLocale(),
           let suggested = try? await localIdea(goal, design), suggested.isValid, suggested != design {
            return suggested
        }
        guard let key else { throw WorkshopError("Enable Apple Intelligence or enter the parent’s workshop link.") }
        return try await post("ideas", key: key, input: Idea(goal: goal.rawValue, design: design))
    }

    private static func localIdea(_ goal: IdeaGoal, _ design: Design) async throws -> Design {
        let values = Part.allCases.map { "\($0.rawValue) \($0.options.joined(separator: ", "))" }.joined(separator: "\n")
        let elements = Element.allCases.map(\.rawValue).joined(separator: ", ")
        let colours = CreatureColour.allCases.map(\.rawValue).joined(separator: ", ")
        let input = String(decoding: try JSONEncoder().encode(design), as: UTF8.self)
        let session = LanguageModelSession(instructions: """
            Suggest an original fantasy creature design by changing at least two options.
            Return a JSON object with type, colours (two choices), and all fields in parts.
            Use only these elements: \(elements).
            Use only these colours: \(colours).
            Use only these values for each part:
            \(values)
            Keep the current element unless asked to surprise.
            """)
        let response = try await session.respond(to: "\(goal.title). Current configuration: \(input)")
        guard let start = response.content.firstIndex(of: "{"), let end = response.content.lastIndex(of: "}") else {
            throw WorkshopError("No design idea was returned.")
        }
        return try JSONDecoder().decode(Design.self, from: Data(response.content[start...end].utf8))
    }

    struct MathReceipt: Decodable {
        let id: String
        let equation: String
        let source: String

        static func parse(_ input: String) -> Self? {
            guard let range = input.range(of: #"MS1\.[\w-]{1,1200}"#, options: .regularExpression) else { return nil }
            var encoded = String(input[range].dropFirst(4)).replacingOccurrences(of: "-", with: "+")
                .replacingOccurrences(of: "_", with: "/")
            encoded += String(repeating: "=", count: (4 - encoded.count % 4) % 4)
            guard let data = Data(base64Encoded: encoded), let receipt = try? JSONDecoder().decode(Self.self, from: data),
                  ["daily", "practice"].contains(receipt.source),
                  receipt.equation.range(of: #"^\d{1,6}(?: [+−×÷] \d{1,6}){1,5}$"#, options: .regularExpression) != nil else { return nil }
            return receipt
        }
    }
}
