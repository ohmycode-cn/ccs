#!/bin/bash

# *****************************************************************************
# * Author     : ohmycode-cn
# * Email      : ohcode@163.com
# * Date       : 2026-11-23
# * Language   : bash
# * Standard   : bash 5.0 or higher
# * License    : MIT (see LICENSE for the additional terms)
# * Description:
# *   A quick edit/compile helper for a single C/C++ source file, or for
# *   a small set of files, or for a NASM assembly source. The output
# *   binary is `pubbin` ("Public Binary") for C/C++ builds and `asmbin`
# *   for assembly builds, written to `bin/ccs/` at the project root; logs
# *   go to `log/ccs/`. The script never creates these directories: if one
# *   is absent, you must create it manually. ANSI highlighting is disabled
# *   by default so that logs stay traceable. To keep the calling shell
# *   clean, everything runs in a subshell, and the script always ends
# *   with `exit 0`, no matter whether the compiled program succeeds.
# *****************************************************************************

# Compile C/C++ sources, or assemble a NASM source, then run the resulting binary.

if [[ "${0}" != "${BASH_SOURCE[0]}" ]]; then
    echo -e "ERROR: Usage: bash runc.sh [flag] (options)"
    return 1 &>/dev/null
fi

################################################################################
# __START:
# SCOPE DESCRIPTION:
# Define readonly constants

__NASM__="nasm"
__LD__="ld"
__NULL__="null"
__OFF__="off"
__ON__="on"
__OK__="ok"
__NO__="no"
readonly __NULL__
readonly __OFF__
readonly __ON__
readonly __OK__
readonly __NO__

# __ENDOF;
################################################################################

################################################################################
# __START:
# SCOPE DESCRIPTION:
# Define key flag constant

__NASM_BIN__="asmbin"
__NASM_CMP__="${__NO__}"
__BIN_NAME__="pubbin"
__BIN_DIR__="bin/ccs"
__LOG_DIR__="log/ccs"
__SRC_FILES__=()
__PARSE_STATUS__=1
__EDIT_FILE__="${__NULL__}"
__STATIC_LINK__="${__OFF__}"
__EDIT_MODE__="${__OFF__}"
__COMPILE_ENABLED__="${__ON__}"
__STD_REQ__="23"
__C_STD__="${__NULL__}"
__COMPILER__="clang"
__EDITOR__="nvim"
__GNUGDB__="gdb"
__AUTO_MODE__="${__NULL__}"
__SEARCH_PATH__="${__NULL__}"
__CMP_LIST__=(
    "clang"
    "clang++"
    "g++"
    "gcc"
    "cc"
    "nasm"
)
__CONF_FILE__="$(pwd)/.ccs/config/bash/runc.sh.conf"
__COUNT_FILE__="$(pwd)/.ccs/track/bash/count.ini"

# __ENDOF;
################################################################################

################################################################################
# __START:
# SCOPE DESCRIPTION:
# ANSI highlight constant value definition zone
# Define:
# reset, black, red, green, yellow, blue, purple, cyan, white
# --dis-ansi: when present, every constant below is set to "" (plain text)

__DIS_ANSI__="${__OFF__}"
for __arg__ in "$@"; do
    if [[ "--dis-ansi" == "${__arg__}" ]]; then
        __DIS_ANSI__="${__ON__}"
    fi
done

__ANSI_ESC__="\033"
__ANSI_PREFIX__="[0;"
__ANSI_SUFFIX__="m"

__RESET__="${__ANSI_ESC__}${__ANSI_PREFIX__}0${__ANSI_SUFFIX__}"
__BLACK__="${__ANSI_ESC__}${__ANSI_PREFIX__}30${__ANSI_SUFFIX__}"
__RED__="${__ANSI_ESC__}${__ANSI_PREFIX__}31${__ANSI_SUFFIX__}"
__GREEN__="${__ANSI_ESC__}${__ANSI_PREFIX__}32${__ANSI_SUFFIX__}"
__YELLOW__="${__ANSI_ESC__}${__ANSI_PREFIX__}33${__ANSI_SUFFIX__}"
__BLUE__="${__ANSI_ESC__}${__ANSI_PREFIX__}34${__ANSI_SUFFIX__}"
__PURPLE__="${__ANSI_ESC__}${__ANSI_PREFIX__}35${__ANSI_SUFFIX__}"
__CYAN__="${__ANSI_ESC__}${__ANSI_PREFIX__}36${__ANSI_SUFFIX__}"
__WHITE__="${__ANSI_ESC__}${__ANSI_PREFIX__}37${__ANSI_SUFFIX__}"

if [[ "${__ON__}" == "${__DIS_ANSI__}" ]]; then
    __ANSI_ESC__=""
    __ANSI_PREFIX__=""
    __ANSI_SUFFIX__=""
    __RESET__=""
    __BLACK__=""
    __RED__=""
    __GREEN__=""
    __YELLOW__=""
    __BLUE__=""
    __PURPLE__=""
    __CYAN__=""
    __WHITE__=""
