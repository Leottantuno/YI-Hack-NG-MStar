#!/bin/sh

YI_HACK_PREFIX="/home/yi-hack"

sedencode(){
#  echo -e "$(sed 's/\\/\\\\\\/g;s/\&/\\\&/g;s/\//\\\//g;')"
  echo "$(sed 's/\\/\\\\/g;s/\"/\\\"/g;s/\&/\\\&/g;s/\//\\\//g;')"
}

removedoublequotes(){
  echo "$(sed 's/^"//g;s/"$//g')"
}

validateDT()
{
    for x in 1 2 3 4 5 6 10 15 20 30 60 120 180 240 360 1440; do
        if [ "$x" == "$1" ]; then
            return 0
        fi
    done
    if [ "${1:0:5}" == "1440+" ]; then
        OFF="${1:5:10}"
        if [ ! -z $OFF ]; then
            case $OFF in
                ''|*[!0-9]* )
                    OFF_OK=0;;
                * )
                    OFF_OK=1;;
            esac
            if [ "$OFF_OK" == "1" ] && [ $OFF -le 1440 ]; then
                return 0
            fi
        fi
    fi

    return 1
}

get_conf_type()
{
    CONF="$(echo $QUERY_STRING | cut -d'=' -f1)"
    VAL="$(echo $QUERY_STRING | cut -d'=' -f2)"

    if [ $CONF == "conf" ] ; then
        echo $VAL
    fi
}

json_error()
{
    printf "Content-type: application/json\r\n\r\n"
    printf "{\n"
    printf "\"%s\":\"%s\"\\n" "error" "true"
    printf "}"
}

