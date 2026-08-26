# Desktop Fresh Install Script

A comprehensive Bash script designed to automate the post-installation setup of a Linux desktop (specifically tailored for Ubuntu and Linux Mint). This script handles system updates, driver installations, and software provisioning to get your machine ready for daily use and gaming.

## Features

*   **System Maintenance**: Performs full system updates, upgrades, and cleanup (autoremove/autoclean).
*   **Nvidia Drivers**: Automatically detects available proprietary Nvidia drivers and offers an interactive menu for installation.
*   **Flatpak Integration**: Installs Flatpak, adds the Flathub repository, and installs selected Flatpak applications.
*   **Software Installation**: Installs a curated list of essential system utilities and applications.
*   **Gaming Ready**: Automatically downloads and installs the latest version of Steam.

## Prerequisites

*   Ubuntu or Linux Mint.
*   `sudo` privileges.
*   Internet connection.
*   An interactive terminal.
*   The `apt` and `add-apt-repository` commands. NVIDIA driver detection is skipped if `ubuntu-drivers` is unavailable.

## Usage

1.  **Clone the repository:**
    ```bash
    git clone https://github.com/Idowza/Desktop-Fresh-Install.git
    cd Desktop-Fresh-Install
    ```

2.  **Make the script executable:**
    ```bash
    chmod +x fresh.sh
    ```

3.  **Run the script:**
    ```bash
    ./fresh.sh
    ```

Follow the on-screen prompts to select your preferred graphics driver.
The script also asks whether existing NVIDIA packages should be purged.
The script checks these prerequisites before making system changes and exits if any are missing.

## Installed Software

### System Utilities & Tools
*   **btop**: Resource monitor
*   **git**, **curl**, **jq**: Essential command-line tools
*   **openssh-server**: SSH connectivity
*   **virt-manager**: Virtual machine management
*   **resolvconf**: DNS resolution configuration
*   **wireguard** & **wireguard-tools**: VPN support
*   **nemo-image-converter** & **nemo-media-columns**: File manager enhancements
*   **gnome-console**: Terminal emulator
*   **papirus-icon-theme**: Modern icon theme
*   **adb**: Android Debug Bridge

### Flatpak Applications
*   **Flatseal**: Manage Flatpak permissions
*   **ProtonUp-Qt** (pupgui2): Manage Proton-GE for Steam
*   **Plex Desktop**: Media player
*   **GIMP**: Image editor
*   **Remmina**: Remote desktop client

### Other
*   **Steam**: Valve's digital distribution platform
*   **Visual Studio Code**: Code editor (latest stable .deb)
*   **scrcpy**: Android screen mirroring (latest source tarball downloaded to ~/Downloads)

## Customization

You can easily customize the software to be installed by editing the `packages` and `flatpaks` arrays inside the `fresh.sh` script.

## Disclaimer

This script performs system-level changes, including driver and package installations. Please review the code before running it on your system. Use at your own risk.