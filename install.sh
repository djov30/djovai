#!/usr/bin/env bash
set -euo pipefail

# ============================================================
#  djovai — super agent installer
#  curl -fsSL https://djovai.ai/install.sh | bash
# ============================================================

DJOVAI_VERSION="${DJOVAI_VERSION:-latest}"
DJOVAI_HOME="${DJOVAI_HOME:-$HOME/.djovai}"
DJOVAI_BIN="$DJOVAI_HOME/bin"
DJOVAI_REPO="https://github.com/djov30/djovai"
INSTALL_METHOD="${INSTALL_METHOD:-pip}"
DRY_RUN="${DRY_RUN:-0}"
NON_INTERACTIVE="${NON_INTERACTIVE:-0}"
[[ ! -t 0 ]] && NON_INTERACTIVE=1   # piped stdin (curl | bash)

# ── colors ───────────────────────────────────────────────────
_reset="\033[0m"
_bold="\033[1m"
_cyan="\033[36m"
_green="\033[32m"
_yellow="\033[33m"
_red="\033[31m"
_dim="\033[2m"

info()    { printf "  ${_cyan}▸${_reset} %s\n" "$*"; }
success() { printf "  ${_green}✔${_reset} ${_bold}%s${_reset}\n" "$*"; }
warn()    { printf "  ${_yellow}⚠${_reset}  %s\n" "$*" >&2; }
error()   { printf "  ${_red}✖${_reset} ${_bold}%s${_reset}\n" "$*" >&2; exit 1; }
dim()     { printf "  ${_dim}%s${_reset}\n" "$*"; }

run() {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf "  ${_dim}[dry-run] %s${_reset}\n" "$*"
  else
    "$@"
  fi
}

# ── banner ───────────────────────────────────────────────────
banner() {
  printf "\n"
  printf "  ${_bold}${_cyan}██████╗      ██╗ ██████╗ ██╗   ██╗ █████╗ ██╗${_reset}\n"
  printf "  ${_bold}${_cyan}██╔══██╗     ██║██╔═══██╗██║   ██║██╔══██╗██║${_reset}\n"
  printf "  ${_bold}${_cyan}██║  ██║     ██║██║   ██║██║   ██║███████║██║${_reset}\n"
  printf "  ${_bold}${_cyan}██║  ██║██   ██║██║   ██║╚██╗ ██╔╝██╔══██║██║${_reset}\n"
  printf "  ${_bold}${_cyan}██████╔╝╚█████╔╝╚██████╔╝ ╚████╔╝ ██║  ██║██║${_reset}\n"
  printf "  ${_bold}${_cyan}╚═════╝  ╚════╝  ╚═════╝   ╚═══╝  ╚═╝  ╚═╝╚═╝${_reset}\n"
  printf "\n"
  printf "  ${_bold}Super Agent${_reset}  ${_dim}v${DJOVAI_VERSION}${_reset}\n"
  printf "\n"
}

# ── arg parsing ───────────────────────────────────────────────
for arg in "$@"; do
  case "$arg" in
    --dry-run)         DRY_RUN=1 ;;
    --non-interactive) NON_INTERACTIVE=1 ;;
    --method=*)        INSTALL_METHOD="${arg#*=}" ;;
    --version=*)       DJOVAI_VERSION="${arg#*=}" ;;
    --help|-h)
      echo "Usage: install.sh [--dry-run] [--non-interactive] [--method=pip|uv|git] [--version=X.Y.Z]"
      exit 0 ;;
  esac
done

# ── platform detection ────────────────────────────────────────
detect_platform() {
  OS="$(uname -s)"
  ARCH="$(uname -m)"
  case "$OS" in
    Darwin) PLATFORM="macos" ;;
    Linux)  PLATFORM="linux" ;;
    *)      error "Unsupported OS: $OS" ;;
  esac
  case "$ARCH" in
    x86_64|amd64)   ARCH="x86_64" ;;
    arm64|aarch64)  ARCH="aarch64" ;;
    *)              error "Unsupported architecture: $ARCH" ;;
  esac
}

# ── dependency helpers ────────────────────────────────────────
has() { command -v "$1" &>/dev/null; }

require_python() {
  local min_major=3 min_minor=11

  if has python3; then
    local ver
    ver="$(python3 -c 'import sys; print(f"{sys.version_info.major}.{sys.version_info.minor}")')"
    local major="${ver%%.*}" minor="${ver#*.}"
    if (( major > min_major || (major == min_major && minor >= min_minor) )); then
      PYTHON="python3"
      success "Python $ver detected"
      return
    fi
  fi

  info "Installing Python 3.11+..."
  case "$PLATFORM" in
    macos)
      if has brew; then
        run brew install python@3.11
      else
        error "Homebrew not found. Install it from https://brew.sh then re-run."
      fi ;;
    linux)
      if has apt-get; then
        run sudo apt-get update -qq && run sudo apt-get install -y python3.11 python3.11-venv
      elif has dnf; then
        run sudo dnf install -y python3.11
      elif has pacman; then
        run sudo pacman -S --noconfirm python
      else
        error "Could not detect package manager. Install Python 3.11+ manually."
      fi ;;
  esac

  PYTHON="python3"
}

