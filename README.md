# DuetPaint

DuetPaint is a sample application of [SwiftDuet](https://github.com/SwiftDuet/SwiftDuet): a bitmap paint program. Each document has a window of its own, and the tools, the colours and the stroke each have a single window that changes what every document uses. The pages are in React and TypeScript, compiled with Vite.

It depends on SwiftDuet with the `ApplePrivateAPIs` trait, which lets the Stroke window be transparent on macOS, so it can't go to the App Store.

## Structure

```text
README.md
Package.swift
Distribute.yaml                  the profiles of sd-cli bundle, for macOS, Windows and Linux
Artwork/Icon/Icon.png            the application's icon
Distributables/                  where sd-cli bundle puts what it makes (not committed)
.github/workflows/Distribute.yml CI: makes the distributables of the Mac, Windows and Linux profiles, as zips
Documentation/
FrontendSource/                  the frontend's project: React, TypeScript and Vite
Sources/DuetPaint/               the application
Sources/DuetPaint/Frontend/      what Vite compiles from FrontendSource, which the application uses by bundle (not committed)
Sources/SDBundlerMailbox/        receives the identity that sd-cli bundle writes in AppIdentity.swift
Tests/DuetPaintTests/
Scripts/                         see Scripts/README.md
```

Compile the frontend with `Scripts/BuildFrontend.py` before building the application: the repository doesn't have the compiled pages.

The organisation follows SwiftDuet's [model project organisation](https://github.com/SwiftDuet/CreateAppAssistant/blob/main/Documentation/ModelProjectOrganization.md).
