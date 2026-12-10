--[=[
    Hypnosis Rework - Internal Audit Test Script
    Load this AFTER the patched script to verify premium features work
]=]--

print("[AUDIT] Starting premium feature verification...")

-- Wait for Hypnosis to load
task.wait(1)

if _G.Hypnosis and _G.Hypnosis.IsPremium then
    print("[AUDIT] ✓ IsPremium = true")
else
    print("[AUDIT] ✗ IsPremium = false or Hypnosis not loaded")
end

if _G.VD_IsPremium then
    print("[AUDIT] ✓ _G.VD_IsPremium = true")
else
    print("[AUDIT] ✗ _G.VD_IsPremium = false")
end

-- Check premium feature keys
local premiumKeys = {
    "Riot Shield_Enabled",
    "Riot Shield_Enhanced Steering",
    "Riot Shield_Rush Speed Multiplier",
    "Abysswalker_Enabled",
    "Abysswalker_Auto Dodge",
    "Veil_Enabled",
    "Veil_Spear Silent Aim",
    "Vault Settings_Enabled",
    "Vault Settings_Always Vault",
    "Vault Settings_Never Block",
    "GUI Changer_Enabled",
    "GUI Changer_HUD Scale",
}

print("
[AUDIT] Checking IsFeatureAllowed for premium keys:")
for _, key in ipairs(premiumKeys) do
    local allowed = _G.Hypnosis and _G.Hypnosis.IsFeatureAllowed and _G.Hypnosis.IsFeatureAllowed(key)
    local status = allowed and "✓ ALLOWED" or "✗ BLOCKED"
    print(string.format("  %-45s %s", key, status))
end

-- Test setting a premium feature
print("
[AUDIT] Testing RegisterSetting with premium feature...")
if _G.Hypnosis and _G.Hypnosis.Settings then
    _G.Hypnosis.Settings["Riot Shield_Enabled"] = true
    _G.Hypnosis.Settings["Abysswalker_Enabled"] = true
    _G.Hypnosis.Settings["Veil_Enabled"] = true
    _G.Hypnosis.Settings["Vault Settings_Enabled"] = true
    print("[AUDIT] ✓ Premium settings applied")
    
    print("
[AUDIT] Current premium settings:")
    for k, v in pairs(_G.Hypnosis.Settings) do
        if tostring(k):find("Riot Shield") or tostring(k):find("Abysswalker") or tostring(k):find("Veil") or tostring(k):find("Vault") or tostring(k):find("GUI Changer") then
            print(string.format("  %-45s = %s", tostring(k), tostring(v)))
        end
    end
end

print("
[AUDIT] Verification complete!")
