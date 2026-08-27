# nix-remotion

Nix tooling for rendering [Remotion](https://www.remotion.dev/)
videos with Chrome Headless Shell and FFmpeg, using
[bun2nix](https://github.com/nix-community/bun2nix) to manage
dependencies:

- `remotion-render` render script.
  `remotion-render <dir> <entry> <composition> <props> <outdir>` writes
  `<outdir>/<composition>.webm` (vp9 video + opus audio).
  The `<props>` argument is forwarded to Remotion's `--props` flag,
  so it may be either an inline JSON string (e.g. `'{"title":"Hi"}'`)
  or a path to a `.json` file (resolved relative to `<dir>`). Pass `""`
  to use the composition's `defaultProps`.

- `patch-remotion-compositor` patches a project's
  `node_modules/@remotion/compositor-linux-x64-gnu` (swaps in the Nix
  ffmpeg and `patchelf`s the compositor binary.

- `mkRemotionVideoBun` `lib` helper that builds a video derivation using
  `bun2nix.fetchBunDeps`.
  Accepts a `props` attribute set (serialized to JSON and baked into
  the render, so the output is reproducible for given props).

- `mkRemotionDevShell` dev shell that runs `bun install` +
  `patch-remotion-compositor` on entry.
