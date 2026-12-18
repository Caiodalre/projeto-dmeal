#!/usr/bin/env bash
# GRSA dMeal Universal Installer v1.1.1 - homologação
set -u -o pipefail
VERSION=0.1.11
ANYDESK_VERSION=8.1.1
RUSTDESK_VERSION=1.5.5
REPO="Caiodalre/projeto-dmeal"
BASE_URL="${DMEAL_BASE_URL:-https://raw.githubusercontent.com/$REPO/main}"
SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MODE="${1:-}"
if [[ -n "$MODE" && "$MODE" != "--check" && "$MODE" != "--install" ]]; then
  echo "Uso: bash install.sh [--check|--install]" >&2; exit 2
fi
ARCH="$(dpkg --print-architecture)" || exit 1
case "$ARCH" in
  amd64)
    DEVICE=MiniPC; RUST_ARCH=x86_64
    HASH=2396728c7302004f6e3a80db4d6c977ea4735695f781ad4244efccfafce7e629
    ANY_HASH=133defb9d4902f3659025e9fa3d5847a663988a2c2faacbfe18b6b3fb188a737
    RUST_HASH=351ad84e10042e061170287ef5332c9fd8d2c8a41596441ea1fefbc452f4f26f
    ;;
  arm64)
    DEVICE=Raspberry; RUST_ARCH=aarch64
    HASH=d22988b84e588819826befdc2eb7ec42af622e66ca92472eb1ea3eda68710ed2
    ANY_HASH=f4da03e30e7f439b7358fcea0e2c27288709fdc0b6d57849f21db0cc11f3abd5
    RUST_HASH=3d9e5f106b7844a306f6b7041075c47510693b62b3aff3b37d69edb99e5d2520
    ;;
  *) echo "Arquitetura não homologada: $ARCH" >&2; exit 2;;
esac
DMEAL="dmeal-app-$VERSION-$ARCH.deb"
ANYDESK="anydesk_${ANYDESK_VERSION}-1_$ARCH.deb"
RUSTDESK="rustdesk-$RUSTDESK_VERSION-$RUST_ARCH.deb"
ANY_URL="https://deb.anydesk.com/pool/main/a/anydesk/anydesk_${ANYDESK_VERSION}_$ARCH.deb"
RUST_URL="https://github.com/rustdesk/rustdesk/releases/download/$RUSTDESK_VERSION/$RUSTDESK"
PACKAGE_DIR="${DMEAL_PACKAGE_DIR:-$SCRIPT_DIR}"
verify_package(){
  local file=$1 pkg=$2 ver=$3 hash=$4
  printf '%s  %s\n' "$hash" "$file" | sha256sum -c || return 1
  [[ "$(dpkg-deb -f "$file" Package)" == "$pkg" &&
     "$(dpkg-deb -f "$file" Architecture)" == "$ARCH" &&
     "$(dpkg-deb -f "$file" Version)" == "$ver" ]]
}
if [[ "$MODE" == "--check" ]]; then
  printf 'Perfil: %s\nArquitetura: %s\nAnyDesk: %s\nRustDesk: %s\ndMeal: %s\n' "$DEVICE" "$ARCH" "$ANYDESK" "$RUSTDESK" "$DMEAL"
  for spec in "$ANYDESK|anydesk|$ANYDESK_VERSION|$ANY_HASH" "$RUSTDESK|rustdesk|$RUSTDESK_VERSION|$RUST_HASH" "$DMEAL|d-meal|$VERSION|$HASH"; do
    IFS='|' read -r file pkg ver hash <<< "$spec"
    if [[ -f "$PACKAGE_DIR/$file" ]]; then
      verify_package "$PACKAGE_DIR/$file" "$pkg" "$ver" "$hash" || { echo "[ERRO] Pacote inválido: $file"; exit 1; }
      dpkg-deb -f "$PACKAGE_DIR/$file" Package Version Architecture
    else
      printf '[INFO] %s não está local; será baixado durante a instalação.\n' "$file"
    fi
  done
  exit 0
