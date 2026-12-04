import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing
@testable import AmazonCreatorsAPI

/// 送られた要求を記録し、決めた応答を返すトランスポート。
private struct StubTransport: ClientTransport {
    actor Recorder {
        var request: HTTPRequest?
        var body: Data?

        func record(_ request: HTTPRequest, _ body: Data?) {
            self.request = request
            self.body = body
        }
    }

    let status: HTTPResponse.Status
    let responseBody: Data
    let recorder = Recorder()

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        let data: Data? = if let body { try await Data(collecting: body, upTo: 1 << 20) } else { nil }
        await recorder.record(request, data)
        return (HTTPResponse(status: status, headerFields: [.contentType: "application/json"]), HTTPBody(responseBody))
    }
}

@Suite struct ClientTests {
    @Test func getItemsSendsMarketplaceHeaderAndDecodesBody() async throws {
        let transport = try StubTransport(status: .ok, responseBody: fixture("responses/get-items.json"))
        let client = try Client(serverURL: Servers.Server1.url(), transport: transport)

        let output = try await client.getItems(
            headers: .init(xMarketplace: "www.amazon.co.jp"),
            body: .json(ModelSerializationTests.sampleRequest)
        )
        let response = try output.ok.body.json
        #expect(response.itemsResult?.items?.first?.asin == "B000000001")

        let request = try #require(await transport.recorder.request)
        #expect(request.method == .post)
        #expect(request.path == "/catalog/v1/getItems")
        #expect(request.headerFields[HTTPField.Name("x-marketplace")!] == "www.amazon.co.jp")

        let sent = try #require(await transport.recorder.body)
        let encoded = try JSONSerialization.jsonObject(with: sent) as? NSDictionary
        let expected = try JSONSerialization.jsonObject(with: fixture("requests/get-items.json")) as? NSDictionary
        #expect(encoded == expected)
    }

    @Test func throttlingIsATypedOutcome() async throws {
        let transport = try StubTransport(status: .tooManyRequests, responseBody: fixture("errors/throttle.json"))
        let client = try Client(serverURL: Servers.Server1.url(), transport: transport)

        let output = try await client.getItems(
            headers: .init(xMarketplace: "www.amazon.co.jp"),
            body: .json(ModelSerializationTests.sampleRequest)
        )
        guard case .tooManyRequests(let throttled) = output else {
            Issue.record("429 が tooManyRequests に写らなかった: \(output)")
            return
        }
        #expect(try throttled.body.json.retryAfterSeconds == 3)
    }
}
