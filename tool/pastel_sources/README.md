# Source artwork for Laixin's icon generator

This directory preserves only the six Oil Pastel Icons designs used to generate
Laixin's app icons. It is part of this application, not a standalone icon pack.
Copyright (c) 2026 intobrand. The original license remains in
[OIL-PASTEL-LICENSE.txt](../../assets/icons/OIL-PASTEL-LICENSE.txt).

`mail-contact.svg`, `users-community.svg`, `pen-craft.svg`,
`search-discovery.svg` and `star-review.svg` are unchanged source designs.
`arrow-forward.svg` preserves the path geometry used by the app's mirrored
back arrow and centered chevron. It was recovered by reversing the app's
existing mirror transform after the external source directory was removed.

Run `python tool/pastel_compiler.py` from the repository root to regenerate all
15 application SVGs. No separate asset-pack download or machine-specific path
is required.
