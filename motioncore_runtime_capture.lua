-- ============================================================
-- MOTION CORE - RUNTIME CAPTURE v4 (audit oleh pemilik script)
-- Fix vs v3:
--   - TIDAK ADA assignment ke getgenv() (readonly di executor ini)
--   - Original function diambil dari RETURN VALUE hookfunction
--   - Guard anti-rekursi di-reset lewat pcall (tidak nyangkut saat error)
-- Dump ke folder MC_DUMP4/
-- Jalankan SEKALI saja per sesi.
-- ============================================================

local TRIAL_URL = "https://raw.githubusercontent.com/MotionCoreOfficial/MotionCore-Loader/refs/heads/main/trial.lua"
local FOLDER = "MC_DUMP4"
local V = "[MC-DUMP4]"

pcall(function()
    if makefolder and not (isfolder and isfolder(FOLDER)) then makefolder(FOLDER) end
end)

local function hashStr(s)
    local h = 5381
    for i = 1, #s do
        h = ((h * 33) + string.byte(s, i)) % 4294967296
    end
    return #s .. "_" .. h
end

local seen = {}
local counter = 0
local inHook = false

local function saveOnce(tag, content, ext)
    if type(content) ~= "string" then return end
    local key = tag .. ":" .. hashStr(content)
    if seen[key] then
        print(V .. " skip duplikat " .. tag .. " (" .. #content .. " bytes)")
        return
    end
    seen[key] = true
    counter = counter + 1
    local name = string.format("%s/%s_%03d.%s", FOLDER, tag, counter, ext or "txt")
    local ok, err = pcall(function() writefile(name, content) end)
    if ok then
        print(string.format("%s saved %s (%d bytes)", V, name, #content))
    else
        print(V .. " writefile gagal: " .. tostring(err))
    end
end

local function bufferToString(b)
    if buffer and buffer.tostring then
        local ok, res = pcall(buffer.tostring, b)
        if ok and type(res) == "string" then return res end
    end
    return nil
end

local function describeArg(i, a)
    local t = type(a)
    if t == "string" then
        print(string.format("%s   arg%d string len=%d head=%q", V, i, #a, string.sub(a, 1, 60)))
        if #a > 0 then saveOnce("call_arg_string", a, "txt") end
    elseif t == "buffer" then
        local s = bufferToString(a)
        print(string.format("%s   arg%d buffer len=%s", V, i, s and tostring(#s) or "?"))
        if s then saveOnce("call_arg_buffer", s, "bin") end
    elseif t == "table" then
        local n = 0
        for _ in pairs(a) do n = n + 1 end
        print(string.format("%s   arg%d table keys=%d", V, i, n))
    else
        print(string.format("%s   arg%d type=%s value=%s", V, i, t, tostring(a)))
    end
end

local function wrapReturned(origFn, tag)
    if type(origFn) ~= "function" then return origFn end
    return function(...)
        if inHook then return origFn(...) end
        inHook = true
        local ok, r1, r2, r3 = pcall(function(...)
            local args = {...}
            print(string.format("%s fungsi hasil %s dipanggil, %d argumen:", V, tag, #args))
            for i = 1, #args do describeArg(i, args[i]) end
            return origFn(...)
        end, ...)
        inHook = false
        if ok then return r1, r2, r3 end
        error(r1, 0)
    end
end

local function installHook(name, targetFn)
    if type(targetFn) ~= "function" then
        print(V .. " " .. name .. " tidak ditemukan, dilewati")
        return nil
    end
    if type(hookfunction) ~= "function" then
        print(V .. " hookfunction tidak tersedia, " .. name .. " tidak di-hook")
        return targetFn
    end
    local origFn
    local replacement = function(chunk, ...)
        if inHook or origFn == nil then return targetFn(chunk, ...) end
        inHook = true
        local ok, fn, err2 = pcall(function(...)
            local rest = {...}
            local restN = select("#", ...)
            if type(chunk) == "string" then
                print(string.format("%s %s() string %d bytes", V, name, #chunk))
                saveOnce(name .. "_chunk", chunk, "lua.txt")
            elseif chunk ~= nil and buffer then
                local s = bufferToString(chunk)
                if s then
                    print(string.format("%s %s() buffer %d bytes", V, name, #s))
                    saveOnce(name .. "_chunk", s, "bin")
                else
                    print(string.format("%s %s() arg type=%s", V, name, type(chunk)))
                end
            else
                print(string.format("%s %s() arg type=%s", V, name, type(chunk)))
            end
            return origFn(chunk, table.unpack(rest, 1, restN))
        end)
        inHook = false
        if not ok then error(fn, 0) end
        return wrapReturned(fn, name), err2
    end
    local ok, ret = pcall(hookfunction, targetFn, replacement)
    if not ok then
        print(V .. " " .. name .. " hookfunction GAGAL: " .. tostring(ret))
        return targetFn
    end
    origFn = (type(ret) == "function") and ret or targetFn
    print(V .. " " .. name .. " hooked (hookfunction)")
    return origFn
end

local realLoadstring = installHook("loadstring", loadstring)
local realLoad = installHook("load", load)

if buffer and type(buffer.fromstring) == "function" and type(hookfunction) == "function" then
    local origBFS = buffer.fromstring
    local replBFS = function(s)
        if not inHook and type(s) == "string" then
            inHook = true
            pcall(function()
                print(string.format("%s buffer.fromstring() string %d bytes", V, #s))
                saveOnce("buffer_fromstring", s, "txt")
            end)
            inHook = false
        end
        return origBFS(s)
    end
    local okB, retB = pcall(hookfunction, origBFS, replBFS)
    print(V .. " buffer.fromstring hookfunction: " .. (okB and "OK" or ("GAGAL " .. tostring(retB))))
end

print(V .. " Hook v4 siap. Menjalankan trial.lua ...")

local okDl, src = pcall(function() return game:HttpGet(TRIAL_URL, true) end)
if not okDl or type(src) ~= "string" then
    print(V .. " GAGAL mengunduh trial.lua: " .. tostring(src))
    return
end
print(string.format("%s trial.lua: %d bytes", V, #src))

local useLoad = realLoadstring or loadstring
local fn, err = useLoad(src, "trial")
if fn then
    local ok, res = pcall(fn)
    print(V .. " trial selesai ok=", ok, " result=", tostring(res))
else
    print(V .. " load asli gagal: " .. tostring(err))
end
print(V .. " Selesai. Kirim log ini + folder " .. FOLDER .. "/")
