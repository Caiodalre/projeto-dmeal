#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
bash -n install.sh
sha256sum -c SHA256SUMS
for arch in amd64 arm64; do
  f="dmeal-app-0.1.11-$arch.deb"
  test "$(dpkg-deb -f "$f" Architecture)" = "$arch"
  test "$(dpkg-deb -f "$f" Package)" = d-meal
  test "$(dpkg-deb -f "$f" Version)" = 0.1.11
  dpkg-deb -f "$f" Depends | grep -q minisign
done
bash install.sh --check
echo "PASS: sintaxe, integridade, metadados e modo check."
