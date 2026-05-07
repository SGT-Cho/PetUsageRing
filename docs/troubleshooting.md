# Troubleshooting

## Rings do not appear

- Open Codex App and run `/pet`.
- Run `./bin/macos/status.sh` and confirm `CodexStateFile: true`.
- Run `./bin/macos/diagnose.sh` and check whether a raw and converted pet rect
  are printed.
- If the ring appears on the wrong monitor, try:

  ```sh
  ./bin/macos/start.sh --coordinate-mode top-left
  ./bin/macos/start.sh --coordinate-mode cocoa
  ```

## Custom pet ring size looks wrong

The helper sizes rings from Codex App's current `mascot` bounds. Run:

```sh
./bin/macos/diagnose.sh
```

Check `SelectedAvatar`, `RawPetRect`, and `CocoaPetRect`. If the custom pet does
not publish a normal `mascot` rectangle, the helper cannot infer the intended
sprite size.

## Dashboard does not open

- Use the menu bar `Dashboard` item or run:

  ```sh
  ./bin/macos/settings.sh
  ```

- The dashboard requires `python3`, which is normally present with Xcode or
  Command Line Tools.

## Usage stays blank

- Confirm Codex App is signed in.
- Live usage can be disabled with `--no-live-usage`; in that mode usage only
  appears after Codex writes a local `codex.rate_limits` log event.
- Check `logs/rings.log` for live usage or SQLite fallback errors.
