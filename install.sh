#!/usr/bin/env bash
# ==============================================================================
# ALL-IN-ONE PINK TERMINAL SETUP FOR MACOS
# Safe, idempotent, manifest-tracked installer with symlink protection.
# ==============================================================================

set -euo pipefail

# --- Pretty Pink ANSI Colors for Installer ---
readonly C_RESET=$'\033[0m'
readonly C_BOLD=$'\033[1m'
readonly C_HOT_PINK=$'\033[38;5;205m'
readonly C_PASTEL_PINK=$'\033[38;5;218m'
readonly C_ROSE=$'\033[38;5;211m'
readonly C_MINT=$'\033[38;5;121m'
readonly C_LAVENDER=$'\033[38;5;183m'

print_banner() {
  printf '%s\n' "${C_HOT_PINK}"
  printf '  ╭─────────────────────────────────────────────────────────────╮\n'
  printf '  │   🌸 ✨  MACOS TERMINAL - PINK AS HELL SETUP  ✨ 🌸        │\n'
  printf '  │       Powerlevel10k + Nerd Fonts + Aesthetic Pink UI       │\n'
  printf '  ╰─────────────────────────────────────────────────────────────╯\n'
  printf '%s\n' "${C_RESET}"
}

log_step()    { printf '%s==>%s %s%s%s\n' "${C_HOT_PINK}" "${C_RESET}" "${C_BOLD}${C_PASTEL_PINK}" "$1" "${C_RESET}"; }
log_sub()     { printf '   %s🌸 %s%s\n' "${C_ROSE}" "$1" "${C_RESET}"; }
log_success() { printf '   %s✨ %s%s\n' "${C_MINT}" "$1" "${C_RESET}"; }
log_warn()    { printf '   %s⚠️  %s%s\n' "${C_LAVENDER}" "$1" "${C_RESET}"; }

# --- Check Operating System ---
if [[ "$(uname -s)" != "Darwin" ]]; then
  printf '%s⚠️  Notice: This script is tailored for macOS.%s\n' "${C_HOT_PINK}" "${C_RESET}"
  printf 'Proceeding with shell & font setup, skipping macOS-only defaults.\n'
  IS_MAC=false
else
  IS_MAC=true
fi

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/pink-mac-terminal"
BACKUP_DIR="${STATE_DIR}/original-backup"
MANIFEST_FILE="${STATE_DIR}/manifest.tsv"

# Check if a target path is already recorded in the original-state manifest.
# Preserves the true pre-install snapshot across repeated install.sh runs.
manifest_has_target() {
  local target="$1"
  [[ -f "$MANIFEST_FILE" ]] && awk -F'\t' -v t="$target" '$2 == t { found=1; exit } END { exit !found }' "$MANIFEST_FILE"
}

# Record original state of a target file before modifying/replacing it.
# If target is a symlink, records its link target without mutating the external file.
backup_target() {
  local target="$1"
  mkdir -p "$BACKUP_DIR"
  touch "$MANIFEST_FILE"

  if manifest_has_target "$target"; then
    return 0
  fi

  if [[ -L "$target" ]]; then
    local link_dest
    link_dest="$(readlink "$target")"
    printf 'SYMLINK\t%s\t%s\n' "$target" "$link_dest" >> "$MANIFEST_FILE"
    log_sub "Recorded symlink ${target} -> ${link_dest} (external target untouched)"
  elif [[ -f "$target" ]]; then
    local rel_path="${target#/}"
    local backup_path="${BACKUP_DIR}/${rel_path}"
    mkdir -p "$(dirname "$backup_path")"
    cp -p "$target" "$backup_path"
    printf 'FILE\t%s\t%s\n' "$target" "$rel_path" >> "$MANIFEST_FILE"
    log_sub "Backed up ${target}"
  else
    printf 'ABSENT\t%s\t-\n' "$target" >> "$MANIFEST_FILE"
  fi
}

