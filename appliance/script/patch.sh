#!/bin/sh
# This script is downloaded and run by the warrior4-appliance service to patch
# the live system during start up of the virtual machine.
# Where this file is downloaded from is configured within the config
# file of /etc/warrior4-appliance.toml

set -e

BACKUP_TAR_PATH="/var/lib/warrior4-appliance/warrior4-backup.tar.gz"

APK_NAME="warrior4-appliance"
APK_VERSION="4.1-20251022-202251"
APK_URL="https://warriorhq.archiveteam.org/downloads/warrior4/patch/$APK_NAME-$APK_VERSION.apk"
#APK_URL="http://10.0.2.2:8000/output/$APK_NAME-$APK_VERSION.apk"
APK_SHA256="35d5b6997cb7ab162fbc0113c967979b887b4e836a0e6c1cbe1177848b64d077"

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
    echo "Downloading apk..."
    # This is BusyBox's wget
    wget "$1" -O /tmp/warrior4-patch.apk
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

case "$WARRIOR_VERSION" in
    *alpha*|*beta*|*rc*) echo "Skipping patching due to prerelease"; exit;;
esac

if [ -n "$APK_SHA256" ] &&
    [ ! "$(apk info -vv | grep $APK_NAME-$APK_VERSION)" ]
then
    patch_by_apk "$APK_URL" "$APK_SHA256"
    restart
fi

echo "Done patching"
