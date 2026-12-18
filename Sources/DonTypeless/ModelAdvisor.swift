import Foundation

/// Flags formatting models that cannot follow the dictation-editor contract.
/// Translation, embedding and audio models silently ignore the system prompt,
/// which is the most common cause of "the output is completely different".
enum ModelAdvisor {
    struct Warning: Equatable {
        let title: String
        let detail: String
    }

    static func warning(for modelID: String) -> Warning? {
        let id = modelID.lowercased()
        guard !id.isEmpty else { return nil }

        if matches(id, translationMarkers) {
            return Warning(
                title: "This looks like a translation model",
                detail: "Machine-translation models ignore instructions and rewrite your dictation into another language. Choose a general instruction-following chat model instead."
            )
        }
        if matches(id, nonChatMarkers) {
            return Warning(
                title: "This model is not a chat model",
                detail: "Embedding, reranking, speech and image models cannot format text. Choose a general instruction-following chat model."
            )
        }
        if matches(id, tinyMarkers) {
            return Warning(
                title: "Very small model",
                detail: "Models under roughly 8B parameters often break the formatting contract and start answering your dictation. A mid-size instruct model is more reliable."
            )
        }
        return nil
    }

    /// Known-good OpenAI-compatible chat models for this task.
    static let suggestions = [
        "openai/gpt-4o-mini",
        "anthropic/claude-3.5-haiku",
        "google/gemini-2.0-flash-001",
        "meta-llama/llama-3.3-70b-instruct"
    ]

    private static let translationMarkers = ["hy-mt", "-mt2", "opus-mt", "nllb", "madlad", "translate", "translation", "seamless", "m2m100", "mbart"]
    private static let nonChatMarkers = ["embed", "rerank", "whisper", "tts", "stt", "moderation", "guard", "diffusion", "sdxl", "flux", "image-gen"]
    private static let tinyMarkers = ["-1b", "-1.5b", "-2b", "-3b", "-4b", "0.5b", "tiny"]

    private static func matches(_ id: String, _ markers: [String]) -> Bool {
        markers.contains { id.contains($0) }
    }
}
