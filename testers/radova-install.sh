#!/usr/bin/env bash
# Author: Al Muhdil Kamil <null@yuros.org>
# Author: Achmad Baihaqi <achmad@yuros.org>
# Author: Muhammad Haydar Ilham Kamil <kamil@yuros.org>

set -e
trap 'echo "[ERROR] Command \"$BASH_COMMAND\" failed at line $LINENO (exit code: $?)" >&2' ERR
trap '' INT QUIT TSTP
stty -isig 2>/dev/null || true

install_clean () {
trap - INT QUIT TSTP
stty echo isig 2>/dev/null || true
}
trap install_clean EXIT

install_stty () {
stty -echo 2>/dev/null || true
}

#---- finishing ----
install_finish () {
install_show_header
echo " Radova Linux installation is complete!"
echo " You can reboot your computer."
echo

tput civis 2>/dev/null || true
echo "> [ Reboot Now ]"
   while true; do
       IFS= read -rsn1 key
       if [[ "$key" == "" || "$key" == " " ]]; then
           break
       fi
   done
tput cnorm 2>/dev/null || true
clear
umount -R /mnt &&
reboot
}

#---- chroot ----
install_chroot_grub_gene () {
install_show_header
echo "step 21"
arch-chroot /mnt /bin/bash <<EOF
mkinitcpio -P
EOF
clear
install_show_header
echo " Generate UKI Successfully"
clear
}

install_chroot_limi_inst () {
echo "step 20"
LUKS_UUID=$(blkid -s UUID -o value "$root")
EFI_DISK="/dev/$(lsblk -no PKNAME "$boot" | head -n1)"
EFI_PART_NUM=$(cat "/sys/class/block/$(basename "$boot")/partition")

mkdir -p /mnt/boot/EFI/limine
cp /mnt/usr/share/limine/BOOTX64.EFI /mnt/boot/EFI/limine/

efibootmgr --create \
        --disk "${EFI_DISK}" \
        --part "${EFI_PART_NUM}" \
        --label "Radova Linux" \
        --loader '\EFI\limine\BOOTX64.EFI' \
        --unicode

cat << 'LIMINE' > /mnt/boot/limine.conf
timeout: 10

/Radova Linux
    protocol: efi
    path: boot():/EFI/Linux/radova-linux-ikaria.efi
LIMINE

mkdir -p /tmp/scan_efi
    while IFS= read -r part; do
        [[ "$part" == "$efi" ]] && continue
        if mount -o ro "$part" /tmp/scan_efi 2>/dev/null; then
            if [[ -f /tmp/scan_efi/EFI/Microsoft/Boot/bootmgfw.efi ]]; then
                WIN_PARTUUID=$(blkid -s PARTUUID -o value "$part")
                cat << WIN_ENTRY >> /mnt/boot/limine.conf

/Windows
    protocol: efi
    path: guid(${WIN_PARTUUID}):/EFI/Microsoft/Boot/bootmgfw.efi
WIN_ENTRY
                umount /tmp/scan_efi
                break
            fi
            umount /tmp/scan_efi
        fi
    done < <(lsblk -lnpo NAME,FSTYPE | awk '$2 == "vfat" {print $1}')
    rmdir /tmp/scan_efi 2>/dev/null || true

clear
install_show_header
echo " Generate Bootloader Successfully"
clear
}

install_chroot_boot () {
install_show_header
install_chroot_limi_inst
install_chroot_grub_gene
}

install_chroot_mkin () {
install_show_header
echo "step 19"
sed -i 's/^HOOKS=.*/HOOKS=(base udev autodetect microcode modconf kms keyboard keymap consolefont plymouth block encrypt filesystems fsck)/' /mnt/etc/mkinitcpio.conf
mkdir -p /mnt/boot/EFI/Linux
cat << 'PRESET' > /mnt/etc/mkinitcpio.d/linux-radova-ikaria.preset
# mkinitcpio preset file for the 'linux-radova-ikaria' package (UKI)
ALL_config="/etc/mkinitcpio.conf"
ALL_kver="/boot/vmlinuz-linux-radova-ikaria"
ALL_kerneldest="/boot/vmlinuz-linux-radova-ikaria"

PRESETS=('default')
#PRESETS=('default' 'fallback')

#default_config="/etc/mkinitcpio.conf"
#default_image="/boot/initramfs-linux-radova-ikaria.img"
default_uki="/boot/EFI/Linux/radova-linux-ikaria.efi"
#default_options="--splash /usr/share/systemd/bootctl/splash-arch.bmp"

#fallback_config="/etc/mkinitcpio.conf"
#fallback_image="/boot/initramfs-linux-radova-ikaria-fallback.img"
#fallback_uki="/boot/EFI/Linux/radova-linux-ikaria-fallback.efi"
#fallback_options="-S autodetect"

PRESET

rm -f /mnt/etc/mkinitcpio.conf.d/blackbird.conf 
rm -f /mnt/etc/mkinitcpio.d/linux.preset
rm -f /mnt/boot/initramfs-linux-*

clear
install_show_header
echo " HOOKS Setup Successfully"
clear
}

