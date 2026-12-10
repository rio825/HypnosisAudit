-- ============================================================
-- MOTION CORE - RUNTIME CAPTURE (audit oleh pemilik script)
-- Pasang hook DULU, lalu script utama dijalankan.
-- Semua chunk/argumen yang lewat loadstring/load disimpan ke
-- folder workspace: MotionCoreDump/
-- ============================================================

local AUTO_RUN = true  -- set false jika mau jalankan trial.lua manual
local TRIAL_URL = "https://raw.githubusercontent.com/MotionCoreOfficial/MotionCore-Loader/refs/heads/main/trial.lua"
local FOLDER = "MotionCoreDump"

local env = (getgenv and getgenv()) or _G

if env.MC_DUMP_ACTIVE then
    print("[MC-DUMP] Hook sudah terpasang, tidak dipasang ulang")
else
    env.MC_DUMP_ACTIVE = true

    pcall(function()
        if makefolder and not (isfolder and isfolder(FOLDER)) then
            makefolder(FOLDER)
        end
    end)

    local counter = 0
    local function nextName(tag, ext)
        counter = counter + 1
        return string.format("%s/%s_%03d.%s", FOLDER, tag, counter, ext or "txt")
    end

    local function saveString(tag, content, ext)
        if type(content) ~= "string" then return end
        local name = nextName(tag, ext)
        local ok, err = pcall(function()
            writefile(name, content)
        end)
        if ok then
            print(string.format("[MC-DUMP] saved %s (%d bytes)", name, #content))
        else
            print("[MC-DUMP] writefile gagal: " .. tostring(err))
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
            print(string.format("[MC-DUMP]   arg%d string len=%d head=%q", i, #a, string.sub(a, 1, 60)))
        elseif t == "buffer" then
            local s = bufferToString(a)
            print(string.format("[MC-DUMP]   arg%d buffer len=%s", i, s and tostring(#s) or "?"))
            if s then
                saveString("call_arg_buffer", s, "bin")
            end
        elseif t == "table" then
            local n = 0
            for _ in pairs(a) do n = n + 1 end
            print(string.format("[MC-DUMP]   arg%d table keys=%d", i, n))
        else
            print(string.format("[MC-DUMP]   arg%d type=%s value=%s", i, t, tostring(a)))
        end
    end

    -- Bungkus fungsi hasil load/loadstring agar argumen pemanggilannya tercatat.
    -- Stub Luraph memanggil fungsi hasil load dengan sebuah buffer -> buffer itulah
    -- bytecode yang diumpankan ke VM.
    local function wrapReturned(fn, tag)
        if type(fn) ~= "function" then return fn end
        return function(...)
            local args = {...}
            print(string.format("[MC-DUMP] fungsi hasil %s dipanggil dengan %d argumen:", tag, #args))
            for i = 1, #args do
                describeArg(i, args[i])
            end
            return fn(...)
        end
    end

    local function wrapLoader(name, original)
        if type(original) ~= "function" then return original end
        return function(chunk, ...)
            local tag = name
            if type(chunk) == "string" then
                print(string.format("[MC-DUMP] %s() menerima string %d bytes", name, #chunk))
                saveString(tag .. "_chunk", chunk, "lua.txt")
            elseif chunk ~= nil and buffer then
                local s = bufferToString(chunk)
                if s then
                    print(string.format("[MC-DUMP] %s() menerima buffer %d bytes", name, #s))
                    saveString(tag .. "_chunk", s, "bin")
                else
                    print(string.format("[MC-DUMP] %s() menerima argumen type=%s", name, type(chunk)))
                end
            else
                print(string.format("[MC-DUMP] %s() menerima argumen type=%s", name, type(chunk)))
            end
            local fn = original(chunk, ...)
            return wrapReturned(fn, name)
        end
    end

    if env.loadstring then
        env.loadstring = wrapLoader("loadstring", env.loadstring)
        print("[MC-DUMP] loadstring hooked")
    end
    if env.load then
        env.load = wrapLoader("load", env.load)
        print("[MC-DUMP] load hooked")
    end

    -- Tangkap juga buffer yang dibuat dari string oleh stub (konteks tambahan)
    if buffer and buffer.fromstring and not env.MC_BUFFER_HOOKED then
        env.MC_BUFFER_HOOKED = true
        local oldFromString = buffer.fromstring
        buffer.fromstring = function(s)
            if type(s) == "string" then
                print(string.format("[MC-DUMP] buffer.fromstring menerima string %d bytes", #s))
                saveString("buffer_fromstring", s, "txt")
            end
            return oldFromString(s)
        end
        print("[MC-DUMP] buffer.fromstring hooked")
    end

    print("[MC-DUMP] Hook siap. Jalankan script utama sekarang.")
end

if AUTO_RUN then
    print("[MC-DUMP] Menjalankan trial.lua ...")
    local src = game:HttpGet(TRIAL_URL, true)
    print(string.format("[MC-DUMP] trial.lua terunduh: %d bytes", #src))
    local fn, err = loadstring(src, "trial")
    if fn then
        local ok, res = pcall(fn)
        print("[MC-DUMP] trial.lua selesai, ok=", ok, " result=", tostring(res))
    else
        print("[MC-DUMP] loadstring(trial) gagal: " .. tostring(err))
    end
end
