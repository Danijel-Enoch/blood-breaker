# attic

The interactive `pkg/ui` front end, parked when the project became a CLI. Nothing here is
compiled: the files keep a `.blood.ui` suffix so Blood's source glob skips them.

To bring it back, restore the `ui`, `ui.app`, `ui.tokens`, `ui.web` and `motion` deps in
`package.blood`, rename the files back to `.blood`, and move `build-web.sh` to `tools/`. It
rendered the same `Report` the CLI prints, so `engine.blood` still feeds it unchanged.
