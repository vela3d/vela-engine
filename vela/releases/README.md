# Release notes

- **Nightly (`nightly.md`):** Notes published when running **Vela Release** with `channel = nightly`.
- **Stable (`stable.md`):** Notes published when running **Vela Release** with `channel = stable`
  (falls back to `nightly.md` if `stable.md` is empty). The workflow archives the notes to
  `vX.Y.Z.md`, prepends them to `vela/CHANGELOG.md`, tags `vela-vX.Y.Z`, and resets both files
  for the next cycle.
