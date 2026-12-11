# iTerminal

[简体中文](README.md) · English

iTerminal is a native macOS SSH client built with Swift and AppKit. Its goal is to keep CPU and memory use low during everyday remote work while offering a modern interface that follows macOS conventions.

Project docs (Chinese) · [Requirements](docs/requirements.md) · [Technical design](docs/design.md) · [Verification and delivery](docs/verification.md)

## Screenshots

The screenshots show the English interface with fictional hosts, terminal output, and files.

### SSH terminal and split panes

![English iTerminal interface showing SSH tabs and two stacked terminal panes](docs/screenshots/terminal-en.png)

### Dual-pane SFTP browser

![English iTerminal SFTP browser showing sample local and remote directories side by side](docs/screenshots/sftp-en.png)

## Product capabilities

- **Work across remote sessions in one window.** Run commands over SSH, compare logs and command output in split panes, or open a local shell for related work.
- **Move files between Macs and servers.** Upload configurations, retrieve logs, and copy files or directories between two remote hosts.
- **Use your existing SSH setup.** Keep using your OpenSSH host aliases, authentication settings, SSH agent, and host key verification.

## Product features

- **Host management.** Save hosts, organize them in nested groups, search by name or address, or enter an address to connect immediately.
- **Terminals.** Use tabs, horizontal splits, and tab search with SSH sessions and local login shells. Reconnect a remote session or restart a local terminal.
- **Dual-pane SFTP.** Browse, filter, rename, and delete files, create folders, and transfer files by drag and drop. The left pane can show a local directory or connect to a second remote host.
- **Credentials.** Save passwords per host, reference local private keys, or import private keys into the key library with an optional public key and OpenSSH user certificate. Saved credentials are stored in macOS Keychain.
- **Appearance and language.** Choose a light, dark, or system theme. The interface displays Simplified Chinese when Chinese is preferred in macOS Language & Region and English otherwise. Reopen iTerminal after changing the language.

## Build from source

iTerminal targets macOS 13 or later. Use Xcode or the Xcode Command Line Tools with a Swift 6 toolchain and check out the version tag you want to build.

```sh
git fetch --tags origin
git switch --detach v0.3.17
./scripts/build-app.sh v0.3.17
open dist/iTerminal.app
```

The build script uses SwiftPM to produce an ad hoc-signed `dist/iTerminal.app`. The `v0.3.17` tag produces app version `0.3.17`.

## Quick start

1. Click **Add Host** and enter a hostname, an IP address, or an alias from `~/.ssh/config`. Leave the username and port blank to use your OpenSSH settings.
2. Double-click a host to open an SSH tab, or select it and click SFTP. To connect from the search field, enter `user@host` or `ssh://user@host:port`.
3. Press `⌘T` to open a local terminal or `⌘J` to search and switch tabs. To stack two terminal panes, right-click a terminal tab and choose **Horizontal Split**.

To connect through a jump host, save it first, then select it under **Jump Host** in the destination's settings. SSH and SFTP both use the selected route and authenticate separately to each host.

In SFTP, use the left pane for a local directory or connect it to a second remote host. Overwriting a remote file requires the server to support OpenSSH's atomic rename extension.

## Tests and CI

```sh
python3 Tests/Integration/run.py
```

The integration tests launch a temporary OpenSSH server on the loopback interface. They cover key and certificate authentication, Keychain, host keys, and SFTP transfers and file operations. They use a temporary SSH configuration and clean up their test resources on exit.

Pushing a `vMAJOR.MINOR.PATCH` tag starts GitHub Actions. An Apple Silicon macOS runner builds the app, verifies its signature and version, and runs the integration tests. See the [workflow configuration](.github/workflows/ci.yml).

After the build and integration tests pass, CI publishes `iTerminal-<version>-local.dmg`. Download it from the matching version on [GitHub Releases](https://github.com/chp-dev-ai/iTerminal/releases). The app carries an ad hoc signature and has yet to be notarized by Apple. To create the same test installer locally, run `./scripts/package-app.sh` after building the app. The DMG is saved to `dist/`.
