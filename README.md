# DuetPaint

DuetPaint is a sample application of [SwiftDuet](https://github.com/SwiftDuet/SwiftDuet): a bitmap paint program. Each document has a window of its own, and the tools, the colours and the stroke each have a single window that changes what every document uses. The pages are in React and TypeScript, compiled with Vite.

It depends on SwiftDuet with the `ApplePrivateAPIs` trait, which lets the Stroke window be transparent on macOS, so it can't go to the App Store.

## Structure

```text
README.md
Package.swift
Distribute.yaml                  the profiles of sd-cli bundle, for macOS, Windows and Linux
Artwork/Icon/Icon.png            the application's icon
Artwork/Document/                the icons of its documents
Distributables/                  where sd-cli bundle puts what it makes (not committed)
.github/workflows/RunBundler.yml CI: makes the distributables of the Windows, Linux and LinuxFlatpak profiles
Documentation/
FrontendSource/                  the frontend's project: React, TypeScript and Vite
Sources/DuetPaint/               the application
Sources/DuetPaint/Frontend/      what Vite compiles from FrontendSource, which the application uses by bundle (not committed)
Sources/SDBundlerMailbox/        receives the identity that sd-cli bundle writes in AppIdentity.swift
Tests/DuetPaintTests/
Scripts/                         see Scripts/README.md
```

Compile the frontend with `Scripts/BuildFrontend.py` before building the application: the repository doesn't have the compiled pages.

The `Mac` profile is signed with a Developer ID certificate, notarised and put in a disk image on the maintainer's Mac rather than by the CI. It reads two environment variables: `DEVELOPER_ID_APPLICATION`, the certificate's name in the keychain, such as `Developer ID Application: Name (TEAMID)`, and `NOTARYTOOL_PROFILE`, the profile made with `xcrun notarytool store-credentials`. The `MacInternal` profile, from which `Mac` inherits, makes only the application bundle, with the ad-hoc signature that the linker gives it, which runs on the Mac it was made on, and reads no environment variable.

The `Windows` profile makes two zips, one for x86_64 and one for ARM64, on a PC of either architecture. The PC needs Visual Studio's MSVC build tools for both.

The `Linux` profile makes a folder, and `LinuxFlatpak`, which inherits from it, a Flatpak, `DuetPaint.flatpak`, for the architecture of the computer that makes it. The Flatpak needs `flatpak`, `flatpak-builder`, and GNOME's runtime with its SDK: `flatpak install flathub org.gnome.Platform//51 org.gnome.Sdk//51`.

The organisation follows SwiftDuet's [model project organisation](https://github.com/SwiftDuet/CreateAppAssistant/blob/main/Documentation/ModelProjectOrganization.md).