# Copy src to dest safely: backs up original state and unlinks any symlink first
# so external dotfiles repositories are never overwritten through symlinks.
safe_copy_file() {
  local src="$1"
  local dest="$2"
  backup_target "$dest"
  mkdir -p "$(dirname "$dest")"
  [[ -L "$dest" ]] && rm -f "$dest"
  cp "$src" "$dest"
}

# Append only lines from src_file that are not already present in dest_file.
append_unique_lines() {
  local dest_file="$1"
  local src_file="$2"
  local tmp_new
  tmp_new="$(mktemp)"

  if [[ -f "$dest_file" ]]; then
    awk 'NR==FNR { seen[$0]=1; next } !seen[$0]++ { print }' "$dest_file" "$src_file" > "$tmp_new"
  else
    awk '!seen[$0]++' "$src_file" > "$tmp_new"
  fi

  local added
  added="$(wc -l < "$tmp_new" | tr -d '[:space:]')"
  if (( added > 0 )); then
    cat "$tmp_new" >> "$dest_file"
  fi
  rm -f "$tmp_new"
  printf '%s\n' "$added"
}

print_banner
mkdir -p "$STATE_DIR"

if [[ -f "$MANIFEST_FILE" ]]; then
  log_sub "Existing original backup detected at ${STATE_DIR}; preserving original snapshot."
  INITIAL_INSTALL=false
else
  log_sub "Initializing original-state backup manifest at ${STATE_DIR}"
  INITIAL_INSTALL=true
fi

# ==============================================================================
# STEP 1: SAFETY BACKUP, AUTOMATED ALIAS/EXPORT PRESERVATION & TERMINAL RESET
# ==============================================================================
log_step "Step 1/5: Safety backup & preservation of existing shell settings..."

SHELL_FILES=(
  ".zshrc" ".zprofile" ".zshenv" ".zlogin"
  ".aliases" ".zsh_aliases" ".bash_profile" ".bashrc" ".p10k.zsh"
)

for file in "${SHELL_FILES[@]}"; do
  if [[ -e "$HOME/$file" || -L "$HOME/$file" ]]; then
    backup_target "$HOME/$file"
  fi
done

ALIAS_DEST="$HOME/.zsh_aliases"
LEGACY_DEST="$HOME/.zsh_custom_legacy"
backup_target "$ALIAS_DEST"
backup_target "$LEGACY_DEST"

