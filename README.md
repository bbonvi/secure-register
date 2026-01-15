<p align="center">
  <img src="SecureRegister/Assets.xcassets/AppIcon.appiconset/icon_256x256@2x.png" width="128" alt="Secure Register icon">
</p>

# Secure Register

Store passwords in memory, recall them with a hotkey.

## Demo

https://github.com/user-attachments/assets/76fce2aa-f0df-47e0-8045-767e87325e79

## Why?

I use an external keyboard with my MacBook across the room. No Touch ID. Typing my password dozens of times a day gets old fast. But I'm not about to store it in a plaintext file or clipboard manager.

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

### Quick Start (Xcode)

```bash
open SecureRegister.xcodeproj
# ⌘R to run
```

### Command Line

```bash
make run      # Build debug + launch (resets Accessibility permission)
make release  # Build production version
make install  # Build + copy to /Applications
make clean    # Remove build artifacts
```

| Command | Description |
|---------|-------------|
| `make build` | Build debug version |
| `make run` | Kill existing, reset TCC, build, launch |
| `make release` | Build optimized release version |
| `make install` | Build release and install to /Applications |
| `make reset` | Reset Accessibility permission only |
| `make path` | Print path to built .app |
| `make open` | Open build folder in Finder |
| `make clean` | Clean all build artifacts |

### Development Iteration

For fast iteration without re-granting Accessibility permissions each rebuild:

```bash
make run
```

This clears the TCC database entry before building, so macOS recognizes the rebuilt app as the same trusted app.

**Note:** Your terminal needs **Full Disk Access** (System Settings → Privacy & Security → Full Disk Access) for the TCC reset to work.

### Build Outputs

| Config | Location |
|--------|----------|
| Debug | `build/Build/Products/Debug/SecureRegister.app` |
| Release | `build/Build/Products/Release/SecureRegister.app` |
| Archive | `build/SecureRegister.xcarchive` |
| Export | `build/export/SecureRegister.app` |
| DMG | `build/SecureRegister.dmg` |

## Distribution

For sharing with others, apps need to be signed and notarized to avoid Gatekeeper warnings.

### Requirements

- **Apple Developer Program** ($99/year) — [developer.apple.com](https://developer.apple.com/programs/)
- **Developer ID certificate** — Created automatically when you enroll
- **App-specific password** — Create at [appleid.apple.com](https://appleid.apple.com) → Security → App-Specific Passwords

### Setup

1. **Update ExportOptions.plist** — Uncomment and fill in your Team ID
2. **Configure Xcode signing** — Select your team in Signing & Capabilities
3. **Set environment variables** for notarization:

```bash
export APPLE_ID='you@example.com'
export TEAM_ID='XXXXXXXXXX'          # Find at developer.apple.com/account
export APP_PASSWORD='xxxx-xxxx-xxxx-xxxx'
```

### Build & Distribute

```bash
# Full pipeline: archive → sign → dmg → notarize → staple
make dist

# Or step by step:
make archive    # Create .xcarchive
make export     # Sign with Developer ID
make dmg        # Create DMG
make notarize   # Submit to Apple (takes 1-5 min)
make staple     # Attach ticket to DMG
```

The final `build/SecureRegister.dmg` can be distributed to anyone — no Gatekeeper warnings.

### Without $99 Account

You can still create DMGs for personal use:

```bash
make dmg  # Will fail at signing, but...
```

To share without notarization, recipients must:
1. Right-click → Open (bypasses "unidentified developer" warning)
2. Or: `xattr -cr /Applications/SecureRegister.app`

## License

MIT
