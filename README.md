# Secure Register

Store passwords in memory, recall them with a hotkey.

## Why?

I use an external keyboard with my MacBook across the room. No Touch ID. Typing my password dozens of times a day gets old fast. But I'm not about to store it in a plaintext file or clipboard manager.

This app keeps secrets in encrypted RAM. Nothing hits disk. Quit the app, secrets are gone.

## Features

- Secrets stay in RAM, encrypted (AES-256-GCM)
- Global hotkeys work anywhere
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

| Layer | What it does |
|-------|--------------|
| Storage | AES-256-GCM with ephemeral session key |
| Memory | `mlock()` keeps it out of swap |
| Cleanup | Zeroed on clear/quit |
| Input | Secure Event Input during entry |

Won't protect you from root or a debugger. See `TODO.md` for future hardening.

## Requirements

- macOS 13+
- Accessibility permission

## Building

```bash
open SecureRegister.xcodeproj
# ⌘R to run
```

## License

MIT
