# Demo Numbering Ledger

The zASR-Whisper project uses unique four-digit prefixes for demo sources, build outputs, evidence files, and screenshots.

## Assigned numbers

- `1700`: `_1700_ZASR_Whisper_CLI` — Pascal CLI self-test and transcription demo. Source: `demos/pascal/_1700_ZASR_Whisper_CLI/`. Output names: `_1700_ZASR_Whisper_CLI.exe`, `_1700_ZASR_Whisper_CLI_result.json`, `_1700_ZASR_Whisper_CLI_run.log`. Screenshot: `demos/screenshots/1700_pascal_cli.jpg`.
- `1701`: `_1701_ZASR_Whisper_WebUI` — responsive WebUI and mobile web demo. Source: `demos/web/_1701_ZASR_Whisper_WebUI/`. Screenshots: `demos/screenshots/1701_webui_desktop.jpg`, `demos/screenshots/1701_webui_mobile.jpg`.
- `1702`: `_1702_ZASR_Whisper_FileReader` — audio-file batch transcription demo. Source: `demos/file_batch/_1702_ZASR_Whisper_FileReader/transcribe_files.py`. Screenshot: `demos/screenshots/1702_file_batch.jpg`.

## Rules

- Prefix new demo folders with the next unused number in the project range.
- Do not renumber published demo folders, result files, or screenshot names.
- Keep source folder names identical to the demo prefix and purpose, using the `_<number>_ZASR_<Backend>_<Purpose>` format.
- Keep generated executables, native libraries, local logs, and raw machine-specific paths out of Git; put sanitized real-run evidence in `source-data/demo/`.