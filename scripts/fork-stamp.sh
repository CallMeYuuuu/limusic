#!/usr/bin/env bash
# Fork only, run by .github/workflows/fork-build.yml in the checkout right before the release build.
# Turns upstream's tree into this fork's build without keeping the changes in git, where they would
# conflict with upstream's edits:
# - the app's version becomes `<upstream>+fork.<run>`. The `semver` crate orders build metadata, so
#   each build is newer than the one before it and older than upstream's next version.
# - the updater asks this fork's latest release and trusts this fork's key.
#
#   scripts/fork-stamp.sh <run number> <owner/repo> <updater public key>
#
# Stops when something it replaces is gone: a build that asked upstream for updates would replace
# itself with upstream's app.
set -euo pipefail

RUN="$1" REPO="$2" KEY="$3"
UPDATE=native/src/update.rs
CORE=crates/core/Cargo.toml

die() { echo "::error::fork-stamp: $*" >&2; exit 1; }

# The reason this fork exists: TLS also trusts the system's certificate store.
for crate in tokio-tungstenite reqwest; do
  grep -Eq "^$crate = .*\"rustls-tls-native-roots\"" "$CORE" || die "$crate lost rustls-tls-native-roots in $CORE"
done

sed -i -E "0,/^version = \"([^\"+]+)\"/s//version = \"\1+fork.$RUN\"/" native/Cargo.toml
grep -Eq "^version = \"[^\"]+\+fork\.$RUN\"" native/Cargo.toml || die "no version in native/Cargo.toml"

sed -i \
  -e "s#https://github.com/SimoHypers/limusic/releases/download/native/latest.json#https://github.com/$REPO/releases/latest/download/native.json#" \
  -e "s#^const PUBKEY: &str = \"[^\"]*\"#const PUBKEY: \&str = \"$KEY\"#" \
  -e "s#https://github.com/SimoHypers/limusic/releases/tag/#https://github.com/$REPO/releases/tag/#" \
  -e "s#https://api.github.com/repos/SimoHypers/limusic/releases#https://api.github.com/repos/$REPO/releases#" \
  "$UPDATE"
for want in \
  "const MANIFEST: &str = \"https://github.com/$REPO/releases/latest/download/native.json\"" \
  "const PUBKEY: &str = \"$KEY\"" \
  "https://github.com/$REPO/releases/tag/" \
  "https://api.github.com/repos/$REPO/releases"; do
  grep -Fq "$want" "$UPDATE" || die "$UPDATE changed upstream, not found after replacing: $want"
done

grep -m1 '^version' native/Cargo.toml
