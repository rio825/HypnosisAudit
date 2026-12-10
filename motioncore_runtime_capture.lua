-- ============================================================
-- MOTION CORE - RUNTIME CAPTURE v3 (audit oleh pemilik script)
-- Anti-rekursi: guard flag + upvalue asli + dedupe chunk identik.
-- Hook via hookfunction. Dump ke folder MC_DUMP2/
-- ============================================================

local TRIAL_URL = "https://raw.githubusercontent.com/MotionCoreOfficial/MotionCore-Loader/refs/heads/main/trial.lua"
local FOLDER = "MC_DUMP2"

local env = (getgenv and getgenv()) or _G
if env.MC_DUMP3_ACTIVE then
    print("[MC-DUMP3] v3 sudah aktif di sesi ini, jalankan ulang trial secara manual")
    return
end
env.MC_DUMP3_ACTIVE = true

pcall(function()
    if makefolder and not (isfolder and isfolder(FOLDER)) then makefolder(FOLDER) end
end)

-- Hash sederhana untuk menolak chunk identik (trial.lua ke-load berulang tak masalah)
local function hashStr(s)
    local h = 5381
    for i = 1, #s do
        h = ((h * 33) + string.byte(s, i)) % 4294967296
    end
    return #s .. "_" .. h
end

local seen = {}
local counter = 0
local inHook = false  -- guard anti-rekursi mutlak

local function saveOnce(tag, content, ext)
    if type(content) ~= "string" then return end
    local key = tag .. ":" .. hashStr(content)
    if seen[key] then
        print("[MC-DUMP3] skip duplikat " .. tag .. " (" .. #content .. " bytes)")
        return
    end
    seen[key] = true
    counter = counter + 1
    local name = string.format("%s/%s_%03d.%s", FOLDER, tag, counter, ext or "txt")
    local ok, err = pcall(function() writefile(name, content) end)
    if ok then
        print(string.format("[MC-DUMP3] saved %s (%d bytes)", name, #content))
    else
        print("[MC-DUMP3] writefile gagal: " .. tostring(err))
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
        print(string.format("[MC-DUMP3]   arg%d string len=%d head=%q", i, #a, string.sub(a, 1, 60)))
        if #a > 0 then saveOnce("call_arg_string", a, "txt") end
    elseif t == "buffer" then
        local s = bufferToString(a)
        print(string.format("[MC-DUMP3]   arg%d buffer len=%s", i, s and tostring(#s) or "?"))
        if s then saveOnce("call_arg_buffer", s, "bin") end
    elseif t == "table" then
        local n = 0
        for _ in pairs(a) do n = n + 1 end
        print(string.format("[MC-DUMP3]   arg%d table keys=%d", i, n))
    else
        print(string.format("[MC-DUMP3]   arg%d type=%s value=%s", i, t, tostring(a)))
    end
end

local alive = {}
local function wrapReturned(fn, tag)
    if type(fn) ~= "function" then return fn end
    local wrapped = function(...)
        if inHook then return fn(...) end
        inHook = true
        local args = {...}
        print(string.format("[MC-DUMP3] fungsi hasil %s dipanggil, %d argumen:", tag, #args))
        for i = 1, #args do describeArg(i, args[i]) end
        inHook = false
        return fn(...)
    end
    alive[#alive + 1] = wrapped
    return wrapped
end

local function makeHook(name, original, storeOriginal)
    if type(original) ~= "function" then
        print("[MC-DUMP3] " .. name .. " tidak ditemukan, hook dilewati")
        return
    end
    -- Simpan fungsi ASLI sebagai satu-satunya jalur eksekusi.
    storeOriginal(original)
    local replacement = function(chunk, ...)
        if inHook then return original(chunk, ...) end
        inHook = true
        if type(chunk) == "string" then
            print(string.format("[MC-DUMP3] %s() string %d bytes", name, #chunk))
            saveOnce(name .. "_chunk", chunk, "lua.txt")
        elseif chunk ~= nil and buffer then
            local s = bufferToString(chunk)
            if s then
                print(string.format("[MC-DUMP3] %s() buffer %d bytes", name, #s))
                saveOnce(name .. "_chunk", s, "bin")
            else
                print(string.format("[MC-DUMP3] %s() arg type=%s", name, type(chunk)))
            end
        else
            print(string.format("[MC-DUMP3] %s() arg type=%s", name, type(chunk)))
        end
        inHook = false
        return wrapReturned(original(chunk, ...), name)
    end
    alive[#alive + 1] = replacement
    if hookfunction then
        local ok, err = pcall(hookfunction, original, replacement)
        print("[MC-DUMP3] " .. name .. " hookfunction: " .. (ok and "OK" or ("GAGAL " .. tostring(err))))
    else
        print("[MC-DUMP3] hookfunction tidak ada, " .. name .. " tidak di-hook")
    end
end

local origLoadstring, origLoad, origFromString
makeHook("loadstring", env.loadstring, function(f) origLoadstring = f end)
makeHook("load", env.load, function(f) origLoad = f end)
if buffer and buffer.fromstring then
    -- buffer.fromstring: hanya catat ukuran, jangan simpan isi (terlalu berisik bila dipanggil berulang)
    local origBFS = buffer.fromstring
    origFromString = origBFS
    local replBFS = function(s)
        if not inHook and type(s) == "string" then
            inHook = true
            print(string.format("[MC-DUMP3] buffer.fromstring() string %d bytes", #s))
            saveOnce("buffer_fromstring", s, "txt")
            inHook = false
        end
        return origBFS(s)
    end
    alive[#alive + 1] = replBFS
    if hookfunction then
        local ok, err = pcall(hookfunction, origBFS, replBFS)
        print("[MC-DUMP3] buffer.fromstring hookfunction: " .. (ok and "OK" or ("GAGAL " .. tostring(err))))
    end
end

env.MC_DUMP3_ALIVE = alive
print("[MC-DUMP3] Hook v3 siap (guard + dedupe aktif). Menjalankan trial.lua ...")

local srcFn = env.HttpGet and function() return env.HttpGet(game, TRIAL_URL, true) end
local src
if srcFn then
    local ok, res = pcall(srcFn)
    src = ok and res or nil
end
if type(src) ~= "string" then
    local ok, res = pcall(function() return game:HttpGet(TRIAL_URL, true) end)
    src = ok and res or nil
end
if type(src) ~= "string" then
    print("[MC-DUMP3] GAGAL mengunduh trial.lua")
    return
end
print(string.format("[MC-DUMP3] trial.lua: %d bytes", #src))

-- Pakai fungsi ASLI tersimpan, bukan yang ter-hook, agar tidak tercatat ganda.
local fn, err
if origLoadstring then
    fn, err = origLoadstring(src, "trial")
else
    fn, err = loadstring(src, "trial")
end
if fn then
    local ok, res = pcall(fn)
    print("[MC-DUMP3] trial selesai ok=", ok, " result=", tostring(res))
else
    print("[MC-DUMP3] load asli gagal: " .. tostring(err))
end
print("[MC-DUMP3] Selesai. Kirim log ini + folder " .. FOLDER .. "/")