fi
umask 077
LOG_DIR="${HOME}/.local/state/grsa-dmeal"
mkdir -p "$LOG_DIR" || exit 1
LOG="$LOG_DIR/install-$(date +%Y%m%d-%H%M%S)-$$.log"
exec > >(tee -a "$LOG") 2>&1
STEP=PRECHECK
declare -a RESULTS=()
ERRORS=0
WARNINGS=0
say(){ printf '[%s][%s][INFO] %s\n' "$(date +%T)" "$STEP" "$*"; }
ok(){ printf '[%s][%s][OK] %s\n' "$(date +%T)" "$STEP" "$*"; }
warn(){ printf '[%s][%s][AVISO] %s\n' "$(date +%T)" "$STEP" "$*"; WARNINGS=$((WARNINGS+1)); }
err(){ printf '[%s][%s][ERRO] %s\n' "$(date +%T)" "$STEP" "$*" >&2; }
summary(){
  printf '\n=== RESUMO DA INSTALAÇÃO ===\n'
  printf '%s\n' "${RESULTS[@]}"
  printf 'Falhas: %s | Avisos: %s\nLog: %s\n' "$ERRORS" "$WARNINGS" "$LOG"
}
fail(){ err "$*"; RESULTS+=("$STEP: ERRO - $*"); ERRORS=$((ERRORS+1)); summary; exit 1; }
stage(){
  STEP=$1; shift
  say "Iniciando etapa."
  local rc=0 before=$WARNINGS
  "$@" || rc=$?
  if (( rc == 0 )); then
    ok "Etapa concluída."
    if (( WARNINGS > before )); then
      RESULTS+=("$STEP: OK COM AVISO")
    else
      RESULTS+=("$STEP: OK")
    fi
  else
    err "Etapa falhou (código $rc); consulte as mensagens acima."
    RESULTS+=("$STEP: ERRO (código $rc)")
    ERRORS=$((ERRORS+1))
  fi
  return "$rc"
}
ask(){ local answer; [[ -t 0 ]] || return 1; read -r -p "$1 [s/N] " answer; [[ "${answer,,}" == s || "${answer,,}" == sim ]]; }
run(){
  local rc=0
  printf '[%s] > ' "$STEP"; printf '%q ' "$@"; printf '\n'
  "$@" || rc=$?
  if (( rc != 0 )); then err "Comando retornou código $rc: $1"; fi
  return "$rc"
}
download(){ local url=$1 dest=$2; rm -f -- "$dest.part"; run wget --tries=3 --timeout=30 -O "$dest.part" "$url" && mv -- "$dest.part" "$dest"; }
installed(){ [[ "$(dpkg-query -W -f='${Status}' "$1" 2>/dev/null || true)" == "install ok installed" ]]; }
version(){ dpkg-query -W -f='${Version}' "$1" 2>/dev/null || true; }
verify_deb(){ [[ "$(dpkg-deb -f "$1" Package)" == "$2" && "$(dpkg-deb -f "$1" Architecture)" == "$ARCH" ]]; }
apt_install(){ run sudo apt install -y "$@"; }
MINISIGN_REPAIRED=0
repair_minipc(){
  warn "MiniPC: minisign indisponível via APT. O POP legado usa binário 0.11 externo e equivs."
  ask "Aplicar o procedimento legado de minisign após validação interna?" || return 1
  (
    cd "$WORK" || exit 1
    download "https://github.com/jedisct1/minisign/releases/download/0.11/minisign-0.11-linux.tar.gz" minisign-0.11-linux.tar.gz || exit 1
    run tar -xzf minisign-0.11-linux.tar.gz || exit 1
    # Verificar que o binário realmente roda antes de declarar a dependência satisfeita.
    run minisign-linux/x86_64/minisign -v || exit 1
    run sudo mv minisign-linux/x86_64/minisign /usr/local/bin/ || exit 1
    run sudo chmod +x /usr/local/bin/minisign || exit 1
    run sudo apt install -y equivs || exit 1
    run equivs-control minisign.control || exit 1
    run sed -i 's/Package: <package name; defaults to equivs-dummy>/Package: minisign/' minisign.control || exit 1
    run sed -i 's/# Version: <enter version here; defaults to 1.0>/Version: 0.11/' minisign.control || exit 1
    grep -qx 'Package: minisign' minisign.control || exit 1
    grep -qx 'Version: 0.11' minisign.control || exit 1
    run equivs-build minisign.control || exit 1
    run sudo apt install -y ./minisign_0.11_all.deb || exit 1
  )
}
repair_raspberry(){
  say "Raspberry: atualizando dependências conforme POP."
  # universe pertence ao Ubuntu, não ao Raspberry Pi OS/Debian.
  if [[ "$OS_ID" == ubuntu ]] && ! apt-cache show minisign >/dev/null 2>&1; then
    command -v add-apt-repository >/dev/null || apt_install software-properties-common || return 1
    run sudo add-apt-repository -y universe || return 1
    run sudo apt-get -o APT::Update::Error-Mode=any update || return 1
  fi
  run apt-cache policy minisign
  if apt_install minisign; then return 0; fi
  if [[ "$OS_ID" != ubuntu ]]; then
    say "Sem minisign no repositório Debian; não misturaremos pacotes Ubuntu."
    return 1
  fi
  say "Pacote indisponível: tentativa com minisign 0.11-1 ARM64 (adaptação arquitetural do POP)."
  (
    cd "$WORK" || exit 1
    download "https://ports.ubuntu.com/ubuntu-ports/pool/universe/m/minisign/minisign_0.11-1_arm64.deb" minisign_0.11-1_arm64.deb || exit 1
    verify_deb ./minisign_0.11-1_arm64.deb minisign || exit 1
    run sudo apt install -y ./minisign_0.11-1_arm64.deb
  )
}
repair_minisign(){
  if (( MINISIGN_REPAIRED )); then return 1; fi
  MINISIGN_REPAIRED=1
  case "$ARCH" in
    amd64) repair_minipc ;;
    arm64) repair_raspberry ;;
  esac || return 1
  installed minisign || return 1
  command -v minisign >/dev/null && run minisign -v
}
check_id(){
  local id
  id="$(timeout 15 anydesk --get-id 2>/dev/null | tr -d '[:space:]' || true)"
  [[ "$id" =~ ^[0-9]{6,}$ ]]
}
check_anydesk(){
  if check_id; then ok "AnyDesk gerou um ID (não registrado no log)."; return 0; fi
  say "AnyDesk sem ID. Verifique rede e sessão gráfica."
  if command -v nmcli >/dev/null && nmcli connection show "Wired connection 1" >/dev/null 2>&1; then
    if ask "Aplicar o DNS do POP (Google DNS; pode interromper o acesso remoto)?"; then
      run sudo nmcli connection modify "Wired connection 1" ipv4.dns "8.8.8.8 8.8.4.4" ipv4.ignore-auto-dns yes &&
      run sudo nmcli connection up "Wired connection 1" || return 1
      sleep 5
      check_id && { ok "AnyDesk gerou um ID."; return 0; }
    fi
  fi
  warn "ID do AnyDesk não confirmado; acesso remoto requer validação."
  return 0
}
[[ $EUID != 0 ]] || fail "Execute como usuário normal; o script solicita sudo quando necessário."
command -v sudo >/dev/null && command -v wget >/dev/null || fail "sudo e wget são necessários."
OS_ID="$(. /etc/os-release; printf '%s' "${ID:-unknown}")"
case "$OS_ID" in ubuntu|debian|raspbian) ;; *) fail "Distribuição não homologada: $OS_ID";; esac
printf '\n=== GRSA - DMEAL UNIVERSAL INSTALLER v1.1.1 ===\n'
say "Perfil: $DEVICE ($ARCH) | SO: $OS_ID | dMeal: $VERSION"
say "Host: $(hostname) | SO: $(. /etc/os-release; printf '%s' "${PRETTY_NAME:-unknown}") | kernel: $(uname -r)"
say "Este instalador modifica pacotes do sistema; não configura senhas de acesso remoto automaticamente."
ask "Iniciar a instalação?" || exit 0
# Valide a execução real: sudo -v pode solicitar senha mesmo quando NOPASSWD
# permite executar comandos administrativos.
if sudo -n true 2>/dev/null; then
  ok "Autorização sudo disponível sem nova solicitação de senha."
