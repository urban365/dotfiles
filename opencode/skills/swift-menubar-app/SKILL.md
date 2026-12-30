# Skill: swift-menubar-app

# Swift macOS Menu Bar App — Blueprint

Production-grade architecture for native macOS menu bar utilities with SwiftUI, SwiftSoup scraping, AI features, and local caching.

## Stack

| Layer | Technology |
|---|---|
| UI | SwiftUI `MenuBarExtra(.window)` + `Window` scene — macOS 13+ |
| Networking | `URLSession` via `HTMLFetching` protocol (DI-able) |
| HTML parsing | SwiftSoup (SPM package) |
| State | `@MainActor ObservableObject` + `async/await` |
| Cache | JSON in `Application Support/<AppName>/` |
| Concurrency | Swift 6 / `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor` |
| DI | Protocols for services, init-based injection, `@EnvironmentObject` for view models |

---

## Xcode Project Settings (required)

Set these build settings on the target (both Debug and Release):

```
INFOPLIST_KEY_LSUIElement = YES          // no Dock icon, menu bar only
ENABLE_APP_SANDBOX = YES
ENABLE_OUTGOING_NETWORK_CONNECTIONS = YES
ENABLE_INCOMING_NETWORK_CONNECTIONS = NO
// Do NOT set REGISTER_APP_GROUPS — requires paid dev account
SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor
SWIFT_APPROACHABLE_CONCURRENCY = YES
MACOSX_DEPLOYMENT_TARGET = 13.0
```

Add SwiftSoup via Swift Package Manager:
- URL: `https://github.com/scinfu/SwiftSoup.git`
- Rule: Up To Next Major Version (`2.x`)

---

## Project File Structure

```
MyApp/
├── MyApp.xcodeproj
└── MyApp/
    ├── MyAppApp.swift              # @main, MenuBarExtra + optional Window scene
    ├── Configuration.swift         # ALL magic strings, numbers, defaults — one file
    ├── MyAppError.swift            # Unified domain error enum (LocalizedError)
    ├── AppConstants.swift          # Optional: SF Symbol names, app-specific constants
    │
    ├── Models/
    │   ├── Models.swift            # Codable structs — Sendable + nonisolated init
    │   ├── UserModel.swift         # User-configurable models + extensions
    │   └── Color+Hex.swift         # UI extensions (NOT in model files)
    │
    ├── Services/
    │   ├── HTMLFetching.swift      # Protocol + default HTMLFetcher implementation
    │   ├── AIConfig.swift          # AI configuration (UserDefaults + env fallback)
    │   ├── AIRateLimiter.swift     # Daily rate limiter with thread-safe locking
    │   ├── DataFetcher.swift       # Hardcoded scrapers — inject HTMLFetching
    │   ├── DynamicFetcher.swift    # Recipe-driven scrapers — inject HTMLFetching
    │   └── AIService.swift         # AI recipe generation — inject HTMLFetching
    │
    ├── Storage/
    │   ├── LocalCacheManager.swift # JSON R/W to Application Support
    │   └── UserStore.swift         # @MainActor ObservableObject, debounced save
    │
    ├── ViewModels/
    │   └── AppViewModel.swift      # @MainActor ObservableObject, async refresh
    │
    └── Views/
        ├── ContentView.swift       # Menu bar dropdown — VStack + ScrollView
        ├── SettingsView.swift      # NavigationSplitView or Settings scene
        ├── DetailView.swift        # Per-item detail + editor
        └── AddSheet.swift          # Modal sheet for adding items
```

---

## Architecture Rules (NON-NEGOTIABLE)

### 1. Views are "dumb" and declarative
- SwiftUI views handle ONLY layout, state-binding, and user interaction.
- **NO** business logic, URL construction, HTML stripping, or API calls in view `body` or views.
- **NO** `URLSession` calls in views — use injected services via `@EnvironmentObject`.
- **NO** `NSApplication.shared` calls in views — delegate to ViewModel.
- Max ~200 lines per view file. Extract sub-views into `private struct`s in the same file if small, or separate files if large. No 700-line view files.

### 2. Single Responsibility Principle
- Networking (HTTP fetch) lives in **one place**: `HTMLFetching` protocol + `HTMLFetcher` default impl.
- Parsing (SwiftSoup selector matching) is separate from fetching — inject `HTMLFetching` into scrapers.
- AI orchestration (prompt building, API call, JSON parsing) is a separate service.
- Storage (cache, user persistence) is separate from ViewModels.
- Configuration is separate from logic — all magic strings/numbers in `Configuration.swift`.

