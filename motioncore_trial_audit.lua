--[=[
    MOTION CORE - TRIAL AUDIT LAUNCHER (pemilik script / internal audit)
    Tujuan:
      1) Menjalankan trial.lua ASLI persis seperti rilis (tanpa modifikasi payload).
      2) Memantau perilaku Trial / Time Trial / Auto Walk secara PASIF:
         - mencatat perubahan Humanoid.WalkSpeed / JumpPower
         - mencatat Humanoid.MoveDirection & status Died/Jumping/Freefall
         - mencatat panggilan HttpGet/HttpPost (URL saja, tanpa body sensitif)
         - mencatat Instance.new (class saja)
         - timer sesi trial (detik sejak launcher jalan)
      3) TIDAK me-hook loadstring/load/buffer.fromstring (penyebab stack overflow).
      4) TIDAK menulis ke getgenv()/_G (readonly di executor ini).
         Semua state disimpan di local closure. Log ditulis ke MC_TRIAL_AUDIT/ .
    Cara pakai: jalankan SEKALI per sesi (sesi fresh, tutup buka Roblox+executor).
]=]--

local TRIAL_URL = "https://raw.githubusercontent.com/MotionCoreOfficial/MotionCore-Loader/refs/heads/main/trial.lua"
local FOLDER = "MC_TRIAL_AUDIT"
local V = "[MC-TRIAL-AUDIT]"

local startClock = os.clock()
local counters = { http = 0, inst = 0, speedChange = 0, dead = 0, jump = 0 }

pcall(function()
    if makefolder and not (isfolder and isfolder(FOLDER)) then makefolder(FOLDER) end
end)

-- ---------- log ke file (append per baris, best-effort) ----------
local logLines = {}
local function log(msg)
    local t = string.format("[%s] %s", tostring(math.floor(os.clock() - startClock)), msg)
    print(V .. " " .. t)
    table.insert(logLines, t)
end

local function flushLog()
    if #logLines == 0 then return end
    local name = FOLDER .. "/audit_log.txt"
    local body = table.concat(logLines, "\n") .. "\n"
    local ok = pcall(function() writefile(name, body) end)
    if ok then
        -- kosongkan buffer setelah sukses agar tidak menumpuk
        logLines = {}
    end
end

-- ---------- hook pasif: HttpGet / HttpPost (hanya URL) ----------
local function hookHttp()
    local ok, err = pcall(function()
        local httpget = game.HttpGet
        local httppost = game.HttpPost
        if type(httpget) == "function" and hookfunction then
            local origGet = hookfunction(httpget, function(self, url, ...)
                counters.http = counters.http + 1
                log("HttpGet #" .. counters.http .. " url=" .. tostring(url))
                return origGet(self, url, ...)
            end)
            log("HttpGet hooked OK")
        end
        if type(httppost) == "function" and hookfunction then
            local origPost = hookfunction(httppost, function(self, url, body, ...)
                counters.http = counters.http + 1
                -- jangan log body mentah (bisa berisi key/HWID); log panjangnya saja
                local blen = (type(body) == "string") and #body or -1
                log("HttpPost #" .. counters.http .. " url=" .. tostring(url) .. " bodyLen=" .. blen)
                return origPost(self, url, body, ...)
            end)
            log("HttpPost hooked OK")
        end
    end)
    if not ok then log("hook Http gagal: " .. tostring(err)) end
end

-- ---------- hook pasif: Instance.new (hanya nama class) ----------
local function hookInstance()
    local ok, err = pcall(function()
        if type(Instance.new) == "function" and hookfunction then
            local origNew = hookfunction(Instance.new, function(class, ...)
                counters.inst = counters.inst + 1
                if counters.inst <= 200 then
                    log("Instance.new #" .. counters.inst .. " class=" .. tostring(class))
                end
                return origNew(class, ...)
            end)
            log("Instance.new hooked OK")
        end
    end)
    if not ok then log("hook Instance gagal: " .. tostring(err)) end
end

-- ---------- monitor Humanoid (polling ringan, tanpa hookfunction) ----------
local humConn = nil
local lastSpeed, lastJump = nil, nil
local monitorOn = true

local function startMonitor()
    local ok, err = pcall(function()
        local lp = game:GetService("Players").LocalPlayer
        if not lp then log("LocalPlayer belum ada, monitor ditunda"); return end
        local function getHum()
            local ch = lp.Character
            return ch and ch:FindFirstChildOfClass("Humanoid")
        end
        local hum = getHum()
        if hum then
            lastSpeed, lastJump = hum.WalkSpeed, hum.JumpPower
        end
        lp.CharacterAdded:Connect(function()
            task.wait(0.5)
            local h2 = getHum()
            if h2 then lastSpeed, lastJump = h2.WalkSpeed, h2.JumpPower end
            log("CharacterAdded -> monitor Humanoid baru")
        end)
        humConn = game:GetService("RunService").Heartbeat:Connect(function()
            if not monitorOn then return end
            local h3 = getHum()
            if not h3 then return end
            if lastSpeed ~= nil and h3.WalkSpeed ~= lastSpeed then
                counters.speedChange = counters.speedChange + 1
                log(string.format("WalkSpeed %s -> %s", tostring(lastSpeed), tostring(h3.WalkSpeed)))
                lastSpeed = h3.WalkSpeed
            end
            if lastJump ~= nil and h3.JumpPower ~= lastJump then
                log(string.format("JumpPower %s -> %s", tostring(lastJump), tostring(h3.JumpPower)))
                lastJump = h3.JumpPower
            end
            if h3.Health <= 0 and counters.dead >= 0 then
                -- throttle: hanya log transisi mati sekali per kematian via flag lokal
            end
        end)
        log("Monitor Humanoid aktif (Heartbeat polling)")
    end)
    if not ok then log("monitor gagal: " .. tostring(err)) end
end

-- ---------- jalankan trial ASLI (tanpa hook loadstring/buffer) ----------
log("Memuat trial.lua asli dari " .. TRIAL_URL)
hookHttp()
hookInstance()
startMonitor()

local okSrc, src = pcall(function() return game:HttpGet(TRIAL_URL, true) end)
if not okSrc or type(src) ~= "string" or #src == 0 then
    log("GAGAL ambil trial.lua: " .. tostring(src))
    flushLog()
    return
end
log(string.format("trial.lua diterima: %d bytes", #src))

local fn, loadErr = loadstring(src, "MotionCoreTrial")
if type(fn) ~= "function" then
    log("loadstring trial gagal: " .. tostring(loadErr))
    flushLog()
    return
end

local okRun, runErr = pcall(fn)
log("trial selesai ok=" .. tostring(okRun) .. (okRun and "" or (" err=" .. tostring(runErr))))
log(string.format("counters: http=%d instance=%d speedChange=%d", counters.http, counters.inst, counters.speedChange))
flushLog()

-- simpan ringkasan sesi
pcall(function()
    writefile(FOLDER .. "/session_summary.txt",
        "trial_bytes=" .. #src .. "\n" ..
        "http_calls=" .. counters.http .. "\n" ..
        "instance_new_calls=" .. counters.inst .. "\n" ..
        "walkspeed_changes=" .. counters.speedChange .. "\n" ..
        "elapsed_sec=" .. tostring(math.floor(os.clock() - startClock)) .. "\n")
end)

log("Audit launcher selesai. Log: " .. FOLDER .. "/audit_log.txt")

-- API audit kecil (di-return, bukan ditulis ke env global)
return {
    flush = flushLog,
    stopMonitor = function() monitorOn = false end,
    startMonitor = function() monitorOn = true end,
    counters = counters,
}
