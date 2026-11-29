# Unnamed Manager

A keyboard manager for macOS that lives in the menu bar. It grew out of [Unnamed Launcher](https://github.com/juyanith/unnamed-launcher). Press a leader chord such as Hyper+Space, then one key per menu level, to open apps, files and URLs, run commands, send shortcuts to the app in front, manage windows, or switch Spaces.

If you finish the sequence quickly, nothing appears on screen. If you pause, a small HUD shows where you are and which keys come next. The app in front never loses focus.

> [!WARNING]
> **Work in progress.** Unnamed Manager is still being built. Features can change or break between releases, and the config format can change too. It reads every key you press and can move, and type into, other apps' windows. If you choose to use it, you do so at your own risk: it comes as is, with no warranty of any kind (see the [license](LICENSE)).

## Features

- **Leader chords and menus.** Bindings form a tree with as many levels as you need. Back (Backspace) goes up a level and Cancel (Escape) ends the sequence. You can have as many leaders as you like.
- **Direct bindings.** A chord such as Hyper+T can run an action on its own, with no menu and no HUD.
- **Actions:**
  - **Use Application** focuses an app, starts it, or does whichever fits (the default). Focusing returns to the app's last focused window.
  - **Open** opens a file, folder or URL.
  - **Run Command** runs a process directly, with no shell.
  - **Send Shortcut** sends key chords to the app in front.
  - **Context Aware** picks a different action depending on which app is in front.
  - **Do Nothing.**
  - **Show Help** opens the Help window. The starter config puts it on Hyper+H.
  - **Window actions:** Place, Move, Resize, Fill, Minimize, Arrange, Focus and Swap Window, from the keyboard. Focus and Swap go by direction, in order, by number, or back to the window used before.
  - **Switch Space** goes to the Space to the left or right, or to one by number, without the slide. **Send to Space** puts the focused window on another Space, and **Follow to Space** does the same and goes there with it.
  - [Built-in actions](#built-in-actions) such as `window-place-left-half` or `space-switch-2` can be used directly in bindings.
- **Held menus and Recent Windows.** A leader can work while you hold its modifiers and choose when you let go, as ⌘Tab does. A list such as Recent Windows fills itself with your windows, minimized and on other Spaces too, and can go to or swap with the one you pick.
- **Icons in the Guide:** menus show the app's keycaps, apps and Open targets show their own icon, and any entry can have an SF Symbol or a file's icon of its own.
- **One Settings window** (Settings…, ⌘,) to edit menus, bindings, actions and contexts, record chords, and reorder items, on tabs beside the General and Windows preferences. A Help window lists your leaders and direct bindings and how sequences work (Help in the menu bar menu, or a Show Help binding).
- **One JSON config file** at `~/.config/unnamed-manager/config.json`. The app watches it and reloads it when it changes, so you can keep it in your dotfiles. A config with errors is reported, and the last valid one stays in use.
- **A menu bar menu** to turn the launcher on or off, reload the config, check permissions, and see the last error.

## Requirements

- macOS 27 or later.
- Swift 6.2 or later (the Xcode 27 command line tools).
- **Device Control and Data Access** (called Accessibility before macOS 27) and **Input Monitoring** permissions. The launcher reads keys through an event tap and doesn't capture anything until both are granted. The menu bar menu links to the right pane in System Settings.

## Install

With Homebrew:

```sh
brew tap juyanith/unnamed-manager https://github.com/juyanith/unnamed-manager-mac
brew install --cask unnamed-manager
```

`brew upgrade` then keeps it up to date, and restarts it after an update. Every release is signed with the same certificate, so macOS keeps the permissions granted across updates.

## Build from source

```sh
./build.sh --open
```

This builds a release version into `build/UnnamedManager.app`, signs it and opens it. Nothing is installed, so a Homebrew copy in /Applications stays as it is. SwiftPM's intermediate products go to `~/Library/Developer/UnnamedManager`, outside the repo. To keep a local build, copy it to /Applications yourself.

It signs with the "Unnamed Launcher Code Signing" certificate when it's in your keychain, so a local build has the same signature as the releases. Otherwise it uses your Apple Development certificate, or signs ad hoc. With an ad hoc signature, macOS asks for the permissions again after each rebuild.

## Config

On first launch the app writes a starter config. A small example:

```json
{
  "version": 1,
  "entries": [
    { "keys": "Hyper+Space", "title": "Commands" },
    { "keys": "Hyper+Space E", "title": "Editor", "action": "open-editor" },
    { "keys": "Hyper+Space F", "title": "Find", "action": "search" },
    { "keys": "Hyper+T", "title": "Terminal", "action": "open-terminal" }
  ],
  "actions": {
    "open-editor": { "type": "application", "bundleId": "dev.zed.Zed" },
    "open-terminal": { "type": "application", "bundleId": "com.apple.Terminal" },
    "search": {
      "type": "contextual",
      "variants": { "browser": { "type": "send", "keys": "Primary+L" } },
      "fallback": { "type": "send", "keys": "Primary+F" }
    }
  },
  "contexts": [
    { "id": "browser", "apps": ["com.google.Chrome", "com.apple.Safari"] }
  ]
}
```

Chords use `Ctrl`, `Opt` (or `Alt`), `Shift` and `Cmd`, the symbols ⌃⌥⇧⌘ (`⌃⌥⇧T`), or the groups `Hyper` (⌃⌥⇧⌘), `Meh` (⌃⌥⇧) and `CAG` (⌃⌥⌘). An entry with an `action` is a binding, and one without is a menu. A top-level entry (a single chord) without an action is a leader; with an action it's a direct binding that runs as soon as you press the chord. The full format, including runtime and HUD settings, is in [docs/SPEC.md](docs/SPEC.md).

### Built-in actions

Use a built-in name as the binding's `action` value without defining it in `actions`. For example, `"action": "window-place-left-half"` places the focused window in the left half of the screen.

| Action | Built-in names |
|---|---|
| Show Help or do nothing | `help`, `noop` |
| Fill or minimize | `window-fill`, `window-minimize` |
| Place in halves | `window-place-left-half`, `window-place-right-half`, `window-place-top-half`, `window-place-bottom-half` |
| Place in thirds | `window-place-left-third`, `window-place-center-third`, `window-place-right-third`, `window-place-left-two-thirds`, `window-place-right-two-thirds` |
| Place in corners or center | `window-place-top-left`, `window-place-top-right`, `window-place-bottom-left`, `window-place-bottom-right`, `window-place-center` |
| Resize | `window-resize-grow`, `window-resize-shrink` |
| Arrange | `window-arrange`, `window-arrange-2` through `window-arrange-8`, `window-arrange-all` |
| Tidy, or undo the last layout | `window-tidy`, `window-undo` |
| Pin to its Space, its place, or both | `window-pin`, `window-pin-space`, `window-pin-position`, `window-pin-both` |
| Focus a window | `window-focus-` plus `left`, `right`, `up`, `down`, `next`, `previous`, `first`, `last`, `recent`, or a window number |
| Swap windows | `window-swap-` plus `left`, `right`, `up`, `down`, `next`, `previous`, `first`, `last`, `recent`, or a window number |
| Switch Space | `space-switch-left`, `space-switch-right`, `space-switch-<number>` |
| Send a window to another Space | `space-send-left`, `space-send-right`, `space-send-<number>` |
| Send a window and follow it | `space-follow-left`, `space-follow-right`, `space-follow-<number>` |

Window and Space numbers start at `1` and use no leading zeros. `window-arrange` is shorthand for `window-arrange-2`, and `window-pin` for `window-pin-both`.

## Development

```sh
swift test --scratch-path ~/Library/Developer/UnnamedManager/test-build   # unit tests
tools/selftest.sh                                                          # the app's own checks, against a /tmp config
tools/snap.sh                                                              # light and dark snapshots of every page
```

- `Sources/UnnamedManager/` is the app. `Sources/UnnamedManagerKit/` holds the rules and config logic, with no UI, and has the unit tests.
- [ARCHITECTURE.md](ARCHITECTURE.md) covers the targets, threads and seams.
- [docs/](docs/) has the brief, the spec, the stories, the glossary and the design notes.

## Releases

GitHub Actions builds and tests every push and pull request (`.github/workflows/ci.yml`). To publish a release, push a version tag:

```sh
git tag v0.2.0 && git push origin v0.2.0
```

`.github/workflows/release.yml` builds the app with that version, zips it, and attaches it to a GitHub Release. A tag with a hyphen, such as `v0.2.0-beta.1`, makes a pre-release.

It then updates `Casks/unnamed-manager.rb` to the new version, so `brew upgrade` picks it up. Pre-releases leave the cask alone.

Releases are signed with the certificate in these repository secrets (Settings > Secrets and variables > Actions). Without them, a release is signed ad hoc and macOS asks for the permissions again after each update.

| Secret | Value |
|---|---|
| `MACOS_CERTIFICATE_P12` | The "Unnamed Launcher Code Signing" certificate and key, exported from Keychain Access as .p12, then `base64 -i cert.p12`. A "Developer ID Application" certificate works too. |
| `MACOS_CERTIFICATE_PASSWORD` | The .p12 password |

The self-signed certificate keeps the signature the same across releases, but the app isn't notarized, so Gatekeeper blocks a copy downloaded with a browser. The cask clears that. To notarize instead, use a Developer ID certificate (Apple Developer Program) and add:

| Secret | Value |
|---|---|
| `NOTARY_KEY_P8` | An App Store Connect API key (Users and Access > Integrations), `base64 -i AuthKey_XXXX.p8` |
| `NOTARY_KEY_ID` | That key's ID |
| `NOTARY_ISSUER_ID` | The issuer ID shown above the keys |

To build a release locally: `APP_VERSION=0.2.0 ./build.sh --out dist`.

## License

MIT. See [LICENSE](LICENSE).
