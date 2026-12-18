import Foundation
import Testing
@testable import DonTypeless

struct ModelCatalogServiceTests {
    @Test func normalizesOpenRouterPricesAndFreeRules() throws {
        let data = Data(#"{"data":[{"id":"vendor/paid","pricing":{"prompt":"0.000002","completion":"0.000003"}},{"id":"vendor/model:free","pricing":{"prompt":"0.1","completion":"0.1"}}]}"#.utf8)
        let models = try ModelCatalogService.normalize(data: data, provider: .openRouter)
        let paid = try #require(models.first { $0.id == "vendor/paid" })
        #expect(paid.inputPricePerMillion == 2)
        #expect(paid.outputPricePerMillion == 3)
        #expect(paid.isFree == false)
        #expect(models.first { $0.id == "vendor/model:free" }?.isFree == true)
    }

    @Test func normalizesRequestyZeroPricesAsFree() throws {
        let data = Data(#"{"data":[{"id":"vendor/free","input_price":0,"output_price":"0"},{"id":"vendor/paid","input_price":"0.0000015","output_price":"0.000004"}]}"#.utf8)
        let models = try ModelCatalogService.normalize(data: data, provider: .requesty)
        #expect(models.first { $0.id == "vendor/free" }?.isFree == true)
        #expect(models.first { $0.id == "vendor/paid" }?.inputPricePerMillion == Decimal(string: "1.5"))
    }

    @Test func tokenRouterUsesOnlyExactOpenRouterPriceMatches() throws {
        let data = Data(#"{"data":[{"id":"vendor/model-free"},{"id":"vendor/matched"},{"id":"vendor/unknown"}]}"#.utf8)
        let prices = ["vendor/matched": ModelCatalogService.PricePair(input: 1, output: 2)]
        let models = try ModelCatalogService.normalize(data: data, provider: .tokenRouter, openRouterPrices: prices)
        #expect(models.first { $0.id == "vendor/model-free" }?.isFree == true)
        #expect(models.first { $0.id == "vendor/matched" }?.priceIsEstimate == true)
        #expect(models.first { $0.id == "vendor/unknown" }?.inputPricePerMillion == nil)
        #expect(models.first { $0.id == "vendor/unknown" }?.priceDescription == "N/A")
    }
}
