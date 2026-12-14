# Release, ADR & research register
## Release plan
Xcode Release archive → unit tests → manual QA → Developer ID signing/hardened runtime → notarization/stapling → clean Mac install → checksum and release notes. Exact entitlements after spike. CI builds/tests without secrets; signing credentials protected. Initial distribution DMG candidate, no auto-update MVP; evaluate signed update framework later. Rollback previous signed release; config migrations preserve backup where feasible.
## ADRs (proposed)
| ADR | Decision | Alternative / consequence |
|---|---|---|
| 001 | Swift/AppKit/SwiftUI | Rust/Electron rejected for integration/footprint |
| 002 | Event-driven hotkey | Auto selection deferred; fewer background events |
| 003 | BYOK modular providers | No backend; user handles keys/cost |
| 004 | AX first, opt-in copy | Manual fallback; compatibility not universal |
| 005 | macOS 14+ candidate | Apple adapter gated; verify SDK |
| 006 | No history by default | Privacy over convenience |
| 007 | Direct distribution candidate | App Store sandbox feasibility unresolved |
| 008 | Independent implementation | GPL review if reuse code/assets |
| 009 | P1 non-streaming | Simpler cancellation; streaming later |
## Risks
High: AX inconsistent (spike); clipboard races (opt-in/manual); Apple vi pair unavailable (runtime check); signing/permissions (clean Mac test); provider changes/cost (adapter tests). Medium: panel focus/Spaces, memory budget, prompt quality, Intel support. Owner: developer until assigned. Review at P0 exit.
## Research sources to verify
https://github.com/FluentRead/FluentRead
https://developer.apple.com/documentation/translation
https://developer.apple.com/documentation/applicationservices
https://developer.apple.com/documentation/servicemanagement
https://developer.apple.com/documentation/vision
https://developer.apple.com/documentation/security
https://cloud.google.com/translate/docs
https://platform.openai.com/docs
These are reference entry points, not evidence of completed API audit. Open decisions: final name/bundle ID, minimum OS, provider priority, distribution channel, license, actual performance targets.
