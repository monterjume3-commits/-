--[[═══════════════════════════════════════════════════════════════
    2K | SCRIPT DUMPER v2  —  ดัมพ์โค้ดทุกสคริปต์ + บันทึกลงเครื่องจริง
    ✔ แก้บั๊กหลัก: makefolder สร้างได้ทีละชั้น -> ใช้ mkdirp สร้าง 2K_Dump/xxx ได้
    ✔ fallback: writefile -> appendfile(+delfile) ถ้า writefile ล้มเหลว
    ✔ เลือกพาธ/โฟลเดอร์ปลายทางได้ + แยกโฟลเดอร์ตาม Service
    ✔ ปุ่มทดสอบเขียนไฟล์ + คัดลอกพาธ + ยกเลิกการดัมพ์
═══════════════════════════════════════════════════════════════]]

if getgenv().TwoK then pcall(getgenv().TwoK.Stop) end

local Hub = {
    Running = true,
    Dumping = false,
    Cancel = false,
    Conns = {},
    LastText = "",
    LastCount = 0,
    LastFolder = "",
    LastFiles = 0,
    Flags = {
        Scope = "ทั้งเกม",
        Hidden = true,
        Modules = true,
        Mode = "ไฟล์แยก + รวมไฟล์",
        PathPreset = "2K_Dump/<PlaceId>_<GameName>",
        ByService = false,
        AutoCopy = false,
    },
}
getgenv().TwoK = Hub

local Players = game:GetService("Players")
local LP = Players.LocalPlayer

local UI = loadstring(game:HttpGet("https://ai.zeinstore.xyz/prism.luau"))()
Hub.UI = UI

function Hub.Stop()
    Hub.Running = false
    Hub.Cancel = true
    for _, c in ipairs(Hub.Conns) do pcall(function() c:Disconnect() end) end
    Hub.Conns = {}
    pcall(function() UI:Destroy() end)
    if getgenv().TwoK == Hub then getgenv().TwoK = nil end
end

UI:SetTitle("2K | SCRIPT DUMPER")
UI:SetStatus("พร้อมดัมพ์")

--══ helpers ══--
local hasWrite  = (type(writefile) == "function")
local hasAppend = (type(appendfile) == "function")
local hasDel    = (type(delfile) == "function")
local hasIsFile = (type(isfile) == "function")
local hasMkdir  = (type(makefolder) == "function")
local hasIsDir  = (type(isfolder) == "function")

local function sanitize(name)
    name = tostring(name or "unnamed")
    name = name:gsub("[\\/:%*%?\"<>|]", "_")
    name = name:gsub("%s+", " ")
    if #name > 110 then name = name:sub(1, 110) end
    if name == "" then name = "unnamed" end
    return name
end

local function fullName(inst)
    local ok, n = pcall(function() return inst:GetFullName() end)
    if ok and type(n) == "string" and n ~= "" then return n end
    return inst.Name
end

local function kind(inst)
    if inst:IsA("ModuleScript") then return "ModuleScript" end
    if inst:IsA("LocalScript") then return "LocalScript" end
    return "Script"
end

local function dirExists(p)
    if not hasIsDir then return false end
    local ok, r = pcall(isfolder, p)
    return ok and r == true
end

-- สร้างโฟลเดอร์แบบไล่ทีละชั้น (makefolder ปกติสร้างได้ชั้นเดียว)
local function mkdirp(path)
    if not hasMkdir then return false end
    if dirExists(path) then return true end
    local acc = ""
    for part in string.gmatch(path, "[^/]+") do
        acc = (acc == "" and part) or (acc .. "/" .. part)
        if not dirExists(acc) then pcall(makefolder, acc) end
    end
    if hasIsDir then return dirExists(path) end
    return true
end

-- เขียนไฟล์: writefile ก่อน ถ้าพังลอง appendfile
local function writeFile(path, content)
    if not hasWrite then return false, "executor ไม่มี writefile" end
    local ok, err = pcall(writefile, path, content)
    if ok then return true, path end
    if hasAppend then
        if hasDel and hasIsFile then pcall(function() if isfile(path) then delfile(path) end end) end
        local ok2, err2 = pcall(appendfile, path, content)
        if ok2 then return true, path end
        return false, tostring(err2)
    end
    return false, tostring(err)
end

local decompiler
if type(decompile) == "function" then
    decompiler = decompile
elseif type(getsource) == "function" then
    decompiler = getsource
else
    decompiler = function(inst) return inst.Source end
end

local rootsMap = {
    ["ทั้งเกม"] = game,
    ["ReplicatedStorage"] = game:GetService("ReplicatedStorage"),
    ["ReplicatedFirst"] = game:GetService("ReplicatedFirst"),
    ["StarterGui"] = game:GetService("StarterGui"),
    ["StarterPlayer"] = game:GetService("StarterPlayer"),
    ["Workspace"] = workspace,
    ["PlayerScripts"] = (LP and LP:FindFirstChild("PlayerScripts")) or nil,
    ["PlayerGui"] = (LP and LP:FindFirstChild("PlayerGui")) or nil,
}