fi

readonly __ANSI_ESC__
readonly __ANSI_PREFIX__
readonly __ANSI_SUFFIX__

readonly __RESET__
readonly __BLACK__
readonly __RED__
readonly __GREEN__
readonly __YELLOW__
readonly __BLUE__
readonly __PURPLE__
readonly __CYAN__
readonly __WHITE__

# __ENDOF;
################################################################################

################################################################################
# __START:
# SCOPE DESCRIPTION:
# Define: constant -> message levels
#         INFO, WARN, ERROR, DONE, PANIC, CONTINUE

# IO Stream controller
__IO_LOG_FILE__="$(pwd)/${__LOG_DIR__}/iofile.txt"
__IO_LOG_ENABLED__="${__OFF__}"

#######################################
# Emit a level-tagged message with optional ANSI coloring and log-file write,
# shared by every message level through the io_* wrappers.
# Globals:
#   __IO_LOG_ENABLED__
#   __IO_LOG_FILE__
#   __GREEN__
#   __CYAN__
#   __RED__
#   __YELLOW__
#   __PURPLE__
#   __BLUE__
#   __BLACK__
#   __WHITE__
#   __RESET__
#   __ON__
#   __OFF__
# Arguments:
#   $@: --level <info|warn|error|panic|done|continue>, required.
#       --color [black|red|green|yellow|blue|purple|cyan|white],
#       --stder, --msgio <text>
# Outputs:
#   Writes "<tag>: <text>" to stdout (or "       <text>" for continue),
#   or to stderr with --stder. Appends a plain line to $__IO_LOG_FILE__
#   when $__IO_LOG_ENABLED__ is "on".
# Returns:
#   0 on success, 1 on unknown level.
#######################################
function outio() {
    local level=""
    local color="${__OFF__}"
    local stder="${__OFF__}"
    local color_name=""
    local msgio=""

    while (($# > 0)); do
        case "${1}" in
        --level)
            if (($# < 2)); then
                echo -e "Inner Error: Missing level value for '--level'"
                return 1
            fi
            shift
            level="${1}"
            shift
            ;;
        --color)
            if (($# >= 2)) && [[ "${2}" != -* ]]; then
                shift
                color_name="${1}"
            fi
            shift
            color="${__ON__}"
            ;;
        --stder)
            shift
            stder="${__ON__}"
            ;;
        --msgio)
            shift
            msgio="${1}"
            shift
            ;;
        *)
            echo -e "Inner Error: Unknown parameter type '?' for '${1}'"
            shift
            ;;
        esac
    done

    local tag="" sep=": "
    local pfx_hc="" pfx_bc=""

    case "${level}" in
    info)
        tag="INFO "
        pfx_hc="${__GREEN__}"
        pfx_bc="${__CYAN__}"
        ;;
    warn)
        tag="WARN "
        pfx_hc="${__YELLOW__}"
        pfx_bc="${__YELLOW__}"
        ;;
    error)
        tag="ERROR"
        pfx_hc="${__RED__}"
        pfx_bc="${__YELLOW__}"
        ;;
    panic)
        tag="PANIC"
        pfx_hc="${__PURPLE__}"
        pfx_bc="${__RED__}"
        ;;
    done)
        tag="DONE "
        pfx_hc="${__BLUE__}"
        pfx_bc="${__GREEN__}"
        ;;
    continue)
        tag="       "
        sep=""
        ;;
    *)
        echo -e "Inner Error: Unknown level '${level}'"
        return 1
        ;;
    esac

    if [[ -n "${color_name}" ]]; then
        case "${color_name}" in
        black)
            pfx_bc="${__BLACK__}"
            ;;
        red)
            pfx_bc="${__RED__}"
            ;;
        green)
            pfx_bc="${__GREEN__}"
            ;;
        yellow)
            pfx_bc="${__YELLOW__}"
            ;;
        blue)
            pfx_bc="${__BLUE__}"
            ;;
        purple)
            pfx_bc="${__PURPLE__}"
            ;;
        cyan)
            pfx_bc="${__CYAN__}"
            ;;
        white)
            pfx_bc="${__WHITE__}"
            ;;
        *)
            pfx_bc=""
            ;;
        esac
    fi

    local set_re=""
    if [[ "${__ON__}" == "${color}" ]]; then
        set_re="${__RESET__}"
    else
        pfx_hc=""
        pfx_bc=""
    fi

    local out_sep="${sep}"
    if [[ -n "${sep}" ]]; then
        out_sep="${set_re}${sep}"
    fi

    if [[ "${__OFF__}" == "${stder}" ]]; then
        echo -e "${pfx_hc}${tag}${out_sep}${pfx_bc}${msgio}${set_re}"
    else
        echo -e "${pfx_hc}${tag}${out_sep}${pfx_bc}${msgio}${set_re}" >&2
    fi

    if [[ "${__ON__}" == "${__IO_LOG_ENABLED__}" ]]; then
        echo -e "${tag}${sep}${msgio}" >>"${__IO_LOG_FILE__}"
    fi
}

