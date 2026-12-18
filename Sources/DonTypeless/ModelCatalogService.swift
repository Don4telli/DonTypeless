import Foundation

protocol HTTPSession {
    func data(for request: URLRequest) async throws -> (Data, URLResponse)
}

extension URLSession: HTTPSession {}

struct ModelCatalogService {
    private let session: HTTPSession
    init(session: HTTPSession = URLSession.shared) { self.session = session }

    func fetchModels(for provider: FormattingProvider, apiKey: String) async throws -> [CatalogModel] {
        let data = try await fetchCatalogData(for: provider, apiKey: apiKey)
        var openRouterPrices: [String: PricePair] = [:]
        if provider == .tokenRouter {
            let openRouterKey = KeychainStore.formattingKey(for: .openRouter)
            if let pricingData = try? await fetchCatalogData(for: .openRouter, apiKey: openRouterKey) {
                openRouterPrices = Self.openRouterPriceMap(from: pricingData)
            }
        }
        return try Self.normalize(data: data, provider: provider, openRouterPrices: openRouterPrices)
            .sorted { lhs, rhs in
                if lhs.isFree != rhs.isFree { return lhs.isFree }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    private func fetchCatalogData(for provider: FormattingProvider, apiKey: String?) async throws -> Data {
        var request = URLRequest(url: provider.baseURL.appending(path: "models"))
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        if let apiKey, !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw CatalogError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw CatalogError.requestFailed(status: http.statusCode)
        }
        return data
    }

    static func normalize(data: Data, provider: FormattingProvider, openRouterPrices: [String: PricePair] = [:]) throws -> [CatalogModel] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let records = root["data"] as? [[String: Any]] else { throw CatalogError.invalidResponse }
        return records.compactMap { record in
            guard let id = record["id"] as? String, !id.isEmpty else { return nil }
            let name = (record["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? id
            switch provider {
            case .openRouter:
                let pair = openRouterPrice(record)
                let free = id.lowercased().hasSuffix(":free") || pair?.bothZero == true
                return CatalogModel(id: id, name: name, isFree: free,
                                    inputPricePerMillion: pair?.input,
                                    outputPricePerMillion: pair?.output,
                                    priceIsEstimate: false)
            case .requesty:
                let pair = requestyPrice(record)
                let free = pair?.bothZero == true
                return CatalogModel(id: id, name: name, isFree: free,
                                    inputPricePerMillion: pair?.input,
                                    outputPricePerMillion: pair?.output,
                                    priceIsEstimate: false)
            case .tokenRouter:
                let lower = id.lowercased()
                let free = lower.contains(":free") || lower.contains("-free")
                let estimate = free ? nil : openRouterPrices[id]
                return CatalogModel(id: id, name: name, isFree: free,
                                    inputPricePerMillion: free ? 0 : estimate?.input,
                                    outputPricePerMillion: free ? 0 : estimate?.output,
                                    priceIsEstimate: estimate != nil)
            }
        }
    }

    static func openRouterPriceMap(from data: Data) -> [String: PricePair] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let records = root["data"] as? [[String: Any]] else { return [:] }
        return records.reduce(into: [:]) { result, record in
            guard let id = record["id"] as? String, let pair = openRouterPrice(record) else { return }
            result[id] = pair
        }
    }

    private static func openRouterPrice(_ record: [String: Any]) -> PricePair? {
        guard let pricing = record["pricing"] as? [String: Any],
              let prompt = decimal(pricing["prompt"]), let completion = decimal(pricing["completion"]) else { return nil }
        return PricePair(input: prompt * 1_000_000, output: completion * 1_000_000)
    }

    private static func requestyPrice(_ record: [String: Any]) -> PricePair? {
        guard let input = decimal(record["input_price"]), let output = decimal(record["output_price"]) else { return nil }
        return PricePair(input: input * 1_000_000, output: output * 1_000_000)
    }

    private static func decimal(_ value: Any?) -> Decimal? {
        if let string = value as? String { return Decimal(string: string, locale: Locale(identifier: "en_US_POSIX")) }
        if let number = value as? NSNumber { return number.decimalValue }
        return nil
    }

    struct PricePair {
        let input: Decimal
        let output: Decimal
        var bothZero: Bool { input == 0 && output == 0 }
    }

    enum CatalogError: LocalizedError {
        case invalidResponse
        case requestFailed(status: Int)
        var errorDescription: String? {
            switch self {
            case .invalidResponse: "The provider returned an invalid model catalog."
            case .requestFailed(let status): trf("Could not update models (HTTP %d). Check the provider key.", status)
            }
        }
    }
}

@MainActor
final class ModelCatalogStore: ObservableObject {
    enum State: Equatable { case idle, loading, loaded, failed(String) }
    @Published private(set) var state: State = .idle
    @Published private(set) var models: [CatalogModel] = []
    private let service: ModelCatalogService

    var freeModels: [CatalogModel] { models.filter(\.isFree) }
    var paidModels: [CatalogModel] { models.filter { !$0.isFree } }

    init(service: ModelCatalogService = ModelCatalogService()) { self.service = service }

    func reset() {
        models = []
        state = .idle
    }

    func refresh(provider: FormattingProvider, selectedModel: inout String) async {
        guard let key = KeychainStore.formattingKey(for: provider), !key.isEmpty else {
            models = []
            state = .failed(trf("Save a %@ key before updating the catalog.", provider.name))
            return
        }
        state = .loading
        do {
            models = try await service.fetchModels(for: provider, apiKey: key)
            if selectedModel.isEmpty, let preferred = preferredTencentModel(in: models) {
                selectedModel = preferred.id
            }
            state = .loaded
        } catch {
            models = []
            state = .failed(error.localizedDescription)
        }
    }

    private func preferredTencentModel(in models: [CatalogModel]) -> CatalogModel? {
        let candidates = models.filter { model in
            let id = model.id.lowercased()
            return id.contains("tencent") && id.contains("hy") && id.contains("mt2") && id.contains("7b")
        }
        return candidates.sorted {
            if $0.isFree != $1.isFree { return $0.isFree }
            return $0.id.count < $1.id.count
        }.first
    }
}
