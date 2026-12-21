#!/bin/env bash
# PACKER ISO AUTOMATION BUILD
# License: BSD 4-Clause License
# Author: Al Muhdil Karim <null@yuros.org> 
# Author: Achmad Baihaqi <achmad@yuros.org>
set -e


# system enviroment
#install_source=$(dirname "$PWD")
#targets_source="sources/airootfs"

install_source="$(realpath -m "../source/latest")"
targets_source="$install_source/airootfs"
targets_worker="$(realpath -m "../worker")" 
targets_output="$(realpath -m "../output")"

function packers_repo_build() {
    if [ ! -d "$targets_source" ];then
        echo "Error: folder airootfs not found"
        exit 1
    else
        sudo mkdir -p "$targets_source/var/cache/pacman"
    fi
    if [ ! -f "$install_source/packages.txt" ];then
        echo "Error: file packages.txt not found"
        exit 1
    else
        sudo mkdir -p "$targets_source/var/cache/pacman/tempdb" 
        sudo pacman -Syw --noconfirm --dbpath "$targets_source/var/cache/pacman/tempdb" --cachedir "$targets_source/var/cache/pacman" -  < "$install_source/packages.txt" 
        sudo rm -fr "$targets_source/var/cache/pacman/tempdb"
    fi

    sudo repo-add "$targets_source/var/cache/pacman/radova-package.db.tar.gz" "$targets_source"/var/cache/pacman/*.pkg.tar.zst
}


function packers_isos_build() {
    mkdir -p "$targets_worker" "$targets_output" && 
    if [ ! -d "$targets_worker" && ! -d "$targets_output" ];then
        echo "Error: Folders worker and output not found"
        exit 1
    else
        sudo mkarchiso -v -w "$targets_worker" -o "$targets_output" $install_source
    fi
    if [[ -d "$targets_worker" ]];then
        sudo rm -fr "$targets_worker"
    fi
}


function packers_make() {
    packers_repo_build
    packers_isos_build
}

packers_make
