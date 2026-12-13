# Release

Release validation requires successful builds, AUnit execution, documentation presence, localization catalog presence, examples, and Ada-only release checks.

The packages are built by CI (`.github/workflows/ci.yml`) from the
release-profile build: `search_tests/bin/search_package_installers` makes the
`.deb`, `.rpm`, Windows setup program and `.dmg` with project_tools'
`Project_Tools.Packaging`. The icons they carry are drawn from
`share/icons/hicolor/scalable/apps/search.svg`: after changing it, run
`search_tests/bin/search_make_icons` from the repository root, since
`search_release_check` fails while `packaging/windows/search.ico` or
`packaging/macos/search.icns` differ from what the drawing gives. A release
is a `v*` tag naming the version in `alire.toml`; CI then publishes the
packages and their SHA-256 sums as a GitHub release.