install_chroot_encr () {
echo "step 18"
LUKS_UUID=$(blkid -s UUID -o value "$root")
mkdir -p /mnt/etc/kernel
echo "cryptdevice=UUID=${LUKS_UUID}:root root=/dev/mapper/root rootflags=subvol=@ rw plymouth.ignore-serial-consoles splash loglevel=3 rootfstype=btrfs" > /mnt/etc/kernel/cmdline
clear
install_show_header
echo " Kernel Parameter Setup Successfully"
clear
}

install_chroot_serv () {
install_show_header
echo "step 17"
arch-chroot /mnt /bin/bash <<EOF
systemctl enable sshd
systemctl enable systemd-oomd
systemctl enable firewalld
systemctl enable NetworkManager
systemctl enable iwd
systemctl enable polkit
systemctl enable greetd.service
systemctl enable bluetooth.service
systemctl enable --global pipewire-pulse
systemctl enable --global xdg-desktop-portal
systemctl disable wpa_supplicant.service
systemctl disable systemd-networkd-wait-online.service
systemctl mask systemd-networkd-wait-online.service 
EOF
clear
install_show_header
echo " Service Setup Successfully"
clear
}

install_chroot_sign () {
arch-chroot /mnt /bin/bash <<EOF
set -e
pacman-key --init
pacman-key --populate archlinux
pacman-key --add /root/radova.asc
pacman-key --lsign-key B8156841F6AA42A7
rm -f /root/radova.asc
gpgconf --homedir /etc/pacman.d/gnupg --kill all
EOF
sleep 3

}


install_chroot_user () {
install_show_header
echo "step 15"
sed -i 's|^SHELL=.*|SHELL=/usr/bin/zsh|' /mnt/etc/default/useradd
arch-chroot /mnt /bin/bash <<EOF
useradd -m -G wheel -s /usr/bin/zsh "$username" &&
echo "$username:$pw" | chpasswd &&
echo "root:$pw" | chpasswd &&
echo "$username ALL=(ALL:ALL) ALL" > /etc/sudoers.d/user &&
chmod 440 /etc/sudoers.d/user
chown -R "$username":"$username" /home/"$username"
usermod -aG wheel "$username"
EOF
arch-chroot /mnt chsh -s /usr/bin/zsh root
clear
install_show_header
echo " Authentication Setup Successfully"
clear
}


install_chroot_host () {
install_show_header
echo "step 14"
arch-chroot /mnt /bin/bash <<EOF
echo "$hostname" > /etc/hostname
EOF
clear
install_show_header
echo " Hostname Setup Successfully"
clear
}

install_chroot_loca () {
install_show_header
echo "step 13"
arch-chroot /mnt /bin/bash <<EOF
sed -i "s/^#\($language UTF-8\)/\1/" /etc/locale.gen
locale-gen
EOF
clear
install_show_header
echo " Locale Setup Successfully"
clear
}


install_chroot_time () {
echo "step 12"
arch-chroot /mnt /bin/bash <<EOF
ln -sf /usr/share/zoneinfo/"$timezone" /etc/localtime
hwclock --systohc
timedatectl set-ntp true
timedatectl set-timezone "$timezone"
EOF
clear
install_show_header
echo " Timezone Setup Successfully"
clear
}

install_chroot () {
install_show_header
install_chroot_time
install_chroot_loca
install_chroot_host
install_chroot_user
install_chroot_serv
install_chroot_encr
install_chroot_sign
install_chroot_mkin
install_chroot_boot
}


#---- configuration ----

install_config_fire () { 
profile_id=$(cat /proc/sys/kernel/random/uuid | cut -c1-8) 
mkdir -p /mnt/etc/skel/.config/mozilla/firefox
mkdir -p /mnt/etc/skel/.config/mozilla/firefox/$profile_id.default-release
cat > "/mnt/etc/skel/.config/mozilla/firefox/profiles.ini" <<EOF
[Install4F96D1932A9F858E]
Default=$profile_id.default-release
Locked=1

[Profile0]
Name=default-release
IsRelative=1
Path=$profile_id.default-release
Default=1

[General]
StartWithLastProfile=1
Version=2
EOF

cat > "/mnt/etc/skel/.config/mozilla/firefox/$profile_id.default-release/user.js" <<EOF
user_pref("browser.startup.page", 1);
user_pref("browser.startup.homepage", "file:///usr/share/firefox/homepage/index.html");
user_pref("browser.startup.homepage_override.mstone", "ignore");
user_pref("browser.shell.checkDefaultBrowser", false);
user_pref("browser.firstRunSkipsHomePage", true);
EOF
}

