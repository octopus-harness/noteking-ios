# noteking for iOS & iPadOS

![Platform](https://img.shields.io/badge/platform-iOS%20%7C%20iPadOS-0A84FF?style=flat-square)
![Swift](https://img.shields.io/badge/Swift-5%2B-F05138?style=flat-square&logo=swift&logoColor=white)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-0071E3?style=flat-square)
![Tests](https://img.shields.io/badge/tests-Swift%20Testing-34C759?style=flat-square)
[![Companion](https://img.shields.io/badge/companion-noteking--tui-6E56CF?style=flat-square)](https://github.com/octopus-harness/noteking-tui)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue?style=flat-square)](LICENSE)

**Your Markdown-backed notes workspace, natively on iPhone and iPad.**

**noteking** is a fast, native SwiftUI companion app for your self-hosted [NoteKing](https://github.com/octopus-harness/noteking) server—built as the mobile sibling to [`noteking-tui`](https://github.com/octopus-harness/noteking-tui). Connect directly to your NoteKing API (`/api/v1`) to browse, organize, edit, append, and manage notes and attachments from anywhere on your local network, with zero external dependencies.

---

## Built for iPhone & iPad

Designed to feel native at every screen size, not scaled up or squeezed down.

| iPhone | iPad |
| --- | --- |
| **Focused compact navigation** (`preferredCompactColumn: .content`) designed for quick one-handed triage and capture | **Adaptive 3-column workspace** (`NavigationSplitView` with `.balanced` style) showing Sidebar, Notes List, and Detail side by side |
| **Fast transitions** between projects, scopes, notes list, and note detail preview | **Spacious persistent columns**: Sidebar (`220–320pt`) and Notes List (`260–420pt`) alongside rich Markdown preview |
| **Quick Append sheet** for jotting down thoughts without leaving your flow | **Slide-over Markdown editor** (`MarkdownEditorSheet`) with distraction-free editing |
| **Polished modal sheets** for creating notes, projects, managing attachments, and configuring server hosts | **Full self-hosted workflow** with toast banners, delete confirmations, and instant scope switching |

---

## Key Features

- **Rich Markdown Preview**
  - Renders structured Markdown blocks natively via `MarkdownBlockParser`, paired with checklist parsing through `ChecklistParser`.
  - Clean, readable preview layout in `NoteDetailView`.
- **Slide-Over Markdown Editor**
  - Dedicated `MarkdownEditorSheet` with smooth spring slide-over transition from the trailing edge.
- **Quick Append**
  - Append quick thoughts directly into an existing note via `QuickAppendSheet` without opening the full editor.
- **Projects & Scopes**
  - Browse notes by project or scope in `SidebarView` and `NotesListView`, with create/edit/delete forms via `ProjectFormSheet` and `NoteFormSheet`.
- **Attachments**
  - Manage note attachments right from `AttachmentsSheet`.
- **Polished Launch & Feedback Experience**
  - Dedicated bootstrap loader (`LaunchLoaderView`), non-intrusive toast banners (`ToastBanner`), and confirmation alerts for destructive actions.
- **Self-Hosted Endpoint Management**
  - Switch between `http://localhost:3000` (default), `http://localhost:3009` (secondary preset), or any custom HTTP/HTTPS host on your local network.
  - Persistent saved hosts in `UserDefaults` with automatic URL normalization.

---

## Quick Start

1. Open **Settings** in the app.
2. Enter your [NoteKing](https://github.com/octopus-harness/noteking) server URL (for example `http://localhost:3000` or your LAN host).
3. Save and start browsing, editing, and appending to your Markdown notes.

---

## For Developers

### How It Relates to [`noteking-tui`](https://github.com/octopus-harness/noteking-tui)

Like [`noteking-tui`](https://github.com/octopus-harness/noteking-tui), this app is a thin client over the shared [NoteKing](https://github.com/octopus-harness/noteking) backend rather than a standalone local database:

- **URL normalization** in `EndpointConfig.normalizeURL` mirrors `noteking-tui/src/config.rs::normalize_url` (trims whitespace, defaults to `http://` when omitted, strips trailing slashes and a trailing `/api/v1` suffix).
- **Shared API surface** under `/api/v1` for interacting with your NoteKing server.

### Architecture & Tech Stack

- **State & Concurrency**: Observable app store (`NoteKingStore`) injected via `@Environment`, backed by `NoteKingAPIClient` for REST requests.
- **Targets**: `noteking` (universal iPhone & iPad app, `TARGETED_DEVICE_FAMILY = "1,2"`, `com.macron1.io.noteking`) and `notekingTests` (unit test bundle).
- **Markdown Engine**: Lightweight custom block parser (`MarkdownBlockParser`) paired with `ChecklistParser`.
- **Dependencies**: Zero third-party packages.

### Configuration

- **Default endpoint**: `http://localhost:3000`
- **Secondary preset host**: `http://localhost:3009`
- **Minimum deployment target**: `IPHONEOS_DEPLOYMENT_TARGET = 27.3` (Swift `5.0`)

### Project Structure

```text
noteking/
├── noteking/
│   ├── MyApp.swift                    # App entry point
│   ├── ContentView.swift              # Root container
│   ├── Info.plist                     # App configuration
│   ├── Models/
│   │   ├── NoteKingModels.swift       # API & domain models
│   │   └── ScopeItem.swift            # Sidebar navigation scope
│   ├── Services/
│   │   ├── NoteKingAPIClient.swift    # REST API client
│   │   ├── EndpointConfig.swift       # URL normalization, validation, persistence
│   │   ├── ChecklistParser.swift      # Checklist parsing utilities
│   │   └── MarkdownBlockParser.swift  # Lightweight Markdown block parser
│   ├── State/
│   │   └── NoteKingStore.swift        # Centralized app state
│   └── Views/
│       ├── RootSplitView.swift        # 3-column split view, sheets, alerts, toasts
│       ├── LaunchLoaderView.swift     # Launch bootstrap loader view
│       ├── SidebarView.swift          # Scopes & projects sidebar
│       ├── NotesListView.swift        # Notes list column & empty state
│       ├── NoteDetailView.swift       # Rendered Markdown note preview
│       ├── MarkdownEditorSheet.swift  # Slide-over Markdown editor
│       ├── QuickAppendSheet.swift     # Fast note append sheet
│       ├── ProjectFormSheet.swift     # Create/edit project form
│       ├── NoteFormSheet.swift        # Create/edit note form
│       ├── AttachmentsSheet.swift     # Manage note attachments
│       ├── SettingsSheet.swift        # Server endpoint configuration
│       ├── ToastBanner.swift          # Transient status/error banner
│       └── Formatting.swift           # Display formatting helpers
└── notekingTests/
    └── notekingTests.swift            # Unit tests
```

### Testing

Run unit tests in Xcode with **⌘U**, or from the command line:

```bash
xcodebuild test \
  -project noteking.xcodeproj \
  -scheme noteking \
  -destination 'platform=iOS Simulator,name=iPhone 16'
```

---

## License

This project is licensed under the [MIT License](LICENSE).
