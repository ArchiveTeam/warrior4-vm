#!/bin/sh
# This script is downloaded and run by the warrior4-appliance service to patch
# the live system during start up of the virtual machine.
# Where this file is downloaded from is configured within the config
# file of /etc/warrior4-appliance.toml

set -e

BACKUP_TAR_PATH="/var/lib/warrior4-appliance/warrior4-backup.tar.gz"

APK_NAME="warrior4-appliance"
APK_URL_PREFIX="https://warriorhq.archiveteam.org/downloads/warrior4/patch"
#APK_URL_PREFIX="http://10.0.2.2:8000/output"

if [ ! -f /etc/warrior4-env ]; then
    echo "This does not appear to be the warrior4 image. Exiting for safety."
    exit 1
fi

. /etc/os-release
. /etc/warrior4-env

process_warrior_version() {
    # Versions older than 4.2.1 did not embed a version in warrior4-env
    if [ -z "$WARRIOR_VERSION" ] && [ "$VERSION_ID" = "3.22.8" ]; then
        WARRIOR_VERSION="4.2.1-beta.1"
    elif [ -z "$WARRIOR_VERSION" ] && [ "$VERSION_ID" = "3.22.2" ]; then
        WARRIOR_VERSION="4.2"
    elif [ -z "$WARRIOR_VERSION" ] && [ "$VERSION_ID" = "3.20.3" ]; then
        WARRIOR_VERSION="4.1"
    elif [ -z "$WARRIOR_VERSION" ]; then
        WARRIOR_VERSION="4"
    fi
}

backup_binaries() {
    echo "Backing up binaries"

    tar -c -z -f "$BACKUP_TAR_PATH" -C / \
        /usr/bin/warrior4* \
        /usr/lib/warrior4*

    echo "Binaries backup done"
}

patch_by_apk() {
    # Args: version string, sha256 string
    echo "Installing apk version $1"
    echo "Downloading apk..."
    # This is BusyBox's wget
    wget "$APK_URL_PREFIX/$APK_NAME-$1.apk" -O /tmp/warrior4-patch.apk
    echo "$2 /tmp/warrior4-patch.apk" > /tmp/warrior4-patch-checksum
    sha256sum -c /tmp/warrior4-patch-checksum
    exit_code=$?

    if [ $exit_code -ne 0 ]; then
        echo "Bad checksum"
        exit 1
    fi

    echo "Applying apk"
    apk add --allow-untrusted /tmp/warrior4-patch.apk

    echo "Patching by apk done"
}

is_installed() {
    # Args: version string
    [ -n "`apk info -vv | grep $APK_NAME-$1`" ]
}

restart() {
    echo "The system is rebooting to apply changes"
    sleep 5
    reboot
    sleep 60
}

process_warrior_version

echo "Warrior version: $WARRIOR_VERSION"

if [ ! -f "$BACKUP_TAR_PATH" ]; then
    backup_binaries
fi

install_apk_version=""
install_apk_hash=""

case "$WARRIOR_VERSION" in
    *alpha*|*beta*|*rc*)
        echo "Skipping patching due to prerelease"
        exit
        ;;
    (4.2.1|4.2.1-*)
        # Build commit f3a5547d0273d640b34296f7bd3cd41fc3437f14
        install_apk_version="4.2.1_p20261228030243"
        install_apk_hash="6af48277a60ec9349146493f30fa6a9c0631cf4eb86d0d94a98415488e2caab3"
        ;;
    (4.2|4.1|4)
        # Build commit 773f72fe313ed8de5b1885806ea21f1e6a9b1683
        install_apk_version="4.1-20251022-202251"
        install_apk_hash="35d5b6997cb7ab162fbc0113c967979b887b4e836a0e6c1cbe1177848b64d077"
        ;;
    *)
        # no patch
        ;;
esac

if [ -z "$install_apk_hash" ] || [ -z "$install_apk_version" ]; then
    echo "No updates needed"
elif ! is_installed "$install_apk_version"; then
    patch_by_apk "$install_apk_version" "$install_apk_hash"
    restart
else
    echo "Latest update already installed"
fi

echo "Done patching"