#######################################
# Forward to outio with level info.
# Arguments:
#   $@: passed through to outio.
#######################################
function io_info() { outio --level "info" "${@}"; }

#######################################
# Forward to outio with level warn.
# Arguments:
#   $@: passed through to outio.
#######################################
function io_warn() { outio --level "warn" "${@}"; }

#######################################
# Forward to outio with level error.
# Arguments:
#   $@: passed through to outio.
#######################################
function io_error() { outio --level "error" "${@}"; }

#######################################
# Forward to outio with level panic.
# Arguments:
#   $@: passed through to outio.
#######################################
function io_panic() { outio --level "panic" "${@}"; }

#######################################
# Forward to outio with level done.
# Arguments:
#   $@: passed through to outio.
#######################################
function io_done() { outio --level "done" "${@}"; }

#######################################
# Forward to outio with level continue.
# Arguments:
#   $@: passed through to outio.
#######################################
function io_continue() { outio --level "continue" "${@}"; }

# __ENDOF;
################################################################################

#######################################
# Emit a plain message line with optional purple ANSI coloring.
# Globals:
#   __PURPLE__
#   __RESET__
#   __ON__
# Arguments:
#   $1: "on" to colorize, any other value prints plain.
#   $2: message text.
# Outputs:
#   Writes "<text>" to stdout, purple when $1 is "on".
#######################################
function ifmt() {
    local color="${1}"
    local msgio="${2}"
    if [[ "${__ON__}" == "${color}" ]]; then
        echo -e "${__PURPLE__}${msgio}${__RESET__}"
    else
        echo -e "${msgio}"
    fi
}

