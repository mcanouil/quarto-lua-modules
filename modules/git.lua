--- MC Git - Git repository utilities for Quarto Lua filters and shortcodes
--- @module "git"
--- @license MIT
--- @copyright 2026 Mickaël Canouil
--- @author Mickaël Canouil

local M = {}

--- Load a sibling module from the same directory as this file.
--- @param filename string The sibling module filename (e.g., 'string.lua')
--- @return table The loaded module
local function load_sibling(filename)
  local name = filename:gsub('%.lua$', '')
  if not (debug and debug.getinfo) then
    -- q2 has no `debug` library, and its `require` looks in the directory of
    -- the module being loaded first.
    return require(name)
  end
  local source = debug.getinfo(1, 'S').source:sub(2)
  local dir = source:match('(.*[/\\])') or ''
  -- Outside a Quarto filter, which adds a searcher for absolute paths,
  -- `require` reads each dot of a module name as a directory separator, so
  -- it cannot load from a path such as `.worktrees/` or `../`. The module is
  -- kept under the key that `require` uses, so a consumer that requires it
  -- shares the same instance.
  local key = dir .. name
  if package.loaded[key] == nil then
    package.loaded[key] = dofile(dir .. filename)
  end
  return package.loaded[key]
end

local engine = load_sibling('engine.lua')

-- ============================================================================
-- GIT REPOSITORY UTILITIES
-- ============================================================================

--- Check if a string is empty or nil
--- @param s string|nil The string to check
--- @return boolean true if the string is nil or empty
local function is_empty(s)
  return s == nil or s == ''
end

--- Get repository name from git remote origin URL
--- Reads the remote of the repository that holds the document being rendered.
--- Quarto 2 keeps the working directory of the process, so git runs in
--- `engine.document_dir()`, and in the working directory only when that gives
--- no directory.
--- Engine status: by design (q2).
--- Reason: q2 renders pages in parallel, so it never changes the working directory of the process.
--- Upstream: https://github.com/quarto-dev/q2/blob/84d1e0d76/crates/pampa/src/lua/process_view.rs#L5-L10
--- @return string|nil The repository name (e.g., "owner/repo") or nil if not found
--- @usage local repo = M.get_repository()
function M.get_repository()
  local is_windows = package.config:sub(1, 1) == '\\'
  local dir = engine.document_dir()
  local git = 'git'
  if dir and is_windows then
    git = 'git -C "' .. dir .. '"'
  elseif dir then
    git = "git -C '" .. dir:gsub("'", "'\\''") .. "'"
  end

  local remote_repository_command
  if is_windows then
    remote_repository_command = "(" .. git .. " remote get-url origin) -replace '.*[:/](.+?)(\\.git)?$', '$1'"
  else
    remote_repository_command = git
      .. " remote get-url origin 2>/dev/null | sed -E 's|.*[:/]([^/]+/[^/.]+)(\\.git)?$|\\1|'"
  end

  local handle = io.popen(remote_repository_command)
  if handle then
    local git_repo = handle:read('*a'):gsub('%s+$', '')
    handle:close()
    if not is_empty(git_repo) then
      return git_repo
    end
  end

  return nil
end

-- ============================================================================
-- MODULE EXPORT
-- ============================================================================

return M
