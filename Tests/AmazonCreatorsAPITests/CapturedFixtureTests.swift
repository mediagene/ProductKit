import Foundation
import Testing
@testable import AmazonCreatorsAPI

/// 実 API（www.amazon.co.jp、2026-12-04）の応答を tools/capture/sanitize.py で縮めたフィクスチャを読む。
/// .NET 版の CapturedFixtureTests と同じ表。
@Suite struct CapturedFixtureTests {
    private func decode<T: Decodable>(_ type: T.Type, _ path: String) throws -> T {
        try JSONDecoder().decode(type, from: fixture(path))
    }

    @Test func getItemsDecodesDealPriceAndBrowseNodes() throws {
        let items = try #require(try decode(Schemas.GetItemsResponseContent.self, "responses/captured/get-items.json").itemsResult?.items)
        #expect(items.count == 1)
        let item = items[0]

        #expect(item.asin == "B000000001")
        #expect(item.parentASIN == "B000000002")
        #expect(item.itemInfo?.title?.displayValue == "Title 1")
        #expect(item.itemInfo?.productInfo?.size?.displayValue == "M")

        let listing = try #require(item.offersV2?.listings?.first)
        #expect(listing.availability?._type == .inStock)
        #expect(listing.condition?.value == .new)
        #expect(listing.isBuyBoxWinner == true)
        #expect(listing.violatesMAP == false)
        #expect(listing.dealDetails?.accessType == .all)
        #expect(listing.dealDetails?.badge == "日替わり目玉商品")
        #expect(listing.dealDetails?.endTime == "2026-12-07T14:59:59Z")
        #expect(listing.price?.money?.amount == 12870)
        #expect(listing.price?.money?.currency == "JPY")
        #expect(listing.price?.savingBasis?.money?.amount == 19800)
        #expect(listing.price?.savingBasis?.savingBasisType == .listPrice)
        #expect(listing.price?.savings?.percentage == 35)
        #expect(listing.loyaltyPoints?.points == 0)

        // 日本のマーケットプレイスでは highRes を頼んでも返らない。
        #expect(item.images?.primary?.hiRes == nil)
        #expect(item.images?.primary?.large?.height == 500)

        let node = try #require(item.browseNodeInfo?.browseNodes?.first)
        #expect(node.salesRank == 16)
        #expect(node.ancestor?.ancestor?.ancestor?.ancestor?.displayName == "ファッション")
        #expect(node.ancestor?.ancestor?.ancestor?.ancestor?.ancestor == nil)
        #expect(item.browseNodeInfo?.websiteSalesRank?.salesRank == 1869)
    }

    @Test func searchItemsDecodesDimensionsExternalIdsAndRefinements() throws {
        let result = try #require(try decode(Schemas.SearchItemsResponseContent.self, "responses/captured/search-items.json").searchResult)

        #expect(result.totalResultCount == 462)
        let items = try #require(result.items)
        #expect(items.count == 2)
        let info = try #require(items[0].itemInfo)
        #expect(info.productInfo?.itemDimensions?.height?.displayValue == 1.153541)
        #expect(info.productInfo?.itemDimensions?.height?.unit == "インチ")
        #expect(info.productInfo?.unitCount?.displayValue == 1)
        #expect(info.externalIds?.eans?.displayValues == ["0000000000001"])
        #expect(info.manufactureInfo?.warranty?.displayValue == "Warranty 1")
        #expect(items[0].offersV2?.listings?.first?.loyaltyPoints?.points == 45)

        #expect(result.searchRefinements?.searchIndex?.id == "SearchIndex")
        #expect(result.searchRefinements?.searchIndex?.bins?.count == 3)
        #expect(result.searchURL?.contains("tag=example-22") == true)
    }

    @Test func getVariationsDecodesSummaryWithoutPriceRange() throws {
        let result = try #require(try decode(Schemas.GetVariationsResponseContent.self, "responses/captured/get-variations.json").variationsResult)

        let summary = try #require(result.variationSummary)
        #expect(summary.pageCount == 1)
        #expect(summary.variationCount == 3)
        // 価格帯を頼んでも、全バリエーションが同じ価格だと返らない。
        #expect(summary.price == nil)
        #expect(summary.variationDimensions?.first?.name == "size_name")
        #expect(summary.variationDimensions?.first?.values?.count == 2)

        let attributes = try #require(result.items?.first?.variationAttributes)
        #expect(attributes.first?.name == "size_name")
        #expect(attributes.first?.value == "S")
    }

    @Test func getBrowseNodesDecodesLeafNodeAndPartialError() throws {
        let response = try decode(Schemas.GetBrowseNodesResponseContent.self, "responses/captured/get-browse-nodes.json")

        let nodes = try #require(response.browseNodesResult?.browseNodes)
        #expect(nodes.count == 1)
        let node = nodes[0]
        #expect(node.id == "10210363051")
        #expect(node.displayName == "ダウンジャケット")
        #expect(node.isRoot == false)
        // 末端のノードは children を頼んでも返らず、salesRank も付かない。
        #expect(node.children == nil)
        #expect(node.salesRank == nil)
        #expect(node.ancestor?.ancestor?.ancestor?.ancestor?.ancestor?.ancestor?.displayName == "ファッション")
        #expect(node.ancestor?.ancestor?.ancestor?.ancestor?.ancestor?.ancestor?.ancestor == nil)

        // 存在しない ID は要求全体を失敗させず、200 の errors に入る。
        #expect(response.errors?.map(\.code) == ["InvalidParameterValue"])
        #expect(response.errors?.first?.message?.contains("9223372036854775807") == true)
    }

    @Test func browseNodeIdValidationErrorHasNoFieldList() throws {
        let error = try decode(Schemas.ValidationExceptionResponseContent.self, "errors/validation-browse-node-ids.json")

        #expect(error.reason == .fieldValidationFailed)
        #expect(error.fieldList == nil)
        #expect(error.message?.contains("browseNodeIds") == true)
    }
}
