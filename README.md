# ServerDeck client

Flutter client for Windows, macOS, Ubuntu and Android, with local SSH profiles,
credentials and software cards, plus optional end-to-end encrypted device sync.

This repository contains client code, assets, native adapters and unit tests.
All specifications and Spec Kit live in the private
[ServerDeck workspace](https://github.com/serverdeck-app/workspace).
The client builds independently of that repository.

Use the pinned Flutter SDK, then run:

```powershell
flutter pub get --enforce-lockfile
./tools/test-unit.ps1
flutter build windows --debug
flutter build apk --debug --target-platform android-arm64,android-x64
```

See [Android build prerequisites](docs/android-build.md) and
[AGENTS.md](AGENTS.md) for check boundaries. Tests use synthetic/fake dependencies;
passing units/builds do not establish full real-device integration.

New releases and update metadata live at
[serverdeck-app/client](https://github.com/serverdeck-app/client/releases).
Starting with 0.3.28, Windows checks release metadata via https://serverdeck.ru/v1/updates/latest and verifies the signed catalog and installer downloaded directly from GitHub. No account is required.
Existing installations receive a separately signed transition release through the
previous public update channel before switching to this repository.

SSH requires `mlkem768x25519-sha256` (X25519 + ML-KEM-768) by default. Servers
without it need an explicitly confirmed exception in that local profile. No
automatic fallback occurs on negotiation, RNG or cryptographic failure. SSH host
and user authentication retain the server's supported classical algorithms.

New Windows update clients verify Pure ML-DSA-65 catalogs with context
`ServerDeck.UpdateCatalog/3` from `serverdeck-update-catalog-pq.txt`. The original
P-256 policy and separate legacy catalog remain for old clients' first trusted
delivery. This does not establish post-quantum authentication of that first
installer, TLS certificates, Android APK signing or external services.

Publisher preparation (never installs or uploads):

```powershell
cmake -S native/crypto/signature -B build/pq-publisher -A x64
cmake --build build/pq-publisher --config Release --target serverdeck_pq_publisher
./tools/initialize-pq-signing.ps1
./tools/build-release.ps1 -Profile publishable
# After obtaining the previous authenticated PQ catalog:
./tools/prepare-release.ps1 -PreviousCatalog previous/serverdeck-update-catalog-pq.txt
python tools/pq-catalog.py check-pair --directory output/release
```

Initialization creates a protected local seed outside this repository. An existing
policy requires its original seed; builds never generate replacements. A seed-only
interruption requires `-RecoverExistingSeed` after restoring the protected file.
Only the first PQ transition may use `-BootstrapFromLegacyCatalog` with the original
authenticated P-256 catalog. Subsequent preparation requires PQ; missing PQ assets
fail. Existing completed pairs are immutable; incomplete pairs block upload and
require operator inspection. Keep `release/update-policy.json` unchanged.

CI needs the existing `SERVERDECK_UPDATE_SIGNING_KEY` and new
`SERVERDECK_UPDATE_PQ_SIGNING_SEED` (canonical base64 of the original 32-byte seed).
For the first transition only, set repository variable `SERVERDECK_PQ_BOOTSTRAP_TAG`
to exactly that new tag, then clear it. No workflow configures those values.
Upload requires both catalogs and the last-written `catalog-pair.json` with matching
hashes. Publishing remains an explicit operator action. Compromised old roots need
an independently trusted installer; re-signing a catalog cannot restore that trust.

## Server catalog and import

Use the server menu to organize profiles into nested groups, assign tags and
filter by project, tags and search text together. A group suggests an SSH user
and port when adding servers. Moving a profile or changing these suggestions
leaves saved connection settings intact. Groups and tags do not restrict MCP
permissions.

On desktop, choose «Импорт серверов» and select an OpenSSH configuration file
or a UTF-8 CSV with the header `displayName,host,port,username`. Windows also
supports saved PuTTY SSH sessions for the current user. Select a regular local
file. On Ubuntu copy it to a local filesystem first if your mount is unsupported
(including FUSE). OpenSSH accepts literal aliases, `Host *`, `HostName`, `User`
and `Port`. Additional routes and unsupported settings are flagged. Includes and
conditional Match sections require a separate file with explicit server values.
Source files are limited to 1 MiB, 8 KiB per line and 500 candidates.

Review the addresses and choose up to 32 new profiles at a time. Supply a
password or private key explicitly for each batch. Duplicate host, port and
user combinations are skipped. The app protects a separate credential for
each profile. Existing authorized agents can access these servers. Sign in
manually on this computer to enable automatic connections for an imported
profile. Host-key trust stays local to each device.

The optional encrypted sync includes groups, tags and assignments on Windows,
macOS, Ubuntu and Android. Update all devices before approving the first upload
of a catalog. Older clients cannot read the new encrypted snapshot. Opening a
workspace with this version also enables a local write guard that prevents older
versions from opening it. Keep the updated client installed to use that workspace.

## macOS and Ubuntu

Download the matching archive from [the stable release](https://github.com/serverdeck-app/client/releases/latest). Each desktop release includes Windows, macOS and Ubuntu. Keep the unpacked application together in its own user-writable directory. The desktop clients share SSH, terminal, monitoring, journals, software management, MCP, encrypted sync and update settings. Close the window to keep sessions running. Choose «Выход» in the tray to quit.

- macOS 12 or later on Apple Silicon and Intel — extract the ZIP and open ServerDeck.app. The application uses an ad hoc signature without Apple notarization. Gatekeeper may block it. Allow login Keychain access. Install Apple Command Line Tools for /usr/bin/python3.
- Ubuntu Desktop 24.04 x86-64 — use GTK 3, libsecret-1-0, an unlocked Secret Service keyring, zenity, xdg-utils, libayatana-appindicator3-1, a desktop indicator host and systemd user services. Extract the tar.gz and run ./ServerDeck/serverdeck.
- Updates require /usr/bin/python3 (3.9 or later). New workspaces use ~/.serverdeck. Existing installations retain their original data directory and OS keyring entries. The v1 sync service groups desktop clients under its Windows platform identifier. Device names distinguish macOS and Ubuntu.
- Update checks default to notifications. Automatic installation is opt-in. The application registers a user LaunchAgent or systemd timer and verifies the signed Unix catalog and archive before replacing the application folder. Keep personal files outside that folder.
- For local builds use a clean checkout, the pinned Flutter SDK, native Flutter build tools and CMake. Ubuntu also needs libsecret-1-dev, libayatana-appindicator3-dev and patchelf. Run bash tools/build-desktop.sh. Archives and SHA256SUMS appear under output/desktop.
