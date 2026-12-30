#!/bin/sh
set -eu
cd "$(dirname "$(realpath "$0")")"
sudo install -Dm644 70-revelation-vxe.rules /etc/udev/rules.d/70-revelation-vxe.rules
sudo udevadm control --reload-rules
echo 'Переподключи приёмник VXE.'
