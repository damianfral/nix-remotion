# nix-remotion

Nix tooling for rendering [Remotion](https://www.remotion.dev/)
videos with Chrome Headless Shell and FFmpeg, using
[bun2nix](https://github.com/nix-community/bun2nix) to manage
dependencies:

- `remotion-render` render script.
  `remotion-render <dir> <entry> <composition> <outdir>` writes
  `<outdir>/<composition>.webm` (vp9 video + opus audio).

- `patch-remotion-compositor` patches a project's
  `node_modules/@remotion/compositor-linux-x64-gnu` (swaps in the Nix ffmpeg and
  `patchelf`s the compositor binary

- `mkRemotionVideoBun` `lib` helper that builds a video derivation without
  running `bun install` in the derivation (uses `bun2nix.fetchBunDeps`).

- `mkRemotionDevShell` dev shell that runs `bun install` +
  `patch-remotion-compositor`
  on entry, so repeated `remotion-render` calls don't re-patch.
