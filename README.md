<p align="center">
  <img src="SecureRegister/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png" width="128" alt="Secure Register icon">
</p>

# Secure Register

Store passwords in memory, recall them with a hotkey.

## Demo

https://github.com/user-attachments/assets/76fce2aa-f0df-47e0-8045-767e87325e79

## Why?

I use an external keyboard with my MacBook at a distance. No Touch ID. Typing my password dozens of times a day gets old fast. But I'm not about to store it in a plaintext file or clipboard manager.

This app keeps secrets in encrypted RAM. Nothing hits disk. Quit the app, secrets are gone.

## Features

- Secrets stay in RAM, encrypted (AES-256-GCM)
- Global hotkeys work anywhere, including secure input fields (password prompts, sudo, etc.)
- Types passwords directly, bypasses clipboard
- Menu bar only, minimal UI
- Shortcuts are configurable

## Usage

### Store something

1. `⌃⌥⇧⌘C` (hyper+C)
2. Press a key (e.g., `s`)
3. Type your secret, hit Enter

### Recall it

`⌃⌥⇧⌘S` (hyper+S) types it into the focused app.

### Menu bar

Shows which registers are set (just the keys, never values). Clear individual registers or all at once.

## Security

Secrets are encrypted in RAM with AES-256-GCM. The encryption key is generated fresh each launch and stored in `mlock()`'d memory, which tells the OS to never swap it to disk. The encrypted blobs can end up in swap, but they're useless without the key.

On clear or quit, all buffers are zeroed with `memset_s()` (can't be optimized away by the compiler).

During secret entry, Secure Event Input is enabled to block other apps from snooping keystrokes.

**Limitations:** This won't stop someone with root access or a debugger attached. It's meant to protect against swap file forensics, crash dumps, and casual memory inspection.

## Requirements

- macOS 13+
- Accessibility permission

## Building

```bash
make install  # Build release + copy to /Applications
```

Or open `SecureRegister.xcodeproj` in Xcode and hit ⌘R.

### Make Commands

| Command | Description |
|---------|-------------|
| `make build` | Build debug version |
| `make run` | Kill existing, reset TCC, build, launch |
| `make release` | Build optimized release version |
| `make install` | Build release and install to /Applications |
| `make clean` | Remove build artifacts |

Build output: `build/Build/Products/Debug/SecureRegister.app` (or `Release/` for release builds).

### Development

For fast iteration without re-granting Accessibility permissions each rebuild:

```bash
make run
```

This resets the TCC database entry before building, so macOS recognizes the rebuilt app as the same trusted app.

**Note:** Your terminal needs **Full Disk Access** (System Settings → Privacy & Security → Full Disk Access) for the TCC reset to work.

### Unsigned Apps

Since the app isn't signed/notarized, recipients need to:
- Right-click → Open (bypasses "unidentified developer" warning)
- Or: `xattr -cr /Applications/SecureRegister.app`

## License

MIT
