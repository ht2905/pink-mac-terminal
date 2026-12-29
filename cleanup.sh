#!/usr/bin/env bash
# ==============================================================================
# PINK TERMINAL BACKUP & MANIFEST ROLLBACK UTILITY
# Cleanly finalizes the installation or restores the exact pre-install state.
# ==============================================================================

set -euo pipefail

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/pink-mac-terminal"
BACKUP_DIR="${STATE_DIR}/original-backup"
MANIFEST_FILE="${STATE_DIR}/manifest.tsv"

# --- Pretty ANSI Colors ---
readonly C_RESET=$'\033[0m'
readonly C_BOLD=$'\033[1m'
readonly C_HOT_PINK=$'\033[38;5;205m'
readonly C_PASTEL_PINK=$'\033[38;5;218m'
readonly C_ROSE=$'\033[38;5;211m'
readonly C_MINT=$'\033[38;5;121m'
readonly C_YELLOW=$'\033[38;5;221m'

log_step()    { printf '%s==>%s %s%s%s\n' "${C_HOT_PINK}" "${C_RESET}" "${C_BOLD}${C_PASTEL_PINK}" "$1" "${C_RESET}"; }
log_sub()     { printf '   %s🌸 %s%s\n' "${C_ROSE}" "$1" "${C_RESET}"; }
log_success() { printf '   %s✨ %s%s\n' "${C_MINT}" "$1" "${C_RESET}"; }
log_warn()    { printf '   %s⚠️  %s%s\n' "${C_YELLOW}" "$1" "${C_RESET}"; }

find_legacy_backups() {
  shopt -s nullglob
  LEGACY_DIRS=("$HOME"/.terminal_pink_backup_*)
  shopt -u nullglob
}

remove_dir_safely() {
  local dir="$1"
  if [[ -d "$dir" ]]; then
    rm -rf "$dir"
    log_success "Removed ${dir}"
  fi
}

