#!/usr/bin/env bash

# LAME 4.0's configure requires pkg-config even when building only the static
# encoder library. This fallback intentionally reports no optional packages,
# avoiding a build-time dependency on Homebrew/pkgconf.
case "${1:-}" in
  --atleast-pkgconfig-version|--version)
    printf '1.0.0\n'
    exit 0
    ;;
  *)
    exit 1
    ;;
esac
