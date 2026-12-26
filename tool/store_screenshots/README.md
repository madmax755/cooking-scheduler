# Simmer store screenshots

From the repository root on Linux, run

```sh
tool/store_screenshots/render.sh
```

Use the project's Flutter SDK, a C compiler, and uv. The command fetches the
Flutter dependencies on a fresh checkout and runs the compositor with Python
3.12 and Pillow 12. It writes five RGB PNGs per device to
`store/screenshots/` and checks all 20 files for naming, dimensions and mode.

- `capture_test.dart` pumps Simmer with a saved book, loads the production
  fonts and artwork, and navigates via the app's own controls. A plain
  `flutter test` discovers tests under `test/` and skips this harness.
- `clock.c` freezes the tester's wall clock at 4:02 PM or 4:48:18 PM on the
  same Sunday. The live capture loads the book with timers already running.
  The status clock comes from the same timestamp the app reads.
- `compose.py` places the Flutter images into the four device layouts. It
  draws the marketing copy, hardware frame and system chrome, and checks
  that no screen is upscaled.

To verify the PNGs without rendering Flutter again, run

```sh
uv run --no-project --python 3.12 --with 'Pillow==12.0.0' \
  python tool/store_screenshots/compose.py store/screenshots
```