else
  say "Autenticação administrativa necessária."
  sudo true || fail "Não foi possível obter autorização sudo."
  ok "Autorização sudo confirmada."
fi
STEP=01_CONTA_SUPORTE
say "Configurando conta local suporte."
# Gerenciamento da conta local de suporte. Nunca use senha em argumentos ou logs.
if grep -q '^suporte:' /etc/passwd; then
  if ask "Alterar agora a senha da conta local suporte?"; then
    [[ -t 0 && -r /dev/tty && -w /dev/tty ]] || fail "A troca de senha requer um terminal interativo."
    say "Informe a nova senha de suporte e confirme-a quando solicitado. A digitação fica oculta."
    sudo passwd suporte </dev/tty >/dev/tty 2>&1 || fail "Não foi possível atualizar a senha da conta suporte."
    ok "Senha da conta local suporte atualizada."
  else
    say "Troca de senha ignorada; mantenha a credencial vigente."
  fi
  if ! id -nG suporte | tr ' ' '\n' | grep -qx sudo; then
    if ask "A conta suporte não pertence ao grupo sudo. Conceder privilégios administrativos?"; then
      grep -q '^sudo:' /etc/group || fail "Grupo sudo local não encontrado; verifique a política administrativa da distribuição."
      [[ "$(sudo passwd -S suporte | awk '{print $2}')" == P ]] || fail "Conta suporte sem senha ativa; defina a senha antes de conceder sudo."
      run sudo usermod -aG sudo suporte || fail "Não foi possível conceder privilégios à conta suporte."
      id -nG suporte | tr ' ' '\n' | grep -qx sudo || fail "Grupo sudo não confirmado para suporte."
      run sudo -l -U suporte || fail "A política sudoers não autoriza suporte; verifique a configuração da distribuição."
      ok "Conta suporte incluída no grupo sudo."
    else
      fail "Conta suporte sem privilégios administrativos; configuração recusada."
    fi
  fi
