--[=[
    MOTION CORE - TRIAL AUDIT LAUNCHER v4 (continuous passive monitor, anti-spam)
    Pemilik script / audit internal.

    Bedanya dari v3 (berdasarkan log run 21:09):
      1) Log "Jumping" diberi COUNTER + cooldown 10 dtk. Di v3, state
         Jumping<->Freefall flicker tiap frame saat Auto Walk meloncat,
         menghasilkan ~10 baris/detik. Sekarang: satu baris pertama,
         lalu ringkasan "Jumping xN" tiap 10 dtk.
      2) Scan GUI juga di CoreGui + gethui() (bukan hanya PlayerGui).
         GUI MotionCore tidak terlihat di PlayerGui pada run v3
         (18 ScreenGui yang terlihat semuanya GUI bawaan game).
      3) Penanda instance: file MC_TRIAL_AUDIT/active_instance.txt berisi
         token + waktu mulai. Instance lama (v3/v2 dari sesi sebelumnya
         yang masih hidup di proses executor yang sama) membaca file ini
         tiap tick dan mematikan monitornya sendiri bila token berubah.
         Cara berhenti manual: tulis "STOP" ke file itu.
      4) max_walkspeed diperbarui juga saat baseline pertama teramati.

    Tetap TANPA hookfunction sama sekali, tanpa tulis ke getgenv()/_G.
    Jalankan SEKALI per sesi (sesi fresh: tutup total Roblox+executor).
]=]--

local VERSION = "v4-continuous"
local TRIAL_URL = "https://raw.githubusercontent.com/MotionCoreOfficial/MotionCore-Loader/refs/heads/main/trial.lua"
local FOLDER = "MC_TRIAL_AUDIT"
local V = "[MC-TRIAL-AUDIT]"

local startClock = os.clock()
local function elapsed() return math.floor(os.clock() - startClock) end

local counters = {
    speedChange = 0, jumpChange = 0, jumpEvents = 0, deaths = 0,
    teleports = 0, distance = 0.0, samples = 0,
    maxSpeed = 0, guiSeen = 0,
}

pcall(function()
    if makefolder and not (isfolder and isfolder(FOLDER)) then makefolder(FOLDER) end
end)

-- ---------- penanda instance aktif (auto-stop instance lama) ----------
local myToken = tostring(math.floor(os.clock() * 1000)) .. "-" .. tostring(math.random(100000, 999999))
local ACTIVE_FILE = FOLDER .. "/active_instance.txt"
pcall(function() writefile(ACTIVE_FILE, myToken) end)

local function stillMine()
    local ok, txt = pcall(function() return readfile(ACTIVE_FILE) end)
    if not ok or type(txt) ~= "string" then return true end
    txt = txt:gsub("%s+", "")
    if txt == "STOP" then return false end
    return txt == myToken
end

-- ---------- log kumulatif + flush berkala ----------
local allLines = {}
local dirty = false
local lastFlush = -10
local writeSummarySono = nil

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
            "token=" .. myToken .. "\n" ..
            "elapsed_sec=" .. elapsed() .. "\n" ..
            "walkspeed_changes=" .. counters.speedChange .. "\n" ..
            "jump_changes=" .. counters.jumpChange .. "\n" ..
            "jump_events=" .. counters.jumpEvents .. "\n" ..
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
local lastJumpLogAt = -100
local seenGui = {}

local function getLP()
    local ok, lp = pcall(function() return game:GetService("Players").LocalPlayer end)
    return ok and lp or nil
end

local function scanContainer(container, label)
    if not container then return end
    local ok, children = pcall(function() return container:GetChildren() end)
    if not ok or not children then return end
    for _, gui in ipairs(children) do
        local isGui = false
        pcall(function() isGui = gui:IsA("ScreenGui") or gui:IsA("BillboardGui") end)
        if isGui and not seenGui[gui:GetDebugId()] then
            seenGui[gui:GetDebugId()] = true
            counters.guiSeen = counters.guiSeen + 1
            log("GUI muncul [" .. label .. "]: " .. gui.Name .. " (" .. gui.ClassName .. ")")
        end
    end
end

local function scanGui(lp)
    scanContainer(lp and lp:FindFirstChildOfClass("PlayerGui"), "PlayerGui")
    scanContainer(game:GetService("CoreGui"), "CoreGui")
    if gethui then
        local ok, hui = pcall(gethui)
        if ok then scanContainer(hui, "gethui") end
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
        if hum then
            lastSpeed, lastJump = hum.WalkSpeed, hum.JumpPower
            if hum.WalkSpeed > counters.maxSpeed then counters.maxSpeed = hum.WalkSpeed end
        end
        lp.CharacterAdded:Connect(function()
            task.wait(0.5)
            local h2 = getHum()
            if h2 then
                lastSpeed, lastJump = h2.WalkSpeed, h2.JumpPower
                if h2.WalkSpeed > counters.maxSpeed then counters.maxSpeed = h2.WalkSpeed end
            end
            lastPos, wasDead, wasJumping, wasMoving = nil, false, false, false
            log("CharacterAdded -> monitor Humanoid baru; WalkSpeed=" .. tostring(lastSpeed))
            scanGui(lp)
        end)
        game:GetService("RunService").Heartbeat:Connect(function()
            if not monitorOn then return end
            local h = getHum()
            if not h then return end
            counters.samples = counters.samples + 1
            if lastSpeed == nil then
                lastSpeed = h.WalkSpeed
                if h.WalkSpeed > counters.maxSpeed then counters.maxSpeed = h.WalkSpeed end
            end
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
            if jumpingNow and not wasJumping then
                counters.jumpEvents = counters.jumpEvents + 1
                local now = os.clock()
                if now - lastJumpLogAt >= 10 then
                    log("Humanoid Jumping (events=" .. counters.jumpEvents .. ")")
                    lastJumpLogAt = now
                end
            end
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

-- tick 30 dtk: bukti hidup + cek token instance (mati otomatis bila digantikan)
task.spawn(function()
    while monitorOn do
        task.wait(30)
        if not monitorOn then break end
        if not stillMine() then
            monitorOn = false
            print(V .. " [" .. elapsed() .. "] instance lama berhenti (token digantikan / STOP)")
            break
        end
        log(string.format("tick elapsed=%ds speedChanges=%d maxSpeed=%s jumps=%d distance=%.1f teleports=%d gui=%d",
            elapsed(), counters.speedChange, tostring(counters.maxSpeed),
            counters.jumpEvents, counters.distance, counters.teleports, counters.guiSeen))
        flushLog(true)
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
log(string.format("counters awal: walkspeedChanges=%d gui=%d (monitor lanjut pasif)",
    counters.speedChange, counters.guiSeen))
flushLog(true)
log("Audit launcher " .. VERSION .. " aktif. Pantau MC_TRIAL_AUDIT/audit_log.txt")

return {
    version = VERSION,
    token = myToken,
    flush = function() flushLog(true) end,
    stopMonitor = function() monitorOn = false; log("monitor dimatikan via API") end,
    startMonitor = function() monitorOn = true; log("monitor diaktifkan via API") end,
    counters = counters,
}