# Harvest aliases and custom exports only from the original pre-install snapshot
# so repeated install.sh runs never duplicate entries or scrape generated pink files.
if [[ "$INITIAL_INSTALL" == "true" ]]; then
  TMP_ALIASES="$(mktemp)"
  for file in ".zshrc" ".zprofile" ".bash_profile" ".bashrc"; do
    src="$HOME/$file"
    if [[ -f "$src" ]]; then
      grep -E '^[[:space:]]*alias[[:space:]]+' "$src" >> "$TMP_ALIASES" 2>/dev/null || true
    fi
  done

  if [[ -s "$TMP_ALIASES" ]]; then
    [[ -L "$ALIAS_DEST" ]] && {
      tmp_copy="$(mktemp)"
      [[ -f "$ALIAS_DEST" ]] && cp "$ALIAS_DEST" "$tmp_copy"
      rm -f "$ALIAS_DEST"
      mv "$tmp_copy" "$ALIAS_DEST"
    }
    if [[ ! -f "$ALIAS_DEST" ]]; then
      {
        printf '# ==============================================================================\n'
        printf '# PRESERVED USER ALIASES (Automatically Migrated)\n'
        printf '# ==============================================================================\n'
      } > "$ALIAS_DEST"
    fi
    COUNT="$(append_unique_lines "$ALIAS_DEST" "$TMP_ALIASES")"
    log_success "Preserved ${COUNT} unique aliases into ~/.zsh_aliases!"
  else
    log_sub "No inline aliases found in old shell configs (or already in dedicated file)."
  fi
  rm -f "$TMP_ALIASES"

  TMP_EXPORTS="$(mktemp)"
  for file in ".zshrc" ".zprofile" ".zshenv" ".zlogin" ".bash_profile" ".bashrc"; do
    src="$HOME/$file"
    if [[ -f "$src" ]]; then
      # Skip only exact Oh My Zsh / Powerlevel10k boilerplate rather than any line containing "ZSH".
      grep -E '^[[:space:]]*(export[[:space:]]+|eval[[:space:]]+|source[[:space:]]+|path\+=)' "$src" \
        | grep -vE '^[[:space:]]*(export[[:space:]]+)?(ZSH|ZSH_THEME|plugins)=|oh-my-zsh\.sh|p10k\.zsh|p10k-instant-prompt' \
        >> "$TMP_EXPORTS" 2>/dev/null || true
    fi
  done

  if [[ -s "$TMP_EXPORTS" ]]; then
    [[ -L "$LEGACY_DEST" ]] && {
      tmp_copy="$(mktemp)"
      [[ -f "$LEGACY_DEST" ]] && cp "$LEGACY_DEST" "$tmp_copy"
      rm -f "$LEGACY_DEST"
      mv "$tmp_copy" "$LEGACY_DEST"
    }
    if [[ ! -f "$LEGACY_DEST" ]]; then
      {
        printf '# ==============================================================================\n'
        printf '# PRESERVED USER ENVIRONMENT & PATH SETTINGS\n'
        printf '# ==============================================================================\n'
      } > "$LEGACY_DEST"
    fi
    EXP_COUNT="$(append_unique_lines "$LEGACY_DEST" "$TMP_EXPORTS")"
    log_success "Preserved ${EXP_COUNT} custom export/eval/source lines into ~/.zsh_custom_legacy!"
    log_warn "Review ~/.zsh_custom_legacy if you had multi-line blocks (e.g., if/fi around brew shellenv)."
  fi
  rm -f "$TMP_EXPORTS"

  # Back up Terminal.app preferences before resetting on macOS.
  if [[ "$IS_MAC" == "true" ]]; then
    PLIST_BACKUP="${BACKUP_DIR}/com.apple.Terminal.plist"
    if ! manifest_has_target "com.apple.Terminal"; then
      if defaults export com.apple.Terminal "$PLIST_BACKUP" 2>/dev/null && [[ -s "$PLIST_BACKUP" ]]; then
        printf 'TERMINAL_PLIST\tcom.apple.Terminal\tcom.apple.Terminal.plist\n' >> "$MANIFEST_FILE"
        log_sub "Backed up com.apple.Terminal preferences to ${PLIST_BACKUP}"
      else
        rm -f "$PLIST_BACKUP"
        printf 'TERMINAL_PLIST\tcom.apple.Terminal\t__ABSENT__\n' >> "$MANIFEST_FILE"
        log_sub "No existing com.apple.Terminal preferences to back up."
      fi
    fi
    log_sub "Resetting Terminal.app preferences to factory defaults..."
    defaults delete com.apple.Terminal 2>/dev/null || true
    killall cfprefsd 2>/dev/null || true
    log_success "Terminal settings backed up and reset to factory defaults!"
  fi
else
  log_sub "Skipping alias/export re-harvest and Terminal reset on re-run to preserve original state."
fi

# ==============================================================================
# STEP 2: INSTALL MESLOLGS NF FONTS (REQUIRED FOR P10K ICONS)
# ==============================================================================
log_step "Step 2/5: Installing MesloLGS NF (Nerd Fonts)..."

if [[ "$IS_MAC" == "true" ]]; then
  FONT_DIR="$HOME/Library/Fonts"
else
  FONT_DIR="$HOME/.local/share/fonts"
fi
mkdir -p "$FONT_DIR"

FONTS=(
  "MesloLGS NF Regular.ttf"
  "MesloLGS NF Bold.ttf"
  "MesloLGS NF Italic.ttf"
  "MesloLGS NF Bold Italic.ttf"
)

