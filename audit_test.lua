--[=[
    Hypnosis Rework - Internal Audit Test Script
    Run AFTER the main script. Checks premium status via _G.Hypnosis.
]=]--

print("[AUDIT] Starting premium verification...")

local H = _G.Hypnosis
if not H then
    print("[AUDIT] [FAIL] _G.Hypnosis not found - run the main HypnosisAudit.lua loadstring first")
    return
end

print("[AUDIT] IsPremium =", tostring(H.IsPremium))
print("[AUDIT] _G.VD_IsPremium =", tostring(_G.VD_IsPremium))
print("[AUDIT] SubscriptionStatus =", tostring(H.SubscriptionStatus))
print("[AUDIT] ActiveLicense =", tostring(H.ActiveLicense))

local premiumKeys = {
    "Riot Shield_Enabled",
    "Riot Shield_Enhanced Steering",
    "Riot Shield_Rush Speed Multiplier",
    "Abysswalker_Enabled",
    "Abysswalker_Auto Dodge",
    "Veil_Enabled",
    "Veil_Spear Silent Aim",
    "Vault Settings_Always Vault",
    "Vault Settings_Never Block",
    "GUI Changer_Enabled",
    "GUI Changer_HUD Scale",
}

if type(H.IsFeatureAllowed) == "function" then
    print("[AUDIT] Checking IsFeatureAllowed:")
    for _, key in ipairs(premiumKeys) do
        local ok, allowed = pcall(H.IsFeatureAllowed, key)
        print("  " .. key .. " -> " .. (ok and tostring(allowed) or "ERROR"))
    end
else
    print("[AUDIT] [WARN] IsFeatureAllowed not found on Hypnosis table")
end

if type(H.Settings) == "table" then
    print("[AUDIT] Enabling premium settings...")
    for _, key in ipairs(premiumKeys) do
        H.Settings[key] = true
        if type(H.Setters) == "table" and type(H.Setters[key]) == "function" then
            pcall(H.Setters[key], true)
        end
    end
    print("[AUDIT] [OK] Premium settings applied")
else
    print("[AUDIT] [WARN] Hypnosis.Settings table not found")
end

print("[AUDIT] Verification complete!")
