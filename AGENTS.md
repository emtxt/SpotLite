# SpotLite contributor guide

- Keep the panel focused on app launching, math expressions prefixed with `=`, unit and currency conversions prefixed with `~`, Dictionary lookups prefixed with `>`, and the help guide prefixed with `?`.
- Use Swift 6 with the macOS 27 SDK. Keep the launcher view in SwiftUI and use AppKit for the floating panel, application lifecycle, and workspace integration. The Carbon hotkey registration lives in `GlobalShortcut`.
- Keep search and app discovery in `SpotLiteCore` so they can be exercised without starting the launcher.
- Use `./scripts/build.py` to run unit tests, package a debug build, and verify its signature. Only use `./scripts/build.py deploy` when asked to install and launch a release build in `~/Applications`. It skips tests. Run end-to-end tests only when explicitly requested.
