# mime-ext.yazi (local.lua only)

Copied from https://github.com/yazi-rs/plugins/tree/main/mime-ext.yazi (MIT, see LICENSE), version of 2026-11-10.
It gives a file its MIME type from the file NAME (extension database) instead of reading the file with file(1).
krmv-setup uses it only for the `Phone` folder (see ../../yazi.toml): reading files over MTP is what made yazi freeze,
but yazi needs a MIME type to open a file with the right program (mpv, image viewer, PDF reader...).
Requires yazi 26.8.15 or newer. To update: `ya pkg add yazi-rs/plugins:mime-ext` and copy local.lua here.