else
  # Não criar conta local que conflite com uma identidade de AD/LDAP.
  if getent passwd suporte >/dev/null; then
    fail "Identidade suporte encontrada fora das contas locais. Nenhuma conta foi criada."
  fi
  if ask "Conta suporte inexistente. Criar conta local com privilégios administrativos via sudo?"; then
    [[ -t 0 && -r /dev/tty && -w /dev/tty ]] || fail "A criação da conta requer um terminal interativo."
    grep -q '^sudo:' /etc/group || fail "Grupo sudo local não encontrado; verifique a política administrativa da distribuição."
    say "Criando a conta local suporte com diretório pessoal e Bash."
    run sudo useradd -m -s /bin/bash suporte || fail "Não foi possível criar a conta suporte."
    say "Informe a senha master de suporte aprovada internamente e confirme-a. A digitação fica oculta."
    if ! sudo passwd suporte </dev/tty >/dev/tty 2>&1; then
      fail "Não foi possível definir a senha. A conta foi criada, mas não recebeu permissões administrativas."
    fi
    run sudo usermod -aG sudo suporte || fail "Conta criada, mas não foi possível conceder privilégios de sudo."
    id -nG suporte | tr ' ' '\n' | grep -qx sudo || fail "Grupo sudo não confirmado para suporte."
    run sudo -l -U suporte || fail "A política sudoers não autoriza suporte; verifique a configuração da distribuição."
    ok "Conta local suporte criada e incluída no grupo sudo."
    say "O usuário deve abrir uma nova sessão para obter as permissões do grupo."
  else
    fail "Criação da conta suporte recusada; instalação interrompida."
  fi
fi
if [[ "$(id -un)" == suporte ]]; then
  say "Nas próximas solicitações de sudo, utilize a senha vigente da conta suporte."
fi
# A conta precisa estar ativa e administradora; a senha nunca passa pelo log.
[[ "$(sudo passwd -S suporte | awk '{print $2}')" == P ]] || fail "Conta suporte sem senha ativa."
id -nG suporte | tr ' ' '\n' | grep -qx sudo || fail "Grupo sudo não confirmado."
run sudo -l -U suporte || fail "Política sudoers não validada."
RESULTS+=("$STEP: OK")
ok "Conta de suporte validada."
WORK="$(mktemp -d)" || fail "Falha ao criar pasta temporária."
trap 'rm -rf -- "$WORK"' EXIT
trap 'err "Instalação interrompida"; summary; exit 130' INT TERM