#######################################
# Print the help document with flags, example and output note.
# Globals:
#   __BIN_DIR__
#   __BIN_NAME__
#   __NASM_BIN__
#   __LOG_DIR__
#   __ON__
# Arguments:
#   None
# Outputs:
#   Writes the help document to stdout via io_info and ifmt.
#######################################
function help_doc() {
    io_info --color --msgio "WELCOME TO RUNC.SH HELP DOC"
    local color="${__ON__}"

    local flags=("Flags" "--auto" "--bin" "--compile, --cmp" "--dis-ansi" "--Dbin" "--Dlog" "--edit, --e" "--file, --f" "--help" "--init" "--iofile, --iof" "--offcmp" "--path" "--static" "--std" "--vi" "--vim")
    local opts=("Options" "all" "<name>" "clang|clang++|gcc|g++|cc|nasm" "-" "<path>" "<path>" "[file]" "<src>..." "-" "dir|env" "-" "-" "<path>" "on|off" "99|11|14|17|18|20|23|26" "-" "-")
    local details=(
        "Details"
        "Collect all *.c under --path for compilation"
        "Set the binary file name (default: pubbin)"
        "Select the compiler; nasm = assembly mode (default: clang)"
        "Disable all ANSI colors and print plain text"
        "Set the binary output dir (persisted, must exist)"
        "Set the log dir (persisted, must exist)"
        "Open [file] (or the first source) in the editor before build"
        "Collect C source files to compile and run"
        "Show this help document"
        "dir: create .ccs dirs; env: check editor/gdb"
        "Write a plain log to ${__LOG_DIR__}/iofile.txt"
        "Suppress compilation (edit-only mode)"
        "Source root for --auto (must be given with --auto)"
        "Toggle static linking (default: off)"
        "Select the std: C {99,11,17,18,23} / C++ {11,14,17,20,23,26} (default: 23)"
        "Select vi as the editor (default: nvim)"
        "Select vim as the editor (default: nvim)"
    )

    local w1=0 w2=0 i len
    for ((i = 0; i < ${#flags[@]}; i++)); do
        len="${#flags[i]}"
        ((len > w1)) && w1="${len}"
        len="${#opts[i]}"
        ((len > w2)) && w2="${len}"
    done
    ((w1 += 1))
    ((w2 += 1))

    ifmt "${color}" ""
    ifmt "${color}" "Usage: bash runc.sh [flag] (options)"
    ifmt "${color}" ""
    for ((i = 0; i < ${#flags[@]}; i++)); do
        ifmt "${color}" "$(printf '%-*s%-*s%s' "${w1}" "${flags[i]}" "${w2}" "${opts[i]}" "${details[i]}")"
    done
    ifmt "${color}" ""
    ifmt "${color}" "Example: bash runc.sh --file main.c --std 23 --edit main.c"
    ifmt "${color}" "         bash runc.sh --cmp nasm --file demo.asm"
    ifmt "${color}" ""
    ifmt "${color}" "Output : ${__BIN_DIR__}/${__BIN_NAME__} (assembly: ${__BIN_DIR__}/${__NASM_BIN__})"
    ifmt "${color}" "Note   : ${__BIN_DIR__}/ and ${__LOG_DIR__}/ must be created manually; the script never creates them"
}

#######################################
# Load persisted --Dbin/--Dlog overrides from the project config files.
# Globals:
#   __COUNT_FILE__
#   __CONF_FILE__
#   __BIN_DIR__
#   __LOG_DIR__
#   __IO_LOG_FILE__
# Arguments:
#   None
# Outputs:
#   Overrides __BIN_DIR__/__LOG_DIR__ when the matching flag in count.ini
#   is 1 and runc.sh.conf stores a path, then recomputes $__IO_LOG_FILE__.
#######################################
function load_config() {
    local d_bin_flag="0"
    local d_log_flag="0"

    if [[ -f "${__COUNT_FILE__}" ]]; then
        while IFS='=' read -r k v; do
            case "${k}" in
            D_BIN)
                d_bin_flag="${v}"
                ;;
            D_LOG)
                d_log_flag="${v}"
                ;;
            esac
        done <"${__COUNT_FILE__}"
    fi

    if [[ -f "${__CONF_FILE__}" ]]; then
        while IFS='=' read -r k v; do
            v="${v%\"}"
            v="${v#\"}"
            case "${k}" in
            D_BIN)
                if [[ "1" == "${d_bin_flag}" && -n "${v}" ]]; then
                    __BIN_DIR__="${v}"
                fi
                ;;
            D_LOG)
                if [[ "1" == "${d_log_flag}" && -n "${v}" ]]; then
                    __LOG_DIR__="${v}"
                fi
                ;;
            esac
        done <"${__CONF_FILE__}"
    fi

    if [[ "${__LOG_DIR__}" = /* ]]; then
        __IO_LOG_FILE__="${__LOG_DIR__}/iofile.txt"
    else
        __IO_LOG_FILE__="$(pwd)/${__LOG_DIR__}/iofile.txt"
    fi
}

#######################################
# Persist the current --Dbin/--Dlog override into the project config files.
# Globals:
#   __COUNT_FILE__
#   __CONF_FILE__
#   __BIN_DIR__
#   __LOG_DIR__
# Arguments:
#   $1: D_BIN or D_LOG, the key being set (its count.ini flag becomes 1).
# Outputs:
#   Creates .ccs/config/bash/ and .ccs/track/bash/ on demand, then writes
#   count.ini (D_BIN/D_LOG flags) and runc.sh.conf (D_BIN/D_LOG paths).
#######################################
function save_config() {
    local key="${1}"
    local d_bin_flag="0"
    local d_log_flag="0"

    if [[ -f "${__COUNT_FILE__}" ]]; then
        while IFS='=' read -r k v; do
            case "${k}" in
            D_BIN)
                d_bin_flag="${v}"
                ;;
            D_LOG)
                d_log_flag="${v}"
                ;;
            esac
        done <"${__COUNT_FILE__}"
    fi

    case "${key}" in
    D_BIN)
        d_bin_flag="1"
        ;;
    D_LOG)
        d_log_flag="1"
        ;;
    esac

    mkdir -p "$(dirname "${__CONF_FILE__}")"
    mkdir -p "$(dirname "${__COUNT_FILE__}")"
    printf 'D_BIN=%s\nD_LOG=%s\n' "${d_bin_flag}" "${d_log_flag}" >"${__COUNT_FILE__}"
    printf 'D_BIN="%s"\nD_LOG="%s"\n' "${__BIN_DIR__}" "${__LOG_DIR__}" >"${__CONF_FILE__}"
}

#######################################
# Probe the external tools used by the script and show their versions.
# Globals:
#   __EDITOR__
#   __GNUGDB__
# Arguments:
#   None
# Outputs:
#   Writes a notice and each tool's --version output to stdout.
# Returns:
#   0 when every tool responds, 1 when one is missing.
#######################################
function __init_env__() {
    io_warn --color --msgio "The script won't make decisions for you; it will simply present the results"
    local lt=(
        "${__EDITOR__}"
        "${__GNUGDB__}"
    )
    local i ret=0
    for i in "${lt[@]}"; do
        "${i}" --version
        ret="${?}"
        if ((ret != 0)); then
            io_panic --color --msgio "Target not found :( -> ${i}"
            return 1
        fi
    done
    return 0 # constant return 0
}

#######################################
# Create the config/track directories used by save_config.
# Globals:
#   __CONF_FILE__
#   __COUNT_FILE__
# Arguments:
#   None
# Outputs:
#   Writes status messages to stdout; creates .ccs/config/bash/ and
#   .ccs/track/bash/ on demand.
# Returns:
#   0 on success, 1 when mkdir fails.
#######################################
function __init_dir__() {
    local lt=("$(dirname "${__CONF_FILE__}")" "$(dirname "${__COUNT_FILE__}")")
    local i ret=0
    for i in "${lt[@]}"; do
        if [[ -d "${i}" ]]; then
            io_warn --color --msgio "Target already exists, skip it -> ${i}"
            continue
        fi
        mkdir -p "${i}"
        ret="${?}"
        if ((ret != 0)); then
            io_error --color --msgio "Non zero status code returned :( '${ret}'"
            return 1
        fi
    done
    return 0
}

#######################################
# Dispatch an init subcommand.
# Arguments:
#   $1: subcommand, currently dir or env.
# Outputs:
#   Writes status messages to stdout.
# Returns:
#   0 on success, 1 on unknown subcommand or failure.
#######################################
function init() {
    local ret=0
    case "${1}" in
    dir)
        __init_dir__
        ret="${?}"
        ;;
    env)
        __init_env__
        ret="${?}"
        ;;
    *)
        io_panic --color --msgio "Unknown init subcommand '${1}' :("
        return 1
        ;;
    esac
    return "${ret}"
}

#######################################
# Collect C sources under the search root into __SRC_FILES__ for compilation.
# Globals:
#   __SEARCH_PATH__
#   __SRC_FILES__
# Arguments:
#   None
# Outputs:
#   Writes a summary line with source and header counts to stdout.
# Returns:
#   0 when at least one source file was collected, 1 otherwise.
#######################################
function auto_collect() {
    local srcs=() hdrs=()

    shopt -s globstar nullglob
    srcs=("${__SEARCH_PATH__}"/**/*.c)
    hdrs=("${__SEARCH_PATH__}"/**/*.h)
    shopt -u globstar nullglob

    __SRC_FILES__+=("${srcs[@]}")

    io_done --color --msgio "auto: ${#srcs[@]} source(s), ${#hdrs[@]} header(s) under ${__SEARCH_PATH__}"

    if ((${#srcs[@]} == 0)); then
        io_error --color --msgio "No C source files found under '${__SEARCH_PATH__}'"
        return 1
    fi
    return 0
}

#######################################
# Map __STD_REQ__ onto the -std= value matching the compiler family.
# C compilers (clang, gcc, cc) accept 99, 11, 17, 18, 23;
# C++ compilers (clang++, g++) accept 11, 14, 17, 20, 23, 26.
# Globals:
#   __STD_REQ__
#   __COMPILER__
#   __C_STD__
# Arguments:
#   None
# Outputs:
#   Writes an error message to stdout when the year is not offered by
#   the compiler family.
# Returns:
#   0 with __C_STD__ resolved, 1 otherwise.
#######################################
function resolve_std() {
    local year="${__STD_REQ__}"

    if [[ "${__COMPILER__}" == *++ ]]; then
        case "${year}" in
        11)
            __C_STD__="c++11"
            ;;
        14)
            __C_STD__="c++14"
            ;;
        17)
            __C_STD__="c++17"
            ;;
        20)
            __C_STD__="c++20"
            ;;
        23)
            __C_STD__="c++23"
            ;;
        26)
            __C_STD__="c++26"
            ;;
        *)
            io_error --color --msgio "--std ${year} is not available for C++ compiler '${__COMPILER__}'; ?:{11,14,17,20,23,26}"
            return 1
            ;;
        esac
    else
        case "${year}" in
        99)
            __C_STD__="c99"
            ;;
        11)
            __C_STD__="c11"
            ;;
        17)
            __C_STD__="c17"
            ;;
        18)
            __C_STD__="c18"
            ;;
        23)
            __C_STD__="c23"
            ;;
        *)
            io_error --color --msgio "--std ${year} is not available for C compiler '${__COMPILER__}'; ?:{99,11,17,18,23}"
            return 1
            ;;
        esac
    fi
    return 0
}

