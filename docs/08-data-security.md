# Data design, security & privacy
## Storage
UserDefaults/Codable versioned settings: schemaVersion, locale, target, activeProfileID, shortcuts, appearance, loginPreference, fallbackConsent. Profile: UUID, type, displayName, endpoint, model, prompt, timeout; no secret. Keychain service app bundle ID, account profile UUID. Delete profile deletes corresponding secret after confirmation.
P2 SQLite tables: history(id, createdAt, source, result, sourceLang, targetLang, providerID); cache(key, result, expiresAt); glossary(id, sourceTerm, targetTerm, locale, profileID). History/cache opt-in; proposed TTL 30 days, cap 50MB; purge on disable if confirmed. Cache key includes provider/model/prompt/glossary versions and language pair; no plaintext key material. No claim of database encryption by default.
## Threat model
| Threat | Mitigation |
|---|---|
| API key exposure | Keychain, redact logs, masked UI |
| Sensitive selection | Explicit trigger, secure field denial, manual alternative |
| Malicious source prompt | Separate source, no tools, output only |
| Endpoint interception | TLS validation, no bypass; loopback exception opt-in |
| Clipboard race | Ownership check, bounded wait, manual fallback |
| Excessive permissions | AX only when needed, Screen Recording only P2 |
| Cloud disclosure | Show provider, no silent fallback, privacy notice |
## Data lifecycle
No account/telemetry. Text in memory for active request; release references on close (not guaranteed secure erasure). Cloud retention depends on provider. Export diagnostics only after preview. Delete local history/cache/settings via explicit controls. Never claim to delete provider-side data.
## License
Reference FluentRead behavior, not code; GPL obligations review if incorporating any code/assets. Audit dependencies and licenses before release.