install_config_clon () {
echo "Step 11"
genfstab -U /mnt > /mnt/etc/fstab &&
rm -fr /mnt/etc/pacman-offline.conf &&
cp -fr /prep/* /mnt/ &&
rm -fr /prep &&

clear
}


install_config () {
install_show_header
install_config_clon
install_config_fire 
}


#---- packages ----
install_package_proce () {
echo "Step 10"
ucodes=""
cpu_vendor=$(lscpu | grep -i "Vendor ID:" | awk '{print $3}')
if [[ "$cpu_vendor" == *"Intel"* ]]; then
    ucodes="intel-ucode"
    echo "Intel processor detected. Using microcode: $ucodes"
elif [[ "$cpu_vendor" == *"AMD"* ]]; then
    ucodes="amd-ucode"
    echo "AMD processor detected. Using microcode: $ucodes"
else
    echo "Processor not recognized. No additional microcode installed."
fi

pacstrap -C /etc/pacman-offline.conf /mnt base base-devel wireless-regdb linux-radova-ikaria linux-radova-ikaria-headers linux-firmware-other linux-firmware $ucodes \
    wget vim openssh firewalld snapper networkmanager sof-firmware iwd ghostty ghostty-terminfo btrfs-progs limine efibootmgr iptables-nft \
    pipewire papers showtime gst-libav gst-plugins-bad gst-plugins-ugly pipewire-alsa polkit pipewire-jack gtk3 gtk4 pipewire-pulse brightnessctl fastfetch mkinitcpio firefox xdg-desktop-portal-gtk luciole \
    xdg-desktop-portal-gnome noctalia-greeter xwayland-satellite niri noctalia bluez plymouth zsh mpv zram-generator zsh-completions yay
clear
install_show_header
echo " Packages Successfully"
clear
}


install_package () {
install_show_header
install_package_proce
}

#---- mounting ----
install_partisi_boot_mounti () {
mkdir -p /mnt/boot &&
if [[ -n "$boot" ]]; then
    mount -o uid=0,gid=0,fmask=0077,dmask=0077 "$boot" /mnt/boot
fi
if [[ -n "$bios_boot" ]]; then
    mount -o uid=0,gid=0,fmask=0077,dmask=0077 "$bios_boot" /mnt/boot
fi
clear
install_show_header
echo "Partitioning Successfully"
clear
}

install_partisi_prim_mounti () {
echo "Step 9"
BTRFS_OPTS="noatime,compress=zstd:3,space_cache=v2,discard=async"
mount -o "${BTRFS_OPTS},subvol=@" /dev/mapper/root /mnt
mkdir -p /mnt/{home,var/log,tmp}

mount -o "${BTRFS_OPTS},subvol=@home" /dev/mapper/root /mnt/home
mount -o "${BTRFS_OPTS},subvol=@var_log" /dev/mapper/root /mnt/var/log
mount -o "${BTRFS_OPTS},subvol=@temp" /dev/mapper/root /mnt/tmp

}

install_partisi_mount () {
install_show_header
install_partisi_prim_mounti
install_partisi_boot_mounti

}

#---- format ----
install_partisi_subv_setup () {
mount /dev/mapper/root /mnt
    
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@var_log
btrfs subvolume create /mnt/@temp    

umount /mnt

clear
}

install_partisi_boot_format () {
if [[ -n "$boot" ]]; then
    mkfs.vfat -F32 -n BOOT "$boot"
fi
if [[ -n "$bios_boot" ]]; then
    mkfs.vfat -F32 -n BOOT "$bios_boot"
fi


clear
}

install_partisi_prim_encrypt () {
echo "Step 8"
echo -n "$pw" | cryptsetup luksFormat $root &&
echo -n "$pw" | cryptsetup open "$root" root - &&
mkfs.btrfs -f -L "primary" /dev/mapper/root &&
clear
}

install_partisi_format () {
install_show_header
install_partisi_prim_encrypt
install_show_header
install_partisi_boot_format
install_show_header
install_partisi_subv_setup
}


install_verif () {
clear
install_show_header
echo " WARNING!"
echo
echo " The following action will delete the data on the selected partition:"
echo
if [[ -n "$boot" ]]; then
    echo "  - Boot Partition: $boot"
fi
if [[ -n "$bios_boot" ]]; then
    echo "  - BIOS Boot Partition: $bios_boot"
fi
echo "  - Primary Partition: $root"
echo "  - Username: $username"
echo "  - Hostname: $hostname"
echo "  - Region: $timezone"
echo
read -r -p " Are you sure you want to proceed with the installation? (type 'yes' to confirm): " confirm
if [[ "$confirm" != "yes" ]]; then
    echo
    echo " Installation cancelled by the user."
    echo " Aborted."
    exit 0
fi
clear
}



install_lotim_time () {
    _lotim_select_list() {
        local -n _items=$1
        local -n _out_var=$2
        local filtered=()
        local search=""
        local search_mode=0
        local item q
        local selected=0
        local total=0
        local start=0
        local end=0
        local visible=12
        local key seq
        local i rendered

        printf '\033[s'

        while true; do
            filtered=()
            q="${search,,}"
            for item in "${_items[@]}"; do
                if [[ -z "$q" || "${item,,}" == *"$q"* ]]; then
                    filtered+=("$item")
                fi
            done

            total=${#filtered[@]}

            if (( total == 0 )); then
                selected=0
                start=0
                end=0
            else
                if (( selected < 0 )); then selected=0; fi
                if (( selected >= total )); then selected=$((total - 1)); fi
                if (( selected < start )); then
                    start=$selected
                elif (( selected >= start + visible )); then
                    start=$((selected - visible + 1))
                fi
                end=$((start + visible))
                if (( end > total )); then end=$total; fi
            fi

            printf '\033[u\033[J'

            if (( total == 0 )); then
                echo "    (No matching item)"
                for ((i=1; i<visible; i++)); do echo; done
            else
                for ((i=start; i<end; i++)); do
                    if (( i == selected )); then
                        printf "  \033[7m > %s \033[0m\n" "${filtered[i]}"
                    else
                        printf "    %s\n" "${filtered[i]}"
                    fi
                done
                rendered=$((end - start))
                for ((i=rendered; i<visible; i++)); do echo; done
            fi

            echo
            if (( search_mode == 1 )); then
                printf "  /%s_\n" "$search"
                echo
                echo "  [SEARCH] Type to filter | Backspace to delete | ENTER/ESC to finish"
            else
                if [[ -z "$search" ]]; then
                    printf "  \033[2m/ Press '/' to search...\033[0m\n"
                else
                    printf "  \033[2m/\033[0m%s \033[2m(press '/' to edit, 'c' to clear)\033[0m\n" "$search"
                fi
                echo
                echo "  Use ↑/↓ or j/k to navigate"
                echo "  Use '/' to search"
                echo "  ENTER to select | ESC to cancel"
            fi

            IFS= read -rsn1 key || true

            if (( search_mode == 1 )); then
                case "$key" in
                    $'\x1b')
                        IFS= read -rsn2 -t 0.1 seq || seq=""
                        case "$seq" in
                            "[A") if (( selected > 0 )); then ((selected--)); fi ;;
                            "[B") if (( selected < total - 1 )); then ((selected++)); fi ;;
                            "")   search_mode=0 ;;
                        esac
                        ;;
                    "")
                        search_mode=0
                        ;;
                    $'\x7f'|$'\b')
                        if [[ -n "$search" ]]; then
                            search="${search%?}"
                            selected=0
                            start=0
                        fi
                        ;;
                    *)
                        if [[ "$key" =~ ^[[:print:]]$ ]]; then
                            search+="$key"
                            selected=0
                            start=0
                        fi
                        ;;
                esac
            else
                case "$key" in
                    $'\x1b')
                        IFS= read -rsn2 -t 0.1 seq || seq=""
                        case "$seq" in
                            "[A") if (( selected > 0 )); then ((selected--)); fi ;;
                            "[B") if (( selected < total - 1 )); then ((selected++)); fi ;;
                            "")
                                echo
                                echo " Installation aborted."
                                echo
                                echo " Installer has been cancelled."
                                return 1
                                ;;
                        esac
                        ;;
                    "j") if (( selected < total - 1 )); then ((selected++)); fi ;;
                    "k") if (( selected > 0 )); then ((selected--)); fi ;;
                    "/") search_mode=1 ;;
                    "c")
                        search=""
                        selected=0
                        start=0
                        ;;
                    "")
                        if (( total > 0 )); then
                            _out_var="${filtered[selected]}"
                            return 0
                        fi
                        ;;
                esac
            fi
        done
    }

    local regions=()
    local cities=()
    local region=""
    local city=""

    # 1. Select Region
    clear
    #install_show_header
    echo " Step 7"
    echo
    echo " Select your region:"
    echo

    mapfile -t regions < <(
        find /usr/share/zoneinfo \
            -mindepth 1 -maxdepth 1 \
            -type d \
            ! -name posix \
            ! -name right \
            -printf '%f\n' | sort
    )

    _lotim_select_list regions region || return 1

    # 2. Select City
    clear
    #install_show_header
    echo " Step 7"
    echo
    echo " Region: $region"
    echo
    echo " Select your city:"
    echo

    mapfile -t cities < <(
        find "/usr/share/zoneinfo/$region" \
            -mindepth 1 -maxdepth 1 \
            -type f \
            -printf '%f\n' | sort
    )

    if (( ${#cities[@]} == 0 )); then
        echo
        echo " No cities found in region '$region'!"
        return 1
    fi

    _lotim_select_list cities city || return 1

    # Save timezone
    timezone="$region/$city"
    clear
    echo " Configuration Region Successfully"
    clear
}

install_lotim_loca () {
    clear
    install_show_header
    echo " Step 5"
    echo
    echo " Select your country:"
    echo

    declare -A locales=(
        ["AE"]="ar_AE.UTF-8" ["AR"]="es_AR.UTF-8" ["AT"]="de_AT.UTF-8"
        ["AU"]="en_AU.UTF-8" ["BD"]="bn_BD.UTF-8" ["BE"]="nl_BE.UTF-8"
        ["BG"]="bg_BG.UTF-8" ["BR"]="pt_BR.UTF-8" ["BY"]="be_BY.UTF-8"
        ["CA"]="en_CA.UTF-8" ["CH"]="de_CH.UTF-8" ["CL"]="es_CL.UTF-8"
        ["CN"]="zh_CN.UTF-8" ["CO"]="es_CO.UTF-8" ["CZ"]="cs_CZ.UTF-8"
        ["DE"]="de_DE.UTF-8" ["DK"]="da_DK.UTF-8" ["EG"]="ar_EG.UTF-8"
        ["ES"]="es_ES.UTF-8" ["FI"]="fi_FI.UTF-8" ["FR"]="fr_FR.UTF-8"
        ["GB"]="en_GB.UTF-8" ["GR"]="el_GR.UTF-8" ["HK"]="zh_HK.UTF-8"
        ["HR"]="hr_HR.UTF-8" ["HU"]="hu_HU.UTF-8" ["ID"]="id_ID.UTF-8"
        ["IE"]="en_IE.UTF-8" ["IL"]="he_IL.UTF-8" ["IN"]="en_IN.UTF-8"
        ["IQ"]="ar_IQ.UTF-8" ["IR"]="fa_IR.UTF-8" ["IS"]="is_IS.UTF-8"
        ["IT"]="it_IT.UTF-8" ["JP"]="ja_JP.UTF-8" ["KE"]="en_KE.UTF-8"
        ["KR"]="ko_KR.UTF-8" ["KW"]="ar_KW.UTF-8" ["KZ"]="kk_KZ.UTF-8"
        ["LK"]="si_LK.UTF-8" ["LT"]="lt_LT.UTF-8" ["LV"]="lv_LV.UTF-8"
        ["MA"]="ar_MA.UTF-8" ["MM"]="my_MM.UTF-8" ["MN"]="mn_MN.UTF-8"
        ["MX"]="es_MX.UTF-8" ["MY"]="ms_MY.UTF-8" ["NG"]="en_NG.UTF-8"
        ["NL"]="nl_NL.UTF-8" ["NO"]="nb_NO.UTF-8" ["NP"]="ne_NP.UTF-8"
        ["NZ"]="en_NZ.UTF-8" ["OM"]="ar_OM.UTF-8" ["PE"]="es_PE.UTF-8"
        ["PH"]="en_PH.UTF-8" ["PK"]="ur_PK.UTF-8" ["PL"]="pl_PL.UTF-8"
        ["PT"]="pt_PT.UTF-8" ["QA"]="ar_QA.UTF-8" ["RO"]="ro_RO.UTF-8"
        ["RS"]="sr_RS.UTF-8" ["RU"]="ru_RU.UTF-8" ["SA"]="ar_SA.UTF-8"
        ["SE"]="sv_SE.UTF-8" ["SG"]="en_SG.UTF-8" ["SI"]="sl_SI.UTF-8"
        ["SK"]="sk_SK.UTF-8" ["TH"]="th_TH.UTF-8" ["TR"]="tr_TR.UTF-8"
        ["TW"]="zh_TW.UTF-8" ["UA"]="uk_UA.UTF-8" ["UK"]="en_GB.UTF-8"
        ["US"]="en_US.UTF-8" ["UY"]="es_UY.UTF-8" ["UZ"]="uz_UZ.UTF-8"
        ["VE"]="es_VE.UTF-8" ["VN"]="vi_VN.UTF-8" ["ZA"]="en_ZA.UTF-8"
    )

    local all_countries=()
    local filtered=()
    local search=""
    local search_mode=0   # 0 = Normal Mode, 1 = Search Mode
    local c loc q
    local selected=0
    local total=0
    local start=0
    local end=0
    local visible=12
    local key seq
    local i rendered

    mapfile -t all_countries < <(
        printf '%s\n' "${!locales[@]}" | sort
    )

    printf '\033[s'

    while true; do
        filtered=()
        q="${search,,}"
        for c in "${all_countries[@]}"; do
            loc="${locales[$c]}"
            if [[ -z "$q" || "${c,,}" == *"$q"* || "${loc,,}" == *"$q"* ]]; then
                filtered+=("$c")
            fi
        done

        total=${#filtered[@]}

        if (( total == 0 )); then
            selected=0
            start=0
            end=0
        else
            if (( selected < 0 )); then selected=0; fi
            if (( selected >= total )); then selected=$((total - 1)); fi
            if (( selected < start )); then
                start=$selected
            elif (( selected >= start + visible )); then
                start=$((selected - visible + 1))
            fi
            end=$((start + visible))
            if (( end > total )); then end=$total; fi
        fi

        printf '\033[u\033[J'

        if (( total == 0 )); then
            echo "    (No matching country/locale)"
            for ((i=1; i<visible; i++)); do echo; done
        else
            for ((i=start; i<end; i++)); do
                c="${filtered[i]}"
                if (( i == selected )); then
                    printf "  \033[7m > %-4s %s \033[0m\n" "$c" "${locales[$c]}"
                else
                    printf "    %-4s %s\n" "$c" "${locales[$c]}"
                fi
            done
            rendered=$((end - start))
            for ((i=rendered; i<visible; i++)); do echo; done
        fi

        echo
        if (( search_mode == 1 )); then
            printf "  /%s_\n" "$search"
            echo
            echo "  [SEARCH] Type to filter | Backspace to delete | ENTER/ESC to finish"
        else
            if [[ -z "$search" ]]; then
                printf "  \033[2m/ Press '/' to search...\033[0m\n"
            else
                printf "  \033[2m/\033[0m%s \033[2m(press '/' to edit, 'c' to clear)\033[0m\n" "$search"
            fi
            echo
            echo "  Use ↑/↓ to navigate"
            echo "  Use '/' to search"
            echo "  ENTER to select | ESC to cancel"
        fi

        IFS= read -rsn1 key || true

        if (( search_mode == 1 )); then
            case "$key" in
                $'\x1b')
                    IFS= read -rsn2 -t 0.1 seq || seq=""
                    case "$seq" in
                        "[A") if (( selected > 0 )); then ((selected--)); fi ;;
                        "[B") if (( selected < total - 1 )); then ((selected++)); fi ;;
                        "")   search_mode=0 ;;
                    esac
                    ;;
                "")
                    search_mode=0
                    ;;
                $'\x7f'|$'\b')
                    if [[ -n "$search" ]]; then
                        search="${search%?}"
                        selected=0
                        start=0
                    fi
                    ;;
                *)
                    if [[ "$key" =~ ^[[:print:]]$ ]]; then
                        search+="$key"
                        selected=0
                        start=0
                    fi
                    ;;
            esac
        else
            case "$key" in
                $'\x1b')
                    IFS= read -rsn2 -t 0.1 seq || seq=""
                    case "$seq" in
                        "[A") if (( selected > 0 )); then ((selected--)); fi ;;
                        "[B") if (( selected < total - 1 )); then ((selected++)); fi ;;
                        "")
                            echo
                            echo " Installation aborted."
                            echo
                            echo " Installer has been cancelled."
                            return 1
                            ;;
                    esac
                    ;;
                "j") if (( selected < total - 1 )); then ((selected++)); fi ;;
                "k") if (( selected > 0 )); then ((selected--)); fi ;;
                "/") search_mode=1 ;;
                "c")
                    search=""
                    selected=0
                    start=0
                    ;;
                "")
                    if (( total > 0 )); then
                        break
                    fi
                    ;;
            esac
        fi
    done

    country="${filtered[selected]}"
    language="${locales[$country]}"
    clear
}

install_lotim () {
install_show_header
install_lotim_loca
install_lotim_time
}

#---- authentication & hostname ----
install_auth_host () {
read -p "  Insert Hostname: " hostname
while [[ -z "$hostname" ]]; do
    echo " [!] Hostname cannot be empty!"
    read -p "  Insert Hostname: " hostname
done
clear
echo " Configuration Authentication Successfully"

}

install_auth_pass () {
while true; do
    read -sp "  Insert Password for $username: " pw
    echo
    if [[ -z "$pw" ]]; then
        echo "  [!] Password cannot be empty!"
        continue
    fi
    read -sp "  Confirm Password: " pw_confirm
    echo
    if [[ "$pw" == "$pw_confirm" ]]; then
        unset pw_confirm
        break
    else
        echo "  [!] Passwords do not match. Please try again."
    fi
done
}

install_auth_user () {
clear
install_show_header
echo "Step 4"
echo " User Identity & Credential:"
read -p "  Insert Username: " username
while [[ -z "$username" ]]; do
    echo " Username cannot be empty!"
    read -p "  Insert username: " username
done
}
install_auth () {
install_auth_user
install_auth_pass
install_auth_host

}

#---- partisi ----

# Get free space on a disk
install_partisi_free() {
disk="$1"

# Check if the disk already has partitions (if so, it is NOT a blank disk)
has_part=$(lsblk -nro TYPE "$disk" 2>/dev/null | grep -c '^part$' || true)

# Get partition table type by matching the disk row directly (instead of NR==2)
table_type=$(LC_ALL=C parted -m -s "$disk" print 2>/dev/null |
    awk -F: -v d="$disk" '$1 == d {print $6}' | tr -d ';')

# Blank disk ONLY if there are no partitions AND table_type is "unknown"
if [[ "$has_part" -eq 0 && "$table_type" == "unknown" ]]; then
    total_sectors=$(blockdev --getsz "$disk")
    sec_size=$(blockdev --getss "$disk")
    start_s=2048
    end_s=$((total_sectors - 2048))
    size_mib=$(( (end_s - start_s) * sec_size / 1024 / 1024 ))
    if (( size_mib > 1025 )); then
        echo "$disk|$start_s|$end_s|$size_mib|1"
    fi
    return
fi

# Existing partition table: extract ONLY unallocated free space
LC_ALL=C parted -m -s "$disk" unit s print free 2>/dev/null |
    awk -F: -v d="$disk" -v ss="$(blockdev --getss "$disk")" '
        $5 ~ /^free/ {
            start=$2; end=$3; size=$4
            gsub(/s/, "", start)
            gsub(/s/, "", end)
            gsub(/s/, "", size)
            size_mib = int((size * ss) / 1024 / 1024)
            if (size_mib >= 100) {
                printf "%s|%s|%s|%d|0\n", d, start, end, size_mib
            }
        }
    '
}

# Get boot mode (UEFI or BIOS)
install_partisi_bomo() {
    BOOT_MODE=""

    if [[ -d /sys/firmware/efi ]]; then
        BOOT_MODE="UEFI"
    else
        BOOT_MODE="BIOS"
    fi
}

# Get the last partition number on a disk
install_partisi_lanu() {
disk="$1"
parted -m -s "$disk" print |
    awk -F: '
        $1 ~ /^[0-9]+$/ {
            if ($1 > max) max=$1
        }
        END {
            print max+0
        }
    '
}

# Get partition device by number
install_partisi_devi() {
disk="$1"
number="$2"
lsblk -nrpo NAME,PARTN "$disk" |
    awk -v n="$number" '$2 == n {print $1; exit}'
}

install_partisi_refre() {
    partprobe "$disk" 
    udevadm settle --timeout=10 
}

install_partisi_boot () {
boot=""
bios_boot=""
boot_size=""
boot_end=""
table_type=""
partition_number=""
clear
install_show_header
echo " step 2"
echo " Creating boot partition..."

# Create GPT for blank disk
if [[ "$init_gpt" == "1" ]]; then
    parted -s "$target_disk" mklabel gpt
    install_partisi_refre "$target_disk"
else
    table_type=$(parted -m -s "$target_disk" print |
        awk -F: 'NR==2 {print $6}' | tr -d ';')
    if [[ "$table_type" != "gpt" ]]; then
        echo " Error: GPT partition table required."
        return 1
    fi
fi

sec_size=$(blockdev --getss "$target_disk")

# UEFI
if [[ "$BOOT_MODE" == "UEFI" ]]; then
    boot_sectors=$(( 1024 * 1024 * 1024 / sec_size ))
    boot_end=$(( target_start + boot_sectors - 1 ))
    echo " Creating EFI partition (1 GB)..."
    parted -s "$target_disk" \
        mkpart ESP fat32 "${target_start}s" "${boot_end}s"
    install_partisi_refre "$target_disk"
    partition_number=$(install_partisi_lanu "$target_disk")
    parted -s "$target_disk" \
        set "$partition_number" esp on
    boot=$(install_partisi_devi "$target_disk" "$partition_number")
    if [[ -z "$boot" ]]; then
        echo " Error: Cannot detect EFI partition."
        return 1
    fi
    echo " EFI partition: $boot"

# BIOS
else
    boot_sectors=$(( 2 * 1024 * 1024 / sec_size ))
    boot_end=$(( target_start + boot_sectors - 1 ))
    echo " Creating BIOS Boot partition (2 MiB)..."
    parted -s "$target_disk" \
        mkpart BIOSGRUB "${target_start}s" "${boot_end}s"
    install_partisi_refre "$target_disk"
    partition_number=$(install_partisi_lanu "$target_disk")
    parted -s "$target_disk" \
        set "$partition_number" bios_grub on
    bios_boot=$(install_partisi_devi "$target_disk" "$partition_number")
    if [[ -z "$bios_boot" ]]; then
        echo " Error: Cannot detect BIOS boot partition."
        return 1
    fi
    echo " BIOS boot partition: $bios_boot"
fi
echo " Boot partition created successfully."
}

install_partisi_root () {
root=""
root_start=""
safe_end=""
partition_number=""
boot_part_num=""
boot_actual_end=""

clear
install_show_header
echo " step 3"
echo " Creating root partition..."

boot_part_num=$(install_partisi_lanu "$target_disk")
boot_actual_end=$(LC_ALL=C parted -m -s "$target_disk" unit s print |
    awk -F: -v p="$boot_part_num" '$1 == p {gsub(/s/, "", $3); print $3}')

if [[ -z "$boot_actual_end" ]]; then
    echo " Error: Cannot detect boot partition end sector."
    return 1
fi


root_start=$(( boot_actual_end + 1 ))
safe_end="$target_end"
if (( safe_end - root_start <= 2048 )); then
    echo " Error: Not enough space for root partition."
    return 1
fi

parted -s "$target_disk" \
    mkpart primary ext4 "${root_start}s" "${safe_end}s"

install_partisi_refre "$target_disk"
partition_number=$(install_partisi_lanu "$target_disk")
root=$(install_partisi_devi "$target_disk" "$partition_number")

if [[ -z "$root" ]]; then
    echo " Error: Cannot detect root partition."
    return 1
fi

echo " Root partition: $root"
echo " Root partition created successfully."
}

install_partisi_list () {
clear

entries=()
disks=()
disk=""
entry=""
target_disk=""
target_start=""
target_end=""
target_size=""
init_gpt=""

live_disk=$(lsblk -no PKNAME "$(findmnt -no SOURCE /run/archiso/bootmnt 2>/dev/null)" 2>/dev/null || true)
mapfile -t disks < <(
    lsblk -dnpo NAME,TYPE,RM |
        awk -v ld="$live_disk" '
            $2 == "disk" {
                if (ld != "" && $1 == "/dev/" ld) next
                if ($3 == "1") next
                print $1
            }
        '
)

for disk in "${disks[@]}"; do
    while IFS= read -r entry; do
        [[ -n "$entry" ]] && entries+=("$entry")
    done < <(install_partisi_free "$disk")
done

if ((${#entries[@]} == 0)); then
    echo " No free space found."
    exit 1
fi

selected=0
action_sel=0
total=${#entries[@]}
key=""

tput civis 2>/dev/null || true

while true; do
    clear
    install_show_header
    echo " step 1"
    echo
    echo " Select free space:"
    echo
    i=0
    for entry in "${entries[@]}"; do
        IFS='|' read -r disk start end size init_gpt <<< "$entry"

        size_label=$(awk -v s="$size" 'BEGIN {
            if (s >= 1024) printf "%.1f GiB", s / 1024
            else printf "%.0f MiB", s
        }')

        if (( i == selected )); then
            printf "> Free space - %s\n" "$size_label"
        else
            printf "  Free space - %s\n" "$size_label"
        fi
        i=$((i + 1))
    done
    echo
    if (( action_sel == 0 )); then
        printf " \e[47;30m Yes, install \e[0m   No, change it\n"
    else
        printf "  Yes, install   \e[47;30m No, change it \e[0m\n"
    fi
    IFS= read -rsn1 key
    if [[ "$key" == $'\x1b' ]]; then
        read -rsn2 -t 1 key || true
        case "$key" in
            '[A')
                if (( selected > 0 )); then
                    selected=$((selected - 1))
                fi
                ;;
            '[B')
                if (( selected < total - 1 )); then
                    selected=$((selected + 1))
                fi
                ;;
            '[C')
                action_sel=1
                ;;
            '[D')
                action_sel=0
                ;;
        esac
    elif [[ -z "$key" ]]; then
        break
    fi
done

tput cnorm 2>/dev/null || true

# Save selected free space
IFS='|' read -r \
    target_disk \
    target_start \
    target_end \
    target_size \
    init_gpt <<< "${entries[$selected]}"

export target_disk
export target_start
export target_end
export target_size
export init_gpt

# Abort installer
if [[ "$action_sel" -eq 1 ]]; then
    clear
    echo
    echo " Installation aborted."
    echo
    echo " Installer has been cancelled."
    echo
    exit 0
fi
}

install_partisi () {
install_partisi_list
install_partisi_bomo
install_partisi_boot
install_partisi_root
}

install_show_header() {
cat /usr/local/bin/installer-asciiart.txt
echo
}

install () {
install_show_header
install_partisi
install_auth
install_lotim
install_verif
install_stty
install_partisi_format
install_partisi_mount
install_package
install_config
install_chroot
install_clean
install_finish
}
install
