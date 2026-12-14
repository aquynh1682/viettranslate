# User flows & state machine
## First launch
```mermaid
flowchart TD
 A[Launch] --> B[Menu bar]
 B --> C[Choose provider]
 C --> D[Test connection]
 D -->|OK| E[Ready]
 D -->|Error| C
 E --> F[Selection hotkey]
 F --> G{AX granted?}
 G -->|No| H[Explain permission or manual input]
 G -->|Yes| I[Capture selection]
```
## Translation
```mermaid
sequenceDiagram
 participant U as User
 participant H as Hotkey
 participant C as Capture
 participant T as Coordinator
 participant P as Provider
 participant V as Panel
 U->>H: Invoke
 H->>C: Capture frontmost context
 C-->>T: Text or typed error
 T->>V: Loading with request ID
 T->>P: Translate async
 P-->>T: Result or error
 T->>V: Update only if ID current
 U->>V: Copy / close / retry
```
## State transitions
Idle→Capturing→Validating→Loading→Success/Error/Cancelled. Any new command cancels previous task. Close cancels unless pinned behavior explicitly chosen; P1 close always cancels pending. Retry creates new ID using same source and profile snapshot. Late result discarded. No network on capture error.
## Fallback copy
Check permission + opt-in → snapshot supported clipboard representations → verify focus/PID → send copy → wait bounded for changeCount → read text → restore only if ownership still matches; abort if external change detected. If snapshot unsafe, use manual input. Race cannot be eliminated completely.
## OCR P2
User command → permission → region overlay → one capture → Vision → editable text → translate → release image. Cancel at any step; no persistent image.
## Replace P2
Preview → confirm → verify original target and selection → paste → report outcome; if changed, copy only. No automatic paste into secure fields.
