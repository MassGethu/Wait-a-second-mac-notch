import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// The Mac's on-device language model (Apple Foundation Models, macOS 26 with Apple Intelligence on).
/// Used only when Chrome asks over the bridge because it has no built-in model of its own. Prompts and
/// replies stay on this Mac and are not logged. Returns nil when the model isn't available.
enum MacLanguageModel {
    static func respond(system: String, user: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            do {
                let session = LanguageModelSession(instructions: system)
                let response = try await session.respond(to: user, options: GenerationOptions(sampling: .greedy, maximumResponseTokens: 80))
                return response.content
            } catch {
                NSLog("[island] language model failed: %@", String(describing: type(of: error)))
                return nil
            }
        }
        #endif
        return nil
    }
}
