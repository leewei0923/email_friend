# Laixin oil pastel icons

These 15 app icons follow the 48 × 48 Oil Pastel Icons visual system by
intobrand. The six source designs needed by this app are preserved in
[`tool/pastel_sources/`](../../tool/pastel_sources/). The original asset pack's license is preserved in
[OIL-PASTEL-LICENSE.txt](OIL-PASTEL-LICENSE.txt); these third-party resources
retain that license rather than the application's MIT license.

| App asset | Origin |
| --- | --- |
| `mail.svg` | Unchanged `mail-contact.svg` |
| `penpals.svg` | Unchanged `users-community.svg` |
| `pen.svg` | Unchanged `pen-craft.svg` |
| `search.svg` | Unchanged `search-discovery.svg` |
| `starFill.svg` | Unchanged `star-review.svg` |
| `me.svg` | First person from `users-community.svg`, enlarged, centered and recolored rose |
| `back.svg` | Mirrored `arrow-forward.svg` |
| `chev.svg` | Centered arrowhead from `arrow-forward.svg` |
| `star.svg` | `star-review.svg` with a true transparent inner star cutout |
| `plus.svg`, `close.svg`, `reply.svg`, `refresh.svg`, `file.svg`, `inboxEmpty.svg` | New matching geometry |

Regenerate from the repository root:

```sh
python tool/pastel_compiler.py
```

The supplied package does not contain the compiler or `examples/` referenced
in its SKILL.md. The project-local compiler was written for these additions;
it is not intobrand's original compiler. It uses only Python's standard library
and the declarative skeletons in `tool/pastel_icons.json`. Outputs contain only
closed vector paths, deterministic edge grain and transparent even-odd pores,
with no filters, raster images, external textures or white cutout overlays.

The app uses the light-surface pigments. `LineIcon` preserves those colors by
default; an explicit color applies a monochrome tint, e.g. white in primary
buttons or muted ink in inactive navigation. The starred state remains a
filled shape, so its distinction does not depend on color.

Do not run `tool/extract_reference.cjs` to regenerate these icons: that tool
extracts the older line icons from the original HTML prototype.
