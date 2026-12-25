#!/usr/bin/env bash
# Helper for installing the standalone caelestia-recovery app (prebuilt release
# download with verified checksum, falling back to building from source).
if [[ -z "${CAELESTIA_RECOVERY_SOURCED:-}" ]]; then
CAELESTIA_RECOVERY_SOURCED=1

# shellcheck source=scripts/lib/log.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/log.sh" 2>/dev/null || true
# shellcheck source=scripts/lib/install-kind.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/install-kind.sh" 2>/dev/null || true
# shellcheck source=scripts/lib/install-fs.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/install-fs.sh" 2>/dev/null || true
# shellcheck source=scripts/lib/packages.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/packages.sh" 2>/dev/null || true
# shellcheck source=scripts/lib/download.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/download.sh" 2>/dev/null || true
# shellcheck source=scripts/lib/toolchain.sh
source "${BUNDLE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}/scripts/lib/toolchain.sh" 2>/dev/null || true

install_recovery_binary() {
    local src="$1" dest_dir dest
    dest_dir="$(install_bin_dir)"
    dest="$dest_dir/caelestia-recovery"
    mkdir -p "$dest_dir"
    if [[ -L "$dest" ]]; then
        warn "Refusing to overwrite symlinked recovery binary: $dest"
        return 1
    fi
    if ! install -m 755 "$src" "${dest}.tmp" || ! mv -f "${dest}.tmp" "$dest"; then
        rm -f "${dest}.tmp"
        warn "Failed to install caelestia-recovery to $dest"
        return 1
    fi
    return 0
}

recovery_tag_valid() {
    local tag="$1"
    [[ -n "$tag" && "$tag" != -* && "$tag" != *..* && "$tag" =~ ^[A-Za-z0-9._-]+$ ]]
}

try_download_prebuilt_recovery() {
    local arch tag url dest expected_digest tmp_bin
    arch="$(uname -m)"
    case "$arch" in
        x86_64|aarch64) ;;
        *) return 1 ;;
    esac
    tag="${CAELESTIA_RECOVERY_TAG:-}"
    if [[ -n "$tag" ]]; then
        if ! recovery_tag_valid "$tag"; then
            warn "Invalid CAELESTIA_RECOVERY_TAG: $tag"
            return 1
        fi
        url="https://github.com/caelestia-kde/recovery/releases/download/${tag}/caelestia-recovery-${arch}"
    else
        url="https://github.com/caelestia-kde/recovery/releases/latest/download/caelestia-recovery-${arch}"
    fi

    dest="$(install_bin_dir)/caelestia-recovery"
    expected_digest=""
    if [[ -f "$dest" && ! -L "$dest" ]]; then
        expected_digest="$(release_digest_for_url "$url" 2>/dev/null || true)"
        if [[ "$expected_digest" == sha256:* ]] \
            && asset_matches_digest "$dest" "$expected_digest"; then
            skip "caelestia-recovery is already up to date (${tag:-latest}, ${arch})."
            return 0
        fi
    fi

    tmp_bin="$(mktemp)" || return 1
    info "Downloading prebuilt recovery app (${tag:-latest}, ${arch})..."
    if ! fetch_asset "$url" "$tmp_bin" --progress-bar; then
        rm -f "$tmp_bin"
        warn "No prebuilt recovery binary published for ${tag:-latest} (${arch}) - falling back to building from source."
        return 1
    fi

    if ! fetch_verified_asset "$url" "$tmp_bin" "$expected_digest" install downloaded; then
        rm -f "$tmp_bin"
        warn "Refusing to use unverified recovery binary from $url - falling back to building from source."
        return 1
    fi

    if ! install_recovery_binary "$tmp_bin"; then
        rm -f "$tmp_bin"
        return 1
    fi
    rm -f "$tmp_bin"
    ok "Installed prebuilt caelestia-recovery from the release."
    return 0
}

install_recovery_build_deps() {
    local -a pkgs=()
    local need_cargo=0
    if ! command -v cargo >/dev/null 2>&1; then
        need_cargo=1
    fi
    case "$BASE_DISTRO" in
        arch)
            if (( need_cargo )); then pkgs+=(rust); fi
            pkgs+=(wayland libxkbcommon pkgconf)
            ;;
        fedora)
            if (( need_cargo )); then pkgs+=(rust cargo); fi
            pkgs+=(wayland-devel libxkbcommon-devel pkgconf-pkg-config)
            ;;
        debian)
            if (( need_cargo )); then pkgs+=(rustc cargo); fi
            pkgs+=(libwayland-dev libxkbcommon-dev pkg-config)
            ;;
        *)
            warn "Unknown distro '$BASE_DISTRO'; cannot install Rust build tools automatically."
            return 1
            ;;
    esac
    info "Installing build tools for caelestia-recovery (${pkgs[*]})..."
    local pkg
    for pkg in "${pkgs[@]}"; do
        install_if_missing "$pkg" || return 1
    done
    return 0
}

