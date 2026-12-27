# ServerDeck client

Flutter desktop client for Windows and Android, with local SSH profiles,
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

## macOS and Ubuntu previews

Download the artifacts from [Desktop previews](https://github.com/serverdeck-app/client/actions/workflows/desktop-preview.yml). Extract the inner archive together with its bundled libraries. These builds support local profiles, SSH, console, monitoring and journals. They do not include sync, MCP, tray or automatic updates.

- macOS 12 or later on Apple Silicon and Intel — extract the ZIP and open ServerDeck.app. The preview has an ad hoc signature and no Apple notarization. Gatekeeper may block it. Allow access to the login Keychain for local secrets.
- Ubuntu Desktop 24.04 x86-64 — use a desktop session with GTK 3, libsecret-1-0, an unlocked Secret Service keyring and zenity. Extract the tar.gz and run ./ServerDeck/serverdeck.

Both builds use a separate ~/.serverdeck-preview directory and the OS keyring. Run one instance at a time. For a local build, use a fresh checkout with the pinned Flutter SDK, native Flutter build tools and CMake. Ubuntu also requires libsecret-1-dev. Run bash tools/build-desktop-preview.sh. Archives and SHA256SUMS appear under output/preview.
