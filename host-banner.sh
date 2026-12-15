#!/usr/bin/env bash
#
# host-banner.sh - print the short hostname as a rainbow block-letter banner.
#
# Meant to be called from ~/.bash_profile (see README.md). Prints nothing
# unless stdout is a terminal.
#
# Usage: host-banner.sh [-c|--color COLOR] [-h|--help]
#
#   -c, --color COLOR   draw the banner in one color instead of the rainbow.
#                       COLOR is a name (red orange yellow green cyan blue
#                       purple magenta white) or a hex value like '#ff8800'.
#
#   HOST_BANNER_COLOR=truecolor|256|16|none   override color detection
#   NO_COLOR=1                                disable color

# Byte semantics: keeps pattern matching predictable and output independent of
# the host's locale. All widths are computed from the bitmaps below.
LC_ALL=C

BLOCK=$'\xe2\x96\x88'   # U+2588 FULL BLOCK in UTF-8
RESET=$'\e[0m'
GLYPH_W=5
GLYPH_H=5

# Gradient stops, evenly spaced: red orange yellow green blue purple
STOP_R=(255 255 255   0   0 160)
STOP_G=(  0 127 255 200  90  32)
STOP_B=(  0   0   0   0 255 240)
ANSI16=(31 33 93 32 34 35)      # dark yellow stands in for orange

# Single color from -c/--color; empty means use the gradient.
SOLID_R='' SOLID_G='' SOLID_B='' SOLID_16=''

usage() {
    cat <<'EOF'
Usage: host-banner.sh [-c|--color COLOR] [-h|--help]

  -c, --color COLOR   draw the banner in one color instead of the rainbow.
                      COLOR is red, orange, yellow, green, cyan, blue, purple,
                      magenta, white, or a hex value like '#ff8800'.
  -h, --help          show this help.
EOF
}

die() {
    printf 'host-banner.sh: %s\n' "$1" >&2
    printf "Try 'host-banner.sh --help'.\n" >&2
    exit 2
}

# Set SOLID_R/G/B and SOLID_16 from a color name or hex value. Returns 1 if
# the color isn't recognized.
parse_color() {
    local c hex max
    c=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    case $c in
        red)     SOLID_R=255 SOLID_G=0   SOLID_B=0   SOLID_16=31 ;;
        orange)  SOLID_R=255 SOLID_G=127 SOLID_B=0   SOLID_16=33 ;;
        yellow)  SOLID_R=255 SOLID_G=255 SOLID_B=0   SOLID_16=93 ;;
        green)   SOLID_R=0   SOLID_G=200 SOLID_B=0   SOLID_16=32 ;;
        cyan)    SOLID_R=0   SOLID_G=200 SOLID_B=255 SOLID_16=36 ;;
        blue)    SOLID_R=0   SOLID_G=90  SOLID_B=255 SOLID_16=34 ;;
        purple)  SOLID_R=160 SOLID_G=32  SOLID_B=240 SOLID_16=35 ;;
        magenta) SOLID_R=255 SOLID_G=0   SOLID_B=255 SOLID_16=95 ;;
        white)   SOLID_R=255 SOLID_G=255 SOLID_B=255 SOLID_16=97 ;;
        *)
            hex=${c#\#}
            case $hex in
                [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]) ;;
                *) return 1 ;;
            esac
            SOLID_R=$(( 16#${hex:0:2} ))
            SOLID_G=$(( 16#${hex:2:2} ))
            SOLID_B=$(( 16#${hex:4:2} ))
            # Nearest basic ANSI color: threshold each channel, then use the
            # bright variant for light colors.
            SOLID_16=$(( 30 + (SOLID_R >= 128) + 2 * (SOLID_G >= 128)
                         + 4 * (SOLID_B >= 128) ))
            max=$SOLID_R
            (( SOLID_G > max )) && max=$SOLID_G
            (( SOLID_B > max )) && max=$SOLID_B
            if (( max > 200 )); then SOLID_16=$(( SOLID_16 + 60 )); fi
            ;;
    esac
}

parse_args() {
    while (( $# > 0 )); do
        case $1 in
            -h | --help) usage; exit 0 ;;
            -c | --color)
                (( $# >= 2 )) || die "option '$1' needs a color"
                parse_color "$2" || die "unknown color '$2'"
                shift 2 ;;
            --color=*)
                parse_color "${1#--color=}" || die "unknown color '${1#--color=}'"
                shift ;;
            *) die "unknown argument '$1'" ;;
        esac
    done
}

# Set WIDTH to the terminal's column count.
get_width() {
    local size
    size=$({ stty size </dev/tty; } 2>/dev/null)
    WIDTH=${size##* }
    valid_width && return
    WIDTH=$(tput cols 2>/dev/null)
    valid_width || WIDTH=80
}

# Serial consoles often report 0 columns, so that counts as unknown.
valid_width() {
    case $WIDTH in '' | 0 | *[!0-9]*) return 1 ;; esac
}

# Set MODE to truecolor, 256, 16 or none.
get_color_mode() {
    local colors
    case ${HOST_BANNER_COLOR:-} in
        truecolor | 256 | 16 | none) MODE=$HOST_BANNER_COLOR; return ;;
    esac
    if [[ -n ${NO_COLOR:-} ]]; then MODE=none; return; fi
    case ${COLORTERM:-} in truecolor | 24bit) MODE=truecolor; return ;; esac
    case $TERM in *256color*) MODE=256; return ;; esac
    MODE=16
    colors=$(tput colors 2>/dev/null)
    case $colors in '' | *[!0-9]*) return ;; esac
    if (( colors >= 256 )); then MODE=256; fi
}

# Set CUBE to the nearest 6x6x6 color-cube level (0-5) for a 0-255 value.
cube_level() {
    if   (( $1 < 48 ));  then CUBE=0
    elif (( $1 < 115 )); then CUBE=1
    else CUBE=$(( ($1 - 35) / 40 ))
    fi
}

# Set ESC to the escape sequence for color r g b (or ANSI code $4 in 16-color
# mode) in the current MODE.
color_escape() {
    local n
    case $MODE in
        none) ESC='' ;;
        16)   ESC=$'\e['"${4}m" ;;
        truecolor) ESC=$'\e[38;2;'"$1;$2;${3}m" ;;
        *)
            n=16
            cube_level $1; n=$(( n + 36 * CUBE ))
            cube_level $2; n=$(( n + 6 * CUBE ))
            cube_level $3; n=$(( n + CUBE ))
            ESC=$'\e[38;5;'"${n}m"
            ;;
    esac
}

