# zASR-Whisper Pascal Demos

This directory contains Pascal client demo source for the zASR-Whisper single-model service.

- `_1700_ZASR_Whisper_CLI/zasr_demo_cli.lpr`: CLI self-test and single-file transcription demo.
- `Binary/`: build output directory. The executable, LingoFuse DLLs, result JSON, and run logs here are ignored by Git. Copy sanitized evidence to `source-data/demo/` before committing.
- `LEDGER.md`: project-wide demo numbering ledger.

Build instructions are in `docs/BUILD_AND_RUN.md`. The demo uses the shared Pascal client units in `clients/pascal/` and the LingoFuse runtime DLLs in `deploy/`.

See `_1700_ZASR_Whisper_CLI/README.md` for usage and evidence.