install_uv() {
  if has uv; then
    success "uv detected ($(uv --version | head -1))"
    return
  fi
  info "Installing uv (fast Python package manager)..."
  run curl -fsSL https://astral.sh/uv/install.sh | sh
  export PATH="$HOME/.cargo/bin:$PATH"
  has uv || error "uv installation failed — install manually: https://github.com/astral-sh/uv"
  success "uv installed"
}

require_node() {
  local min=22
  if has node; then
    local ver; ver="$(node --version | sed 's/v//' | cut -d. -f1)"
    if (( ver >= min )); then
      success "Node.js v$(node --version | sed 's/v//') detected"
      return
    fi
    warn "Node.js v$ver found but v$min+ required"
  fi
  info "Installing Node.js $min LTS..."
  case "$PLATFORM" in
    macos) run brew install node@$min ;;
    linux)
      run curl -fsSL https://deb.nodesource.com/setup_${min}.x | sudo -E bash -
      run sudo apt-get install -y nodejs ;;
  esac
  has node || error "Node.js installation failed."
  success "Node.js $(node --version) installed"
}

# ── install methods ───────────────────────────────────────────
install_via_uv() {
  install_uv
  info "Creating djovai environment at $DJOVAI_HOME/env ..."
  run uv venv "$DJOVAI_HOME/env" --python 3.11 --quiet

  local pkg="git+$DJOVAI_REPO.git"
  [[ "$DJOVAI_VERSION" != "latest" ]] && pkg="git+$DJOVAI_REPO.git@$DJOVAI_VERSION"

  info "Installing djovai from GitHub..."
  run uv pip install --quiet --python "$DJOVAI_HOME/env/bin/python" "$pkg"

  # create wrapper script
  [[ "$DRY_RUN" == "0" ]] && cat > "$DJOVAI_BIN/djovai" <<'WRAPPER'
#!/usr/bin/env bash
exec "$HOME/.djovai/env/bin/python" -m djovai "$@"
WRAPPER
  [[ "$DRY_RUN" == "0" ]] && chmod +x "$DJOVAI_BIN/djovai"
  success "djovai installed via uv"
}

install_via_pip() {
  require_python
  info "Creating virtualenv at $DJOVAI_HOME/env ..."
  run "$PYTHON" -m venv "$DJOVAI_HOME/env"

  local pip="$DJOVAI_HOME/env/bin/pip"
  local pkg="git+$DJOVAI_REPO.git"
  [[ "$DJOVAI_VERSION" != "latest" ]] && pkg="git+$DJOVAI_REPO.git@$DJOVAI_VERSION"

  info "Installing djovai from GitHub..."
  run "$pip" install --quiet "$pkg"

  [[ "$DRY_RUN" == "0" ]] && cat > "$DJOVAI_BIN/djovai" <<'WRAPPER'
#!/usr/bin/env bash
exec "$HOME/.djovai/env/bin/python" -m djovai "$@"
WRAPPER
  [[ "$DRY_RUN" == "0" ]] && chmod +x "$DJOVAI_BIN/djovai"
  success "djovai installed via pip"
}

install_via_git() {
  require_python
  install_uv

  local dest="$DJOVAI_HOME/src"
  if [[ -d "$dest/.git" ]]; then
    info "Updating existing clone..."
    run git -C "$dest" stash
    run git -C "$dest" pull --ff-only
    run git -C "$dest" stash pop 2>/dev/null || true
  else
    info "Cloning djovai..."
    run git clone --depth 1 "$DJOVAI_REPO" "$dest" || \
      run git clone --depth 1 "${DJOVAI_REPO/git@github.com:/https:\/\/github.com\/}" "$dest"
  fi

  info "Building from source..."
  run uv venv "$DJOVAI_HOME/env" --python 3.11 --quiet
  run uv pip install --quiet --python "$DJOVAI_HOME/env/bin/python" -e "$dest"

  [[ "$DRY_RUN" == "0" ]] && cat > "$DJOVAI_BIN/djovai" <<'WRAPPER'
#!/usr/bin/env bash
exec "$HOME/.djovai/env/bin/python" -m djovai "$@"
WRAPPER
  [[ "$DRY_RUN" == "0" ]] && chmod +x "$DJOVAI_BIN/djovai"
  success "djovai installed from source"
}

