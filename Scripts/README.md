# Scripts

The scripts need Node.js with `npm` and Python 3. Run them from anywhere.

SwiftDuet's tool, `sd-cli`, doesn't need installing: the scripts run it with `swift run sd-cli`, which is always the version of SwiftDuet that the package uses. SwiftPM builds it the first time, and again when SwiftDuet is updated.

| Script | What it does and when to use it |
|---|---|
| `BuildFrontend.py` | Compiles the frontend: generates the TypeScript of the windows with `sd-cli generate`, installs the dependencies if they're missing, and builds the pages with Vite from `FrontendSource` into `Sources/DuetPaint/Frontend`. Use it after changing the frontend, and before building the application, which needs the pages. |
| `Run.py` | Runs `BuildFrontend.py`, and then the debug build, which has no bundle. Use it to try the application. |
| `Gen.py` | Runs `sd-cli generate` once, which generates the TypeScript of the windows from their Swift declarations. Use it after changing them, when `HotGen.py` isn't running. |
| `HotGen.py` | Runs `sd-cli generate` with its watch option, which generates the TypeScript again whenever the windows' Swift declarations change. Leave it running while you edit them. |
| `Distribute.py [profile]` | Runs `BuildFrontend.py`, and then `sd-cli bundle` on this project, into `Distributables`. Without a profile, it asks which one to use, among those of `Distribute.yaml` that this machine can build, because Swift doesn't cross-compile. |
| `GenerateFont.swift` | Draws IBM Plex Mono into the bitmap font's table: `swift Scripts/GenerateFont.swift > Sources/DuetPaint/Model/BitmapFontData.swift`. Use it only to change the font; the font must be installed. |
