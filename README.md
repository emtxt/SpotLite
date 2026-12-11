# SpotLite

SpotLite is a keyboard launcher for macOS Golden Gate 27. Press your chosen activation shortcut to see the last five apps opened through SpotLite. With an empty search field and no app selected, press **Return** to switch between recent apps and all installed apps. Type an app name to see ranked matches. Use the arrow keys and **Return** to open an app in any list, or click it directly. **Escape** dismisses the panel. **⌘Q** quits SpotLite while the panel is open.

Search accepts partial names, initials such as `vsc` for Visual Studio Code, and small typos such as `safrai` for Safari. SpotLite looks in the system, shared, and per-user Applications folders, including their subfolders, and includes Finder.

While Recents is visible, **⌘1** through **⌘5** open the corresponding app from left to right.

On first launch, the welcome screen includes a guide and lets you choose an activation shortcut before opening the launcher. Type `?` in the launcher to see the guide again.

## Install with Homebrew

SpotLite requires an Apple silicon Mac with macOS 27 or later.

```sh
brew install --cask emtxt/tap/spotlite
```

The release is ad hoc signed and unnotarized. Open SpotLite from Applications. If macOS blocks it, open **System Settings → Privacy & Security** and choose **Open Anyway** if you trust the release. [Apple’s instructions for approving an app](https://support.apple.com/en-us/102445)

## Calculator

Start a query with `=` to see the result as you type. Try `=2 + 3 * 4`, `=sqrt(81)`, or `=2^8`. Press **Return** to copy the result to the clipboard and close the launcher.

Type `=` by itself to see all available functions. Use `ln(x)` for the natural logarithm or `log(x, base)` for a logarithm with a specified base. For example, `=log(100, 10)` returns `2`.

## Unit conversion

Start a query with `~` and enter a value, a source unit, and a destination unit, as in `~451 f to c`, `~5 km to mi`, or `~150 lb to kg`. Press **Return** to copy the number and destination unit to the clipboard and close the launcher.

- Temperature supports `c`, `f`, and `k`. You can also type `°C` and `°F`.
- Distance supports `mm`, `cm`, `m`, `km`, `in`, `ft`, `yd`, and `mi`.
- Weight supports `mg`, `g`, `kg`, `oz`, and `lb` (or `lbs`).

## Currency conversion

Use the same syntax with currency codes, as in `~100 usd to eur`. After the query settles, SpotLite requests that pair from [Frankfurter](https://frankfurter.dev/) and calculates the amount locally. The footer shows the reference rate date and credits Frankfurter. Press **Return** to copy the converted amount and currency code and close the launcher.

SpotLite reuses successful rates for later lookups for up to an hour while the process is running. Unit conversions work offline.

## Dictionary

Start a query with `>` to look up a word or phrase, such as `>serendipity`. SpotLite groups matching entries by enabled dictionary and selects the first entry. Use **↑** and **↓** to change the selection. **Return** copies the selected entry, **Shift+Return** copies all matching entries, and **⌘Return** opens the selected entry in Dictionary. These actions close the launcher. For translations, enable the relevant bilingual dictionary in **Dictionary → Settings** and let it finish downloading.

SpotLite uses available entry markup to style headwords, pronunciation, senses, examples, and translations. Entries without usable markup appear in plain text. Both copy shortcuts put plain text on the clipboard.

SpotLite uses undocumented macOS Dictionary Services functions to enumerate sources and read markup. If source enumeration is unavailable, it displays the first match from the public API.

## Activation shortcut

Press **⌘,** while the launcher is open, click **Change…**, and press your new shortcut. If the combination is unavailable, SpotLite keeps the current shortcut. If the saved shortcut is blocked at startup, SpotLite opens Settings so you can select a different combination or retry.

To use **⌘Space** with SpotLite, you may need to free it up first. In **System Settings → Keyboard → Keyboard Shortcuts → Spotlight**, uncheck **Show Spotlight search**. Return to SpotLite Settings and click **Retry Saved Shortcut** if the saved shortcut was blocked.

## Build and run

Use Xcode 27.2 for the macOS 27.2 SDK. The app builds with Xcode’s bundled compiler and was verified with Swift 6.4.3.

```sh
./scripts/build.sh
open .build/bundles/debug/SpotLite.app
```

The build script compiles the debug configuration once, runs the unit tests, and packages the resulting executable in an ad hoc signed macOS app bundle. SpotLite registers your chosen activation shortcut for as long as the app is running.

SpotLite builds with App Sandbox enabled by default. It discovers apps in `/Applications`, the system Applications folders, and `~/Applications`. A read-only sandbox entitlement covers `~/Applications` so discovery works automatically. Currency conversion uses outgoing network access. For an unsandboxed diagnostic build, run `SPOTLITE_APP_SANDBOX=0 ./scripts/build.sh`.

## Install in Applications

```sh
./scripts/deploy.sh
```

The deploy script builds the release configuration without running tests, then replaces `~/Applications/SpotLite.app` with that build. If SpotLite was running, the script stops it after installation and opens the new copy once the old process has exited.

To clear SpotLite’s saved settings during deployment, run `./scripts/deploy.sh --reset-settings`. This clears the activation shortcut, recent apps, and welcome-screen state. The welcome screen appears the next time SpotLite opens.

## Unit tests

```sh
swift test --disable-xctest
```

The Swift Testing suite covers fuzzy ranking, app discovery, and shortcut preference recovery. Set `SWIFT=/path/to/swift` in the environment to use another Swift installation with either script.

## App icon

Run `swift scripts/draw-icon.swift` to redraw and regenerate `Resources/SpotLite.icns`. The build script copies the icon into the app bundle.
