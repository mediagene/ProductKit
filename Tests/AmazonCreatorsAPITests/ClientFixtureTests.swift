import Foundation
import HTTPTypes
import Testing
@testable import AmazonCreatorsAPI

/// 4 操作とエラー 6 種を、共通フィクスチャのままクライアント全体（認証・レート制限・再試行・変換）に通す。
/// .NET 版の ClientFixtureTests と同じ表。
@Suite struct ClientFixtureTests {
    private func jsonObject(_ data: Data?) throws -> NSDictionary? {
        try JSONSerialization.jsonObject(with: try #require(data)) as? NSDictionary
    }

    /// requests/<name>.json を読んだ値を送り、送られた本文が同じ JSON に戻ることと、共通ヘッダーを確かめる。
    private func roundTrip<Request: Decodable, Response>(
        _ name: String,
        _ requestType: Request.Type,
        _ call: (CreatorsAPIClient, Request) async throws -> APIResponse<Response>
    ) async throws -> (Response, HTTPRequest) {
        let api = try StubAPITransport([(.ok, fixture("responses/\(name).json"))])
        let request = try JSONDecoder().decode(requestType, from: fixture("requests/\(name).json"))

        let response = try await call(makeClient(api: api), request)

        #expect(api.requests.count == 1)
        let sent = try #require(api.requests.first)
        #expect(try jsonObject(sent.body) == jsonObject(fixture("requests/\(name).json")))
        #expect(sent.request.headerFields[.authorization] == "Bearer token-1")
        #expect(sent.request.headerFields[HTTPField.Name("x-marketplace")!] == "www.amazon.co.jp")
        return (response.value, sent.request)
    }

    @Test func getItemsGoesThroughClient() async throws {
        let (value, request) = try await roundTrip("get-items", GetItemsRequest.self) { try await $0.getItems($1) }
        #expect(request.path == "/catalog/v1/getItems")
        #expect(value.itemsResult?.items?.first?.asin == "B000000001")
    }

    @Test func searchItemsGoesThroughClient() async throws {
        let (value, request) = try await roundTrip("search-items", SearchItemsRequest.self) { try await $0.searchItems($1) }
        #expect(request.path == "/catalog/v1/searchItems")
        #expect(value.searchResult?.totalResultCount == 123)
        #expect(value.searchResult?.items?.count == 2)
    }

    @Test func getVariationsGoesThroughClient() async throws {
        let (value, request) = try await roundTrip("get-variations", GetVariationsRequest.self) { try await $0.getVariations($1) }
        #expect(request.path == "/catalog/v1/getVariations")
        #expect(value.variationsResult?.variationSummary?.variationCount == 12)
    }

    @Test func getBrowseNodesGoesThroughClient() async throws {
        let (value, request) = try await roundTrip("get-browse-nodes", GetBrowseNodesRequest.self) { try await $0.getBrowseNodes($1) }
        #expect(request.path == "/catalog/v1/getBrowseNodes")
        #expect(value.browseNodesResult?.browseNodes?.count == 1)
        // 一部の ID だけ失敗した応答は 200 のまま返り、エラーにはしない。
        #expect(value.errors?.map(\.code) == ["InvalidParameterValue"])
    }

    /// errors/<name>.json を status で返し続けるスタブに getItems を送り、投げられたエラーと送信回数を返す。
    private func failure(
        _ status: HTTPResponse.Status,
        _ name: String,
        clock: TestClock = TestClock()
    ) async throws -> (CreatorsAPIError, attempts: Int) {
        let api = try StubAPITransport([(status, fixture("errors/\(name).json"))])
        do {
            _ = try await makeClient(api: api, clock: clock).getItems(ModelSerializationTests.sampleRequest)
        } catch let error as CreatorsAPIError {
            return (error, api.requests.count)
        }
        Issue.record("エラーにならなかった")
        throw CancellationError()
    }

    @Test func validationFixtureBecomesValidationError() async throws {
        let (error, attempts) = try await failure(.badRequest, "validation")
        guard case .validation(let body) = error else { Issue.record("\(error)"); return }
        #expect(body.reason == .fieldValidationFailed)
        #expect(body.fieldList?.map(\.name) == ["itemIds"])
        #expect(attempts == 1)
    }

    @Test func unauthorizedFixtureSurfacesAfterOneReissue() async throws {
        let (error, attempts) = try await failure(.unauthorized, "unauthorized")
        guard case .unauthorized(let body) = error else { Issue.record("\(error)"); return }
        #expect(body.reason == .tokenExpired)
        #expect(attempts == 2)
    }

    @Test func accessDeniedFixtureBecomesAccessDeniedError() async throws {
        let (error, attempts) = try await failure(.forbidden, "access-denied")
        guard case .accessDenied(let body) = error else { Issue.record("\(error)"); return }
        #expect(body.reason == .associateNotEligible)
        #expect(attempts == 1)
    }

    @Test func notFoundFixtureBecomesNotFoundError() async throws {
        let (error, attempts) = try await failure(.notFound, "not-found")
        guard case .notFound(let body) = error else { Issue.record("\(error)"); return }
        #expect(body.resourceId == "B000000099")
        #expect(attempts == 1)
    }

    @Test func throttleFixtureIsRetriedWithBodyDelayThenThrown() async throws {
        let clock = TestClock()
        let (error, attempts) = try await failure(.tooManyRequests, "throttle", clock: clock)
        guard case .throttled(_, let retryAfter) = error else { Issue.record("\(error)"); return }
        #expect(retryAfter == .seconds(3))
        #expect(attempts == 4)
        #expect(clock.sleeps.filter { $0 == .seconds(3) }.count == 3)
    }

    @Test func internalServerFixtureIsRetriedThenThrown() async throws {
        let (error, attempts) = try await failure(.internalServerError, "internal-server")
        guard case .internalServer(let body) = error else { Issue.record("\(error)"); return }
        #expect(body.message == "An internal error occurred.")
        #expect(attempts == 4)
    }
}
