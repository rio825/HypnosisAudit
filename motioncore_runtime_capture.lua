-- ============================================================
-- MOTION CORE - RUNTIME CAPTURE (audit oleh pemilik script)
-- Hook loadstring/load/buffer.fromstring memakai hookfunction
-- (bukan menulis ke tabel global yang readonly).
-- Hasil dump disimpan ke workspace: MotionCoreDump/
-- ============================================================

local AUTO_RUN = true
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
    local alive = { value = true }  -- anchor supaya upvalue tidak ter-GC

    local function saveString(tag, content, ext)
        if type(content) ~= "string" then return end
        counter = counter + 1
        local name = string.format("%s/%s_%03d.%s", FOLDER, tag, counter, ext or "txt")
        local ok, err = pcall(function() writefile(name, content) end)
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
            if s then saveString("call_arg_buffer", s, "bin") end
        elseif t == "table" then
            local n = 0
            for _ in pairs(a) do n = n + 1 end
            print(string.format("[MC-DUMP]   arg%d table keys=%d", i, n))
        else
            print(string.format("[MC-DUMP]   arg%d type=%s value=%s", i, t, tostring(a)))
        end
    end

    -- Bungkus fungsi hasil load agar argumen pemanggilannya tercatat.
    -- Stub Luraph memanggil: load(buffer, "Luraph V14.9") lalu memanggil
    -- hasilnya dengan buffer. Buffer tersebut = bytecode untuk VM.
    local function wrapReturned(fn, tag)
        if type(fn) ~= "function" then return fn end
        local wrapped = function(...)
            local args = {...}
            print(string.format("[MC-DUMP] fungsi hasil %s dipanggil dengan %d argumen:", tag, #args))
            for i = 1, #args do describeArg(i, args[i]) end
            return fn(...)
        end
        alive[#alive + 1] = wrapped
        return wrapped
    end

    local function makeHook(name, original)
        if type(original) ~= "function" then return end
        local replacement = function(chunk, ...)
            if type(chunk) == "string" then
                print(string.format("[MC-DUMP] %s() menerima string %d bytes", name, #chunk))
                saveString(name .. "_chunk", chunk, "lua.txt")
            elseif chunk ~= nil and buffer then
                local s = bufferToString(chunk)
                if s then
                    print(string.format("[MC-DUMP] %s() menerima buffer %d bytes", name, #s))
                    saveString(name .. "_chunk", s, "bin")
                else
                    print(string.format("[MC-DUMP] %s() menerima argumen type=%s", name, type(chunk)))
                end
            else
                print(string.format("[MC-DUMP] %s() menerima argumen type=%s", name, type(chunk)))
            end
            local fn = original(chunk, ...)
            return wrapReturned(fn, name)
        end
        if hookfunction then
            local ok, err = pcall(hookfunction, original, replacement)
            if ok then
                print("[MC-DUMP] " .. name .. " hooked via hookfunction")
                return
            else
                print("[MC-DUMP] hookfunction(" .. name .. ") gagal: " .. tostring(err))
            end
        end
        -- Fallback: setreadonly lalu tulis (hanya jika hookfunction tidak ada)
        if setreadonly then pcall(setreadonly, env, false) end
        local ok, err = pcall(function() env[name] = replacement end)
        if setreadonly then pcall(setreadonly, env, true) end
        if ok then
            print("[MC-DUMP] " .. name .. " hooked via table write (fallback)")
        else
            print("[MC-DUMP] GAGAL hook " .. name .. ": " .. tostring(err))
        end
    end

    makeHook("loadstring", env.loadstring)
    makeHook("load", env.load)

    if buffer and buffer.fromstring and not env.MC_BUFFER_HOOKED then
        env.MC_BUFFER_HOOKED = true
        makeHook("buffer.fromstring", buffer.fromstring)
    end

    print("[MC-DUMP] Hook siap.")
    env.MC_DUMP_ALIVE = alive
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
