#!/bin/sh

validateFile()
{
    case $1 in
        *[\'!\"@\#\$%\&^*\(\),:\;]* )
            return 1;;
        *)
            return 0;;
    esac
}

validateBaseName()
{
    if [ "${1::1}" == "." ]; then
        return 1
    fi
    case $1 in
        *[\/\'!\"@\#\$%\&^*\(\),:\;]* )
            return 1;;
        *)
            return 0;;
    esac
}

validateDir()
{
    case $1 in
        *[\'!\"@\#\$%^*\(\)_+.,:\;]* )
            return 1;;
        *)
            return 0;;
    esac
}

validateLang()
{
    if [ "${#1}" != "5" ]; then
        return 1
    else
        RES=$(echo ${1} | sed -E 's/[a-zA-Z-]//g')
        if [ -z "$RES" ]; then
            return 0
        else
            return 1
        fi
    fi
}

# Integer and float with . or ,
validateNumber(){
    case $1 in
        ''|*[!0-9.,\-]* )
            return 1;;
        * )
            return 0;;
    esac
}

# Only chars, ditigs and some special chars: '_' '-' ' '
validateString()
{
    case $1 in
        *[\'!\"@\#\$%\&^*\(\).,:\;]* )
            return 1;;
        *)
            return 0;;
    esac
}

# Config CGI query conf=TYPE — keep this list in sync with get/set_configs.sh
validateConfType()
{
    case "$1" in
        system|camera|mqtt|mqtt_advertise|proxychains|ptz_presets)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

validateQueryString()
{
    case $1 in
        *[\'!\"@\#\$%^*\(\),:\;]* )
            return 1;;
        *)
            return 0;;
    esac
}

validateKey()
{
    case $1 in
        *[\|\\\/\'!\"@\#\$%\&^*\(\).,:\;{}=?]* )
            return 1;;
        *)
            return 0;;
    esac
}

# Reject CR/LF and other control bytes so conf writers cannot inject extra lines.
validateNoCtrl()
{
    NL='
'
    CR=$(printf '\r')
    case "$1" in
        *"$NL"*|*"$CR"*)
            return 1;;
    esac
    if printf '%s' "$1" | grep -q '[[:cntrl:]]'; then
        return 1
    fi
    return 0
}

validateBool()
{
    case "$1" in
        yes|no)
            return 0;;
        *)
            return 1;;
    esac
}

validateIntRange()
{
    VAL="$1"
    MIN="$2"
    MAX="$3"
    case "$VAL" in
        ''|*[!0-9]*)
            return 1;;
    esac
    if [ "$VAL" -lt "$MIN" ] || [ "$VAL" -gt "$MAX" ]; then
        return 1
    fi
    return 0
}

validatePort()
{
    validateIntRange "$1" 1 65535
}

# Empty is allowed (DHCP / unset). Otherwise dotted IPv4-ish.
validateIPv4OrEmpty()
{
    if [ -z "$1" ]; then
        return 0
    fi
    case "$1" in
        *[!0-9.]*)
            return 1;;
        *.*.*.*)
            return 0;;
        *)
            return 1;;
    esac
}

# Five-field cron schedule used by mqtt_advertise (command is appended later).
validateCronSchedule()
{
    if [ -z "$1" ]; then
        return 0
    fi
    case "$1" in
        *[!0-9*,/\ \-]*)
            return 1;;
        *)
            return 0;;
    esac
}

# Recording hour directory: YYYYYmmMDDDh e.g. 2024Y01M15D10H
validateRecDir()
{
    case "$1" in
        [0-9][0-9][0-9][0-9]Y[0-9][0-9]M[0-9][0-9]D[0-9][0-9]H)
            return 0 ;;
        *)
            return 1 ;;
    esac
}

# Recording clip path under record/: DIR/NNmNNsNN.mp4
validateRecFile()
{
    case "$1" in
        [0-9][0-9][0-9][0-9]Y[0-9][0-9]M[0-9][0-9]D[0-9][0-9]H/[0-9][0-9]M[0-9][0-9]S[0-9][0-9].mp4)
            return 0 ;;
        *)
            return 1 ;;
    esac
}
