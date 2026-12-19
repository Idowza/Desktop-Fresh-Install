#!/bin/bash

# Show line numbers as green text
export PS4=$'\e[1;32m+ ${LINENO}: \e[0m'

# Function to handle errors in the script
handle_error() {
  echo -e "\033[0;31mAn error occurred in line $1.\033[0m"
}

# Set up error handling with the trap command
trap 'handle_error $LINENO' ERR

STEAM_DEB=""
VSCODE_DEB=""
FAILED_ITEMS=()

cleanup_downloads() {
  [[ -z "$STEAM_DEB" ]] || rm -f -- "$STEAM_DEB"
  [[ -z "$VSCODE_DEB" ]] || rm -f -- "$VSCODE_DEB"
}

record_failure() {
  FAILED_ITEMS+=("$1")
}

trap cleanup_downloads EXIT

# Verify the environment before making system changes.
preflight_checks() {
  local required_command
  local required_commands=(sudo apt add-apt-repository)

  if [[ ! -r /etc/os-release ]]; then
    echo "Cannot determine the operating system." >&2
    exit 1
  fi

  source /etc/os-release
  if [[ "$ID" != "ubuntu" && "$ID" != "linuxmint" ]]; then
    echo "This script supports Ubuntu and Linux Mint only." >&2
    exit 1
  fi

  for required_command in "${required_commands[@]}"; do
    if ! command -v "$required_command" >/dev/null 2>&1; then
      echo "Required command not found: $required_command" >&2
      exit 1
    fi
  done

  if [[ ! -t 0 ]]; then
    echo "This script must be run from an interactive terminal." >&2
    exit 1
  fi

  if ! sudo -v; then
    echo "Sudo access is required." >&2
    exit 1
  fi

  # Keep sudo alive for the duration of the script
  while true; do sudo -n true; sleep 60; kill -0 "$$" || exit; done 2>/dev/null &
}

echo "Checking system prerequisites..."
preflight_checks

# Function to install a package and check its status
install_package() {
  local package=$1
  if [[ -z "$package" ]]; then
    return
  fi
  sudo apt install -y "$package"
  if [ $? -ne 0 ]; then
    echo "An error occurred during the installation of $package."
    record_failure "Package: $package"
    return 1
  fi
}

# Function to install a Flatpak and check its status
install_flatpak() {
  local flatpak=$1
  sudo flatpak install -y flathub "$flatpak"
  if [ $? -ne 0 ]; then
    echo "An error occurred during the installation of $flatpak."
    record_failure "Flatpak: $flatpak"
    return 1
  fi
}

install_deb() {
  local name=$1
  local url=$2
  local destination=$3

  if ! curl -fL --retry 3 -o "$destination" "$url"; then
    echo "Failed to download $name."
    record_failure "$name download"
    return 1
  fi
  if ! sudo apt install -y "$destination"; then
    echo "Failed to install $name."
    record_failure "$name installation"
    return 1
  fi
}

download_github_release() {
  local name=$1
  local repo=$2
  local pattern=$3
  local dest_dir=$4

  echo "Fetching latest $name release from GitHub..."
  local download_url
  download_url=$(curl -fsSL --retry 3 "https://api.github.com/repos/${repo}/releases/latest" \
    | jq -r --arg pat "$pattern" '.assets[] | select(.name | test($pat)) | .browser_download_url' \
    | head -n 1)

  if [[ -z "$download_url" ]]; then
    echo "Could not find a matching release asset for $name."
    record_failure "$name GitHub lookup"
    return 1
  fi

  local filename
  filename=$(basename "$download_url")
  mkdir -p "$dest_dir"

  if ! curl -fL --retry 3 -o "${dest_dir}/${filename}" "$download_url"; then
    echo "Failed to download $name."
    record_failure "$name download"
    return 1
  fi

  echo "Downloaded ${filename} to ${dest_dir}"

  if [[ "$filename" == *.deb ]]; then
    if ! sudo apt install -y "${dest_dir}/${filename}"; then
      echo "Failed to install $name."
      record_failure "$name installation"
      return 1
    fi
    rm -f -- "${dest_dir}/${filename}"
  fi
}

install_signal() {
  echo "Installing Signal Desktop..."
  if ! curl -fsSL --retry 3 https://updates.signal.org/desktop/apt/keys.asc | gpg --dearmor | sudo tee /usr/share/keyrings/signal-desktop-keyring.gpg > /dev/null; then
    echo "Failed to install Signal signing key."
    record_failure "Signal Desktop signing key"
    return 1
  fi

  if ! curl -fsSL --retry 3 https://updates.signal.org/static/desktop/apt/signal-desktop.sources | sudo tee /etc/apt/sources.list.d/signal-desktop.sources > /dev/null; then
    echo "Failed to add Signal repository."
    record_failure "Signal Desktop repository"
    return 1
  fi

  sudo apt update -y
  install_package "signal-desktop"
}

