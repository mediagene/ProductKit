import Foundation
import HTTPTypes
import Testing
@testable import AmazonCreatorsAPI

@Suite struct AuthenticationTests {
    @Test func loginWithAmazonTokenRequestAndAuthorizationHeader() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let tokens = StubTokenTransport()
        _ = try await makeClient(api: api, tokens: tokens).getItems(ModelSerializationTests.sampleRequest)

        let tokenRequest = try #require(tokens.requests.first)
        #expect(tokenRequest.url?.absoluteString == "https://api.amazon.co.jp/auth/o2/token")
        #expect(tokenRequest.value(forHTTPHeaderField: "Content-Type") == "application/json")
        let body = try JSONSerialization.jsonObject(with: try #require(tokenRequest.httpBody)) as? [String: String]
        #expect(body == [
            "grant_type": "client_credentials",
            "client_id": "client-id",
            "client_secret": "s3cr&t",
            "scope": "creatorsapi::default",
        ])

        let request = try #require(api.requests.first?.request)
        #expect(request.headerFields[.authorization] == "Bearer token-1")
        #expect(request.headerFields[HTTPField.Name("x-marketplace")!] == "www.amazon.co.jp")
        #expect(request.headerFields[.userAgent] == "ProductKit-AmazonCreatorsAPI/\(CreatorsAPIInfo.sdkVersion)")
    }

    @Test func cognitoUsesFormBodyAndVersionedHeader() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let tokens = StubTokenTransport()
        _ = try await makeClient(api: api, tokens: tokens, version: .v2_3).getItems(ModelSerializationTests.sampleRequest)

        let tokenRequest = try #require(tokens.requests.first)
        #expect(tokenRequest.url?.absoluteString == "https://creatorsapi.auth.us-west-2.amazoncognito.com/oauth2/token")
        #expect(tokenRequest.value(forHTTPHeaderField: "Content-Type") == "application/x-www-form-urlencoded")
        let form = String(decoding: try #require(tokenRequest.httpBody), as: UTF8.self)
        #expect(form == "client_id=client-id&client_secret=s3cr%26t&grant_type=client_credentials&scope=creatorsapi%2Fdefault")
        #expect(api.requests.first?.request.headerFields[.authorization] == "Bearer token-1, Version 2.3")
    }

    @Test func concurrentRequestsShareOneTokenFetch() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let tokens = StubTokenTransport(delay: .milliseconds(50))
        let client = makeClient(api: api, tokens: tokens)

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<50 {
                group.addTask { _ = try await client.getItems(ModelSerializationTests.sampleRequest) }
            }
            try await group.waitForAll()
        }
        #expect(tokens.requests.count == 1)
        #expect(api.requests.count == 50)
    }

    @Test func tokenIsRenewedThirtySecondsBeforeExpiry() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let tokens = StubTokenTransport()
        let clock = TestClock()
        let client = makeClient(api: api, tokens: tokens, clock: clock)

        _ = try await client.getItems(ModelSerializationTests.sampleRequest)
        clock.advance(by: 3569)
        _ = try await client.getItems(ModelSerializationTests.sampleRequest)
        #expect(tokens.requests.count == 1)

        clock.advance(by: 1)
        _ = try await client.getItems(ModelSerializationTests.sampleRequest)
        #expect(tokens.requests.count == 2)
    }

    @Test func storedTokenSurvivesANewClient() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let tokens = StubTokenTransport()
        let clock = TestClock()
        let store = InMemoryTokenStore()

        _ = try await makeClient(api: api, tokens: tokens, clock: clock, store: store).getItems(ModelSerializationTests.sampleRequest)
        _ = try await makeClient(api: api, tokens: tokens, clock: clock, store: store).getItems(ModelSerializationTests.sampleRequest)
        #expect(tokens.requests.count == 1)
    }

    @Test func unauthorizedRetriesOnceWithAFreshToken() async throws {
        let api = try StubAPITransport([(.unauthorized, unauthorizedBody), (.ok, fixture("responses/get-items.json"))])
        let tokens = StubTokenTransport([
            .init(body: #"{"access_token":"token-1","expires_in":3600}"#),
            .init(body: #"{"access_token":"token-2","expires_in":3600}"#),
        ])
        let response = try await makeClient(api: api, tokens: tokens).getItems(ModelSerializationTests.sampleRequest)

        #expect(response.value.itemsResult?.items?.first?.asin == "B000000001")
        #expect(tokens.requests.count == 2)
        #expect(api.requests.map { $0.request.headerFields[.authorization] } == ["Bearer token-1", "Bearer token-2"])
        #expect(api.requests.last?.body == api.requests.first?.body)
    }

    @Test func unauthorizedTwiceSurfacesAsError() async throws {
        let api = StubAPITransport([(.unauthorized, unauthorizedBody)])
        let tokens = StubTokenTransport()
        do {
            _ = try await makeClient(api: api, tokens: tokens).getItems(ModelSerializationTests.sampleRequest)
            Issue.record("エラーにならなかった")
        } catch CreatorsAPIError.unauthorized(let body) {
            #expect(body.message == "Token expired")
        }
        #expect(api.requests.count == 2)
        #expect(tokens.requests.count == 2)
    }

    @Test func tokenEndpointThrottlingIsNotRetried() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let tokens = StubTokenTransport([.init(status: 429, body: #"{"error":"rate_exceeded"}"#, headers: ["Retry-After": "300"])])
        do {
            _ = try await makeClient(api: api, tokens: tokens).getItems(ModelSerializationTests.sampleRequest)
            Issue.record("エラーにならなかった")
        } catch CreatorsAPIError.tokenAcquisitionFailed(let failure) {
            #expect(failure.statusCode == 429)
            #expect(failure.retryAfter == .seconds(300))
        }
        #expect(tokens.requests.count == 1)
        #expect(api.requests.isEmpty)
    }

    @Test func unsupportedVersionFailsBeforeAnyRequest() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let tokens = StubTokenTransport()
        do {
            _ = try await makeClient(api: api, tokens: tokens, version: "9.9").getItems(ModelSerializationTests.sampleRequest)
            Issue.record("エラーにならなかった")
        } catch CreatorsAPIError.unsupportedCredentialVersion(let version) {
            #expect(version == "9.9")
        }
        #expect(tokens.requests.isEmpty)
    }
}

@Suite struct RetryAndRateLimitTests {
    @Test func throttlingHonorsRetryAfterSeconds() async throws {
        let api = try StubAPITransport([(.tooManyRequests, fixture("errors/throttle.json")), (.ok, fixture("responses/get-items.json"))])
        let clock = TestClock()
        let response = try await makeClient(api: api, clock: clock).getItems(ModelSerializationTests.sampleRequest)

        #expect(response.value.itemsResult?.items?.isEmpty == false)
        #expect(clock.sleeps == [.seconds(3)])
        #expect(api.requests.count == 2)
    }

    @Test func serverErrorsBackOffExponentiallyThenFail() async throws {
        let api = StubAPITransport([(.internalServerError, internalErrorBody)])
        let clock = TestClock()
        do {
            _ = try await makeClient(api: api, clock: clock).getItems(ModelSerializationTests.sampleRequest)
            Issue.record("エラーにならなかった")
        } catch CreatorsAPIError.internalServer(let body) {
            #expect(body.message == "Internal error")
        }
        #expect(clock.sleeps == [.seconds(1), .seconds(2), .seconds(4)])
        #expect(api.requests.count == 4)
    }

    @Test func tooLongRetryAfterIsReturnedInsteadOfWaiting() async throws {
        let api = StubAPITransport([(.tooManyRequests, json(#"{"type":"ThrottleException","message":"slow down","retryAfterSeconds":120}"#))])
        let clock = TestClock()
        do {
            _ = try await makeClient(api: api, clock: clock).getItems(ModelSerializationTests.sampleRequest)
            Issue.record("エラーにならなかった")
        } catch CreatorsAPIError.throttled(_, let retryAfter) {
            #expect(retryAfter == .seconds(120))
        }
        #expect(clock.sleeps.isEmpty)
        #expect(api.requests.count == 1)
    }

    @Test func requestsAreSpacedByTheRateLimit() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let clock = TestClock()
        let client = makeClient(api: api, clock: clock, requestsPerSecond: 2)
        for _ in 0..<3 {
            _ = try await client.getItems(ModelSerializationTests.sampleRequest)
        }
        #expect(clock.sleeps == [.milliseconds(500), .milliseconds(500)])
    }

    @Test func partialErrorsStayInTheValueAndFetchTimeIsStamped() async throws {
        let api = try StubAPITransport([(.ok, fixture("responses/get-items.json"))])
        let clock = TestClock()
        let response = try await makeClient(api: api, clock: clock).getItems(ModelSerializationTests.sampleRequest)
        #expect(response.value.errors?.first?.code == "ItemNotAccessible")
        #expect(response.fetchedAt == clock.now)
    }

    @Test func cancellationStopsTheRetryWait() async throws {
        let api = StubAPITransport([(.internalServerError, internalErrorBody)])
        let (waiting, signal) = AsyncStream.makeStream(of: Void.self)
        let client = CreatorsAPIClient(
            configuration: .init(
                credentials: StaticCredentialProvider(.init(clientID: "id", clientSecret: "secret", version: .v3_3)),
                requestsPerSecond: nil
            ),
            transport: api,
            tokenTransport: StubTokenTransport(),
            clock: SDKClock(now: { Date() }, sleep: { _ in
                signal.yield()
                try await Task.sleep(for: .seconds(3600))
            })
        )
        let task = Task { try await client.getItems(ModelSerializationTests.sampleRequest) }
        for await _ in waiting { break }
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(api.requests.count == 1)
    }
}

#if canImport(Security)
@Suite struct KeychainTokenStoreTests {
    @Test func roundTrip() async throws {
        let store = KeychainTokenStore(service: "jp.co.mediagene.productkit.tests.\(UUID().uuidString)")
        let token = AccessToken(value: "token", expiresAt: Date(timeIntervalSince1970: 1_800_000_000))
        await store.save(token, key: "3.3/client")
        #expect(await store.load(key: "3.3/client") == token)
        await store.remove(key: "3.3/client")
        #expect(await store.load(key: "3.3/client") == nil)
    }
}
#endif
