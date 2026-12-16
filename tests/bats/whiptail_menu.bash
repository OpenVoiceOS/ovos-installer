# The installer shows a single choice as a whiptail menu (tui_whiptail_radiolist_as_menu in
# tui/dialogs.sh: on a radiolist Enter returns the marked entry, not the highlighted one).
# The whiptail stand-ins of these tests were written for the radiolist the screens describe,
# so this turns a menu call back into it: the entry --default-item names, or the first
# one, is ON. $1 names the argument array, which is rewritten in place.
function whiptail_menu_to_radiolist() {
    local -n menu_call="$1"
    local index=0 menu_index=-1 default_tag="" list_height_index=-1 numbers=0
    local -a rebuilt=()

    for ((index = 0; index < ${#menu_call[@]}; index++)); do
        case "${menu_call[$index]}" in
            --menu) menu_index="$index" ;;
            --default-item)
                default_tag="${menu_call[$((index + 1))]}"
                ;;
        esac
    done
    [ "$menu_index" -ge 0 ] || return 0

    # The list height is the third number after --menu's text.
    for ((index = menu_index + 2; index < ${#menu_call[@]}; index++)); do
        if [[ "${menu_call[$index]}" =~ ^[0-9]+$ ]]; then
            numbers=$((numbers + 1))
            if [ "$numbers" -eq 3 ]; then
                list_height_index="$index"
                break
            fi
        fi
    done
    [ "$list_height_index" -ge 0 ] || return 0

    local first=$((list_height_index + 1))
    local seen_on=false
    # Drop "--default-item TAG" and swap the box option back.
    for ((index = 0; index < first; index++)); do
        if [ "${menu_call[$index]}" == "--default-item" ]; then
            index=$((index + 1))
            continue
        fi
        if [ "$index" -eq "$menu_index" ]; then
            rebuilt+=(--radiolist)
        else
            rebuilt+=("${menu_call[$index]}")
        fi
    done
    for ((index = first; index + 1 < ${#menu_call[@]}; index += 2)); do
        rebuilt+=("${menu_call[$index]}" "${menu_call[$((index + 1))]}")
        if { [ -n "$default_tag" ] && [ "${menu_call[$index]}" == "$default_tag" ]; } ||
            { [ -z "$default_tag" ] && [ "$seen_on" == "false" ]; }; then
            rebuilt+=(ON)
            seen_on=true
        else
            rebuilt+=(OFF)
        fi
    done
    menu_call=("${rebuilt[@]}")
}
export -f whiptail_menu_to_radiolist
