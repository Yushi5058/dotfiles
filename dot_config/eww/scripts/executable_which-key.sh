#!/bin/bash
# which-key overlay helper for Sway + Eww.
#
#   which-key.sh show <mode>   parse ~/.config/sway/config, update the eww
#                              variables and open the "which-key" window
#   which-key.sh hide          close the overlay
#   which-key.sh enter <mode>  swaymsg mode <mode> + show <mode>
#   which-key.sh run '<cmd>'   hide, return to default mode, run a sway command
#
# Single source of truth is the live sway config: a binding is listed when it
# carries a trailing `# wk: Label` comment. Bindings whose action is
# `mode "<sub>"` become group entries (+Sub); everything else is a leaf.
set -euo pipefail

CONFIG="${SWAY_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/sway/config}"
EWW_BIN="${EWW_BIN:-eww}"

die() {
    echo "which-key: $*" >&2
    exit 1
}

hide() {
    "$EWW_BIN" close which-key >/dev/null 2>&1 || true
}

# Parse the sway config into a JSON payload: {title, rows:[[{key,desc,group}]]}
build_json() {
    local wanted="$1"
    local -A vars=()
    local line

    # Resolve `set $var value` so $left/$down/$up/$right display as h/j/k/l.
    while IFS= read -r line || [[ -n "$line" ]]; do
        if [[ "$line" =~ ^[[:space:]]*set[[:space:]]+\$([A-Za-z_][A-Za-z0-9_]*)[[:space:]]+(.+)$ ]]; then
            vars["${BASH_REMATCH[1]}"]="${BASH_REMATCH[2]}"
        fi
    done <"$CONFIG"

    expand() {
        local s="$1" key n=0
        while [[ "$s" =~ \$([A-Za-z_][A-Za-z0-9_]*) ]] && (( n++ < 8 )); do
            key="${BASH_REMATCH[1]}"
            [[ -n "${vars[$key]+x}" ]] || break
            s="${s//\$$key/${vars[$key]}}"
        done
        printf '%s' "$s"
    }

    display_part() {
        case "$1" in
            Mod4 | mod) printf 'Super' ;;
            shift) printf 'Shift' ;;
            Control | control | Ctrl) printf 'Ctrl' ;;
            ampersand) printf '1' ;;
            eacute) printf '2' ;;
            quotedbl) printf '3' ;;
            apostrophe) printf '4' ;;
            parenleft) printf '5' ;;
            minus) printf '6' ;;
            egrave) printf '7' ;;
            underscore) printf '8' ;;
            ccedilla) printf '9' ;;
            agrave) printf '0' ;;
            XF86AudioRaiseVolume) printf 'Vol+' ;;
            XF86AudioLowerVolume) printf 'Vol-' ;;
            XF86AudioMute) printf 'Mute' ;;
            XF86MonBrightnessUp) printf 'Bri+' ;;
            XF86MonBrightnessDown) printf 'Bri-' ;;
            *) printf '%s' "$1" ;;
        esac
    }

    # Show readable keys: AZERTY keysyms -> digits, Mod4 -> Super, chords joined.
    display_key() {
        local k="$1" base="${1#Shift+}" d=""
        case "$base" in
            ampersand | eacute | quotedbl | apostrophe | parenleft | minus | egrave | underscore | ccedilla | agrave)
                d="$(display_part "$base")"
                if [[ "$k" == Shift+* ]]; then printf '⇧%s' "$d"; else printf '%s' "$d"; fi
                return
                ;;
        esac
        local -a parts=() out=()
        local p
        IFS='+' read -r -a parts <<<"$k"
        for p in "${parts[@]}"; do
            out+=("$(display_part "$p")")
        done
        local IFS='+'
        printf '%s' "${out[*]}"
    }

    local in_mode=""
    local pending=""
    local -a entries=()
    local re_mode='^[[:space:]]*mode[[:space:]]+"([^"]+)"[[:space:]]*\{'
    local re_wk='^[[:space:]]*#[[:space:]]*wk:[[:space:]]*(.+)$'
    local re_bind='^[[:space:]]*bindsym[[:space:]]+(.+)$'

    while IFS= read -r line || [[ -n "$line" ]]; do
        # `# wk: Label` is a standalone comment line preceding its bindsym:
        # Sway keeps inline comments as command arguments, so annotations
        # must never share the bindsym line.
        if [[ "$line" =~ $re_wk ]]; then
            pending="${BASH_REMATCH[1]}"
            pending="${pending%"${pending##*[![:space:]]}"}"
            continue
        fi
        if [[ "$line" =~ ^[[:space:]]*# ]] || [[ -z "${line//[[:space:]]/}" ]]; then
            # A label only applies to the line directly under it; any other
            # comment or blank line drops it so it cannot leak to a later bind.
            pending=""
            continue
        fi
        local label="$pending"
        pending=""
        if [[ -z "$in_mode" ]]; then
            if [[ "$line" =~ $re_mode ]]; then
                in_mode="${BASH_REMATCH[1]}"
                continue
            fi
            # Top-level bindings are the "default" (hold Super) map only.
            [[ "$wanted" == "default" ]] || continue
        else
            if [[ "$line" =~ ^[[:space:]]*\} ]]; then
                in_mode=""
                continue
            fi
            [[ "$in_mode" == "$wanted" ]] || continue
        fi
        [[ -n "$label" ]] || continue
        [[ "$line" =~ $re_bind ]] || continue

        local left="${BASH_REMATCH[1]}" desc="$label"

        # bindsym [--flag ...] <key> <action...>
        local -a toks=()
        read -r -a toks <<<"$left"
        local i=0
        while (( i < ${#toks[@]} )) && [[ "${toks[$i]}" == --* ]]; do
            i=$((i + 1))
        done
        (( i < ${#toks[@]} )) || continue
        local key
        key="$(display_key "$(expand "${toks[$i]}")")"
        local action=""
        local j=$((i + 1))
        while (( j < ${#toks[@]} )); do
            action+="${action:+ }${toks[$j]}"
            j=$((j + 1))
        done
        local group=0
        if [[ "$action" =~ ^mode[[:space:]]+\"([^\"]+)\" ]]; then
            group=1
        fi
        entries+=("$key"$'\t'"$desc"$'\t'"$group")
    done <"$CONFIG"

    local title
    case "$wanted" in
        default) title="Super" ;;
        leader) title="Leader" ;;
        resize) title="Resize" ;;
        *) title="+${wanted^}" ;;
    esac

    if (( ${#entries[@]} == 0 )); then
        jq -n --arg title "$title" '{title: $title, rows: []}'
        return
    fi
    printf '%s\n' "${entries[@]}" | jq -R -s --arg title "$title" '
        split("\n") | map(select(length > 0))
        | map(split("\t") | {key: .[0], desc: .[1], group: (.[2] == "1")}) as $items
        | {title: $title,
           rows: [range(0; ($items | length); 4) as $i | $items[$i:$i+4]]}'
}

release() {
    local state
    state="$(swaymsg -t get_binding_state 2>/dev/null | jq -r '.name' 2>/dev/null || true)"
    if [[ -z "$state" || "$state" == "default" ]]; then
        hide
    fi
}

show() {
    local mode="${1:-}"
    [[ -n "$mode" ]] || die "usage: which-key.sh show <mode>"
    local payload title rows
    [[ -r "$CONFIG" ]] || die "cannot read sway config: $CONFIG"
    payload="$(build_json "$mode")"
    title="$(jq -r '.title' <<<"$payload")"
    rows="$(jq -c '.rows' <<<"$payload")"

    if ! "$EWW_BIN" ping >/dev/null 2>&1; then
        die "eww daemon is not running"
    fi
    "$EWW_BIN" update "whichkey_title=$title" "whichkey_rows=$rows"
    local active
    active="$("$EWW_BIN" active-windows 2>/dev/null || true)"
    if ! grep -qE '^[^:]+: which-key$' <<<"$active"; then
        "$EWW_BIN" open which-key
    fi
}

case "${1:-}" in
    show)
        shift
        show "${1:-}"
        ;;
    hide)
        hide
        ;;
    release)
        release
        ;;
    enter)
        shift
        mode="${1:-}"
        [[ -n "$mode" ]] || die "usage: which-key.sh enter <mode>"
        swaymsg mode "$mode" >/dev/null 2>&1 || true
        show "$mode"
        ;;
    run)
        shift
        cmd="${1:-}"
        [[ -n "$cmd" ]] || die "usage: which-key.sh run '<sway command>'"
        hide
        swaymsg mode default >/dev/null 2>&1 || true
        swaymsg "$cmd"
        ;;
    *)
        die "usage: which-key.sh {show <mode>|hide|release|enter <mode>|run '<cmd>'}"
        ;;
esac
