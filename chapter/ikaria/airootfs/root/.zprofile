if [[ -z $DISPLAY && $(tty) == /dev/tty1 ]]; then
    clear
    cat /usr/local/bin/installer-asciiart.txt
    echo
fi
