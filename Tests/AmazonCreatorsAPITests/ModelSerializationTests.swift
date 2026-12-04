import Foundation
import Testing
@testable import AmazonCreatorsAPI

typealias Schemas = Components.Schemas

func fixture(_ path: String) throws -> Data {
    let base = try #require(Bundle.module.url(forResource: "Fixtures", withExtension: nil))
    return try Data(contentsOf: base.appendingPathComponent(path))
}

@Suite struct ModelSerializationTests {
    @Test func getItemsResponseDecodesPricesDealsAndPartialErrors() throws {
        let response = try JSONDecoder().decode(Schemas.GetItemsResponseContent.self, from: fixture("responses/get-items.json"))

        let item = try #require(response.itemsResult?.items?.first)
        #expect(item.asin == "B000000001")
        #expect(item.parentASIN == "B000000000")
        #expect(item.images?.primary?.hiRes == nil)

        let listing = try #require(item.offersV2?.listings?.first)
        #expect(listing.price?.money?.amount == 2980)
        #expect(listing.price?.savingBasis?.money?.amount == 3980)
        #expect(listing.price?.savingBasis?.savingBasisType == .listPrice)
        #expect(listing.price?.savings?.percentage == 25)
        #expect(listing.dealDetails?.accessType == .primeExclusive)
        #expect(listing._type == .lightningDeal)
        #expect(listing.availability?._type == .inStock)
        #expect(listing.loyaltyPoints?.points == 30)

        #expect(response.errors?.map(\.code) == ["ItemNotAccessible"])
    }

    @Test func unknownEnumValuesAndFieldsDoNotBreakDecoding() throws {
        let response = try JSONDecoder().decode(Schemas.GetItemsResponseContent.self, from: fixture("responses/get-items.json"))

        let listing = try #require(response.itemsResult?.items?.first?.offersV2?.listings?.last)
        let availability = try #require(listing.availability?._type)
        #expect(availability.rawValue == "BACKORDERED")
        #expect(!availability.isKnown)
    }

    @Test func recursiveBrowseNodeAncestorsDecode() throws {
        let response = try JSONDecoder().decode(Schemas.GetItemsResponseContent.self, from: fixture("responses/get-items.json"))

        let node = try #require(response.itemsResult?.items?.first?.browseNodeInfo?.browseNodes?.first)
        #expect(node.salesRank == 42)
        #expect(node.ancestor?.ancestor?.displayName == "ルート")
    }

    @Test func getItemsRequestEncodesToExpectedJSON() throws {
        let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(Self.sampleRequest)) as? NSDictionary
        let expected = try JSONSerialization.jsonObject(with: fixture("requests/get-items.json")) as? NSDictionary
        #expect(encoded == expected)
    }

    @Test func throttleErrorCarriesRetryAfter() throws {
        let error = try JSONDecoder().decode(Schemas.ThrottleExceptionResponseContent.self, from: fixture("errors/throttle.json"))
        #expect(error.message == "Rate exceeded")
        #expect(error.retryAfterSeconds == 3)
    }

    @Test func openEnumComparesByValue() {
        #expect(Condition.new == "New")
        #expect(SortBy.priceHighToLow.description == "Price:HighToLow")
        #expect(SortBy.knownValues.contains(.relevance))
    }

    static let sampleRequest = Schemas.GetItemsRequestContent(
        partnerTag: "example-22",
        itemIds: ["B000000001", "B000000002"],
        condition: .new,
        resources: [
            .imagesPrimaryMedium,
            .itemInfoTitle,
            .offersV2ListingsPrice,
            .offersV2ListingsAvailability,
            .offersV2ListingsDealDetails,
        ]
    )
}
