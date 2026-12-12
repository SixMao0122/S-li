-- S-li Prompt Module for Windows CMD (via Clink)
-- Designed for Shell Line Interface

local function run_cmd(cmd, mode)
    local pipe = io.popen(cmd)
    if not pipe then return nil end
    local res = pipe:read(mode or "*l")
    pipe:close()
    return res
end

local function load_active_theme()
    local cfg = {
        user_bg = "123;44;191",
        user_fg = "255;255;255",
        user_bold = "1",
        path_bg = "217;70;118",
        path_fg = "255;255;255",
        path_bold = "0",
        git_clean_bg = "240;138;93",
        git_dirty_bg = "226;109;92",
        git_fg = "255;255;255",
        git_bold = "0",
        time_bg = "67;133;190",
        time_fg = "255;255;255",
        time_bold = "0",
        sep = "\xee\x82\xb0",
        branch_icon = "→",
        dirty_icon = "*",
        venv_icon = "🐍",
        time_icon = "♡",
        custom_user = "",
        privacy = "0",
        show_venv = "1",
        show_git = "1",
        show_time = "1"
    }

    local sli_home = os.getenv("SLI_HOME")
    if not sli_home or sli_home == "" then
        return cfg
    end

    local env_path = sli_home .. "\\core\\active-theme.env"
    local f = io.open(env_path, "r")
    if not f then
        return cfg
    end

    local map = {
        SLI_USER_BG = "user_bg",
        SLI_USER_FG = "user_fg",
        SLI_USER_BOLD = "user_bold",
        SLI_PATH_BG = "path_bg",
        SLI_PATH_FG = "path_fg",
        SLI_PATH_BOLD = "path_bold",
        SLI_GIT_CLEAN_BG = "git_clean_bg",
        SLI_GIT_DIRTY_BG = "git_dirty_bg",
        SLI_GIT_FG = "git_fg",
        SLI_GIT_BOLD = "git_bold",
        SLI_TIME_BG = "time_bg",
        SLI_TIME_FG = "time_fg",
        SLI_TIME_BOLD = "time_bold",
        SLI_SEP = "sep",
        SLI_BRANCH_ICON = "branch_icon",
        SLI_DIRTY_ICON = "dirty_icon",
        SLI_VENV_ICON = "venv_icon",
        SLI_TIME_ICON = "time_icon",
        SLI_CUSTOM_USER = "custom_user",
        SLI_PRIVACY = "privacy",
        SLI_SHOW_VENV = "show_venv",
        SLI_SHOW_GIT = "show_git",
        SLI_SHOW_TIME = "show_time"
    }

    for line in f:lines() do
        local k, v = line:match("^([A-Z0-9_]+)='(.*)'$")
        if k and map[k] then
            v = v:gsub("'\\''", "'")
            cfg[map[k]] = v
        end
    end
    f:close()
    return cfg
end

