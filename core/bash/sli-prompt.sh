#!/usr/bin/env bash
# S-li Prompt Engine for Git Bash (MSYS2 / MinGW) & Linux WSL
# Designed for Shell Line Interface

_SLI_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"

_sli_get_git_info() {
    local status_output
    status_output=$(git status --porcelain=v2 --branch 2>/dev/null) || return 1

    local branch="" oid="" ahead=0 behind=0 is_dirty=0 line
    while IFS= read -r line; do
        case "$line" in
            "# branch.head "*)
                branch="${line#\# branch.head }"
                ;;
            "# branch.oid "*)
                oid="${line#\# branch.oid }"
                ;;
            "# branch.ab "*)
                if [[ "$line" =~ \+([0-9]+)[[:space:]]+-([0-9]+) ]]; then
                    ahead="${BASH_REMATCH[1]}"
                    behind="${BASH_REMATCH[2]}"
                fi
                ;;
            ""|"#"*)
                ;;
            *)
                is_dirty=1
                ;;
        esac
    done <<< "$status_output"

    if [ "$branch" = "(detached)" ]; then
        branch="${oid:0:7}"
        [ -z "$branch" ] && branch="HEAD"
    elif [ "$branch" = "(initial)" ] || [ -z "$branch" ]; then
        branch=$(git config init.defaultBranch 2>/dev/null || echo "main")
    fi

    local ab=""
    [ "$ahead" -gt 0 ] && ab+=" ↑${ahead}"
    [ "$behind" -gt 0 ] && ab+=" ↓${behind}"

    printf "%s|%s|%s" "$branch" "$is_dirty" "$ab"
}

