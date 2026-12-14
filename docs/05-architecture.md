# High-level architecture
```mermaid
flowchart LR
 Shell[AppShell] --> Hotkey[HotkeyKit]
 Shell --> UI[Presentation]
 Hotkey --> Capture[CaptureKit]
 Capture --> Core[TranslationCore]
 Core --> Registry[ProviderRegistry]
 Registry --> Cloud[Cloud adapters]
 Registry --> Local[Local adapters]
 Core --> Store[Persistence]
 Core --> UI
 Store --> Keychain
```
AppShell owns lifecycle and dependency composition. CaptureKit has OS adapters only. Core contains pure models and coordinator actor; no AppKit import in domain. Presentation observes state on MainActor. Providers implement domain protocol; persistence behind protocol. Diagnostics redacts at source. Dependency direction toward domain, no cyclic imports.
## Deployment
macOS 14+ candidate; universal build candidate, test on actual hardware. Apple adapter gated by OS/SDK and runtime language pair. Direct signed/notarized distribution candidate; sandbox feasibility spike before App Store decision. No helper daemon or root privileges.
## Concurrency
One active translation per popup; Task cancellation cooperative; generation token guards late results. URLSession async, bounded timeout; no blocking main. Settings snapshot immutable per request. Shutdown unregister hotkeys and cancel tasks.
## Observability
Local counters for duration/error class only, no text/URL query/key. Diagnostics export user initiated and previewed.
