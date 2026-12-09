#!/bin/bash
# -----------------------------------------------------------------------------
# Description:
#   This script installs ROS2 packages into the ARM64 sysroot environment.
# Input Arguments:
#   1. Path to the ROS2 workspace directory (default: /home/$USER/ros2_ws)
# Environment:
#   SYSROOT_APT_MAX_AGE_HOURS  Refresh the sysroot apt package lists when the
#                              last refresh is older than this (default: 24;
#                              0 refreshes on every run).
# -----------------------------------------------------------------------------
set -e

CURRENT_WS="${1:-$ROS2_WS}"
APT_MAX_AGE_HOURS="${SYSROOT_APT_MAX_AGE_HOURS:-24}"

# Colors for better readability (if terminal supports it)
if [ -t 1 ]; then
    GREEN='\033[0;32m'
    YELLOW='\033[1;33m'
    BLUE='\033[0;34m'
    RED='\033[0;31m'
    NC='\033[0m' # No Color
else
    GREEN='' YELLOW='' BLUE='' RED='' NC=''
fi

# Logging functions
log_info() {
    printf "${BLUE}[INFO]${NC} %s\n" "$1"
}

log_success() {
    printf "${GREEN}[SUCCESS]${NC} %s\n" "$1"
}

log_warn() {
    printf "${YELLOW}[WARN]${NC} %s\n" "$1" >&2
}

log_error() {
    printf "${RED}[ERROR]${NC} %s\n" "$1" >&2
}

log_step() {
    printf "\n${YELLOW}=== %s ===${NC}\n" "$1"
}

echo "Installing ROS2 packages..."

# Function to remove exec_depend lines from package.xml files
remove_exec_depends() {
    local workspace_path="$1"

    log_step "Removing exec_depend entries from package.xml files"
    log_info "This can improve the speed of rosdep install by avoiding unnecessary runtime dependencies."

    # Find all package.xml files and remove exec_depend lines. The copied
    # workspace lives inside the sysroot and may be root-owned after rsync.
    sudo find "${workspace_path}/src" -name "package.xml" -type f -print0 | while IFS= read -r -d '' xml_file; do
        sudo sed -i '/<exec_depend>/d' "$xml_file"
    done

    printf "Removed exec_depend entries from package.xml files in ${workspace_path}/src\n"
}

# The image ships the sysroot without apt package lists to keep it small.
# Without them rosdep cannot resolve or install any system package, and
# with outdated ones apt asks for package versions the mirrors no longer
# serve, so fetch them when they are missing or older than
# APT_MAX_AGE_HOURS.
#
# The age comes from a stamp written after each successful refresh: apt
# sets the list files' mtime to the repository's Last-Modified time, so
# they can look old right after a refresh. The stamp sits outside lists/
# because apt-get update deletes files in there that it does not know.
APT_UPDATE_STAMP="${ARM64_SYSROOT}/var/lib/apt/sysroot-rosdep-update-stamp"

have_apt_lists() {
    compgen -G "${ARM64_SYSROOT}/var/lib/apt/lists/*_Packages*" > /dev/null
}

apt_lists_fresh() {
    [ "${APT_MAX_AGE_HOURS}" -gt 0 ] && [ -f "${APT_UPDATE_STAMP}" ] &&
        [ -n "$(find "${APT_UPDATE_STAMP}" -mmin "-$((APT_MAX_AGE_HOURS * 60))")" ]
}

ensure_apt_lists() {
    if ! have_apt_lists; then
        log_step "Fetching the sysroot apt package lists"
    elif [ "${APT_MAX_AGE_HOURS}" -le 0 ]; then
        log_step "Refreshing the sysroot apt package lists (SYSROOT_APT_MAX_AGE_HOURS=0)"
    elif ! apt_lists_fresh; then
        log_step "Refreshing the sysroot apt package lists (older than ${APT_MAX_AGE_HOURS}h)"
    else
        log_info "Sysroot apt package lists are up to date."
        return 0
    fi

    # Without --error-on=any, apt-get update exits 0 even when every
    # repository failed to download.
    if arm64-chroot apt-get update --error-on=any; then
        sudo touch "${APT_UPDATE_STAMP}"
    elif have_apt_lists; then
        log_warn "Some sysroot apt package lists could not be refreshed; continuing with the lists available."
    else
        log_error "Could not fetch the sysroot apt package lists."
        log_error "Check the network and DNS (${ARM64_SYSROOT}/etc/resolv.conf)."
        exit 1
    fi
}

# Copy ROS2 workspace to ARM64 SYSROOT
if [ -d "${CURRENT_WS}" ]; then

    # Check if the 'src' folder exists in the provided workspace
    if [ ! -d "${CURRENT_WS}/src" ]; then
        log_error "ROS2 workspace exists, but the 'src' folder was not found!"
        log_error "Expected src folder at: ${CURRENT_WS}/src"
        log_error "Please create the src folder or provide a valid ROS2 workspace."
        exit 1
    fi

    log_step "Copying ROS2 workspace to ARM64_SYSROOT"
    log_info "Source: ${CURRENT_WS}"
    log_info "Target: $ARM64_SYSROOT"

    CHROOT_WS="${ARM64_SYSROOT}/home/ubuntu/ros2_ws"
    sudo mkdir -p "${CHROOT_WS}"

    # Copy first
    log_info "Syncing files..."
    sudo rsync -az --delete --exclude='.git' \
        "${CURRENT_WS}/src/" "${CHROOT_WS}/src/"
    log_success "Workspace copied successfully"

    # Remove exec_depend from copied files
    remove_exec_depends "${CHROOT_WS}"

    ensure_apt_lists

    # Only install build-time dependencies
    log_step "Installing build-time dependencies with rosdep"
    log_info "This may take several minutes..."
    log_info "Please wait..."

    arm64-chroot bash -c "export ROS_VERSION=2 && \
export ROS_PYTHON_VERSION=3 && \
export ROS_DISTRO=jazzy && \
rosdep install --from-paths /home/ubuntu/ros2_ws/src --ignore-src -r -y"

    log_success "ROS2 packages installation completed successfully!"

    log_step "Fixing sysroot issues with sysroot-fix script"
    sysroot-fix

    log_success "Sysroot fixes applied!"
else
    log_error "No ROS2 workspace found! Please ensure the workspace exists!"
    log_error "The current workspace path is: ${CURRENT_WS}"
    log_error "Make sure there is the 'src' folder inside the workspace."
    exit 1
fi
