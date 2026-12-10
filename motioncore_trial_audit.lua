--[=[
    MOTION CORE - TRIAL AUDIT LAUNCHER (pemilik script / internal audit)
    Tujuan:
      1) Menjalankan trial.lua ASLI persis seperti rilis (tanpa modifikasi payload).
      2) TIDAK me-hook loadstring/load/buffer.fromstring (penyebab stack overflow).
      2b) TIDAK me-hook Instance.new / HttpGet / HttpPost (v1 audit launcher):
          hookfunction di Instance.new membuat pembuatan GUI trial patah
          ("attempt to call a nil value" tepat setelah ScreenGui #1 tercipta),
          karena VM Luraph membaca return asli / argumen dengan cara yang
          berubah setelah di-hook. v2 hanya memantau secara pasif via
          polling Heartbeat (WalkSpeed/JumpPower) + log koneksi.
      3) TIDAK menulis ke getgenv()/_G (readonly di executor ini).
         Semua state disimpan di local closure. Log ditulis ke MC_TRIAL_AUDIT/ .
    Cara pakai: jalankan SEKALI per sesi (sesi fresh, tutup buka Roblox+executor).
    v2: tanpa hookfunction sama sekali. Error trial ditangkap xpcall+traceback.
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

-- ---------- jalankan trial ASLI (tanpa hook apa pun) ----------
log("Memuat trial.lua asli dari " .. TRIAL_URL)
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

local okRun, runErr = xpcall(fn, function(e)
    local tb = (debug and debug.traceback) and debug.traceback(tostring(e), 2) or tostring(e)
    return tb
end)
log("trial selesai ok=" .. tostring(okRun) .. (okRun and "" or (" err=" .. tostring(runErr))))
log(string.format("counters: walkspeedChanges=%d (tanpa hook Http/Instance)", counters.speedChange))
flushLog()

-- simpan ringkasan sesi
pcall(function()
    writefile(FOLDER .. "/session_summary.txt",
        "trial_bytes=" .. #src .. "\n" ..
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