# ── config scaffolding ────────────────────────────────────────
scaffold_config() {
  local cfg="$DJOVAI_HOME/config.yaml"
  local env_file="$DJOVAI_HOME/.env"

  if [[ ! -f "$cfg" ]]; then
    [[ "$DRY_RUN" == "0" ]] && cat > "$cfg" <<'YAML'
# djovai configuration
model: claude-sonnet-4-6
temperature: 1.0
max_tokens: 8096
tools:
  - bash
  - web_search
  - file_read
  - file_write
memory:
  enabled: true
  path: ~/.djovai/memory
log_level: info
YAML
    success "Config written to $cfg"
  else
    dim "Config already exists — skipping"
  fi

  if [[ ! -f "$env_file" ]]; then
    [[ "$DRY_RUN" == "0" ]] && cat > "$env_file" <<'ENV'
# djovai environment variables
# ANTHROPIC_API_KEY=sk-ant-...
# DJOVAI_MODEL=claude-sonnet-4-6
ENV
    [[ "$DRY_RUN" == "0" ]] && chmod 0600 "$env_file"
    success ".env created at $env_file (mode 0600)"
  fi
}

# ── shell PATH integration ────────────────────────────────────
configure_shell() {
  local export_line="export PATH=\"\$HOME/.djovai/bin:\$PATH\""
  local sourced=0

  for rc in "$HOME/.zshrc" "$HOME/.bashrc" "$HOME/.bash_profile" "$HOME/.config/fish/config.fish"; do
    [[ ! -f "$rc" ]] && continue
    if grep -q "djovai/bin" "$rc" 2>/dev/null; then
      dim "PATH already set in $rc"
      sourced=1
      continue
    fi
    if [[ "$rc" == *fish* ]]; then
      local fish_line="fish_add_path \$HOME/.djovai/bin"
      [[ "$DRY_RUN" == "0" ]] && echo "$fish_line" >> "$rc"
    else
      [[ "$DRY_RUN" == "0" ]] && printf "\n# djovai\n%s\n" "$export_line" >> "$rc"
    fi
    success "PATH added to $rc"
    sourced=1
  done

  if [[ "$sourced" == "0" ]]; then
    warn "Could not detect shell profile — add this manually:"
    printf "\n    %s\n\n" "$export_line"
  fi
}

# ── api key prompt ────────────────────────────────────────────
prompt_api_key() {
  [[ "$NON_INTERACTIVE" == "1" ]] && return
  [[ -n "${ANTHROPIC_API_KEY:-}" ]] && { success "ANTHROPIC_API_KEY already set in environment"; return; }

  local env_file="$DJOVAI_HOME/.env"
  if grep -q "^ANTHROPIC_API_KEY=sk-" "$env_file" 2>/dev/null; then
    success "API key already configured"
    return
  fi

  printf "\n  ${_bold}Anthropic API key${_reset} ${_dim}(get one at console.anthropic.com)${_reset}\n"
  printf "  Enter key (or press Enter to skip): "
  read -r -s key
  printf "\n"

  if [[ -n "$key" ]]; then
    [[ "$DRY_RUN" == "0" ]] && sed -i.bak "s|# ANTHROPIC_API_KEY=.*|ANTHROPIC_API_KEY=$key|" "$env_file" \
      && rm -f "${env_file}.bak"
    success "API key saved to $env_file"
  else
    warn "Skipped — set ANTHROPIC_API_KEY in $env_file before running djovai"
  fi
}

# ── post-install check ────────────────────────────────────────
verify_install() {
  local bin="$DJOVAI_BIN/djovai"
  if [[ "$DRY_RUN" == "1" ]]; then
    info "[dry-run] would verify: $bin --version"
    return
  fi
  if [[ -x "$bin" ]]; then
    success "djovai binary verified at $bin"
  else
    warn "Binary not found at $bin — PATH may need reload"
  fi
}

# ── main ──────────────────────────────────────────────────────
main() {
  banner
  detect_platform
  info "Platform: $PLATFORM/$ARCH  |  Method: $INSTALL_METHOD  |  Dry-run: $DRY_RUN"
  printf "\n"

  # create directory structure
  run mkdir -p "$DJOVAI_HOME/bin" "$DJOVAI_HOME/memory" "$DJOVAI_HOME/logs"

  case "$INSTALL_METHOD" in
    uv)  install_via_uv ;;
    pip) install_via_pip ;;
    git) install_via_git ;;
    *)   error "Unknown install method: $INSTALL_METHOD  (use uv|pip|git)" ;;
  esac

  scaffold_config
  prompt_api_key
  configure_shell
  verify_install

  printf "\n"
  printf "  ${_bold}${_green}djovai is ready.${_reset}\n\n"
  printf "  Reload your shell, then run:\n\n"
  printf "    ${_bold}djovai${_reset}          — start the agent\n"
  printf "    ${_bold}djovai chat${_reset}     — interactive chat mode\n"
  printf "    ${_bold}djovai run <task>${_reset} — one-shot task\n"
  printf "    ${_bold}djovai --help${_reset}   — all options\n"
  printf "\n"
  printf "  Config:  ${_dim}$DJOVAI_HOME/config.yaml${_reset}\n"
  printf "  API key: ${_dim}$DJOVAI_HOME/.env${_reset}\n"
  printf "\n"
}

main "$@"