_sli_render_prompt() {
    local last_exit=$?
    local esc=$'\033'
    local reset="\[${esc}[0m\]"

    # 預設主題色彩與符號 (Sunset Theme)
    local SLI_USER_BG="123;44;191"
    local SLI_USER_FG="255;255;255"
    local SLI_USER_BOLD="1"
    local SLI_PATH_BG="217;70;118"
    local SLI_PATH_FG="255;255;255"
    local SLI_PATH_BOLD="0"
    local SLI_GIT_CLEAN_BG="240;138;93"
    local SLI_GIT_DIRTY_BG="226;109;92"
    local SLI_GIT_FG="255;255;255"
    local SLI_GIT_BOLD="0"
    local SLI_TIME_BG="67;133;190"
    local SLI_TIME_FG="255;255;255"
    local SLI_TIME_BOLD="0"
    local SLI_SEP=$'\ue0b0'
    local SLI_BRANCH_ICON="→"
    local SLI_DIRTY_ICON="*"
    local SLI_VENV_ICON="🐍"
    local SLI_TIME_ICON="♡"
    local SLI_CUSTOM_USER=""
    local SLI_PRIVACY="0"
    local SLI_SHOW_VENV="1"
    local SLI_SHOW_GIT="1"
    local SLI_SHOW_TIME="1"
    local SLI_SHOW_EXIT="1"

    # 讀取跨 Shell 同步檔
    if [ -f "$_SLI_ROOT/core/active-theme.env" ]; then
        # shellcheck disable=SC1091
        source "$_SLI_ROOT/core/active-theme.env"
    fi

    # 1. User
    local username
    if [ "$SLI_PRIVACY" = "1" ]; then
        username="user"
    elif [ -n "$SLI_CUSTOM_USER" ]; then
        username="$SLI_CUSTOM_USER"
    else
        username="${SLI_USER:-${USER:-${USERNAME:-user}}}"
    fi

    # 2. Path & Python Venv
    local venv_text=""
    if [ "$SLI_SHOW_VENV" = "1" ]; then
        if [ -n "$VIRTUAL_ENV" ]; then
            venv_text="${SLI_VENV_ICON} ($(basename "$VIRTUAL_ENV")) "
        elif [ -n "$CONDA_DEFAULT_ENV" ]; then
            venv_text="${SLI_VENV_ICON} ($CONDA_DEFAULT_ENV) "
        fi
    fi

    local cur_dir
    if [ "$SLI_PRIVACY" = "1" ] || [ "$PWD" = "$HOME" ]; then
        cur_dir="~"
    else
        cur_dir=$(basename "$PWD")
    fi
    local path_text="${venv_text}${cur_dir}"

    # 3. Git Status
    local has_git=0 git_text="" git_bg="$SLI_GIT_CLEAN_BG"
    if [ "$SLI_SHOW_GIT" = "1" ]; then
        local git_raw
        if git_raw=$(_sli_get_git_info); then
            has_git=1
            local git_branch git_dirty git_ab
            IFS='|' read -r git_branch git_dirty git_ab <<< "$git_raw"
            if [ "$git_dirty" = "1" ]; then
                git_text="${SLI_DIRTY_ICON} ${SLI_BRANCH_ICON} (${git_branch})${git_ab}"
                git_bg="$SLI_GIT_DIRTY_BG"
            else
                git_text="${SLI_BRANCH_ICON} (${git_branch})${git_ab}"
                git_bg="$SLI_GIT_CLEAN_BG"
            fi
        fi
    fi

    # 4. 組合段落
    local u_bold="" p_bold="" g_bold="" t_bold=""
    [ "$SLI_USER_BOLD" = "1" ] && u_bold="${esc}[1m"
    [ "$SLI_PATH_BOLD" = "1" ] && p_bold="${esc}[1m"
    [ "$SLI_GIT_BOLD" = "1" ] && g_bold="${esc}[1m"
    [ "$SLI_TIME_BOLD" = "1" ] && t_bold="${esc}[1m"

    local p="" last_bg="$SLI_PATH_BG"
    p+="\[${esc}[48;2;${SLI_USER_BG}m${esc}[38;2;${SLI_USER_FG}m${u_bold}\] ${username} \[${esc}[22m\]"
    p+="\[${esc}[48;2;${SLI_PATH_BG}m${esc}[38;2;${SLI_USER_BG}m\]${SLI_SEP}"
    p+="\[${esc}[48;2;${SLI_PATH_BG}m${esc}[38;2;${SLI_PATH_FG}m${p_bold}\] ${path_text} \[${esc}[22m\]"

    if [ "$has_git" -eq 1 ]; then
        p+="\[${esc}[48;2;${git_bg}m${esc}[38;2;${SLI_PATH_BG}m\]${SLI_SEP}"
        p+="\[${esc}[48;2;${git_bg}m${esc}[38;2;${SLI_GIT_FG}m${g_bold}\] ${git_text} \[${esc}[22m\]"
        last_bg="$git_bg"
    fi

    if [ "$SLI_SHOW_TIME" = "1" ]; then
        local time_str
        time_str=$(date +%H:%M)
        local time_text="${SLI_TIME_ICON} ${time_str}"
        p+="\[${esc}[48;2;${SLI_TIME_BG}m${esc}[38;2;${last_bg}m\]${SLI_SEP}"
        p+="\[${esc}[48;2;${SLI_TIME_BG}m${esc}[38;2;${SLI_TIME_FG}m${t_bold}\] ${time_text} \[${esc}[22m\]"
        last_bg="$SLI_TIME_BG"
    fi

    local close_fg="$last_bg"
    if [ "$SLI_SHOW_EXIT" = "1" ] && [ "$last_exit" -ne 0 ]; then
        close_fg="239;68;68"
    fi

    if [ -n "${SLI_SEP// /}" ]; then
        p+="${reset}\[${esc}[38;2;${close_fg}m\]${SLI_SEP}${reset} "
    elif [ "$SLI_SHOW_EXIT" = "1" ] && [ "$last_exit" -ne 0 ]; then
        p+="${reset}\[${esc}[38;2;239;68;68m\]✗${reset} "
    else
        p+="${reset} "
    fi

    # shellcheck disable=SC2034
    PS1="$p"
}

# shellcheck disable=SC2034
PROMPT_COMMAND="_sli_render_prompt"