FONT_BASE_URL="https://github.com/romkatv/powerlevel10k-media/raw/master"

for font in "${FONTS[@]}"; do
  ENCODED_FONT="${font// /%20}"
  TARGET_PATH="$FONT_DIR/$font"
  if [[ ! -f "$TARGET_PATH" ]]; then
    backup_target "$TARGET_PATH"
    log_sub "Downloading $font..."
    tmp_font="$(mktemp)"
    curl -fsSL "$FONT_BASE_URL/$ENCODED_FONT" -o "$tmp_font"
    mv "$tmp_font" "$TARGET_PATH"
  else
    log_sub "$font already present, skipping download."
  fi
done

if command -v fc-cache &>/dev/null; then
  fc-cache -f "$FONT_DIR" 2>/dev/null || true
fi
log_success "MesloLGS NF fonts ready in ${FONT_DIR}!"

# ==============================================================================
# STEP 3: INSTALL OH MY ZSH & PLUGINS
# ==============================================================================
log_step "Step 3/5: Installing Oh My Zsh and plugins..."

if [[ ! -d "$HOME/.oh-my-zsh" ]]; then
  log_sub "Installing Oh My Zsh (unattended)..."
  omz_script="$(mktemp)"
  curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh -o "$omz_script"
  [[ -s "$omz_script" ]] || {
    rm -f "$omz_script"
    printf 'Error: downloaded Oh My Zsh installer is empty.\n' >&2
    exit 1
  }
  RUNZSH=no KEEP_ZSHRC=yes sh "$omz_script" --unattended
  rm -f "$omz_script"
  log_success "Oh My Zsh installed!"
else
  log_sub "Oh My Zsh is already installed."
fi

ZSH_CUSTOM="${ZSH_CUSTOM:-$HOME/.oh-my-zsh/custom}"

# 1. Powerlevel10k theme
if [[ ! -d "$ZSH_CUSTOM/themes/powerlevel10k" ]]; then
  log_sub "Cloning Powerlevel10k..."
  git clone --depth=1 https://github.com/romkatv/powerlevel10k.git "$ZSH_CUSTOM/themes/powerlevel10k"
else
  log_sub "Updating Powerlevel10k..."
  git -C "$ZSH_CUSTOM/themes/powerlevel10k" pull --ff-only 2>/dev/null || true
fi

# 2. zsh-autosuggestions
if [[ ! -d "$ZSH_CUSTOM/plugins/zsh-autosuggestions" ]]; then
  log_sub "Cloning zsh-autosuggestions..."
  git clone --depth=1 https://github.com/zsh-users/zsh-autosuggestions "$ZSH_CUSTOM/plugins/zsh-autosuggestions"
else
  log_sub "Updating zsh-autosuggestions..."
  git -C "$ZSH_CUSTOM/plugins/zsh-autosuggestions" pull --ff-only 2>/dev/null || true
fi

# 3. zsh-syntax-highlighting
if [[ ! -d "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting" ]]; then
  log_sub "Cloning zsh-syntax-highlighting..."
  git clone --depth=1 https://github.com/zsh-users/zsh-syntax-highlighting.git "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting"
else
  log_sub "Updating zsh-syntax-highlighting..."
  git -C "$ZSH_CUSTOM/plugins/zsh-syntax-highlighting" pull --ff-only 2>/dev/null || true
fi

log_success "Oh My Zsh, Powerlevel10k & plugins ready!"

# ==============================================================================
# STEP 4: CONFIGURE POWERLEVEL10K & .ZSHRC
# ==============================================================================
log_step "Step 4/5: Configuring Powerlevel10k (Pink Edition) and ~/.zshrc..."

# Copy .p10k.zsh safely (records backup & unlinks symlink first)
if [[ -f "$SCRIPT_DIR/.p10k.zsh" ]]; then
  safe_copy_file "$SCRIPT_DIR/.p10k.zsh" "$HOME/.p10k.zsh"
  log_sub "Copied custom Pink .p10k.zsh to ${HOME}/.p10k.zsh"
