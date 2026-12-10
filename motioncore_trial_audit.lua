--[=[
    MOTION CORE - TRIAL AUDIT LAUNCHER v3 (continuous passive monitor)
    Pemilik script / audit internal.

    Tujuan:
      1) Menjalankan trial.lua ASLI persis, tanpa modifikasi payload.
      2) TANPA hookfunction sama sekali:
         - tidak me-hook loadstring/load/buffer.fromstring (stack overflow)
         - tidak me-hook Instance.new/HttpGet/HttpPost (bikin GUI trial
           "attempt to call a nil value" tepat setelah ScreenGui #1)
      3) Tidak menulis ke getgenv()/_G (readonly). State di local closure.
      4) Monitor pasif CONTINUOUS (berbeda dari v2 yang snapshot 8 detik):
         Heartbeat polling mencatat WalkSpeed/JumpPower, mati/hidup,
         Jumping, gerak RootPart (jarak tempuh + teleport), MoveDirection,
         dan ScreenGui baru di PlayerGui. Log + summary ditulis berkala
         ke MC_TRIAL_AUDIT/ selama sesi jalan, bukan sekali di awal.

    Cara pakai: sesi fresh (tutup total Roblox+executor), jalankan SEKALI:
    loadstring(game:HttpGet("https://raw.githubusercontent.com/rio825/HypnosisAudit/refs/heads/main/motioncore_trial_audit.lua", true))()
]=]--

local VERSION = "v3-continuous"
local TRIAL_URL = "https://raw.githubusercontent.com/MotionCoreOfficial/MotionCore-Loader/refs/heads/main/trial.lua"
local FOLDER = "MC_TRIAL_AUDIT"
local V = "[MC-TRIAL-AUDIT]"

local startClock = os.clock()
local function elapsed() return math.floor(os.clock() - startClock) end

local counters = {
    speedChange = 0, jumpChange = 0, deaths = 0,
    teleports = 0, distance = 0.0, samples = 0,
    maxSpeed = 0, guiSeen = 0,
}

pcall(function()
    if makefolder and not (isfolder and isfolder(FOLDER)) then makefolder(FOLDER) end
end)

-- ---------- log kumulatif + flush berkala ----------
local allLines = {}
local dirty = false
local lastFlush = -10

local writeSummarySono = nil -- forward (diisi di bawah, dipakai flushLog)
local function flushLog(force)
    if not dirty and not force then return end
    local now = os.clock()
    if not force and (now - lastFlush) < 2 then return end
    local ok = pcall(function()
        writefile(FOLDER .. "/audit_log.txt", table.concat(allLines, "\n") .. "\n")
    end)
    if ok then
        dirty = false
        lastFlush = now
        if writeSummarySono then pcall(writeSummarySono) end
    end
end

local function log(msg)
    local t = string.format("[%s] %s", tostring(elapsed()), msg)
    print(V .. " " .. t)
    table.insert(allLines, t)
    dirty = true
    flushLog(false)
end

function writeSummarySono()
    pcall(function()
        writefile(FOLDER .. "/session_summary.txt",
            "version=" .. VERSION .. "\n" ..
            "elapsed_sec=" .. elapsed() .. "\n" ..
            "walkspeed_changes=" .. counters.speedChange .. "\n" ..
            "jump_changes=" .. counters.jumpChange .. "\n" ..
            "deaths=" .. counters.deaths .. "\n" ..
            "teleports=" .. counters.teleports .. "\n" ..
            "distance_studs=" .. string.format("%.1f", counters.distance) .. "\n" ..
            "max_walkspeed=" .. tostring(counters.maxSpeed) .. "\n" ..
            "gui_seen=" .. counters.guiSeen .. "\n" ..
            "samples=" .. counters.samples .. "\n")
    end)
end

-- ---------- monitor Humanoid pasif (polling, tanpa hook) ----------
local monitorOn = true
local lastSpeed, lastJump = nil, nil
local wasDead, wasJumping, wasMoving = false, false, false
local lastPos = nil
local lastSampleAt = -10
local seenGui = {}

local function getLP()
    local ok, lp = pcall(function() return game:GetService("Players").LocalPlayer end)
    return ok and lp or nil
end

local function scanGui(lp)
    local pg = lp and lp:FindFirstChildOfClass("PlayerGui")
    if not pg then return end
    for _, gui in ipairs(pg:GetChildren()) do
        if gui:IsA("ScreenGui") and not seenGui[gui.Name] then
            seenGui[gui.Name] = true
            counters.guiSeen = counters.guiSeen + 1
            log("ScreenGui muncul: " .. gui.Name)
        end
    end
end

