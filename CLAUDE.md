# Repository Guidelines

## Project Structure & Module Organization

This repository is a Swift Package Manager package named `Entitlements`.

- `Package.swift` declares Swift tools version 6.2, iOS 26, and macOS 26.
- `Sources/Entitlements/` contains the core StoreKit entitlement model and `EntitlementAuthority`.
- `Sources/EntitlementsUI/` contains SwiftUI-facing helpers, property wrappers, and purchase UI extensions.
- `Sources/EntitlementsUI/Resources/Localizable.xcstrings` stores localized UI strings for the `EntitlementsUI` target.
- There is no `Tests/` directory yet. Add tests under `Tests/EntitlementsTests/` or `Tests/EntitlementsUITests/` as coverage is introduced.

## Build, Test, and Development Commands

Run commands from the package root.

```sh
swift package resolve
```

Resolves the `swift-async-result` dependency.

```sh
swift build
```

Builds both library targets and catches compiler, availability, and concurrency diagnostics.

```sh
swift test
```

Runs package tests once test targets exist. Keep this command green before opening a pull request.

## Coding Style & Naming Conventions

Use Swift 6 style with four-space indentation. Prefer value types, explicit access control, and APIs that make invalid states difficult to represent. Public APIs should read naturally at the call site, for example `has(anyOf:)`, `isEntitled(to:)`, and `product(for:)`.

Keep source files focused on one primary type or a narrow extension group. Preserve the existing copyright header in new Swift files. Use `@MainActor`, `Sendable`, and `@inlinable` deliberately where they express the API contract.

## Testing Guidelines

Use Swift Testing for new tests. Name test files after the behavior under test, such as `EntitlementAuthorityTests.swift`. Prefer behavioral test names that describe the expected outcome. Cover entitlement resolution, product lookup, transaction handling, and UI resolver behavior when changing those areas.

## Commit & Pull Request Guidelines

The current Git history uses concise, imperative commit messages, for example `Create Entitlements package`. Match that style and write in the project owner’s voice.

Pull requests should include a short description of the change, relevant issue links, and test results such as `swift build` or `swift test`. Include screenshots only for visible SwiftUI behavior changes.

## Agent-Specific Instructions

Keep edits narrowly scoped and consistent with the package’s existing patterns. Do not introduce new dependencies unless the package manifest needs them for a concrete feature.