# Fill COLOR[column] with the escape sequence for each terminal column.
build_gradient() {
    local last=$(( ${#STOP_R[@]} - 1 )) span=$(( WIDTH > 1 ? WIDTH - 1 : 1 ))
    local x pos i f r g b
    COLOR=()
    if [[ -n $SOLID_R ]]; then
        color_escape "$SOLID_R" "$SOLID_G" "$SOLID_B" "$SOLID_16"
        for (( x = 0; x < WIDTH; x++ )); do COLOR[x]=$ESC; done
        return
    fi
    for (( x = 0; x < WIDTH; x++ )); do
        if [[ $MODE == 16 ]]; then
            color_escape 0 0 0 "${ANSI16[x * (last + 1) / WIDTH]}"
            COLOR[x]=$ESC
            continue
        fi
        pos=$(( x * last ))
        i=$(( pos / span ))
        f=$(( pos % span ))
        if (( i >= last )); then i=$(( last - 1 )); f=$span; fi
        r=$(( STOP_R[i] + (STOP_R[i+1] - STOP_R[i]) * f / span ))
        g=$(( STOP_G[i] + (STOP_G[i+1] - STOP_G[i]) * f / span ))
        b=$(( STOP_B[i] + (STOP_B[i+1] - STOP_B[i]) * f / span ))
        color_escape $r $g $b
        COLOR[x]=$ESC
    done
}

# Set GLYPH to the five rows of a character ('#' = filled, '.' = empty).
get_glyph() {
    case $1 in
        A|a) GLYPH=(.###. '#...#' '#####' '#...#' '#...#') ;;
        B|b) GLYPH=('####.' '#...#' '####.' '#...#' '####.') ;;
        C|c) GLYPH=(.#### '#....' '#....' '#....' .####) ;;
        D|d) GLYPH=('####.' '#...#' '#...#' '#...#' '####.') ;;
        E|e) GLYPH=('#####' '#....' '####.' '#....' '#####') ;;
        F|f) GLYPH=('#####' '#....' '####.' '#....' '#....') ;;
        G|g) GLYPH=(.#### '#....' '#..##' '#...#' .####) ;;
        H|h) GLYPH=('#...#' '#...#' '#####' '#...#' '#...#') ;;
        I|i) GLYPH=('#####' ..#.. ..#.. ..#.. '#####') ;;
        J|j) GLYPH=(..### ...#. ...#. '#..#.' .##..) ;;
        K|k) GLYPH=('#...#' '#..#.' '###..' '#..#.' '#...#') ;;
        L|l) GLYPH=('#....' '#....' '#....' '#....' '#####') ;;
        M|m) GLYPH=('#...#' '##.##' '#.#.#' '#...#' '#...#') ;;
        N|n) GLYPH=('#...#' '##..#' '#.#.#' '#..##' '#...#') ;;
        O|o) GLYPH=(.###. '#...#' '#...#' '#...#' .###.) ;;
        P|p) GLYPH=('####.' '#...#' '####.' '#....' '#....') ;;
        Q|q) GLYPH=(.###. '#...#' '#.#.#' '#..#.' .##.#) ;;
        R|r) GLYPH=('####.' '#...#' '####.' '#..#.' '#...#') ;;
        S|s) GLYPH=(.#### '#....' .###. ....# '####.') ;;
        T|t) GLYPH=('#####' ..#.. ..#.. ..#.. ..#..) ;;
        U|u) GLYPH=('#...#' '#...#' '#...#' '#...#' .###.) ;;
        V|v) GLYPH=('#...#' '#...#' '#...#' .#.#. ..#..) ;;
        W|w) GLYPH=('#...#' '#...#' '#.#.#' '##.##' '#...#') ;;
        X|x) GLYPH=('#...#' .#.#. ..#.. .#.#. '#...#') ;;
        Y|y) GLYPH=('#...#' .#.#. ..#.. ..#.. ..#..) ;;
        Z|z) GLYPH=('#####' ...#. ..#.. .#... '#####') ;;
        0)   GLYPH=(.###. '#..##' '#.#.#' '##..#' .###.) ;;
        1)   GLYPH=(..#.. .##.. ..#.. ..#.. .###.) ;;
        2)   GLYPH=('####.' ....# .###. '#....' '#####') ;;
        3)   GLYPH=('####.' ....# .###. ....# '####.') ;;
        4)   GLYPH=('#..#.' '#..#.' '#####' ...#. ...#.) ;;
        5)   GLYPH=('#####' '#....' '####.' ....# '####.') ;;
        6)   GLYPH=(.###. '#....' '####.' '#...#' .###.) ;;
        7)   GLYPH=('#####' ....# ...#. ..#.. ..#..) ;;
        8)   GLYPH=(.###. '#...#' .###. '#...#' .###.) ;;
        9)   GLYPH=(.###. '#...#' .#### ....# .###.) ;;
        -)   GLYPH=(..... ..... .###. ..... .....) ;;
        _)   GLYPH=(..... ..... ..... ..... '#####') ;;
        *)   GLYPH=(.###. '#...#' ..##. ..... ..#..) ;;   # '?'
    esac
}

