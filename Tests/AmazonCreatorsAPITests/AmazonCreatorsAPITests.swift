import Testing
@testable import AmazonCreatorsAPI

@Suite struct ScaffoldTests {
    @Test func identifierUsesReverseDomain() {
        #expect(AmazonCreatorsAPI.identifier.hasPrefix("jp.co.mediagene."))
    }
}
