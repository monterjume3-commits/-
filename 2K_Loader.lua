--[[═══════════════════════════════════════════════
    2K | LOADER  —  โหลด 2K_ScriptDumper_v2
    ลำดับการโหลด:
      1) อ่านจากไฟล์ในเครื่อง (workspace) ถ้ามี
      2) ถ้าไม่มี -> โหลดจากลิงก์ (Url)
═══════════════════════════════════════════════]]

local Config = {
    -- ใส่ลิงก์ raw ของสคริปต์ (เช่น GitHub raw / Pastebin raw)
    Url = "https://raw.githubusercontent.com/USER/REPO/main/2K_ScriptDumper_v2.lua",

    -- ชื่อไฟล์ในโฟลเดอร์ workspace ของ executor
    LocalFile = "2K_ScriptDumper_v2.lua",

    -- true = ลองอ่านไฟล์ในเครื่องก่อน
    PreferLocal = true,
}

local function notify(msg)
    pcall(function()
        game:GetService("StarterGui"):SetCore("SendNotification", {
            Title = "2K Loader",
            Text = msg,
            Duration = 5,
        })
    end)
    print("[2K Loader] " .. msg)
end

local function fetchSource()
    -- 1) ไฟล์ในเครื่อง
    if Config.PreferLocal and isfile and readfile then
        local ok, exists = pcall(isfile, Config.LocalFile)
        if ok and exists then
            local okRead, src = pcall(readfile, Config.LocalFile)
            if okRead and type(src) == "string" and #src > 0 then
                return src, "ไฟล์ในเครื่อง"
            end
        end
    end

    -- 2) ลิงก์
    if Config.Url ~= "" and not Config.Url:find("USER/REPO", 1, true) then
        local okGet, src = pcall(function()
            return game:HttpGet(Config.Url)
        end)
        if okGet and type(src) == "string" and #src > 0 then
            return src, "ลิงก์"
        end
        return nil, "โหลดจากลิงก์ไม่สำเร็จ"
    end

    return nil, "ไม่พบไฟล์ " .. Config.LocalFile .. " และยังไม่ได้ตั้งค่า Url"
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
    notify("โหลดสำเร็จ (จาก" .. from .. ")")
else
    notify("รันไม่สำเร็จ: " .. tostring(runErr))
end