#######################################
# Parse command-line arguments into global compile settings.
# Globals:
#   __SRC_FILES__
#   __PARSE_STATUS__
#   __STATIC_LINK__
#   __STD_REQ__
#   __C_STD__
#   __COMPILER__
#   __EDITOR__
#   __NASM__
#   __NASM_CMP__
#   __EDIT_MODE__
#   __EDIT_FILE__
#   __COMPILE_ENABLED__
#   __AUTO_MODE__
#   __SEARCH_PATH__
#   __BIN_NAME__
#   __IO_LOG_ENABLED__
#   __IO_LOG_FILE__
#   __LOG_DIR__
#   __NULL__
#   __OFF__
#   __ON__
#   __OK__
#   __NO__
# Arguments:
#   $@: --file/--f <src>..., --static on|off, --std 99|11|14|17|18|20|23|26,
#       --edit/--e (file), --iofile/--iof, --compile/--cmp (clang|clang++|gcc|g++|cc|nasm),
#       --offcmp, --dis-ansi, --init (dir|env), --Dbin/--Dlog (path),
#       --auto (all), --path (path), --bin (name), --vi/--vim
# Outputs:
#   Writes status and error messages to stdout. Skips std resolution
#   when assembly mode is selected.
# Returns:
#   0 on success, 1 on invalid arguments.
#######################################
function parser() {
    io_info --color --msgio "Parser start"
    while (($# > 0)); do
        case "${1}" in
        --file | --f)
            shift
            if (($# == 0)) || [[ "${1}" == -* ]]; then
                io_error --color --msgio "At least one actual argument for --file/--f must be provided"
                return 1
            fi
            while (($# > 0)) && [[ "${1}" != -* ]]; do
                __SRC_FILES__+=("${1}")
                shift
            done
            ;;
        --static)
            if (($# < 2)); then
                io_error --color --msgio "--static ?, ?:{off/on}"
                return 1
            fi
            shift
            if [[ "${1}" != "${__ON__}" && "${1}" != "${__OFF__}" ]]; then
                io_error --color --msgio "--static ?, ?:{off/on}. But you provided ${1}"
                return 1
            else
                __STATIC_LINK__="${1}"
                shift
            fi
            ;;
        --std)
            if (($# < 2)); then
                io_error --color --msgio "--std ?, ?:{99,11,14,17,18,20,23,26}"
                return 1
            fi
            shift
            case "${1}" in
            99 | 11 | 14 | 17 | 18 | 20 | 23 | 26)
                __STD_REQ__="${1}"
                ;;
            *)
                io_error --color --msgio "--std ?, ?:{99,11,14,17,18,20,23,26}. But you provided ${1}"
                return 1
                ;;
            esac
            shift
            ;;
        --edit | --e)
            if (($# >= 2)) && [[ "${2}" != -* ]]; then
                shift
                __EDIT_FILE__="${1}"
            fi
            __EDIT_MODE__="${__ON__}"
            shift
            ;;
        --iofile | --iof)
            if [[ ! -d "${__LOG_DIR__}" ]]; then
                io_panic --color --msgio "Directory '${__LOG_DIR__}' does not exist; you must create it manually"
                return 1
            fi
            __IO_LOG_ENABLED__="${__ON__}"
            echo "" >"${__IO_LOG_FILE__}" # clean last log.
            shift
            ;;
        --help)
            shift
            help_doc
            __PARSE_STATUS__=2
            return 1
            ;;
        --compile | --cmp)
            if (($# >= 2)) && [[ "${2}" != -* ]]; then
                shift
                if [[ "${__NASM__}" = "${1}" ]]; then
                    io_warn --color --msgio "You have used assembly mode, currently only supports assembler NASM"
                    io_warn --color --msgio "The script will ignore parameters unrelated to assembly mode"
                    __NASM_CMP__="${__OK__}"
                fi
                __COMPILER__="${1}"
            else
                io_warn --color --msgio "--cmp without a compiler name; the default compiler '${__COMPILER__}' is used and we take no responsibility"
            fi
            shift
            ;;
        --offcmp)
            __COMPILE_ENABLED__="${__OFF__}"
            shift
            ;;
        --dis-ansi)
            shift
            ;;
        --init)
            shift
            if (($# == 0)) || [[ "${1}" == -* ]]; then
                io_error --color --msgio "--init ?, ?:{dir|env}"
                __PARSE_STATUS__=1
                return 1
            fi
            while (($# > 0)) && [[ "${1}" != -* ]]; do
                if ! init "${1}"; then
                    __PARSE_STATUS__=1
                    return 1
                fi
                shift
            done
            __PARSE_STATUS__=2
            return 1
            ;;
        --Dbin)
            if (($# < 2)) || [[ "${2}" == -* ]]; then
                io_error --color --msgio "--Dbin ?, ?:{path}"
                return 1
            fi
            shift
            if [[ ! -d "${1}" ]]; then
                io_panic --color --msgio "Directory '${1}' does not exist; you must create it manually"
                return 1
            fi
            __BIN_DIR__="${1}"
            save_config "D_BIN"
            shift
            ;;
        --Dlog)
            if (($# < 2)) || [[ "${2}" == -* ]]; then
                io_error --color --msgio "--Dlog ?, ?:{path}"
                return 1
            fi
            shift
            if [[ ! -d "${1}" ]]; then
                io_panic --color --msgio "Directory '${1}' does not exist; you must create it manually"
                return 1
            fi
            __LOG_DIR__="${1}"
            if [[ "${__LOG_DIR__}" = /* ]]; then
                __IO_LOG_FILE__="${__LOG_DIR__}/iofile.txt"
            else
                __IO_LOG_FILE__="$(pwd)/${__LOG_DIR__}/iofile.txt"
            fi
            if [[ "${__ON__}" == "${__IO_LOG_ENABLED__}" ]]; then
                echo "" >"${__IO_LOG_FILE__}" # re-clean after log dir change
            fi
            save_config "D_LOG"
            shift
            ;;
        --auto)
            if (($# < 2)); then
                io_error --color --msgio "--auto ?, ?:{all}"
                return 1
            fi
            shift
            if [[ "${1}" != "all" ]]; then
                io_error --color --msgio "--auto ?, ?:{all}. But you provided ${1}"
                return 1
            fi
            __AUTO_MODE__="${1}"
            shift
            ;;
        --path)
            if (($# < 2)); then
                io_error --color --msgio "--path ?, ?:{path}"
                return 1
            fi
            shift
            if [[ ! -d "${1}" ]]; then
                io_panic --color --msgio "Directory '${1}' does not exist; you must create it manually"
                return 1
            fi
            __SEARCH_PATH__="${1%/}"
            shift
            ;;
        --bin)
            if (($# < 2)); then
                io_error --color --msgio "--bin ?, ?:{name}"
                return 1
            fi
            shift
            __BIN_NAME__="${1}"
            shift
            ;;
        --vim)
            shift
            __EDITOR__="vim"
            ;;
        --vi)
            shift
            __EDITOR__="vi"
            ;;
        *)
            io_panic --color --msgio "Unknown parameter :("
            __PARSE_STATUS__=1
            return 1
            ;;
        esac
    done

    local has_auto=0 has_path=0
    [[ "${__NULL__}" != "${__AUTO_MODE__}" ]] && has_auto=1
    [[ "${__NULL__}" != "${__SEARCH_PATH__}" ]] && has_path=1
    if ((has_auto != has_path)); then
        io_error --color --msgio "Incomplete parameter pattern: '--auto <cmd> --path <path>' must be used together"
        __PARSE_STATUS__=1
        return 1
    fi

    if ((has_auto == 1)) && ((${#__SRC_FILES__} > 0)); then
        io_panic --color --msgio "Conflicting parameter pattern: '--file <src>...' and '--auto all --path <path>'; choose one"
        __PARSE_STATUS__=1
        return 1
    fi

    if ((has_auto == 1)); then
        if ! auto_collect; then
            __PARSE_STATUS__=1
            return 1
        fi
    fi

    if [[ "${__OFF__}" == "${__COMPILE_ENABLED__}" ]] && ((${#__SRC_FILES__} > 0)); then
        io_panic --color --msgio "Conflicting parameter pattern: '--file <src>...' (compile mode) and '--offcmp' (suppress compile); choose one"
        __PARSE_STATUS__=1
        return 1
    fi

    if [[ "${__ON__}" == "${__COMPILE_ENABLED__}" ]] && ((${#__SRC_FILES__} == 0)); then
        io_error --color --msgio "You must provide a compilable C file :( !"
        __PARSE_STATUS__=1
        return 1
    fi

    if [[ "${__ON__}" == "${__EDIT_MODE__}" ]]; then
        if [[ "${__NULL__}" == "${__EDIT_FILE__}" ]]; then
            if ((${#__SRC_FILES__} == 0)); then
                io_error --color --msgio "--edit without <file> requires --file sources"
                __PARSE_STATUS__=1
                return 1
            fi
            io_warn --color --msgio "No file specified for --edit; defaulting to the first source file '${__SRC_FILES__[0]}'"
            __EDIT_FILE__="${__SRC_FILES__[0]}"
        elif [[ "${__ON__}" == "${__COMPILE_ENABLED__}" ]]; then
            local flag_="${__NO__}"
            for f in "${__SRC_FILES__[@]}"; do
                if [[ "${__EDIT_FILE__}" == "${f}" ]]; then
                    flag_="${__OK__}"
                    break
                fi
            done
            if [[ "${__NO__}" == "${flag_}" ]]; then
                io_panic --color --msgio "Can't find file ${__EDIT_FILE__}"
                return 1
            fi
        fi
    fi

    if [[ "${__OK__}" != "${__NASM_CMP__}" ]]; then
        if ! resolve_std; then
            __PARSE_STATUS__=1
            return 1
        fi
    fi

    io_info --color --msgio "Current compiler: ${__COMPILER__}"
    io_done --color --msgio "Compilation std : ${__C_STD__}"
    io_done --color --msgio "Edit file       : ${__EDIT_FILE__}"

    __PARSE_STATUS__=0
}

#######################################
# Verify that the binary output directory exists before any build starts.
# Globals:
#   __BIN_DIR__
# Arguments:
#   None
# Outputs:
#   Writes status messages to stdout.
# Returns:
#   0 when the directory is usable, 1 when it is missing.
#######################################
function initcheck() {
    io_info --color --msgio "Initializing check"
    if [[ ! -d "${__BIN_DIR__}" ]]; then
        io_panic --color --msgio "Directory '${__BIN_DIR__}' does not exist; you must create it manually"
        return 1
    fi
    io_done --color --msgio "Approved"
    return 0
}

#######################################
# Assemble the first source with NASM (elf64), link it and run the binary.
# Globals:
#   __SRC_FILES__
#   __BIN_DIR__
#   __NASM_BIN__
#   __NASM__
#   __LD__
# Arguments:
#   None
# Outputs:
#   Writes progress messages and the assembled program's output to stdout.
# Returns:
#   0 on success, 1 on missing source, failed initcheck, assemble failure,
#   or link failure.
#######################################
function asmc() {
    io_info --color --msgio "You are currently using assembly mode"

    local asmf="${__SRC_FILES__[0]}"
    if [[ ! -f "${asmf}" ]]; then
        io_panic --color --msgio "You need to specify the assembly file"
        return 1
    fi

    if ! initcheck; then
        return 1
    fi

    local tmp="${__NASM_BIN__}.o"
    local ret

    "${__NASM__}" -f elf64 "${asmf}" -o "${__BIN_DIR__}/${tmp}"
    ret=$?
    if ((ret != 0)); then
        return 1
    fi

    "${__LD__}" "${__BIN_DIR__}/${tmp}" -o "${__BIN_DIR__}/${__NASM_BIN__}"
    ret=$?
    if ((ret != 0)); then
        return 1
    fi

    "${__BIN_DIR__}/${__NASM_BIN__}"
    return 0
}

#######################################
# Compile the collected C sources with the selected compiler and run the binary.
# Globals:
#   __BIN_NAME__
#   __BIN_DIR__
#   __SRC_FILES__
#   __STATIC_LINK__
#   __C_STD__
#   __EDIT_MODE__
#   __EDIT_FILE__
#   __COMPILER__
#   __CMP_LIST__
#   __EDITOR__
#   __COMPILE_ENABLED__
#   __OFF__
#   __ON__
#   __OK__
#   __NO__
# Arguments:
#   None
# Outputs:
#   Writes progress messages and program output to stdout.
#######################################
function runc() {
    local ret

    if [[ "${__ON__}" == "${__EDIT_MODE__}" ]]; then
        "${__EDITOR__}" "${__EDIT_FILE__}"
    fi

    if [[ "${__OFF__}" == "${__COMPILE_ENABLED__}" ]]; then
        io_warn --color --msgio "You suppressed the compiler from compiling files; if this is expected behavior, please ignore"
        return 0
    fi

    io_info --color --msgio "Running compile ..."

    if ! initcheck; then
        return 1
    fi

    local exec_cmp="${__NO__}"
    for i in "${__CMP_LIST__[@]}"; do
        if [[ "${i}" == "${__COMPILER__}" ]]; then
            exec_cmp="${__OK__}"
            break
        fi
    done

    if [[ "${__NO__}" == "${exec_cmp}" ]]; then
        io_panic --color --msgio "Unknown compiler '${__COMPILER__}' :( !"
        io_continue --color --msgio "Run 'bash runc.sh --help' to get more help"
        return 1
    fi

    if [[ "${__ON__}" == "${__STATIC_LINK__}" ]]; then
        "${__COMPILER__}" -std="${__C_STD__}" -static "${__SRC_FILES__[@]}" -o "${__BIN_DIR__}/${__BIN_NAME__}"
    else
        "${__COMPILER__}" -std="${__C_STD__}" "${__SRC_FILES__[@]}" -o "${__BIN_DIR__}/${__BIN_NAME__}"
    fi

    ret="${?}"

    if [[ 0 == "${ret}" ]]; then
        "${__BIN_DIR__}/${__BIN_NAME__}"
    else
        io_panic --color --msgio "Running ${__BIN_DIR__}/${__BIN_NAME__} failed !"
    fi
}

#######################################
# Parse arguments, then assemble (NASM) or compile and run the sources.
# Globals:
#   __PARSE_STATUS__
#   __NASM_CMP__
#   __OK__
# Arguments:
#   $@: program options forwarded to parser.
# Outputs:
#   Writes status and error messages to stdout.
# Returns:
#   0 on success, 1 if argument parsing fails.
#######################################
function main() {
    load_config

    if (($# == 0)); then
        io_panic --color --msgio "You must provide at least one parameter"
        io_continue --color "red" --msgio "You can run 'bash runc.sh --help' to get more help"
        return 1
    fi

    parser "${@}"

    if [[ $__PARSE_STATUS__ -eq 2 ]]; then
        # If runc.sh --help or --init ...... exit 0
        return 1
    fi

    if [[ $__PARSE_STATUS__ -ne 0 ]]; then
        io_error --color --msgio "Current configuration is not compilable"
        return 1
    fi

    if [[ "${__OK__}" == "${__NASM_CMP__}" ]]; then
        asmc
        return 0
    fi

    runc
    return 0
}

main "${@}"

exit 0 # This is the expected exit status '--contract-exit'