### 3. Unified Error Handling
- **ONE** error enum per app: `enum MyAppError: LocalizedError, Sendable`.
- Cases for: `.networkFailure`, `.parseFailure`, `.emptyResponse`, `.menuNotFound`, `.rateLimitExceeded`, `.cacheLoadFailed`, `.cacheWriteFailed`, `.storeDecodeFailed`.
- Every error propagates — NO `catch { print(error) }` blocks. Log + propagate or handle gracefully.
- Use `guard let` + `throw` not `try?` for critical operations.

### 4. Dependency Injection
- Services are protocols with default implementations.
- ViewModels and scrapers inject services via `init` parameters with defaults.
- ViewModels are `@EnvironmentObject` in the view hierarchy.
- Singletons only for shared cache/state where truly needed. Prefer injected instances.
- Example:
  ```swift
  final class DataFetcher {
      private let htmlFetcher: HTMLFetching
      init(htmlFetcher: HTMLFetching = HTMLFetcher()) {
          self.htmlFetcher = htmlFetcher
      }
  }
  ```

### 5. Swift Concurrency
- `@MainActor` on all ViewModels and `ObservableObject` stores.
- `nonisolated` on all fetcher/scraper/AI methods (work off MainActor).
- `actor` types for shared mutable state with thread safety (rate limiters, caches).
- Use `.task {}` not `.onAppear { Task {} }` — structured concurrency, auto-cancels.
- No orphaned `Task {}` blocks. Store task references if cancellation is needed.

### 6. No Force-Unwraps
- `guard let` instead of `first!` on `FileManager.urls` and similar platform APIs.
- No `!` anywhere. Use `guard let`, nil-coalescing, or `if let`.
- Optional `URL` types for paths, `guard let` before use.