local function buildBase()
    local pid = tostring(game.PlaceId)
    local gname = sanitize(game.Name)
    local preset = Hub.Flags.PathPreset
    if preset == "2K_Dump/<GameName>" then
        return "2K_Dump/" .. gname
    elseif preset == "2K_Dump/<PlaceId>" then
        return "2K_Dump/" .. pid
    elseif preset == "2K_Dump/<PlaceId>_<GameName>_<เวลา>" then
        return "2K_Dump/" .. pid .. "_" .. gname .. "_" .. os.date("%Y%m%d_%H%M%S")
    elseif preset == "2K_Dump/latest (เขียนทับ)" then
        return "2K_Dump/latest"
    end
    return "2K_Dump/" .. pid .. "_" .. gname
end

--══ collect ══--
local function collect()
    local list, seen = {}, {}
    local function add(s)
        if typeof(s) ~= "Instance" then return end
        if not s:IsA("LuaSourceContainer") then return end
        if not Hub.Flags.Modules and s:IsA("ModuleScript") then return end
        if seen[s] then return end
        seen[s] = true
        list[#list + 1] = s
    end

    local scope = Hub.Flags.Scope or "ทั้งเกม"
    if scope == "ทั้งเกม" then
        for _, d in ipairs(game:GetDescendants()) do add(d) end
    else
        local root = rootsMap[scope]
        if root then
            add(root)
            for _, d in ipairs(root:GetDescendants()) do add(d) end
        end
    end

    if Hub.Flags.Hidden then
        if type(getnilinstances) == "function" then
            pcall(function() for _, d in ipairs(getnilinstances()) do add(d) end end)
        end
        if type(getinstances) == "function" then
            pcall(function() for _, d in ipairs(getinstances()) do add(d) end end)
        end
        if type(getloadedmodules) == "function" then
            pcall(function() for _, m in ipairs(getloadedmodules()) do add(m) end end)
        end
        if type(getreg) == "function" then
            pcall(function()
                for _, v in pairs(getreg()) do
                    if typeof(v) == "Instance" and v:IsA("LuaSourceContainer") then add(v) end
                end
            end)
        end
    end
    return list
end

--══ main dump ══--
local function doDump(save, copy)
    if Hub.Dumping then
        UI:Notify({ Title = "Dumper", Text = "กำลังดัมพ์อยู่ รอสักครู่...", Duration = 3 })
        return
    end
    Hub.Dumping = true
    Hub.Cancel = false

    task.spawn(function()
        local okAll, errAll = pcall(function()
            UI:SetStatus("กำลังเก็บรายชื่อสคริปต์...")
            local list = collect()
            local total = #list
            if total == 0 then
                UI:SetStatus("ไม่พบสคริปต์")
                UI:Notify({ Title = "Dumper", Text = "ไม่พบสคริปต์ในขอบเขตที่เลือก", Duration = 5 })
                return
            end

            local base = buildBase()
            local canSave = save and hasWrite
            local folderOk = false
            if canSave then
                folderOk = mkdirp(base)
            end

            local splitMode = (Hub.Flags.Mode ~= "รวมไฟล์เดียว")
            local writeCombined = (Hub.Flags.Mode ~= "ไฟล์แยกเท่านั้น")

            local combined, index = {}, {}
            local okCount, failCount, writeFail, bytes, filesWritten = 0, 0, 0, 0, 0
            local firstWriteErr = nil

            for i, s in ipairs(list) do
                if not Hub.Running or Hub.Cancel then break end
                local path = fullName(s)
                local src
                local dok, res = pcall(decompiler, s)
                if dok and type(res) == "string" and res ~= "" then
                    src = res
                    okCount = okCount + 1
                else
                    src = "-- [DECOMPILE FAILED] " .. tostring(res)
                    failCount = failCount + 1
                end
                bytes = bytes + #src

                local chunk = string.format(
                    "--==[ %s #%d ]==--\n-- Path: %s\n%s\n\n",
                    kind(s), i, path, src
                )
                combined[#combined + 1] = chunk
                index[#index + 1] = string.format("#%04d  %-14s %s  (%d bytes)", i, kind(s), path, #src)

                if canSave and folderOk and splitMode then
                    local dir = base
                    if Hub.Flags.ByService then
                        local svc = path:match("^([^%.]+)") or "Misc"
                        dir = base .. "/" .. sanitize(svc)
                        mkdirp(dir)
                    end
                    local fname = dir .. "/" .. string.format("%04d_%s.lua", i, sanitize(path))
                    local wok, werr = writeFile(fname, chunk)
                    if wok then
                        filesWritten = filesWritten + 1
                    else
                        writeFail = writeFail + 1
                        firstWriteErr = firstWriteErr or tostring(werr)
                    end
                end

                if i % 10 == 0 or i == total then
                    UI:SetStatus(string.format("ดัมพ์แล้ว %d/%d  (%d KB)", i, total, math.floor(bytes / 1024)))
                    task.wait()
                end
            end

            local text = table.concat(combined, "")
            Hub.LastText = text
            Hub.LastCount = total
            Hub.LastFolder = base

            local savedMsg = "ไม่มี writefile (ใช้ปุ่มคัดลอกแทน)"
            if canSave then
                if not folderOk then
                    savedMsg = "สร้างโฟลเดอร์ไม่ได้: " .. base
                else
                    local wrote = 0
                    if writeCombined then
                        local aok, aerr = writeFile(base .. "/_ALL_SCRIPTS.lua", text)
                        if aok then wrote = wrote + 1 else firstWriteErr = firstWriteErr or tostring(aerr) end
                    end
                    local iok = writeFile(base .. "/_INDEX.txt", table.concat(index, "\n"))
                    if iok then wrote = wrote + 1 end
                    local manifest = string.format(
                        '{\n  "placeId": %d,\n  "game": %q,\n  "date": %q,\n  "total": %d,\n  "ok": %d,\n  "failed": %d,\n  "bytes": %d,\n  "files": %d\n}\n',
                        game.PlaceId, game.Name, os.date("%Y-%m-%d %H:%M:%S"), total, okCount, failCount, bytes, filesWritten
                    )
                    if writeFile(base .. "/_MANIFEST.json", manifest) then wrote = wrote + 1 end

                    Hub.LastFiles = filesWritten
                    savedMsg = string.format("บันทึก %d ไฟล์ -> %s", filesWritten + wrote, base)
                    if writeFail > 0 then
                        savedMsg = savedMsg .. string.format("  (เขียนพลาด %d: %s)", writeFail, tostring(firstWriteErr))
                    end
                end
            end

            if copy and type(setclipboard) == "function" then
                pcall(setclipboard, text)
                savedMsg = savedMsg .. "  + คัดลอก Clipboard แล้ว"
            end

            UI:SetStatus(string.format("เสร็จ: %d สคริปต์ (%d KB)", total, math.floor(bytes / 1024)))
            UI:Notify({
                Title = "Dumper เสร็จแล้ว",
                Text = string.format("ทั้งหมด %d | สำเร็จ %d | ล้มเหลว %d | %.1f KB\n%s", total, okCount, failCount, bytes / 1024, savedMsg),
                Duration = 12,
            })
            print(("[2K Dumper] total=%d ok=%d fail=%d bytes=%d folder=%s"):format(total, okCount, failCount, bytes, base))
        end)

        Hub.Dumping = false
        if not okAll then
            UI:SetStatus("error")
            UI:Notify({ Title = "Dumper Error", Text = tostring(errAll), Duration = 8 })
            warn("[2K Dumper] " .. tostring(errAll))
        end
    end)
end

--══ UI ══--
local Main = UI:Tab("DUMPER")

local S1 = Main:Section("ตั้งค่าการดัมพ์")
S1:Dropdown({
    Name = "ขอบเขต",
    Options = { "ทั้งเกม", "ReplicatedStorage", "ReplicatedFirst", "StarterGui", "StarterPlayer", "Workspace", "PlayerScripts", "PlayerGui" },
    Default = "ทั้งเกม",
    Callback = function(v) Hub.Flags.Scope = v end,
})
S1:Dropdown({
    Name = "โหมดบันทึก",
    Options = { "ไฟล์แยก + รวมไฟล์", "รวมไฟล์เดียว", "ไฟล์แยกเท่านั้น" },
    Default = "ไฟล์แยก + รวมไฟล์",
    Callback = function(v) Hub.Flags.Mode = v end,
})
S1:Dropdown({
    Name = "โฟลเดอร์ปลายทาง",
    Options = { "2K_Dump/<PlaceId>_<GameName>", "2K_Dump/<GameName>", "2K_Dump/<PlaceId>", "2K_Dump/<PlaceId>_<GameName>_<เวลา>", "2K_Dump/latest (เขียนทับ)" },
    Default = "2K_Dump/<PlaceId>_<GameName>",
    Callback = function(v) Hub.Flags.PathPreset = v end,
})
S1:Toggle({
    Name = "แยกโฟลเดอร์ตาม Service",
    Desc = "เช่น 2K_Dump/xxx/ReplicatedStorage/...",
    Default = false,
    Callback = function(v) Hub.Flags.ByService = v end,
})
S1:Toggle({
    Name = "รวม Hidden / Nil Instances",
    Desc = "getnilinstances + getinstances + getloadedmodules + getreg",
    Default = true,
    Callback = function(v) Hub.Flags.Hidden = v end,
})
S1:Toggle({
    Name = "รวม ModuleScript",
    Default = true,
    Callback = function(v) Hub.Flags.Modules = v end,
})
S1:Toggle({
    Name = "คัดลอกลง Clipboard อัตโนมัติ",
    Default = false,
    Callback = function(v) Hub.Flags.AutoCopy = v end,
})

local S2 = Main:Section("ทำงาน")
S2:Button({
    Name = "เริ่มดัมพ์ + บันทึกไฟล์",
    Desc = "สร้างโฟลเดอร์ให้อัตโนมัติ (mkdirp)",
    Callback = function() doDump(true, Hub.Flags.AutoCopy) end,
})
S2:Button({
    Name = "ดัมพ์ + คัดลอกทั้งหมด",
    Desc = "บันทึกไฟล์และ copy โค้ดรวมลง Clipboard",
    Callback = function() doDump(true, true) end,
})
S2:Button({
    Name = "ทดสอบเขียนไฟล์ (Test Write)",
    Desc = "เช็กว่า executor เขียนไฟล์ลงเครื่องได้จริงไหม",
    Callback = function()
        if not hasWrite then
            UI:Notify({ Title = "Test Write", Text = "executor นี้ไม่มี writefile — บันทึกลงเครื่องไม่ได้", Duration = 6 })
            return
        end
        local base = buildBase()
        local okDir = mkdirp(base)
        local p = base .. "/_TEST.txt"
        local ok, err = writeFile(p, "2K test write " .. os.date("%Y-%m-%d %H:%M:%S"))
        if ok then
            UI:Notify({ Title = "Test Write ✔", Text = "เขียนสำเร็จ: " .. p, Duration = 8 })
            print("[2K Dumper] test write OK -> " .. p)
        else
            UI:Notify({ Title = "Test Write ✘", Text = "ล้มเหลว: " .. tostring(err) .. (okDir and "" or " (สร้างโฟลเดอร์ไม่ได้)"), Duration = 8 })
            warn("[2K Dumper] test write FAIL -> " .. tostring(err))
        end
    end,
})
S2:Button({
    Name = "คัดลอกพาธโฟลเดอร์ล่าสุด",
    Callback = function()
        local p = Hub.LastFolder ~= "" and Hub.LastFolder or buildBase()
        if type(setclipboard) == "function" then
            pcall(setclipboard, p)
            UI:Notify({ Title = "Dumper", Text = "คัดลอกพาธแล้ว: " .. p, Duration = 5 })
        else
            UI:Notify({ Title = "Dumper", Text = p, Duration = 6 })
        end
    end,
})
S2:Button({
    Name = "คัดลอกผลที่ดัมพ์ล่าสุด",
    Desc = "ไม่ต้องดัมพ์ใหม่ ใช้ผลเดิม",
    Callback = function()
        if Hub.LastText == "" then
            UI:Notify({ Title = "Dumper", Text = "ยังไม่มีผลลัพธ์ กดดัมพ์ก่อน", Duration = 4 })
            return
        end
        if type(setclipboard) == "function" then
            pcall(setclipboard, Hub.LastText)
            UI:Notify({ Title = "Dumper", Text = string.format("คัดลอก %d สคริปต์ (%.1f KB) แล้ว", Hub.LastCount, #Hub.LastText / 1024), Duration = 5 })
        else
            UI:Notify({ Title = "Dumper", Text = "executor นี้ไม่มี setclipboard", Duration = 5 })
        end
    end,
})
S2:Button({
    Name = "ยกเลิกการดัมพ์",
    Callback = function()
        Hub.Cancel = true
        UI:Notify({ Title = "Dumper", Text = "สั่งยกเลิกแล้ว", Duration = 3 })
    end,
})

S2:Label(hasWrite and "writefile ✔ พร้อมบันทึกลงเครื่อง" or "writefile ✘ ไม่พบ — ใช้ปุ่มคัดลอกแทน")
S2:Label(hasMkdir and "makefolder ✔ (ใช้ mkdirp สร้างหลายชั้น)" or "makefolder ✘ โฟลเดอร์อาจสร้างไม่ได้")
S2:Label("สคริปต์ฝั่ง Server ที่ client มองไม่เห็นจะขึ้น DECOMPILE FAILED")

-- Anti-AFK
if LP then
    Hub.Conns[#Hub.Conns + 1] = LP.Idled:Connect(function()
        if type(virtualuser) == "table" and type(virtualuser.CaptureController) == "function" then
            pcall(function()
                virtualuser:CaptureController()
                virtualuser:ClickButton2(Vector2.new())
            end)
        end
    end)
end

UI:AddSettingsTab()
UI:Toggle(true)