# Type-ish checks for keys the UI / HA actually write. Unknown keys are rejected.
validateSetPair()
{
    TYPE="$1"
    KEY="$2"
    VALUE="$3"

    case "$TYPE" in
        system)
            case "$KEY" in
                HTTPD|TELNETD|SSHD|FTPD|BUSYBOX_FTPD|MDNSD|DISABLE_CLOUD|REC_WITHOUT_CLOUD|MQTT|RTSP|SPEAKER_AUDIO|SNAPSHOT|SNAPSHOT_VIDEO|SNAPSHOT_LOW|TIMELAPSE|TIMELAPSE_FTP|TIMELAPSE_FTP_SAME_NAME|ONVIF|ONVIF_WSDD|ONVIF_WM_SNAPSHOT|ONVIF_ENABLE_MEDIA2|ONVIF_FAULT_IF_UNKNOWN|ONVIF_FAULT_IF_SET|ONVIF_SYNOLOGY_NVR|TIME_OSD|NTPD|PROXYCHAINSNG|FTP_UPLOAD|FTP_DIR_TREE|FTP_FILE_DELETE_AFTER_UPLOAD|DEBUG_LOG|SWAP_FILE)
                    validateBool "$VALUE" || return 1
                    ;;
                RTSP_ALT)
                    case "$VALUE" in
                        standard|go2rtc|alternative) ;;
                        *) return 1 ;;
                    esac
                    ;;
                RTSP_STREAM|ONVIF_PROFILE)
                    case "$VALUE" in
                        high|low|both) ;;
                        *) return 1 ;;
                    esac
                    ;;
                RTSP_AUDIO)
                    case "$VALUE" in
                        no|pcm|alaw|ulaw|aac) ;;
                        *) return 1 ;;
                    esac
                    ;;
                ONVIF_AUDIO_BC)
                    case "$VALUE" in
                        NONE|G711|AAC) ;;
                        *) return 1 ;;
                    esac
                    ;;
                EVENTS_TIME)
                    case "$VALUE" in
                        autodetect|local|gmt) ;;
                        *) return 1 ;;
                    esac
                    ;;
                RTSP_AUDIO_NR_LEVEL)
                    validateIntRange "$VALUE" 0 30 || return 1
                    ;;
                SWAP_SWAPPINESS|FREE_SPACE)
                    validateIntRange "$VALUE" 0 100 || return 1
                    ;;
                RTSP_PORT|HTTPD_PORT)
                    validatePort "$VALUE" || return 1
                    ;;
                STATIC_IP|STATIC_MASK|STATIC_GW|STATIC_DNS1|STATIC_DNS2)
                    validateIPv4OrEmpty "$VALUE" || return 1
                    ;;
                USERNAME)
                    case "$VALUE" in
                        *:*) return 1 ;;
                    esac
                    ;;
                HOSTNAME|TIMEZONE|NTP_SERVER|PASSWORD|SSH_PASSWORD|FTP_HOST|FTP_DIR|FTP_USERNAME|FTP_PASSWORD|ONVIF_NETIF|TIMELAPSE_VDT|CRONTAB)
                    ;;
                TIMELAPSE_DT)
                    ;;
                *)
                    return 1
                    ;;
            esac
            ;;
        camera)
            case "$KEY" in
                SWITCH_ON|SAVE_VIDEO_ON_MOTION|MOTION_DETECTION|AI_HUMAN_DETECTION|AI_VEHICLE_DETECTION|AI_ANIMAL_DETECTION|FACE_DETECTION|BABY_CRYING_DETECT|LED|ROTATE|IR|SOUND_DETECTION|MOTION_TRACKING)
                    validateBool "$VALUE" || return 1
                    ;;
                SENSITIVITY)
                    case "$VALUE" in
                        low|medium|high) ;;
                        *) return 1 ;;
                    esac
                    ;;
                CRUISE)
                    case "$VALUE" in
                        no|presets|360) ;;
                        *) return 1 ;;
                    esac
                    ;;
                SOUND_SENSITIVITY)
                    validateIntRange "$VALUE" 30 90 || return 1
                    ;;
                *)
                    return 1
                    ;;
            esac
            ;;
        mqtt)
            case "$KEY" in
                MQTT_PORT)
                    validatePort "$VALUE" || return 1
                    ;;
                MQTT_KEEPALIVE)
                    validateIntRange "$VALUE" 1 3600 || return 1
                    ;;
                MQTT_QOS|MQTT_RETAIN_BIRTH_WILL|MQTT_RETAIN_MOTION|MQTT_RETAIN_MOTION_IMAGE|MQTT_RETAIN_MOTION_FILES|MQTT_RETAIN_SOUND_DETECTION)
                    validateIntRange "$VALUE" 0 2 || return 1
                    ;;
                MOTION_IMAGE_DELAY)
                    ;;
                MQTT_IP|MQTT_CLIENT_ID|MQTT_USER|MQTT_PASSWORD|MQTT_PREFIX|TOPIC_BIRTH_WILL|TOPIC_MOTION|TOPIC_MOTION_IMAGE|TOPIC_MOTION_FILES|TOPIC_SOUND_DETECTION|BIRTH_MSG|WILL_MSG|MOTION_START_MSG|MOTION_STOP_MSG|BABY_CRYING_MSG|SOUND_DETECTION_MSG)
                    ;;
                *)
                    return 1
                    ;;
            esac
            ;;
        mqtt_advertise)
            case "$KEY" in
                MQTT_ADV_LINK_ENABLE|MQTT_ADV_LINK_BOOT|MQTT_ADV_LINK_CRON|MQTT_ADV_INFO_GLOBAL_ENABLE|MQTT_ADV_INFO_GLOBAL_BOOT|MQTT_ADV_INFO_GLOBAL_CRON|MQTT_ADV_CAMERA_SETTING_ENABLE|MQTT_ADV_CAMERA_SETTING_BOOT|MQTT_ADV_CAMERA_SETTING_CRON|MQTT_ADV_TELEMETRY_ENABLE|MQTT_ADV_TELEMETRY_BOOT|MQTT_ADV_TELEMETRY_CRON|HOMEASSISTANT_ENABLE|HOMEASSISTANT_BOOT|HOMEASSISTANT_CRON)
                    validateBool "$VALUE" || return 1
                    ;;
                MQTT_ADV_LINK_CRONTAB|MQTT_ADV_INFO_GLOBAL_CRONTAB|MQTT_ADV_CAMERA_SETTING_CRONTAB|MQTT_ADV_TELEMETRY_CRONTAB|HOMEASSISTANT_CRONTAB)
                    validateCronSchedule "$VALUE" || return 1
                    ;;
                MQTT_ADV_LINK_RETAIN|MQTT_ADV_INFO_GLOBAL_RETAIN|MQTT_ADV_CAMERA_SETTING_RETAIN|MQTT_ADV_TELEMETRY_RETAIN|HOMEASSISTANT_RETAIN)
                    validateIntRange "$VALUE" 0 1 || return 1
                    ;;
                MQTT_ADV_LINK_QOS|MQTT_ADV_INFO_GLOBAL_QOS|MQTT_ADV_CAMERA_SETTING_QOS|MQTT_ADV_TELEMETRY_QOS|HOMEASSISTANT_QOS)
                    validateIntRange "$VALUE" 0 2 || return 1
                    ;;
                MQTT_ADV_LINK_TOPIC|MQTT_ADV_INFO_GLOBAL_TOPIC|MQTT_ADV_CAMERA_SETTING_TOPIC|MQTT_ADV_TELEMETRY_TOPIC|HOMEASSISTANT_MQTT_PREFIX|HOMEASSISTANT_NAME|HOMEASSISTANT_IDENTIFIERS|HOMEASSISTANT_MANUFACTURER|HOMEASSISTANT_MODEL)
                    ;;
                *)
                    return 1
                    ;;
            esac
            ;;
        proxychains)
            [ "$KEY" = "PROXYCHAINS_SERVERS" ] || return 1
            ;;
        ptz_presets)
            case "$KEY" in
                0|1|2|3|4|5|6|7) ;;
                *) return 1 ;;
            esac
            ;;
        *)
            return 1
            ;;
    esac
    return 0
}