# Append one line to OUT, colored by column. $1 is the text, $2 the starting
# column, $3 is "bitmap" ('#' becomes a block) or "text" (printed literally).
append_row() {
    local text=$1 start=$2 kind=$3 i x ch current=''
    local pad
    printf -v pad '%*s' "$start" ''
    OUT+=$pad
    for (( i = 0; i < ${#text}; i++ )); do
        ch=${text:i:1}
        if [[ $kind == bitmap ]]; then
            case $ch in
                '#') ch=$BLOCK ;;
                *)   OUT+=' '; continue ;;
            esac
        fi
        # Plain text longer than the terminal wraps; keep the gradient aligned.
        x=$(( (start + i) % WIDTH ))
        if [[ ${COLOR[x]} != "$current" ]]; then
            current=${COLOR[x]}
            OUT+=$current
        fi
        OUT+=$ch
    done
    if [[ -n $current ]]; then OUT+=$RESET; fi
    OUT+=$'\n'
}

main() {
    local name bar rows i r start art_width
    parse_args "$@"

    [[ -t 1 ]] || exit 0
    case ${TERM:-dumb} in dumb) exit 0 ;; esac

    name=$(uname -n) || exit 0
    name=${name%%.*}
    [[ -n $name ]] || exit 0

    get_width
    get_color_mode
    build_gradient

    printf -v bar '%*s' "$WIDTH" ''
    bar=${bar// /#}

    OUT=''
    append_row "$bar" 0 bitmap
    OUT+=$'\n'

    art_width=$(( ${#name} * (GLYPH_W + 1) - 1 ))
    if (( art_width <= WIDTH )); then
        rows=()
        for (( i = 0; i < ${#name}; i++ )); do
            get_glyph "${name:i:1}"
            for (( r = 0; r < GLYPH_H; r++ )); do
                if (( i > 0 )); then rows[r]+=.; fi
                rows[r]+=${GLYPH[r]}
            done
        done
        start=$(( (WIDTH - art_width) / 2 ))
        for (( r = 0; r < GLYPH_H; r++ )); do
            append_row "${rows[r]}" "$start" bitmap
        done
    else
        start=$(( WIDTH > ${#name} ? (WIDTH - ${#name}) / 2 : 0 ))
        append_row "$name" "$start" text
    fi

    OUT+=$'\n'
    append_row "$bar" 0 bitmap
    printf '%s' "$OUT"
}

main "$@"