local function startMonitor()
    local ok, err = pcall(function()
        local lp = getLP()
        if not lp then log("LocalPlayer belum ada, monitor ditunda"); return end
        local function getHum()
            local ch = lp.Character
            return ch and ch:FindFirstChildOfClass("Humanoid")
        end
        local function getRoot()
            local ch = lp.Character
            return ch and ch:FindFirstChild("HumanoidRootPart")
        end
        local hum = getHum()
        if hum then lastSpeed, lastJump = hum.WalkSpeed, hum.JumpPower end
        lp.CharacterAdded:Connect(function()
            task.wait(0.5)
            local h2 = getHum()
            if h2 then lastSpeed, lastJump = h2.WalkSpeed, h2.JumpPower end
            lastPos, wasDead, wasJumping, wasMoving = nil, false, false, false
            log("CharacterAdded -> monitor Humanoid baru; WalkSpeed=" .. tostring(lastSpeed))
            scanGui(lp)
        end)
        game:GetService("RunService").Heartbeat:Connect(function()
            if not monitorOn then return end
            local h = getHum()
            if not h then return end
            counters.samples = counters.samples + 1
            if lastSpeed == nil then lastSpeed = h.WalkSpeed end
            if lastJump == nil then lastJump = h.JumpPower end
            if h.WalkSpeed ~= lastSpeed then
                counters.speedChange = counters.speedChange + 1
                if h.WalkSpeed > counters.maxSpeed then counters.maxSpeed = h.WalkSpeed end
                log(string.format("WalkSpeed %s -> %s", tostring(lastSpeed), tostring(h.WalkSpeed)))
                lastSpeed = h.WalkSpeed
            end
            if h.JumpPower ~= lastJump then
                counters.jumpChange = counters.jumpChange + 1
                log(string.format("JumpPower %s -> %s", tostring(lastJump), tostring(h.JumpPower)))
                lastJump = h.JumpPower
            end
            local deadNow = h.Health <= 0
            if deadNow and not wasDead then
                counters.deaths = counters.deaths + 1
                log("Humanoid Died (Health<=0) #" .. counters.deaths)
            elseif not deadNow and wasDead then
                log("Humanoid hidup kembali Health=" .. tostring(h.Health))
            end
            wasDead = deadNow
            local st = nil
            pcall(function() st = h:GetState() end)
            local jumpingNow = (st == Enum.HumanoidStateType.Jumping)
            if jumpingNow and not wasJumping then log("Humanoid Jumping") end
            wasJumping = jumpingNow
            local movingNow = false
            pcall(function() movingNow = h.MoveDirection.Magnitude > 0.1 end)
            if movingNow ~= wasMoving then
                log(movingNow and "MoveDirection aktif (bergerak)" or "MoveDirection berhenti (diam)")
                wasMoving = movingNow
            end
            local root = getRoot()
            if root then
                local pos = root.Position
                if lastPos then
                    local d = (pos - lastPos).Magnitude
                    if d > 100 then
                        counters.teleports = counters.teleports + 1
                        log(string.format("Teleport terdeteksi (%.1f studs)", d))
                    elseif d > 0.01 then
                        counters.distance = counters.distance + d
                    end
                end
                lastPos = pos
            end
            local now = os.clock()
            if now - lastSampleAt >= 5 then
                lastSampleAt = now
                scanGui(lp)
                flushLog(true)
            end
        end)
        log("Monitor Humanoid aktif (Heartbeat polling, continuous)")
    end)
    if not ok then log("monitor gagal: " .. tostring(err)) end
end

task.spawn(function()
    while monitorOn do
        task.wait(30)
        if monitorOn then
            log(string.format("tick elapsed=%ds speedChanges=%d maxSpeed=%s distance=%.1f teleports=%d gui=%d", elapsed(), counters.speedChange, tostring(counters.maxSpeed), counters.distance, counters.teleports, counters.guiSeen))
            flushLog(true)
        end
    end
end)

log("MC-TRIAL-AUDIT " .. VERSION .. " - Memuat trial.lua asli dari " .. TRIAL_URL)
startMonitor()
scanGui(getLP())

local okSrc, src = pcall(function() return game:HttpGet(TRIAL_URL, true) end)
if not okSrc or type(src) ~= "string" or #src == 0 then
    log("GAGAL ambil trial.lua: " .. tostring(src))
    flushLog(true)
    return
end
log(string.format("trial.lua diterima: %d bytes", #src))

local fn, loadErr = loadstring(src, "MotionCoreTrial")
if type(fn) ~= "function" then
    log("loadstring trial gagal: " .. tostring(loadErr))
    flushLog(true)
    return
end

local okRun, runErr = xpcall(fn, function(e)
    local tb = (debug and debug.traceback) and debug.traceback(tostring(e), 2) or tostring(e)
    return tb
end)
log("trial selesai ok=" .. tostring(okRun) .. (okRun and "" or (" err=" .. tostring(runErr))))
log(string.format("counters awal: walkspeedChanges=%d gui=%d (monitor lanjut pasif)", counters.speedChange, counters.guiSeen))
flushLog(true)
log("Audit launcher " .. VERSION .. " aktif. Pantau MC_TRIAL_AUDIT/audit_log.txt")

return {
    version = VERSION,
    flush = function() flushLog(true) end,
    stopMonitor = function() monitorOn = false; log("monitor dimatikan via API") end,
    startMonitor = function() monitorOn = true; log("monitor diaktifkan via API") end,
    counters = counters,
}