fi

# Unlink ~/.zshrc if symlinked so external dotfiles repos are never overwritten
backup_target "$HOME/.zshrc"
[[ -L "$HOME/.zshrc" ]] && rm -f "$HOME/.zshrc"

# Write pristine ~/.zshrc with all integrations
cat << 'EOF' > "$HOME/.zshrc"
# Enable Powerlevel10k instant prompt. Keep this near the top of ~/.zshrc.
if [[ -r "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh" ]]; then
  source "${XDG_CACHE_HOME:-$HOME/.cache}/p10k-instant-prompt-${(%):-%n}.zsh"
fi

# macOS Homebrew initialization (Apple Silicon & Intel)
if [[ -f /opt/homebrew/bin/brew ]]; then
  eval "$(/opt/homebrew/bin/brew shellenv)"
elif [[ -f /usr/local/bin/brew ]]; then
  eval "$(/usr/local/bin/brew shellenv)"
fi

# Path to your Oh My Zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Set Powerlevel10k theme
ZSH_THEME="powerlevel10k/powerlevel10k"

# Standard Oh My Zsh settings
COMPLETION_WAITING_DOTS="true"
DISABLE_UNTRACKED_FILES_DIRTY="false"

# Plugins
plugins=(
  git
  zsh-autosuggestions
  zsh-syntax-highlighting
)

source $ZSH/oh-my-zsh.sh

