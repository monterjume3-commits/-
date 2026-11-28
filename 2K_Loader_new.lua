--[[═══════════════════════════════════════════════
    2K | LOADER v2  —  โหลด 2K_ScriptDumper_v2
    ✔ ลองไฟล์ในเครื่องก่อน (workspace)
    ✔ ถ้าไม่มี ลองโหลดจาก GitHub หลายชื่อไฟล์/branch อัตโนมัติ
    ✔ แจ้งสาเหตุชัดเจนถ้าโหลดไม่ได้
═══════════════════════════════════════════════]]

local Config = {
    User   = "monterjume3-commits",
    Repo   = "-",
    Branches = { "main", "master" },

    -- ชื่อไฟล์ตัวดัมพ์ที่อาจมีใน repo (ลองตามลำดับ)
    Files = {
        "2K_ScriptDumper_v2.lua",
        "2K_ScriptDumper_v2_lua__1_.txt",
        "2K_ScriptDumper_v2.txt",
        "2K_ScriptDumper_v2_lua.txt",
    },

    LocalFile   = "2K_ScriptDumper_v2.lua",
    PreferLocal = true,
}

local function notify(msg)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "2K Loader",
            Text = msg,
            Duration = 6,
        })
    end)
    print("[2K Loader] " .. msg)
end

local function looksLikeLua(src)
    -- กันกรณีได้หน้า 404 / HTML กลับมา
    if type(src) ~= "string" or #src < 50 then return false end
    if src:sub(1, 3) == "404" or src:find("<!DOCTYPE", 1, true) then return false end
    return true
end

local function fetchSource()
    -- 1) ไฟล์ในเครื่อง
    if Config.PreferLocal and isfile and readfile then
        local ok, exists = pcall(isfile, Config.LocalFile)
        if ok and exists then
            local okRead, src = pcall(readfile, Config.LocalFile)
            if okRead and looksLikeLua(src) then
                return src, "ไฟล์ในเครื่อง"
            end
        end
    end

    -- 2) GitHub: ลองทุก branch x ทุกชื่อไฟล์
    for _, branch in ipairs(Config.Branches) do
        for _, file in ipairs(Config.Files) do
            local url = ("https://raw.githubusercontent.com/%s/%s/%s/%s")
                :format(Config.User, Config.Repo, branch, file)
            local ok, src = pcall(function()
                return game:HttpGet(url)
            end)
            if ok and looksLikeLua(src) then
                return src, branch .. "/" .. file
            end
        end
    end

    return nil, "ไม่พบไฟล์ตัวดัมพ์ใน repo (เช็กชื่อไฟล์/ว่า repo เป็น Public)"
end

local src, from = fetchSource()
if not src then
    notify("ล้มเหลว: " .. tostring(from))
    return
end

local fn, compileErr = loadstring(src)
if not fn then
    notify("คอมไพล์ไม่ผ่าน: " .. tostring(compileErr))
    return
end

local ok, runErr = pcall(fn)
if ok then
    notify("โหลดสำเร็จ (" .. from .. ")")
else
    notify("รันไม่สำเร็จ: " .. tostring(runErr))
end
