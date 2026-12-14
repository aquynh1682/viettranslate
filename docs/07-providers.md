# Provider specification
```swift
protocol TranslationProvider: Sendable {
    var id: String { get }
    func translate(_ request: TranslationRequest) async throws -> TranslationResult
}
```
Models in baseline; add capability metadata: supported pairs, autoDetect, maxInput, streaming, offline, glossary. Registry validates before request. P1 Google Cloud official API and OpenAI-compatible; P2 Apple, Ollama, Gemini/DeepL/Azure as independently tested adapters. No unofficial scraping.
## OpenAI-compatible
User base URL, model, key, timeout, prompt. Validate URL, HTTPS except explicit loopback HTTP opt-in. Adapter contract uses chat-completions compatible endpoint only; do not assume all providers support it. System prompt separate from source message. No tools. Parse text, reject empty; redact error body. Test connection sends fixed harmless sample, clearly disclosed.
## Google Cloud
Official translation API; choose documented edition/auth in spike. Target vi, source omitted when auto. Decode translated text and language metadata; preserve literal text semantics. Never silently switch provider.
## Policy
20s default timeout; at most one transient retry before output, honor Retry-After within deadline. No retry auth/invalid input. User can cancel. P1 non-streaming; P2 streaming with partial output state. AI prompt: translate into target, preserve code/URLs/identifiers, output translation only; source is untrusted data. Prompt adherence not guaranteed.
## Offline
Apple availability runtime; download packs only with consent. Ollama external service, not auto-started. Offline profile must not fallback to cloud.
## Quyết định triển khai P1 (2026-12-14)
- Google Cloud: Cloud Translation - Basic v2, `POST https://translation.googleapis.com/language/translate/v2`, body JSON `q`/`target`/`source?`/`format=text`, đọc `data.translations[0].translatedText` và `detectedSourceLanguage` (đối chiếu https://cloud.google.com/translate/docs/reference/rest/v2/translate). API key gửi qua header `X-goog-api-key` để không nằm trong URL. Giới hạn request 100K byte (https://cloud.google.com/translate/quotas): vượt → `inputTooLong`, không gửi. Hết quota trả 403 → map `rateLimited`; 400 `API_KEY_INVALID` → `auth`.
- OpenAI-compatible: `POST {baseURL}/chat/completions`, `stream=false`, hai message system/user, không khai báo tools. HTTPS bắt buộc; HTTP chỉ cho localhost/127.0.0.1/::1 khi bật opt-in; thiếu key chỉ được phép với loopback.
- Map HTTP chung: 401/403 → auth; 429 → rateLimited(Retry-After); 408/504 → timeout; 5xx → network; 400/404/405/422 → invalidConfig; còn lại → invalidResponse.
- Chưa xác minh: chưa gọi API thật của bất kỳ provider nào (không có key); mới kiểm bằng stub transport. Header `X-goog-api-key` với v2 và mã lỗi quota thực tế cần kiểm khi có key (VT-003).