# Load Powerlevel10k configuration
[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh

# --- Pink Aesthetic Syntax & Suggestions Customization ---
export ZSH_AUTOSUGGEST_HIGHLIGHT_STYLE='fg=218'

typeset -A ZSH_HIGHLIGHT_STYLES
ZSH_HIGHLIGHT_STYLES[command]='fg=205,bold'            # Vibrant hot pink
ZSH_HIGHLIGHT_STYLES[builtin]='fg=212,bold'            # Pastel pink builtins
ZSH_HIGHLIGHT_STYLES[alias]='fg=219,bold'              # Lavender pink aliases
ZSH_HIGHLIGHT_STYLES[function]='fg=213,bold'           # Bubblegum pink functions
ZSH_HIGHLIGHT_STYLES[single-hyphen-option]='fg=217'     # Soft rose flags
ZSH_HIGHLIGHT_STYLES[double-hyphen-option]='fg=217'
ZSH_HIGHLIGHT_STYLES[single-quoted-argument]='fg=225'   # Pale cotton candy strings
ZSH_HIGHLIGHT_STYLES[double-quoted-argument]='fg=225'
ZSH_HIGHLIGHT_STYLES[back-quoted-argument]='fg=225'
ZSH_HIGHLIGHT_STYLES[path]='fg=211,underline'          # Pretty underline pink paths
ZSH_HIGHLIGHT_STYLES[unknown-token]='fg=197,bold'      # Ruby berry when misspelled

# --- User Aliases & Paths (Preserved & Loaded Automatically) ---
[[ -f ~/.zsh_aliases ]] && source ~/.zsh_aliases
[[ -f ~/.aliases ]] && source ~/.aliases
[[ -f ~/.config/zsh/aliases.zsh ]] && source ~/.config/zsh/aliases.zsh
[[ -f ~/.zsh_custom_legacy ]] && source ~/.zsh_custom_legacy

export PATH="$HOME/.local/bin:$PATH"

# --- Cute Pink Welcome Greeting ---
if [[ -o interactive ]]; then
  echo ""
  echo -e "\033[38;5;218m   /\\_/\\  \033[38;5;205m ✨ Welcome back! ✨ \033[0m"
  echo -e "\033[38;5;218m  ( o.o ) \033[38;5;212m Everything is set and ready to glow! 🌸 \033[0m"
  echo -e "\033[38;5;218m   > ^ <  \033[38;5;219m Have a lovely coding day 💕 \033[0m"
  echo ""
fi
EOF

log_success "${HOME}/.zshrc and ${HOME}/.p10k.zsh configured!"

# ==============================================================================
# STEP 5: APPLY PINK THEME TO TERMINAL.APP
# ==============================================================================
log_step "Step 5/5: Setting up Terminal.app UI (Pink Paradise)..."

THEME_DIR="$HOME/.config/terminal-themes"
mkdir -p "$THEME_DIR"

for theme_file in "PinkParadise.terminal" "PastelSakura.terminal" "PinkParadise.itermcolors"; do
  if [[ -f "$SCRIPT_DIR/$theme_file" ]]; then
    safe_copy_file "$SCRIPT_DIR/$theme_file" "$THEME_DIR/$theme_file"
  fi
done

if [[ "$IS_MAC" == "true" ]]; then
  log_sub "Importing Pink Paradise profile into Terminal.app..."
  open "$THEME_DIR/PinkParadise.terminal"

  # Wait up to 5s for Terminal.app to register the imported profile instead of fixed sleep.
  profile_ready=false
  for _ in {1..10}; do
    if [[ "$(osascript -e 'tell application "Terminal" to exists settings set "Pink Paradise"' 2>/dev/null || true)" == "true" ]]; then
      profile_ready=true
      break
    fi
    sleep 0.5
  done

  if [[ "$profile_ready" == "true" ]]; then
    defaults write com.apple.Terminal "Default Window Settings" -string "Pink Paradise"
    defaults write com.apple.Terminal "Startup Window Settings" -string "Pink Paradise"

    osascript -e '
      tell application "Terminal"
        try
          set default settings to settings set "Pink Paradise"
          repeat with w in windows
            repeat with t in tabs of w
              set current settings of t to settings set "Pink Paradise"
            end repeat
          end repeat
        end try
      end tell
    ' 2>/dev/null || true
    log_success "Pink Paradise is now the active & default Terminal profile!"
  else
    log_warn "Timed out waiting for Terminal.app to register 'Pink Paradise'. Open ${THEME_DIR}/PinkParadise.terminal manually to import."
  fi
fi

printf '\n'
printf '%s═════════════════════════════════════════════════════════════════%s\n' "${C_HOT_PINK}" "${C_RESET}"
printf '%s  🎉 ALL DONE! YOUR TERMINAL IS NOW PINK AS HELL! 💖%s\n' "${C_BOLD}${C_HOT_PINK}" "${C_RESET}"
printf '%s  1. Original backup manifest saved to:%s %s%s%s\n' "${C_ROSE}" "${C_RESET}" "${C_PASTEL_PINK}" "${STATE_DIR}" "${C_RESET}"
printf '%s  2. Preserved aliases loaded from:%s %s~/.zsh_aliases%s\n' "${C_ROSE}" "${C_RESET}" "${C_PASTEL_PINK}" "${C_RESET}"
printf '%s  3. MesloLGS NF Nerd Fonts ready in:%s %s%s%s\n' "${C_ROSE}" "${C_RESET}" "${C_PASTEL_PINK}" "${FONT_DIR}" "${C_RESET}"
printf '%s  4. Powerlevel10k + Pink theme configured (~/.p10k.zsh)%s\n' "${C_ROSE}" "${C_RESET}"
printf '%s  5. Optional presets saved to:%s %s~/.config/terminal-themes/%s\n' "${C_ROSE}" "${C_RESET}" "${C_PASTEL_PINK}" "${C_RESET}"
printf '%s═════════════════════════════════════════════════════════════════%s\n' "${C_HOT_PINK}" "${C_RESET}"
printf '%sTo apply changes immediately, open a new Terminal window or run:%s\n' "${C_PASTEL_PINK}" "${C_RESET}"
printf '%s  exec zsh%s\n\n' "${C_HOT_PINK}" "${C_RESET}"
