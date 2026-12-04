import Foundation
import Testing
@testable import AmazonCreatorsAPI

/// .NET 版の SharedFixtureTests と同じ表。fixtures/ の JSON を両言語で同じように読めることを確かめる。
@Suite struct SharedFixtureTests {
    private func decode<T: Decodable>(_ type: T.Type, _ path: String) throws -> T {
        try JSONDecoder().decode(type, from: fixture(path))
    }

    private func expectEncodes<T: Encodable>(_ value: T, to path: String) throws {
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary
        let expected = try JSONSerialization.jsonObject(with: fixture(path)) as? NSDictionary
        #expect(encoded == expected)
    }

    @Test func searchItemsResponseDecodesResultsReviewsAndRefinements() throws {
        let result = try #require(try decode(Schemas.SearchItemsResponseContent.self, "responses/search-items.json").searchResult)

        #expect(result.totalResultCount == 123)
        #expect(result.searchURL == "https://www.amazon.co.jp/s?k=example&tag=example-22")
        let items = try #require(result.items)
        #expect(items.count == 2)
        #expect(items[0].itemInfo?.title?.displayValue == "イヤホン A")
        #expect(items[0].customerReviews?.count == 1520)
        #expect(items[0].customerReviews?.starRating?.value == 4.3)
        #expect(items[0].offersV2?.listings?.first?.price?.savings?.percentage == 30)
        #expect(items[1].offersV2 == nil)
        #expect(result.searchRefinements?.searchIndex?.bins?.first?.id == "Electronics")
        #expect(result.searchRefinements?.otherRefinements?.first?.id == "Brand")
    }

    @Test func getVariationsResponseDecodesSummaryAndAttributes() throws {
        let result = try #require(try decode(Schemas.GetVariationsResponseContent.self, "responses/get-variations.json").variationsResult)

        let summary = try #require(result.variationSummary)
        #expect(summary.pageCount == 3)
        #expect(summary.variationCount == 12)
        #expect(summary.price?.lowestPrice?.amount == 1980)
        #expect(summary.price?.highestPrice?.amount == 2480)
        #expect(summary.variationDimensions?[1].values == ["S", "M", "L"])

        let item = try #require(result.items?[1])
        #expect(item.parentASIN == "B000000020")
        #expect(item.variationAttributes?.first?.value == "黒")
    }

    @Test func getBrowseNodesResponseDecodesHierarchyAndPartialErrors() throws {
        let response = try decode(Schemas.GetBrowseNodesResponseContent.self, "responses/get-browse-nodes.json")

        let node = try #require(response.browseNodesResult?.browseNodes?.first)
        #expect(node.isRoot == false)
        #expect(node.salesRank == 3)
        #expect(node.ancestor?.ancestor?.displayName == "家電＆カメラ")
        #expect(node.ancestor?.ancestor?.ancestor == nil)
        #expect(node.children?.first?.displayName == "ワイヤレスイヤホン")
        #expect(response.errors?.map(\.code) == ["InvalidParameterValue"])
    }

    @Test func searchItemsRequestEncodesToExpectedJSON() throws {
        let request = Schemas.SearchItemsRequestContent(
            deliveryFlags: [.prime],
            itemCount: 10,
            itemPage: 1,
            keywords: "ワイヤレスイヤホン",
            minSavingPercent: 20,
            partnerTag: "example-22",
            resources: [.itemInfoTitle, .customerReviewsStarRating, .offersV2ListingsPrice, .searchRefinements],
            searchIndex: "Electronics",
            sortBy: .priceLowToHigh
        )
        try expectEncodes(request, to: "requests/search-items.json")
    }

    @Test func getVariationsRequestEncodesToExpectedJSON() throws {
        let request = Schemas.GetVariationsRequestContent(
            partnerTag: "example-22",
            asin: "B000000020",
            condition: .`any`,
            resources: [
                .itemInfoTitle,
                .variationSummaryPriceLowestPrice,
                .variationSummaryPriceHighestPrice,
                .variationSummaryVariationDimension,
            ],
            variationCount: 5,
            variationPage: 1
        )
        try expectEncodes(request, to: "requests/get-variations.json")
    }

    @Test func getBrowseNodesRequestEncodesToExpectedJSON() throws {
        let request = Schemas.GetBrowseNodesRequestContent(
            partnerTag: "example-22",
            browseNodeIds: ["1000000001", "1000000099"],
            languagesOfPreference: ["ja_JP"],
            resources: [.browseNodesAncestor, .browseNodesChildren]
        )
        try expectEncodes(request, to: "requests/get-browse-nodes.json")
    }

    @Test func errorBodiesDecode() throws {
        let validation = try decode(Schemas.ValidationExceptionResponseContent.self, "errors/validation.json")
        #expect(validation.reason == .fieldValidationFailed)
        #expect(validation.fieldList?.map(\.name) == ["itemIds"])

        let unauthorized = try decode(Schemas.UnauthorizedExceptionResponseContent.self, "errors/unauthorized.json")
        #expect(unauthorized.reason == .tokenExpired)

        let denied = try decode(Schemas.AccessDeniedExceptionResponseContent.self, "errors/access-denied.json")
        #expect(denied.reason == .associateNotEligible)

        let notFound = try decode(Schemas.ResourceNotFoundExceptionResponseContent.self, "errors/not-found.json")
        #expect(notFound.resourceId == "B000000099")
        #expect(notFound.resourceType == "Item")

        let internalError = try decode(Schemas.InternalServerExceptionResponseContent.self, "errors/internal-server.json")
        #expect(internalError.message == "An internal error occurred.")
    }
}