build_recovery_from_source() {
    local repo_url="https://github.com/caelestia-kde/recovery.git"
    local src_dir="" tmp_src="" manifest="" built="" cache_root="" ref=""
    local -a clone_args=(clone --depth 1)
    local -a cargo_args=()

    if [[ -n "${CAELESTIA_RECOVERY_SOURCE_DIR:-}" ]]; then
        src_dir="$CAELESTIA_RECOVERY_SOURCE_DIR"
        if [[ ! -f "$src_dir/Cargo.toml" ]]; then
            warn "CAELESTIA_RECOVERY_SOURCE_DIR ($src_dir) has no Cargo.toml; skipping caelestia-recovery."
            return 1
        fi
    else
        if [[ "${CAELESTIA_OFFLINE:-OFF}" == "ON" ]]; then
            warn "CAELESTIA_OFFLINE=ON and no CAELESTIA_RECOVERY_SOURCE_DIR set; skipping caelestia-recovery build."
            return 1
        fi
        if ! command -v git >/dev/null 2>&1; then
            warn "git is missing; cannot clone caelestia-recovery to build from source."
            return 1
        fi
        ref="${CAELESTIA_RECOVERY_TAG:-}"
        if [[ -n "$ref" ]] && ! recovery_tag_valid "$ref"; then
            warn "Invalid CAELESTIA_RECOVERY_TAG: $ref"
            return 1
        fi
        cache_root="${XDG_CACHE_HOME:-$HOME/.cache}/caelestia-kde"
        if [[ -L "$cache_root" ]] || { [[ -e "$cache_root" ]] && [[ ! -O "$cache_root" ]]; }; then
            warn "Refusing to use unsafe cache directory: $cache_root"
            return 1
        fi
    fi

    if [[ "${CAELESTIA_OFFLINE:-OFF}" != "ON" ]]; then
        install_recovery_build_deps || {
            warn "Could not install Rust build tools; skipping caelestia-recovery."
            return 1
        }
    elif ! command -v cargo >/dev/null 2>&1; then
        warn "cargo is missing and CAELESTIA_OFFLINE=ON; skipping caelestia-recovery build."
        return 1
    fi

    if [[ -z "$src_dir" ]]; then
        if ! install -d -m 700 -- "$cache_root" 2>/dev/null; then
            warn "Could not create cache directory: $cache_root"
            return 1
        fi
        tmp_src="$(mktemp -d "$cache_root/.recovery-build.XXXXXX")" || {
            warn "Could not create temporary build directory under $cache_root"
            return 1
        }
        if [[ -z "$ref" ]]; then
            local -a ls_remote_cmd=(git ls-remote --tags --refs --sort=-v:refname -- "$repo_url" 'refs/tags/v*')
            if command -v timeout >/dev/null 2>&1; then
                ls_remote_cmd=(timeout 10s "${ls_remote_cmd[@]}")
            fi
            ref="$("${ls_remote_cmd[@]}" 2>/dev/null | sed 's|.*refs/tags/||' | grep -E '^v[0-9]+\.[0-9]+\.[0-9]+$' | head -n 1 || true)"
            if [[ -n "$ref" ]] && ! recovery_tag_valid "$ref"; then
                ref=""
            fi
        fi
        if [[ -n "$ref" ]]; then
            clone_args+=(--branch "$ref")
        fi
        info "Cloning caelestia-recovery (${ref:-default branch}) into temporary build directory..."
        if ! git "${clone_args[@]}" -- "$repo_url" "$tmp_src"; then
            rm -rf -- "$tmp_src"
            warn "Failed to clone $repo_url; skipping caelestia-recovery build."
            return 1
        fi
        src_dir="$tmp_src"
    fi

    manifest="$src_dir/Cargo.toml"
    built="$src_dir/target/release/caelestia-recovery"
    cargo_args=(build --release --manifest-path "$manifest")

    if [[ -f "$src_dir/Cargo.lock" ]]; then
        cargo_args+=(--locked)
    fi
    if [[ "${CAELESTIA_OFFLINE:-OFF}" == "ON" ]]; then
        cargo_args+=(--offline)
    fi

    info "Building standalone caelestia-recovery from source..."
    if ! caelestia_build cargo "${cargo_args[@]}"; then
        if [[ -n "$tmp_src" ]]; then rm -rf -- "$tmp_src"; fi
        warn "Building caelestia-recovery failed; continuing without the standalone recovery app."
        return 1
    fi

    if ! install_recovery_binary "$built"; then
        if [[ -n "$tmp_src" ]]; then rm -rf -- "$tmp_src"; fi
        return 1
    fi
    if [[ -n "$tmp_src" ]]; then rm -rf -- "$tmp_src"; fi
    ok "Built and installed caelestia-recovery to $(install_bin_dir)/caelestia-recovery"
    return 0
}

install_recovery_app() {
    if [[ "${CAELESTIA_SKIP_RECOVERY:-0}" == "1" ]]; then
        skip "Skipping caelestia-recovery (CAELESTIA_SKIP_RECOVERY=1)."
        return 0
    fi
    if [[ -n "${CAELESTIA_RECOVERY_SOURCE_DIR:-}" ]]; then
        build_recovery_from_source || true
        return 0
    fi
    if [[ "${CAELESTIA_OFFLINE:-OFF}" == "ON" ]]; then
        warn "CAELESTIA_OFFLINE=ON and no CAELESTIA_RECOVERY_SOURCE_DIR set; skipping caelestia-recovery."
        return 0
    fi
    if [[ -z "${CAELESTIA_FORCE_BUILD_RECOVERY:-}" ]] \
        && command -v curl >/dev/null 2>&1; then
        if try_download_prebuilt_recovery; then
            return 0
        fi
    fi
    build_recovery_from_source || true
}

fi