apt_refresh(){ run sudo apt-get -o APT::Update::Error-Mode=any update; }
raspberry_dependencies(){
  apt_refresh || return 21
  repair_raspberry || return 22
  installed minisign && command -v minisign >/dev/null && run minisign -v || return 23
}
if [[ "$ARCH" == arm64 ]]; then
  stage 02_DEPENDENCIAS_RASPBERRY raspberry_dependencies || {
    RESULTS+=("03_ANYDESK: NÃO EXECUTADO" "04_RUSTDESK: NÃO EXECUTADO" "05_DMEAL: NÃO EXECUTADO")
    summary; exit 1
  }
else
  STEP=02_DEPENDENCIAS_MINIPC
  say "Atualização preventiva dispensada; somente em falha de instalação."
  RESULTS+=("$STEP: SOB DEMANDA")
fi

prepare_package(){
  local file=$1 pkg=$2 ver=$3 hash=$4 url=$5
  if [[ -f "$PACKAGE_DIR/$file" ]]; then
    say "Usando pacote local: $file"
    run cp -- "$PACKAGE_DIR/$file" "$WORK/$file" || return 31
  else
    say "Baixando $file."
    download "$url" "$WORK/$file" || { err "Falha no download: $file"; return 32; }
  fi
  verify_package "$WORK/$file" "$pkg" "$ver" "$hash" || { err "SHA-256, arquitetura, nome ou versão inválidos: $file"; return 33; }
}
install_package(){
  local file=$1 pkg=$2 ver=$3 hash=$4 url=$5
  if installed "$pkg" && dpkg --compare-versions "$(version "$pkg")" ge "$ver"; then
    ok "$pkg $(version "$pkg") já instalado; não será feito downgrade."
    return 0
  fi
  prepare_package "$file" "$pkg" "$ver" "$hash" "$url" || return "$?"
  if ! apt_install "$WORK/$file" 2>&1 | tee "$WORK/$pkg-apt.log"; then
    warn "Primeira tentativa de instalação de $pkg falhou; iniciando recuperação."
    if [[ "$ARCH" == amd64 ]]; then
      say "MiniPC: atualização de índices APT acionada pela falha."
      apt_refresh || return 41
    fi
    if [[ "$pkg" == d-meal ]] && grep -qi minisign "$WORK/$pkg-apt.log" && ! installed minisign; then
      # Preferir pacote nativo da distribuição; preservar a rotina POP como fallback.
      if ! apt_install minisign; then
        repair_minisign || return 42
      fi
    else
      run sudo apt --fix-broken install -y || return 43
    fi
    apt_install "$WORK/$file" || return 44
  fi
  installed "$pkg" && dpkg --compare-versions "$(version "$pkg")" ge "$ver" || { err "Validação de instalação falhou: $pkg"; return 45; }
  ok "$pkg $(version "$pkg") instalado."
}
service_check(){
  local svc=$1
  if command -v systemctl >/dev/null && systemctl is-active --quiet "$svc"; then
    ok "Serviço $svc ativo."
  else
    warn "Serviço $svc não confirmado como ativo. Verifique: systemctl status $svc"
  fi
}
install_anydesk(){
  install_package "$ANYDESK" anydesk "$ANYDESK_VERSION" "$ANY_HASH" "$ANY_URL" || return "$?"
  service_check anydesk.service
  check_anydesk || warn "Correção de rede não concluída."
}
install_rustdesk(){
  install_package "$RUSTDESK" rustdesk "$RUSTDESK_VERSION" "$RUST_HASH" "$RUST_URL" || return "$?"
  service_check rustdesk.service
}
install_dmeal(){
  install_package "$DMEAL" d-meal "$VERSION" "$HASH" "$BASE_URL/$DMEAL" || return "$?"
  service_check dmeal-updater.path
}
stage 03_ANYDESK install_anydesk || true
stage 04_RUSTDESK install_rustdesk || true
stage 05_DMEAL install_dmeal || true
STEP=FINAL
say "Valide a sessão gráfica, IDs e conexão dos aplicativos remotos e a exibição do cardápio. Configure credenciais de acesso remoto pelo procedimento interno."
summary
if (( ERRORS > 0 )); then exit 1; fi
exit 0