# Create a function for updating the system and removing unnecessary packages
update_system() {
  sudo apt update -y
  sudo apt upgrade -y
  if command -v flatpak &> /dev/null; then
    sudo flatpak update -y
  fi
  sudo apt autoclean -y
  sudo apt autopurge -y
  sudo apt install -f -y
}

# Ensure 32-bit architecture is enabled for Steam
sudo dpkg --add-architecture i386

# Initial system update
echo "Performing initial system update..."
update_system

# --- Nvidia Driver Management ---
# Purge any existing Nvidia drivers to ensure a clean installation.
echo "Purging existing Nvidia drivers..."
read -r -p "Purge existing Nvidia packages? [y/N] " purge_nvidia
if [[ "$purge_nvidia" =~ ^[Yy]$ ]]; then
  sudo apt purge -y 'nvidia*'
else
  echo "Skipping Nvidia package purge."
fi

# Install repositories
echo "Adding repositories..."
sudo add-apt-repository -y ppa:graphics-drivers/ppa
sudo add-apt-repository -y ppa:papirus/papirus

# Update package lists after adding repositories
sudo apt update -y

# Install Flatpak and add Flathub remote
echo "Installing Flatpak and configuring Flathub..."
sudo apt install -y flatpak
sudo flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo

# --- Nvidia Driver Selection ---
# Find and list available Nvidia drivers (including open kernel modules) for user selection.
echo "Searching for available Nvidia drivers..."
if ! command -v ubuntu-drivers >/dev/null 2>&1; then
  echo "ubuntu-drivers is not installed. Skipping Nvidia driver installation."
else
  if ! driver_output=$(ubuntu-drivers devices); then
    echo "Unable to detect Nvidia drivers. Skipping Nvidia driver installation."
  else
    mapfile -t nvidia_drivers < <(printf '%s\n' "$driver_output" | grep 'driver\s*:\s*nvidia-driver' | awk '{print $3}' | sort -u)
    if [ ${#nvidia_drivers[@]} -eq 0 ]; then
      echo "No Nvidia drivers found. You might want to check your hardware or repository configuration."
      echo "Skipping Nvidia driver installation."
    else
      echo "Please select which Nvidia driver to install:"
      select driver_choice in "${nvidia_drivers[@]}" "Skip"; do
        if [[ -n "$driver_choice" ]]; then
          if [[ "$driver_choice" == "Skip" ]]; then
            echo "Skipping Nvidia driver installation."
            break
          fi
          echo "Selected driver: $driver_choice"
          install_package "$driver_choice"
          break
        else
          echo "Invalid selection. Please try again."
        fi
      done
    fi
  fi
fi

# List of packages to install
packages=(
  "nemo-image-converter"
  "nemo-media-columns"
  "openssh-server"
  "virt-manager"
  "wireguard"
  "wireguard-tools"
  "btop"
  "git"
  "curl"
  "jq"
  "papirus-icon-theme"
  "gnome-console"
  "adb"
)

# Install Packages
echo "Installing packages..."
for package in "${packages[@]}"; do
  install_package "$package"
done

echo "Packages installed successfully."

# List of Flatpaks to install
flatpaks=(
  "com.github.tchx84.Flatseal"
  "net.davidotek.pupgui2"
  "org.gimp.GIMP"
  "org.remmina.Remmina"
)

# Install Flatpaks
echo "Installing Flatpaks..."
for flatpak in "${flatpaks[@]}"; do
  install_flatpak "$flatpak"
done

echo "Flatpaks installed successfully."

# Install Signal Desktop from official repository
install_signal || true

# Download latest prebuilt Linux release of scrcpy to ~/Downloads
download_github_release "scrcpy" "Genymobile/scrcpy" "^scrcpy-linux-x86_64-.*\.tar\.gz$" "$HOME/Downloads" || true

# Download and install the latest version of Steam from the official website
echo "Installing Steam..."
STEAM_DEB=$(mktemp "${TMPDIR:-/tmp}/steam.XXXXXX.deb")
install_deb "Steam" "https://steamcdn-a.akamaihd.net/client/installer/steam.deb" "$STEAM_DEB" || true

# Download and install the latest version of VS Code
echo "Installing VS Code..."
VSCODE_DEB=$(mktemp "${TMPDIR:-/tmp}/vscode.XXXXXX.deb")
install_deb "VS Code" "https://code.visualstudio.com/sha/download?build=stable&os=linux-deb-x64" "$VSCODE_DEB" || true

# Final system cleanup
echo "Performing final system cleanup..."
update_system

if [[ ${#FAILED_ITEMS[@]} -gt 0 ]]; then
  echo
  echo "Completed with the following failures:"
  printf ' - %s\n' "${FAILED_ITEMS[@]}"
else
  echo "Completed successfully with no reported failures."
fi

exit 0