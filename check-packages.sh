#!/usr/bin/env bash
# Não instala nada. Executa verificação real de cada pacote local.
set -euo pipefail
cd "$(dirname "$0")"
bash -n install.sh
sha256sum -c SHA256SUMS
PACKAGE_DIR="${DMEAL_PACKAGE_DIR:-$PWD}"
dpkg_real="$(command -v dpkg)"
mock="$(mktemp -d)"
trap 'rm -rf "$mock"' EXIT
cat > "$mock/dpkg" <<'MOCK'
#!/usr/bin/env bash
if [[ "$*" == "--print-architecture" ]]; then
  printf '%s\n' "$TEST_ARCH"
else
  exec "$REAL_DPKG" "$@"
fi
MOCK
chmod +x "$mock/dpkg"
for arch in amd64 arm64; do
  f="dmeal-app-0.1.11-$arch.deb"
  test "$(dpkg-deb -f "$f" Architecture)" = "$arch"
  test "$(dpkg-deb -f "$f" Package)" = d-meal
  test "$(dpkg-deb -f "$f" Version)" = 0.1.11
  dpkg-deb -f "$f" Depends | grep -q minisign
  TEST_ARCH="$arch" REAL_DPKG="$dpkg_real" PATH="$mock:$PATH" DMEAL_PACKAGE_DIR="$PACKAGE_DIR" bash install.sh --check
done
echo "PASS: sintaxe, integridade dMeal e seleção/validação dos pacotes locais nas duas arquiteturas."
