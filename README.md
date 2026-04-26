# BALauncher

Flutter Windows desktop migration of the Blue Archive JP launcher.

## Development

```powershell
flutter pub get
flutter analyze
flutter test
flutter build windows
```

Linux builds are supported by the Flutter Linux runner:

```bash
flutter build linux
```

On Linux, game launch can use Proton from the settings dialog. `umu-run` is
preferred when it is installed; otherwise the launcher falls back to the selected
Proton executable directly. Proton archives are installed with the system `tar`
command, so make sure `tar` is available on the target system.

The old Electron package is kept locally in `.legacy_electron/` only as a migration reference and is intentionally ignored by Git.