### 7. Expensive Objects Cached
- `DateFormatter` — create once as `static let`, never inline in computed properties.
- `NSRegularExpression` — precompile, never build from string literal per call.
- `JSONEncoder`/`JSONDecoder` — reuse with stored instances (they're thread-safe).

### 8. Debounced Persistence + Termination Observer
- Use `Combine` debounce (0.5s) for saving user data to disk.
- Always observe `NSApplication.willTerminateNotification` and call `persistNow()`.
- No data loss on force-quit.

### 9. Security — API Key Management
- **Never** store API keys in UserDefaults plaintext.
- Use `Keychain` for secrets (`apiKey`). UserDefaults only for non-sensitive config (base URL, model, limits).
- Env var fallback is acceptable for CLI/CI — read from `ProcessInfo` as secondary source.
- Sandbox must have outgoing network enabled, incoming disabled.
- Settings view: use `SecureField` for API key input, add "Show key" toggle.
- Rate limit AI/API calls to prevent accidental token burn.

```swift
import Security

struct Keychain {
    static func save(key: String, value: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecValueData as String: data,
        ]
        SecItemDelete(query as CFDictionary)  // overwrite existing
        SecItemAdd(query as CFDictionary, nil)
    }

    static func load(key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func delete(key: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
```

### 10. Testing with Dependency Injection
- DI makes every component testable: inject mock `HTMLFetching`, mock `AIService`.
- Test ViewModel logic in isolation — no real network calls.
- Test scrapers with fixture HTML files — no live HTTP required.
- Test error paths: inject a mock that throws, verify `errorMessage` is set.
- Test edge cases: empty HTML, missing selectors, network timeout, rate limit exceeded.

```swift
import XCTest
@testable import MyApp

final class MockFetcher: HTMLFetching {
    var htmlToReturn: String = ""
    var errorToThrow: MyAppError? = nil

    func fetch(urlString: String) async throws -> String {
        if let error = errorToThrow { throw error }
        return htmlToReturn
    }
    func fetchViaJina(urlString: String) async throws -> String {
        try await fetch(urlString: urlString)
    }
}

final class AppViewModelTests: XCTestCase {
    func testRefreshPopulatesGroups() async {
        let mock = MockFetcher()
        mock.htmlToReturn = "<html><body>...</body></html>"
        let scraper = DataFetcher(htmlFetcher: mock)
        let vm = AppViewModel(fetcher: scraper)

        await vm.refresh()

        XCTAssertFalse(vm.isLoading)
        XCTAssertNotNil(vm.lastUpdated)
    }

    func testRefreshFailsGracefully() async {
        let mock = MockFetcher()
        mock.errorToThrow = .networkFailure("No connection")
        let scraper = DataFetcher(htmlFetcher: mock)
        let vm = AppViewModel(fetcher: scraper)

        await vm.refresh()

        XCTAssertFalse(vm.isLoading)
        // Errors embedded in DataGroup.error, not thrown
    }
}
```

**Testing anti-patterns to avoid:**
- Don't test implementation details — test observable behavior (published state, error message).
- Don't create order-dependent tests — each test independently runnable.
- Don't skip error-path testing — every `catch` must have a test.
- Don't use production URLs/data in tests — fixtures only.

### 11. Scroll Performance
- Use `VStack` (not `LazyVStack`) for <20 items — avoids lazy container overhead.
- Add `.drawingGroup()` to heavy card views — rasterizes shadow + background into one draw call.
- Avoid `NSColor` bridging in view bodies — use `Color(nsColor:)` or pre-computed colors.
- SF Symbols at `.imageScale(.small)` for minimal render cost.

---

## Code Review Checklist (Menu Bar App PRs)

When reviewing PRs for this app type, verify:

**Architecture:**
- [ ] No `URLSession` or networking code in views
- [ ] All services injectable via init (protocol-based)
- [ ] One error enum, not per-file
- [ ] Configuration constants in `Configuration.swift`, not inline

**Concurrency:**
- [ ] `nonisolated` on all network/CPU methods
- [ ] `@MainActor` on ViewModels and stores
- [ ] `.task {}` not `.onAppear { Task {} }`
- [ ] No orphaned `Task {}` blocks

**Code quality:**
- [ ] Zero force-unwraps (`!`)
- [ ] `DateFormatter` cached as `static let`
- [ ] `guard let` for optional URLs/file paths
- [ ] No `print()` for errors — propagate or log with context

**Security:**
- [ ] API key in Keychain or env var, never UserDefaults plaintext
- [ ] Sandbox: outgoing connections only
- [ ] Rate limit on API calls

**Testing:**
- [ ] ViewModel has mock-able init (receives protocols)
- [ ] Scrapers tested with fixture HTML, not live URLs
- [ ] Error paths covered (network failure, parse failure, empty response)
- [ ] Deleted restaurant does not crash detail view

---

## Boilerplate: `Configuration.swift`

```swift
import Foundation

/// All magic strings, numbers, and defaults. No raw values scattered.
enum Configuration {

    enum Network {
        static let userAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " +
            "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.4 Safari/605.1.15"
        static let acceptHeader         = "text/html,application/xhtml+xml"
        static let acceptLanguageHeader = "sk-SK,sk;q=0.9,en;q=0.8"
        static let cacheControlHeader   = "no-cache"
        static let jsonContentType      = "application/json"
        static let timeout: TimeInterval     = 15
        static let aiTimeout: TimeInterval   = 60
    }

    enum UI {
        static let menuBarIcon      = "YOUR_SF_SYMBOL"
        static let settingsWindowID = "settings"
        static let windowWidth: CGFloat  = 340
        static let windowHeight: CGFloat = 480
        // Put ALL SF Symbol names here, not as string literals in views
    }

    enum System {
        static let appSupportFolder = "MyApp"
        static let cacheFileName    = "cache.json"
        static let storeFileName    = "user_data.json"
        static let dateFormat       = "yyyy-MM-dd"
    }
}
```

---

## Boilerplate: `MyAppError.swift`

```swift
import Foundation

/// One error enum for the entire app. Conforms to LocalizedError.
enum MyAppError: LocalizedError, Sendable {
    case networkFailure(String)
    case httpFailure(Int, String)
    case parseFailure(String)
    case emptyResponse
    case menuNotFound(String)
    case missingConfig(String)
    case cacheLoadFailed(String)
    case cacheWriteFailed(String)
    case storeDecodeFailed(String)

    var errorDescription: String? {
        switch self {
        case .networkFailure(let m):  return "Network error: \(m)"
        case .httpFailure(let c, let m): return "HTTP \(c): \(m)"
        case .parseFailure(let m):    return "Parse error: \(m)"
        case .emptyResponse:          return "Empty response."
        case .menuNotFound(let m):    return m
        case .missingConfig(let m):   return "Config error: \(m)"
        case .cacheLoadFailed(let p): return "Failed to load cache: \(p)"
        case .cacheWriteFailed(let p): return "Failed to save cache: \(p)"
        case .storeDecodeFailed(let p): return "Failed to decode: \(p)"
        }
    }
}
```

---

## Boilerplate: `HTMLFetching.swift`

```swift
import Foundation

protocol HTMLFetching: Sendable {
    func fetch(urlString: String) async throws -> String
    func fetchViaJina(urlString: String) async throws -> String  // optional
}

/// Single source for all HTTP requests. App-wide User-Agent, headers, encoding fallback.
final class HTMLFetcher: HTMLFetching {

    private let timeout: TimeInterval

    init(timeout: TimeInterval = Configuration.Network.timeout) {
        self.timeout = timeout
    }

    nonisolated func fetch(urlString: String) async throws -> String {
        guard let url = URL(string: urlString) else {
            throw MyAppError.parseFailure("Invalid URL: \(urlString)")
        }
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue(Configuration.Network.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Configuration.Network.acceptHeader, forHTTPHeaderField: "Accept")
        request.setValue(Configuration.Network.acceptLanguageHeader, forHTTPHeaderField: "Accept-Language")
        request.setValue(Configuration.Network.cacheControlHeader, forHTTPHeaderField: "Cache-Control")

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            if let html = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1) {
                return html
            }
            throw MyAppError.parseFailure("Could not decode response from \(urlString)")
        } catch let e as MyAppError {
            throw e
        } catch {
            throw MyAppError.networkFailure(error.localizedDescription)
        }
    }

    nonisolated func fetchViaJina(urlString: String) async throws -> String {
        let jinaURL = "https://r.jina.ai/" + urlString
        guard let url = URL(string: jinaURL) else {
            throw MyAppError.parseFailure("Invalid Jina URL: \(jinaURL)")
        }
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(Configuration.Network.userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue(Configuration.Network.acceptHeader, forHTTPHeaderField: "Accept")

        do {
            let (data, _) = try await URLSession.shared.data(for: request)
            if let html = String(data: data, encoding: .utf8)
                ?? String(data: data, encoding: .isoLatin1) {
                return html
            }
            throw MyAppError.parseFailure("Could not decode Jina response")
        } catch let e as MyAppError {
            throw e
        } catch {
            throw MyAppError.networkFailure(error.localizedDescription)
        }
    }
}
```

---

## Boilerplate: `Models.swift`

```swift
import Foundation

// All model structs must be Sendable + nonisolated init.
// SWIFT_DEFAULT_ACTOR_ISOLATION=MainActor requires this for non-main-actor usage.

struct DataItem: Codable, Identifiable, Sendable {
    var id: UUID = UUID()
    let name: String
    let value: String?
    let isSpecial: Bool

    enum CodingKeys: String, CodingKey { case name, value, isSpecial }

    nonisolated init(name: String, value: String? = nil, isSpecial: Bool = false) {
        self.id = UUID()
        self.name = name
        self.value = value
        self.isSpecial = isSpecial
    }
}

struct DataGroup: Codable, Identifiable, Sendable {
    var id: UUID = UUID()
    let sourceName: String
    let zone: String
    let url: String
    let items: [DataItem]
    let error: String?
    let accentColorHex: String?
    var displayOrder: Int

    enum CodingKeys: String, CodingKey {
        case sourceName, zone, url, items, error, accentColorHex, displayOrder
    }

    nonisolated init(
        sourceName: String,
        zone: String,
        url: String,
        items: [DataItem] = [],
        error: String? = nil,
        accentColorHex: String? = nil,
        displayOrder: Int = 0
    ) {
        self.id = UUID()
        self.sourceName = sourceName
        self.zone = zone
        self.url = url
        self.items = items
        self.error = error
        self.accentColorHex = accentColorHex
        self.displayOrder = displayOrder
    }

    var hasError: Bool { error != nil }
}

struct CachedData: Codable {
    let date: String      // "yyyy-MM-dd" — staleness check
    let savedAt: Date?    // full timestamp (ISO 8601) — display time
    let groups: [DataGroup]
}
```

---

## Boilerplate: `LocalCacheManager.swift`

```swift
import Foundation

final class LocalCacheManager: @unchecked Sendable {

    static let shared = LocalCacheManager()
    private init() {}

    private var cacheDirectory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent(Configuration.System.appSupportFolder, isDirectory: true)
    }

    private var cacheFileURL: URL? {
        cacheDirectory?.appendingPathComponent(Configuration.System.cacheFileName)
    }

    private static let dateFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = Configuration.System.dateFormat
        return fmt
    }()

    var todayString: String { Self.dateFormatter.string(from: Date()) }

    /// Load from disk. Returns nil if no cache or decode failure.
    func load() -> CachedData? {
        guard let file = cacheFileURL,
              FileManager.default.fileExists(atPath: file.path) else { return nil }
        do {
            let data = try Data(contentsOf: file)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            return try decoder.decode(CachedData.self, from: data)
        } catch {
            print(MyAppError.cacheLoadFailed(error.localizedDescription).errorDescription ?? "")
            return nil
        }
    }

    func save(groups: [DataGroup]) {
        guard let dir = cacheDirectory, let file = cacheFileURL else {
            print(MyAppError.cacheWriteFailed("Directory unavailable").errorDescription ?? "")
            return
        }
        let payload = CachedData(date: todayString, savedAt: Date(), groups: groups)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(payload)
            try data.write(to: file, options: .atomic)
        } catch {
            print(MyAppError.cacheWriteFailed(error.localizedDescription).errorDescription ?? "")
        }
    }

    func clear() {
        guard let file = cacheFileURL else { return }
        try? FileManager.default.removeItem(at: file)
    }
}
```

---

## Boilerplate: `UserStore.swift`

```swift
import Foundation
import Combine
import SwiftUI

@MainActor
final class UserStore: ObservableObject {

    @Published var items: [UserItem] = []

    let didUpdate = PassthroughSubject<UUID, Never>()
    let didChange = PassthroughSubject<Void, Never>()

    private let dirtySubject = PassthroughSubject<Void, Never>()
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Init

    init() {
        load()
        setupDebouncedSave()
        observeTermination()
    }

    private func setupDebouncedSave() {
        dirtySubject
            .debounce(for: .seconds(0.5), scheduler: RunLoop.main)
            .sink { [weak self] in self?.persistNow() }
            .store(in: &cancellables)
    }

    private func observeTermination() {
        NotificationCenter.default
            .publisher(for: NSApplication.willTerminateNotification)
            .sink { [weak self] _ in self?.persistNow() }
            .store(in: &cancellables)
    }

    func markDirty() { dirtySubject.send() }

    // MARK: - Load / Save

    private var storeDirectory: URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent(Configuration.System.appSupportFolder, isDirectory: true)
    }

    private var storeFileURL: URL? {
        storeDirectory?.appendingPathComponent(Configuration.System.storeFileName)
    }

    private func load() {
        guard let file = storeFileURL,
              FileManager.default.fileExists(atPath: file.path),
              let data = try? Data(contentsOf: file) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        do {
            items = try decoder.decode([UserItem].self, from: data)
        } catch {
            print(MyAppError.storeDecodeFailed(error.localizedDescription).errorDescription ?? "")
        }
    }

    func persistNow() {
        guard let dir = storeDirectory, let file = storeFileURL else { return }
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(items)
            try data.write(to: file, options: .atomic)
        } catch {
            print("Store save error: \(error)")
        }
    }

    // MARK: - CRUD

    func add(_ item: UserItem) {
        items.append(item)
        markDirty()
        didChange.send()
    }

    func update(_ item: UserItem) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx] = item
        markDirty()
        didChange.send()
    }

    func delete(_ item: UserItem) {
        items.removeAll { $0.id == item.id }
        markDirty()
        didChange.send()
    }

    func move(fromOffsets src: IndexSet, toOffset dst: Int) {
        items.move(fromOffsets: src, toOffset: dst)
        markDirty()
        didChange.send()
    }

    func clearAll() {
        items.removeAll()
        if let file = storeFileURL { try? FileManager.default.removeItem(at: file) }
        didChange.send()
    }
}
```

---

## Boilerplate: `DataFetcher.swift`

```swift
import Foundation
import SwiftSoup

final class DataFetcher: @unchecked Sendable {

    static let shared = DataFetcher()

    private let htmlFetcher: HTMLFetching

    init(htmlFetcher: HTMLFetching = HTMLFetcher()) {
        self.htmlFetcher = htmlFetcher
    }

    nonisolated func fetchAll() async -> [DataGroup] {
        async let s1 = fetchSource1()
        async let s2 = fetchSource2()
        return await [s1, s2]
    }

    // Each source scraper embeds errors in DataGroup.error — never throws
    nonisolated private func fetchSource1() async -> DataGroup {
        let config = SourceConfig.all[0]
        do {
            let html = try await htmlFetcher.fetch(urlString: config.url)
            let doc = try SwiftSoup.parse(html)

            // Parse with selectors
            var items: [DataItem] = []
            for el in try doc.select("div.item") {
                let name = try el.select("h3").text()
                let val  = try el.select("span.price").text()
                items.append(DataItem(name: name, value: val.isEmpty ? nil : val))
            }

            guard !items.isEmpty else {
                return DataGroup(sourceName: config.name, zone: config.zone, url: config.url,
                                 error: "No data found.")
            }
            return DataGroup(sourceName: config.name, zone: config.zone, url: config.url,
                             items: items)

        } catch let e as MyAppError {
            return DataGroup(sourceName: config.name, zone: config.zone, url: config.url,
                             error: e.errorDescription ?? "Unknown error.")
        } catch {
            return DataGroup(sourceName: config.name, zone: config.zone, url: config.url,
                             error: "Network error: \(error.localizedDescription)")
        }
    }

    nonisolated private func fetchSource2() async -> DataGroup {
        // Same pattern as fetchSource1
        DataGroup(sourceName: SourceConfig.all[1].name, zone: "", url: "",
                  error: "Not implemented.")
    }
}
```

---

## Boilerplate: `AppViewModel.swift`

```swift
import SwiftUI
import Combine

@MainActor
final class AppViewModel: ObservableObject {

    @Published var groups: [DataGroup] = []
    @Published var isLoading = false
    @Published var lastUpdated: Date? = nil
    @Published var errorMessage: String? = nil

    private let cache  = LocalCacheManager.shared
    private let fetcher = DataFetcher.shared
    private var userStore: UserStore?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Store injection

    func attach(store: UserStore) {
        self.userStore = store
        store.didChange
            .sink { [weak self] in self?.syncWithStore() }
            .store(in: &cancellables)
    }

    // MARK: - Appear / Refresh

    func onAppear() async {
        let needsRefresh = loadFromCache()
        if needsRefresh { await refresh() }
    }

    func refresh() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil

        let results = await fetcher.fetchAll()
        groups = results
        lastUpdated = Date()
        cache.save(groups: results)
        isLoading = false
    }

    func reset() {
        groups = []
        lastUpdated = nil
        isLoading = false
        errorMessage = nil
        cache.clear()
    }

    // MARK: - Cache

    @discardableResult
    private func loadFromCache() -> Bool {
        guard let cached = cache.load() else { return true }
        groups = cached.groups
        lastUpdated = cached.savedAt ?? Date()
        return cached.date != cache.todayString
    }

    // MARK: - Sync with store

    private func syncWithStore() {
        guard let store = userStore else { return }
        let userURLs = Set(store.items.map(\.url))
        var updated: [DataGroup] = []
        for group in groups {
            if userURLs.contains(group.url) || group.displayOrder < 0 {
                updated.append(group)
            }
        }
        groups = updated
        cache.save(groups: updated)
    }

    // MARK: - Computed

    private static let timeFormatter: DateFormatter = {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt
    }()

    var lastUpdatedLabel: String {
        guard let date = lastUpdated else { return "Never" }
        if Calendar.current.isDateInToday(date) {
            return "Today \(Self.timeFormatter.string(from: date))"
        }
        return date.formatted()
    }
}
```

---

## Boilerplate: `ContentView.swift`

```swift
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var vm: AppViewModel
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(spacing: 0) {
            HeaderView()
            Divider()
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(vm.groups) { group in
                        GroupCardView(group: group)
                    }
                }
                .padding(12)
            }
            Divider()
            FooterView(openWindow: openWindow)
        }
        .frame(width: Configuration.UI.windowWidth, height: Configuration.UI.windowHeight)
        .background(.background)
        .task { await vm.onAppear() }
    }
}

// MARK: - Sub-views (private, same file if <100 lines each)

private struct HeaderView: View {
    @EnvironmentObject private var vm: AppViewModel
    var body: some View {
        HStack {
            Image(systemName: Configuration.UI.menuBarIcon).foregroundStyle(.secondary)
            Text("MyApp").font(.headline)
            Spacer()
            if vm.isLoading { ProgressView().controlSize(.small) }
            else {
                Button { Task { await vm.refresh() } } label: {
                    Image(systemName: "arrow.clockwise")
                }.buttonStyle(.borderless)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }
}

private struct FooterView: View {
    @EnvironmentObject private var vm: AppViewModel
    let openWindow: OpenWindowAction
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "clock").foregroundStyle(.tertiary).imageScale(.small)
            Text(vm.lastUpdatedLabel).font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button {
                NSApplication.shared.activate(ignoringOtherApps: true)
                openWindow(id: Configuration.UI.settingsWindowID)
            } label: {
                Image(systemName: "gearshape").imageScale(.medium)
            }
            .buttonStyle(.borderless)
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
    }
}

struct GroupCardView: View {
    let group: DataGroup
    private var accentColor: Color {
        if let hex = group.accentColorHex { return Color(hex: hex) }
        return .accentColor
    }

    var body: some View {
        HStack(spacing: 0) {
            RoundedRectangle(cornerRadius: 2)
                .fill(accentColor).frame(width: 4).padding(.vertical, 10)
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(group.sourceName).font(.system(size: 12, weight: .semibold))
                    Spacer()
                }.padding(.horizontal, 10).padding(.top, 10).padding(.bottom, 6)
                Divider().padding(.horizontal, 6)
                if group.hasError {
                    ErrorRow(message: group.error ?? "Error")
                } else {
                    ForEach(group.items) { item in
                        HStack {
                            Text(item.name).font(.system(size: 12))
                            Spacer()
                            if let v = item.value {
                                Text(v).font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        }.padding(.horizontal, 10).padding(.vertical, 7)
                    }
                    .padding(.bottom, 6)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 10)
            .fill(Color(nsColor: .controlBackgroundColor))
            .shadow(color: .black.opacity(0.06), radius: 2, x: 0, y: 1))
        .drawingGroup() // rasterize for smooth scrolling
    }
}

private struct ErrorRow: View {
    let message: String
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
            Text(message).font(.system(size: 11)).foregroundStyle(.secondary)
        }.padding(10)
    }
}
```

---

## `App.swift` with Settings Window

```swift
import SwiftUI

@main
struct MyAppApp: App {
    @StateObject private var viewModel = AppViewModel()
    @StateObject private var userStore  = UserStore()

    var body: some Scene {
        MenuBarExtra("MyApp", systemImage: Configuration.UI.menuBarIcon) {
            ContentView()
                .environmentObject(viewModel)
                .environmentObject(userStore)
                .task { viewModel.attach(store: userStore) }
        }
        .menuBarExtraStyle(.window)

        Window("Settings", id: Configuration.UI.settingsWindowID) {
            SettingsView()
                .environmentObject(viewModel)
                .environmentObject(userStore)
        }
        .defaultSize(width: 700, height: 500)
    }
}
```

---

## Rules Checklist (Before Writing Code)

- [ ] No force-unwrap (`!`) anywhere — `guard let` + nil-coalescing only
- [ ] One error enum (`MyAppError: LocalizedError, Sendable`)
- [ ] `HTMLFetching` protocol — only one `fetchHTML` implementation app-wide
- [ ] `Configuration.swift` — no magic strings in views, fetchers, or models
- [ ] All model structs: `Sendable` + `nonisolated init`
- [ ] All fetcher/AI methods: `nonisolated`
- [ ] No `catch { print(error) }` — propagate via `MyAppError` or show in UI
- [ ] `DateFormatter` cached as `static let`, not created per call
- [ ] ViewModels: `@MainActor`, services injected via init, `@Published` for state
- [ ] No business logic in `View.body` or views — delegate to ViewModel/services
- [ ] `.task {}` not `.onAppear { Task {} }`
- [ ] Debounced persistence (0.5s) + `willTerminate` observer
- [ ] Views < 200 lines; extract sub-views into `private struct`s
- [ ] `CachedData` includes `savedAt: Date?` (ISO 8601) for accurate timestamps
- [ ] Custom `Codable` decoder for models with added fields — use `decodeIfPresent` for backward compatibility
- [ ] API keys in Keychain, not UserDefaults plaintext
- [ ] ViewModels + scrapers constructable with mock dependencies for testing
- [ ] Error paths covered: network fail, parse fail, empty response, rate limit exceeded

Base directory for this skill: /Users/michalurban/.config/opencode/skills/swift-menubar-app
Relative paths in this skill (e.g., scripts/, reference/) are relative to this base directory.