. $YI_HACK_PREFIX/www/cgi-bin/validate.sh

if ! $(validateQueryString $QUERY_STRING); then
    printf "Content-type: application/json\r\n\r\n"
    printf "{\n"
    printf "\"%s\":\"%s\"\\n" "error" "true"
    printf "}"
    exit
fi

CONF_TYPE="$(get_conf_type)"
CONF_FILE=""

if ! validateConfType "$CONF_TYPE"; then
    printf "Content-type: application/json\r\n\r\n"
    printf "{\n"
    printf "\"%s\":\"%s\"\\n" "error" "true"
    printf "}"
    exit
fi

if [ "$CONF_TYPE" == "mqtt" ] ; then
    CONF_FILE="$YI_HACK_PREFIX/etc/mqttv4.conf"
else
    CONF_FILE="$YI_HACK_PREFIX/etc/$CONF_TYPE.conf"
fi

read -r POST_DATA
# Validate json
VALID=$(echo "$POST_DATA" | jq -e . >/dev/null 2>&1; echo $?)
if [ "$VALID" != "0" ]; then
    printf "Content-type: application/json\r\n\r\n"
    printf "{\n"
    printf "\"%s\":\"%s\"\\n" "error" "true"
    printf "}"
    exit
fi
# Change temporarily \n with \t (2 bytes)
POST_DATA="${POST_DATA//\\n/\\t}"
IFS=$(echo -en "\n\b")
ROWS=$(echo "$POST_DATA" | jq -r '. | keys[] as $k | "\($k)=\(.[$k])"')
for ROW in $ROWS; do
    ROW=$(echo "$ROW" | removedoublequotes)
    KEY=$(echo "$ROW" | cut -d'=' -f1)
    # Change back tab with \n
    VALUE=$(echo "$ROW" | cut -d'=' -f2- | sed 's/\t/\\n/g')

    if ! $(validateKey $KEY); then
        json_error
        exit
    fi

    if ! validateNoCtrl "$VALUE"; then
        json_error
        exit
    fi

    if ! validateSetPair "$CONF_TYPE" "$KEY" "$VALUE"; then
        json_error
        exit
    fi

    if [ "$KEY" == "HOSTNAME" ] ; then
        if [ -z "$VALUE" ] ; then

            # Use 2 last MAC address numbers to set a different hostname
            MAC=$(cat /sys/class/net/wlan0/address|cut -d ':' -f 5,6|sed 's/://g')
            if [ "$MAC" != "" ]; then
                hostname "yi-$MAC"
            else
                hostname yi-hack
            fi
            hostname > $YI_HACK_PREFIX/etc/hostname
        else
            # Reject shell/JS metacharacters and path separators
            case "$VALUE" in
                ''|*[!A-Za-z0-9._-]*)
                    printf "Content-type: application/json\r\n\r\n"
                    printf "{\n"
                    printf "\"%s\":\"%s\"\\n" "error" "true"
                    printf "}"
                    exit
                    ;;
            esac
            hostname "$VALUE"
            echo "$VALUE" > $YI_HACK_PREFIX/etc/hostname
        fi
    elif [ "$KEY" == "CRONTAB" ] ; then
        # Allow crontab schedule + paths; keep UI "\n" line separators, reject other backslashes
        # and the same shell metacharacters system.sh refuses at boot.
        CRON_CHECK=$(echo "$VALUE" | sed 's/\\n/ /g')
        case "$CRON_CHECK" in
            *[\;\`\$\|\&\<\>\(\)\{\}\'\"\\]*)
                json_error
                exit
                ;;
        esac
        KEY=$(echo "$KEY" | sedencode)
        VALUE=$(echo "$VALUE" | sedencode)
        sed -i "s/^\(${KEY}\s*=\s*\).*$/\1${VALUE}/" $CONF_FILE
    elif [ "$KEY" == "TIMEZONE" ] ; then
        echo "$VALUE" > $YI_HACK_PREFIX/etc/TZ
    elif [ "$KEY" == "MOTION_IMAGE_DELAY" ] ; then
        if $(validateNumber $VALUE); then
            VALUE=$(echo $VALUE | sed 's/,/./g')
            VAR=$(awk 'BEGIN{ print "'$VALUE'"<="'5.0'" }')
            if [ "$VAR" == "1" ]; then
                sed -i "s/^\(${KEY}\s*=\s*\).*$/\1${VALUE}/" $CONF_FILE
            fi
        fi
    elif [ "$KEY" == "PROXYCHAINS_SERVERS" ] ; then
        VALUE=$(echo $VALUE | sed 's/^\"//g')
        VALUE=$(echo $VALUE | sed 's/\"$//g')
        VALUE=$(echo $VALUE | sed 's/;/\\n/g')
        cat $CONF_FILE.template > $CONF_FILE
        echo -e $VALUE >> $CONF_FILE
    elif [ "$KEY" == "TIMELAPSE_DT" ] ; then
        if $(validateDT $VALUE); then
            sed -i "s/^\(${KEY}\s*=\s*\).*$/\1${VALUE}/" $CONF_FILE
        fi
    else
        # Legacy alternative RTSP engine removed — coerce to standard.
        if [ "$KEY" == "RTSP_ALT" ] && [ "$VALUE" == "alternative" ]; then
            VALUE="standard"
        fi
        KEY=$(echo "$KEY" | sedencode)
        VALUE=$(echo "$VALUE" | sedencode)
        sed -i "s/^\(${KEY}\s*=\s*\).*$/\1${VALUE}/" $CONF_FILE
    fi

done

# Yeah, it's pretty ugly.

printf "Content-type: application/json\r\n\r\n"

printf "{\n"
printf "\"%s\":\"%s\"\\n" "error" "false"
printf "}"