local function get_git_info()
    local status = run_cmd("git status --porcelain=v2 --branch 2>nul", "*a")
    if not status or status == "" then
        return nil
    end

    local branch = ""
    local oid = ""
    local ahead = 0
    local behind = 0
    local is_dirty = false

    for line in status:gmatch("[^\r\n]+") do
        if line:sub(1, 14) == "# branch.head " then
            branch = line:sub(15)
        elseif line:sub(1, 13) == "# branch.oid " then
            oid = line:sub(14)
        elseif line:sub(1, 12) == "# branch.ab " then
            local a, b = line:match("%+(%d+)%s+%-(%d+)")
            if a and b then
                ahead = tonumber(a) or 0
                behind = tonumber(b) or 0
            end
        elseif line:sub(1, 1) ~= "#" then
            is_dirty = true
        end
    end

    if branch == "(detached)" then
        branch = (#oid >= 7) and oid:sub(1, 7) or "HEAD"
    elseif branch == "(initial)" or branch == "" then
        branch = "main"
    end

    return {
        branch = branch,
        is_dirty = is_dirty,
        ahead = ahead,
        behind = behind
    }
end

local function get_venv_info(venv_icon)
    local venv = os.getenv("VIRTUAL_ENV")
    if venv and venv ~= "" then
        local name = venv:match("([^/\\]+)$")
        return venv_icon .. " (" .. (name or "venv") .. ") "
    end
    local conda = os.getenv("CONDA_DEFAULT_ENV")
    if conda and conda ~= "" then
        return venv_icon .. " (" .. conda .. ") "
    end
    return ""
end

local function sli_prompt_filter()
    local cfg = load_active_theme()
    local esc = "\x1b"
    local reset = esc .. "[0m"

    -- Segment 1: User
    local username
    if cfg.privacy == "1" then
        username = "user"
    elseif cfg.custom_user ~= "" then
        username = cfg.custom_user
    else
        username = os.getenv("USERNAME") or "user"
    end

    -- Segment 2: Path & Venv
    local venv_text = (cfg.show_venv == "1") and get_venv_info(cfg.venv_icon) or ""
    local cwd = os.getcwd()
    local userprofile = os.getenv("USERPROFILE") or ""
    local folder
    if cfg.privacy == "1" then
        folder = "~"
    elseif userprofile ~= "" and cwd:lower() == userprofile:lower() then
        folder = "~"
    else
        folder = cwd:match("([^/\\]+)$") or cwd
    end
    local path_text = venv_text .. folder

    -- Segment 3: Git
    local git_info = (cfg.show_git == "1") and get_git_info() or nil

    local u_bold = (cfg.user_bold == "1") and (esc .. "[1m") or ""
    local p_bold = (cfg.path_bold == "1") and (esc .. "[1m") or ""
    local g_bold = (cfg.git_bold == "1") and (esc .. "[1m") or ""
    local t_bold = (cfg.time_bold == "1") and (esc .. "[1m") or ""

    local prompt = ""
    local last_bg = cfg.path_bg

    prompt = prompt .. esc .. "[48;2;" .. cfg.user_bg .. "m" .. esc .. "[38;2;" .. cfg.user_fg .. "m" .. u_bold .. " " .. username .. " " .. esc .. "[22m"
    prompt = prompt .. esc .. "[48;2;" .. cfg.path_bg .. "m" .. esc .. "[38;2;" .. cfg.user_bg .. "m" .. cfg.sep
    prompt = prompt .. esc .. "[48;2;" .. cfg.path_bg .. "m" .. esc .. "[38;2;" .. cfg.path_fg .. "m" .. p_bold .. " " .. path_text .. " " .. esc .. "[22m"

    if git_info then
        local git_bg = git_info.is_dirty and cfg.git_dirty_bg or cfg.git_clean_bg
        local ab = ""
        if git_info.ahead > 0 then ab = ab .. " ↑" .. git_info.ahead end
        if git_info.behind > 0 then ab = ab .. " ↓" .. git_info.behind end
        local git_marker = git_info.is_dirty and (cfg.dirty_icon .. " " .. cfg.branch_icon) or cfg.branch_icon
        local git_text = git_marker .. " (" .. git_info.branch .. ")" .. ab

        prompt = prompt .. esc .. "[48;2;" .. git_bg .. "m" .. esc .. "[38;2;" .. cfg.path_bg .. "m" .. cfg.sep
        prompt = prompt .. esc .. "[48;2;" .. git_bg .. "m" .. esc .. "[38;2;" .. cfg.git_fg .. "m" .. g_bold .. " " .. git_text .. " " .. esc .. "[22m"
        last_bg = git_bg
    end

    if cfg.show_time == "1" then
        local time_text = cfg.time_icon .. " " .. os.date("%H:%M")
        prompt = prompt .. esc .. "[48;2;" .. cfg.time_bg .. "m" .. esc .. "[38;2;" .. last_bg .. "m" .. cfg.sep
        prompt = prompt .. esc .. "[48;2;" .. cfg.time_bg .. "m" .. esc .. "[38;2;" .. cfg.time_fg .. "m" .. t_bold .. " " .. time_text .. " " .. esc .. "[22m"
        last_bg = cfg.time_bg
    end

    if cfg.sep:match("%S") then
        prompt = prompt .. reset .. esc .. "[38;2;" .. last_bg .. "m" .. cfg.sep .. reset .. " "
    else
        prompt = prompt .. reset .. " "
    end

    clink.prompt.value = prompt
end

if clink and clink.prompt then
    clink.prompt.register_filter(sli_prompt_filter, 1)
end
