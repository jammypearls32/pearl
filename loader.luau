
-- femutility | fresh-source loader

local HttpService = game:GetService("HttpService")

local TestURL = "https://raw.githubusercontent.com/LinkLiteRBX/testing/refs/heads/main/test.lua"
local Owner = "muhammedeurdkeem-stack"
local Repo = "femutility"
local Branch = "main"

local BranchBase = ("https://raw.githubusercontent.com/%s/%s/%s/"):format(Owner, Repo, Branch)
local APIBase = ("https://api.github.com/repos/%s/%s/"):format(Owner, Repo)

local function bust(url)
    local separator = url:find("?", 1, true) and "&" or "?"
    return url .. separator .. "_nocache=" .. HttpService:GenerateGUID(false)
end

local function fetch(url)
    url = bust(url)

    local customRequest =
        (type(syn) == "table" and syn.request)
        or (type(http) == "table" and http.request)
        or http_request
        or request

    if type(customRequest) == "function" then
        local ok, response = pcall(customRequest, {
            Url = url,
            Method = "GET",
            Headers = {
                ["Cache-Control"] = "no-cache, no-store, max-age=0",
                ["Pragma"] = "no-cache",
                ["Expires"] = "0",
                ["Accept"] = "application/vnd.github+json, text/plain, */*"
            }
        })

        if ok and type(response) == "table" then
            local status = tonumber(response.StatusCode or response.Status)
            local body = response.Body

            if (not status or (status >= 200 and status < 300))
                and type(body) == "string" and #body > 0 then
                return body
            end
        end
    end

    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)

    if not ok or type(body) ~= "string" or #body == 0 then
        error("[femutility] Download failed: " .. tostring(url) .. " (" .. tostring(body) .. ")", 2)
    end

    if body == "404: Not Found" then
        error("[femutility] File not found: " .. url, 2)
    end

    return body
end

local function runSource(source, label)
    local chunk, compileError = loadstring(source)

    assert(chunk, "[femutility] " .. label .. " failed to compile: " .. tostring(compileError))

    local results = table.pack(pcall(chunk))

    if not results[1] then
        error("[femutility] " .. label .. " failed: " .. tostring(results[2]), 2)
    end

    return table.unpack(results, 2, results.n)
end

-- FIRST: execute test.lua before any femutility download.
runSource(fetch(TestURL), "test.lua")

local function isSha(value)
    return type(value) == "string"
        and #value == 40
        and value:match("^[%da-fA-F]+$") ~= nil
end

local function latestCommit()
    local ok, body = pcall(fetch, APIBase .. "commits/" .. Branch)

    if ok then
        local parsed, data = pcall(HttpService.JSONDecode, HttpService, body)

        if parsed and type(data) == "table" and isSha(data.sha) then
            local tree = data.commit and data.commit.tree and data.commit.tree.sha
            return data.sha, isSha(tree) and tree or nil
        end
    end

    ok, body = pcall(fetch, APIBase .. "git/ref/heads/" .. Branch)

    if ok then
        local parsed, data = pcall(HttpService.JSONDecode, HttpService, body)
        local sha = parsed and type(data) == "table" and data.object and data.object.sha

        if isSha(sha) then
            return sha, nil
        end
    end

    error("[femutility] Could not verify latest main commit via GitHub API", 2)
end

local sha, treeSha = latestCommit()
local PinnedBase = ("https://raw.githubusercontent.com/%s/%s/%s/"):format(Owner, Repo, sha)

local mainSource = fetch(PinnedBase .. "main.luau")

-- Pin internal femutility module downloads to the same revision.
local branchPattern = BranchBase:gsub("([^%w])", "%%%1")
local replacements

mainSource, replacements = mainSource:gsub(branchPattern, PinnedBase)

assert(replacements > 0,
    "[femutility] Unexpected main.luau format: module URLs not found")

-- Pin dynamically constructed shader URLs too.
local shaderRaw = '"https://raw.githubusercontent.com/" .. ShaderRepo .. "/main/"'
local shaderPinned = '"https://raw.githubusercontent.com/" .. ShaderRepo .. "/' .. sha .. '/"'
local shaderRawPattern = shaderRaw:gsub("([^%w])", "%%%1")

mainSource = mainSource:gsub(shaderRawPattern, shaderPinned)

if treeSha then
    local shaderTree = '"/git/trees/main?recursive=1"'
    local shaderTreePinned = '"/git/trees/' .. treeSha .. '?recursive=1"'
    local shaderTreePattern = shaderTree:gsub("([^%w])", "%%%1")

    mainSource = mainSource:gsub(shaderTreePattern, shaderTreePinned)
end

print("[femutility] test.lua finished; launching revision " .. sha:sub(1, 12))

return runSource(mainSource, "main.luau")
