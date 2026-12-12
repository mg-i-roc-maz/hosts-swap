# HostsSwap

A macOS menu bar app to manage `/etc/hosts` with multiple profiles you can switch on and off.

The app interface is in Italian.

> [!IMPORTANT]
> **macOS will say the app is from an unidentified developer.** For now we are not enrolled in the
> Apple Developer Program, so the app is not signed with a Developer ID or notarized by Apple.
> You only need to allow it on first launch:
>
> - Open the app once, then go to **System Settings → Privacy & Security → Open Anyway**.
> - Or run this in Terminal:
>   ```bash
>   xattr -dr com.apple.quarantine /Applications/HostsSwap.app
>   ```

## Screenshots

*Illustrative screenshots, recreated with sample hosts.*

| Menu | Add host |
| --- | --- |
| <img src="docs/menu.png" alt="HostsSwap menu with profiles" width="340"> | <img src="docs/aggiungi-host.png" alt="Add host window" width="380"> |

<img src="docs/editor.png" alt="Profile editor" width="760">

## Download

For Apple Silicon Macs (M1 or later), macOS 13+:
[**HostsSwap-arm64.zip**](https://github.com/mg-i-roc-maz/hosts-swap/releases/latest/download/HostsSwap-arm64.zip)

Unzip it and move `HostsSwap.app` to Applications. To open it the first time, see the important note at the top.

## Build from source

    xcode-select --install   # only if you don't have Apple's command line tools
    bash build.sh
    mv HostsSwap.app /Applications/
    open /Applications/HostsSwap.app

## Usage

- The administrator password is asked once, at startup.
- One click on a profile turns it on or off immediately.
- **Modifica file hosts…** (edit hosts file): edit system lines and profiles, import files, reorder.
- **Aggiungi host…** (add host) with *Temporaneo* (temporary): the line is removed at the next restart.
- **Svuota cache DNS** flushes the DNS cache.
- Text changes made in the editor are written with **Applica** (apply).

## Updates

HostsSwap checks this repository's [releases](https://github.com/mg-i-roc-maz/hosts-swap/releases) once a day.
When a new version is out, an arrow appears on the menu bar icon and you can install it from the menu.
The app restarts and asks for the password again. You can also check manually.

Updates are not signed with an Apple certificate: they are only as trustworthy as whoever can publish to this repository.

### Publishing a new version

1. Bump `CFBundleShortVersionString` in `build.sh`.
2. Push to `main`: GitHub Actions builds the app and publishes the release.

To publish from your Mac instead: `bash release.sh` (requires an authenticated [`gh`](https://cli.github.com)).

## How it writes the file

HostsSwap only manages the block between `# >>> HostsSwap >>>` and `# <<< HostsSwap <<<`.
Before every write it saves a copy to `/etc/hosts.hostsswap.bak`, then flushes the DNS cache.

Restore: `sudo cp /etc/hosts.hostsswap.bak /etc/hosts`

Profiles are stored in `~/Library/Application Support/HostsSwap/profiles.json`.