print_menu() {
  printf '%s\n' "${C_HOT_PINK}"
  printf '  ╭─────────────────────────────────────────────────────────────╮\n'
  printf '  │        🧹  PINK TERMINAL BACKUP & CLEANUP UTILITY  🧹       │\n'
  printf '  ╰─────────────────────────────────────────────────────────────╯\n'
  printf '%s\n' "${C_RESET}"
  if [[ -f "$MANIFEST_FILE" ]]; then
    printf '%sBackup state:%s %s%s%s\n' "${C_ROSE}" "${C_RESET}" "${C_PASTEL_PINK}" "${STATE_DIR}" "${C_RESET}"
  fi
  if [[ ${#LEGACY_DIRS[@]} -gt 0 ]]; then
    printf '%sLegacy backups found:%s %s%s%s\n' "${C_ROSE}" "${C_RESET}" "${C_PASTEL_PINK}" "${LEGACY_DIRS[*]}" "${C_RESET}"
  fi
  printf '\n%sPlease select an action:%s\n' "${C_BOLD}" "${C_RESET}"
  printf '  %s[1]%s %sFinalize & Delete Backups%s (Keep pink setup active, remove backup snapshots)\n' "${C_HOT_PINK}" "${C_RESET}" "${C_BOLD}" "${C_RESET}"
  if [[ -f "$MANIFEST_FILE" ]]; then
    printf '  %s[2]%s %sFull Rollback / Restore%s (Restore exact pre-install files, symlinks & Terminal plist)\n' "${C_HOT_PINK}" "${C_RESET}" "${C_BOLD}" "${C_RESET}"
  else
    printf '  %s[2]%s %sFull Rollback (unavailable)%s (No manifest.tsv found; legacy backups must be restored manually)\n' "${C_YELLOW}" "${C_RESET}" "${C_BOLD}" "${C_RESET}"
  fi
  printf '  %s[3]%s %sDelete Backups Only%s (Alias for finalize; keep current setup as-is)\n' "${C_HOT_PINK}" "${C_RESET}" "${C_BOLD}" "${C_RESET}"
  printf '  %s[4]%s Cancel\n\n' "${C_HOT_PINK}" "${C_RESET}"
}

action_finalize() {
  log_step "Keeping pink setup active and removing backup snapshots..."
  remove_dir_safely "$STATE_DIR"

  find_legacy_backups
  local bdir
  for bdir in "${LEGACY_DIRS[@]}"; do
    remove_dir_safely "$bdir"
  done

  printf '\n'
  printf '%s═════════════════════════════════════════════════════════════════%s\n' "${C_HOT_PINK}" "${C_RESET}"
  printf '%s  🎉 SUCCESS: Backup snapshots cleaned up! 💖%s\n' "${C_BOLD}${C_MINT}" "${C_RESET}"
  printf '%s  Your aliases, paths, and pink theme remain active.%s\n' "${C_ROSE}" "${C_RESET}"
  printf '%s═════════════════════════════════════════════════════════════════%s\n\n' "${C_HOT_PINK}" "${C_RESET}"
}

action_rollback() {
  if [[ ! -f "$MANIFEST_FILE" ]]; then
    log_warn "No manifest found at ${MANIFEST_FILE}. Cannot safely auto-rollback legacy backups."
    log_warn "Restore files manually from your legacy backup directory, or run './cleanup.sh --delete-only' to remove them."
    exit 1
  fi

  log_step "Replaying manifest in reverse to restore exact pre-install state..."

  local -a entries=()
  local line
  while IFS= read -r line; do
    [[ -n "$line" ]] && entries+=("$line")
  done < "$MANIFEST_FILE"

  local idx entry_type target extra
  for (( idx=${#entries[@]}-1; idx>=0; idx-- )); do
    IFS=$'\t' read -r entry_type target extra <<< "${entries[$idx]}"
    case "$entry_type" in
      FILE)
        local backup_src="${BACKUP_DIR}/${extra}"
        if [[ -f "$backup_src" ]]; then
          mkdir -p "$(dirname "$target")"
          [[ -L "$target" ]] && rm -f "$target"
          cp -p "$backup_src" "$target"
          log_sub "Restored file: ${target}"
        else
          log_warn "Missing backup file for ${target} (${backup_src})"
        fi
        ;;
      SYMLINK)
        mkdir -p "$(dirname "$target")"
        rm -f "$target"
        ln -s "$extra" "$target"
        log_sub "Restored symlink: ${target} -> ${extra}"
        ;;
      ABSENT)
        if [[ -e "$target" || -L "$target" ]]; then
          rm -f "$target"
          log_sub "Removed installed file: ${target}"
        fi
        ;;
      TERMINAL_PLIST)
        if [[ "$(uname -s)" == "Darwin" ]]; then
          if [[ "$extra" == "__ABSENT__" ]]; then
            defaults delete com.apple.Terminal 2>/dev/null || true
            killall cfprefsd 2>/dev/null || true
            log_sub "Removed com.apple.Terminal preferences (none existed before install)"
          elif [[ -f "${BACKUP_DIR}/${extra}" ]]; then
            defaults delete com.apple.Terminal 2>/dev/null || true
            defaults import com.apple.Terminal "${BACKUP_DIR}/${extra}"
            killall cfprefsd 2>/dev/null || true
            log_success "Restored original com.apple.Terminal preferences from backup!"
          else
            log_warn "Missing Terminal plist backup (${BACKUP_DIR}/${extra}); resetting default profile to 'Basic'."
            defaults write com.apple.Terminal "Default Window Settings" -string "Basic"
            defaults write com.apple.Terminal "Startup Window Settings" -string "Basic"
          fi
        fi
        ;;
      *)
        log_warn "Unknown manifest entry type '${entry_type}' for ${target}"
        ;;
    esac
  done

  # Clean up empty installer-created directories without touching non-empty ones.
  rmdir "$HOME/.config/terminal-themes" 2>/dev/null || true

  if command -v fc-cache &>/dev/null; then
    fc-cache -f "$HOME/Library/Fonts" "$HOME/.local/share/fonts" 2>/dev/null || true
  fi

  remove_dir_safely "$STATE_DIR"

  printf '\n'
  printf '%s═════════════════════════════════════════════════════════════════%s\n' "${C_HOT_PINK}" "${C_RESET}"
  printf '%s  🔄 SUCCESS: Pre-install state restored from manifest!%s\n' "${C_BOLD}${C_MINT}" "${C_RESET}"
  printf '%s═════════════════════════════════════════════════════════════════%s\n' "${C_HOT_PINK}" "${C_RESET}"
  printf '%sRun %sexec zsh%s to reload your original shell.%s\n\n' "${C_PASTEL_PINK}" "${C_HOT_PINK}" "${C_PASTEL_PINK}" "${C_RESET}"
}

main() {
  find_legacy_backups
  if [[ ! -f "$MANIFEST_FILE" && ${#LEGACY_DIRS[@]} -eq 0 ]]; then
    printf '\n'
    log_warn "No Pink Terminal backup state found at ${STATE_DIR}."
    printf '%sYour terminal is already clean or backups were previously removed.%s\n\n' "${C_PASTEL_PINK}" "${C_RESET}"
    exit 0
  fi

  local choice="${1:-}"
  if [[ -z "$choice" ]]; then
    print_menu
    read -r -p "Enter choice [1-4]: " choice
  fi

  case "$choice" in
    1|--integrate|-i|3|--delete-only|-d)
      action_finalize
      ;;
    2|--restore|--rollback|-r)
      action_rollback
      ;;
    4|cancel|q|exit)
      printf '%sCancelled. No files were changed or deleted.%s\n' "${C_PASTEL_PINK}" "${C_RESET}"
      exit 0
      ;;
    *)
      log_warn "Invalid option '${choice}'. Usage: ./cleanup.sh [--integrate | --restore | --delete-only]"
      exit 1
      ;;
  esac
}

main "$@"
