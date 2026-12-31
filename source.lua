
local function svc(name)
    local s = game:GetService(name)
    if cloneref then
        local ok, c = pcall(cloneref, s)
        if ok and c then return c end
    end
    return s
end

local Players          = svc("Players")
local TweenService     = svc("TweenService")
local UserInputService = svc("UserInputService")
local RunService       = svc("RunService")
local CoreGui          = svc("CoreGui")
local HttpService      = svc("HttpService")
local Lighting         = svc("Lighting")
local ContextActionService = svc("ContextActionService")
local LogService       = svc("LogService")
local ScriptContext    = svc("ScriptContext")


if not game:IsLoaded() then pcall(function() game.Loaded:Wait() end) end
local LocalPlayer = Players.LocalPlayer
if not LocalPlayer then
    repeat task.wait() until Players.LocalPlayer
    LocalPlayer = Players.LocalPlayer
end

----------------------------------------------------------------------
-- Executor compatibility layer
-- Every executor function is optional. Missing ones fall back to something that still works:
--   files     -> in-memory store (configs work for the session)
--   http      -> HttpGet -> request/http_request/syn.request/... -> HttpGetAsync -> HttpService
--   clipboard -> setclipboard / toclipboard / set_clipboard / Clipboard.set / syn.write_clipboard
--   gui mount -> gethui -> CoreGui -> PlayerGui
--   images    -> need writefile + getcustomasset, otherwise skipped (drawn icons stay)
----------------------------------------------------------------------
local Compat = {}
do
    local mem = { files = {}, folders = {} }
    local function has(f) return f ~= nil and f ~= false end
    local function norm(p) return (tostring(p):gsub("\\", "/")) end

    Compat.canFiles  = has(writefile) and has(readfile) and has(isfile)
    Compat.canAssets = has(writefile) and (has(getcustomasset) or has(getsynasset))

    do
        local ok, name = pcall(function() if identifyexecutor then return (identifyexecutor()) end end)
        Compat.executor = (ok and name) and tostring(name) or "Unknown"
    end

    ---------------------------------------------- files
    function Compat.makefolder(p)
        p = norm(p)
        local acc = ""
        for seg in p:gmatch("[^/]+") do
            acc = acc == "" and seg or (acc .. "/" .. seg)
            if has(makefolder) then
                local ok, ex = pcall(function() return has(isfolder) and isfolder(acc) end)
                if not (ok and ex) then pcall(makefolder, acc) end
            end
            mem.folders[acc] = true
        end
    end
    function Compat.isfolder(p)
        p = norm(p)
        if has(isfolder) then
            local ok, r = pcall(isfolder, p)
            if ok and r then return true end
        end
        return mem.folders[p] == true
    end
    function Compat.writefile(p, data)
        p = norm(p)
        mem.files[p] = tostring(data)
        if has(writefile) then
            local folder = p:match("^(.*)/[^/]+$")
            if folder then Compat.makefolder(folder) end
            local ok = pcall(writefile, p, data)
            return true, ok          -- (saved, persisted to disk)
        end
        return true, false
    end
    function Compat.isfile(p)
        p = norm(p)
        if has(isfile) then
            local ok, r = pcall(isfile, p)
            if ok and r then return true end
        end
        return mem.files[p] ~= nil
    end
    function Compat.readfile(p)
        p = norm(p)
        if has(readfile) then
            local ok, r = pcall(readfile, p)
            if ok and type(r) == "string" then return r end
        end
        return mem.files[p]
    end
    function Compat.delfile(p)
        p = norm(p)
        mem.files[p] = nil
        if has(delfile) then pcall(delfile, p) end
        return true
    end
    function Compat.listfiles(folder)
        folder = norm(folder)
        local out, seen = {}, {}
        if has(listfiles) then
            local ok, r = pcall(listfiles, folder)
            if ok and type(r) == "table" then
                for _, f in ipairs(r) do
                    f = norm(f)
                    if not seen[f] then seen[f] = true; out[#out + 1] = f end
                end
            end
        end
        for f in pairs(mem.files) do
            if f:sub(1, #folder + 1) == folder .. "/" and not seen[f] then
                seen[f] = true; out[#out + 1] = f
            end
        end
        return out
    end

    ---------------------------------------------- http
    local function requestFns()
        local list = {}
        if syn and syn.request then list[#list + 1] = syn.request end
        if http and http.request then list[#list + 1] = http.request end
        if fluxus and fluxus.request then list[#list + 1] = fluxus.request end
        if has(http_request) then list[#list + 1] = http_request end
        if has(request) then list[#list + 1] = request end
        return list
    end
    Compat.canHttp = function()
        if #requestFns() > 0 then return true end
        return pcall(function() return game.HttpGet end) and true or false
    end
    function Compat.get(url)
        local function good(r) return type(r) == "string" and #r > 0 end
        local ok, res = pcall(function() return game:HttpGet(url) end)
        if ok and good(res) then return res end
        for _, fn in ipairs(requestFns()) do
            local ok2, r = pcall(fn, { Url = url, Method = "GET" })
            if ok2 and type(r) == "table" and good(r.Body) and (r.StatusCode == nil or (r.StatusCode >= 200 and r.StatusCode < 300)) then
                return r.Body
            end
        end
        ok, res = pcall(function() return game:HttpGetAsync(url) end)
        if ok and good(res) then return res end
        ok, res = pcall(function() return HttpService:GetAsync(url) end)
        if ok and good(res) then return res end
    end

    ---------------------------------------------- clipboard
    local function clipFns()
        local list = {}
        if has(setclipboard) then list[#list + 1] = setclipboard end
        if has(toclipboard) then list[#list + 1] = toclipboard end
        if has(set_clipboard) then list[#list + 1] = set_clipboard end
        if Clipboard and Clipboard.set then list[#list + 1] = Clipboard.set end
        if syn and syn.write_clipboard then list[#list + 1] = syn.write_clipboard end
        return list
    end
    Compat.canClip = function() return #clipFns() > 0 end
    function Compat.copy(text)
        text = tostring(text)
        for _, fn in ipairs(clipFns()) do
            if pcall(fn, text) then return true end
        end
        return false
    end

    ---------------------------------------------- gui mount
    function Compat.mountGui(g)
        if syn and syn.protect_gui then pcall(syn.protect_gui, g)
        elseif has(protect_gui) then pcall(protect_gui, g)
        elseif has(protectgui) then pcall(protectgui, g) end

        if has(gethui) then
            local ok = pcall(function() g.Parent = gethui() end)
            if ok and g.Parent then return "gethui" end
        end
        local ok = pcall(function() g.Parent = CoreGui end)
        if ok and g.Parent then return "CoreGui" end
        g.Parent = LocalPlayer:FindFirstChildOfClass("PlayerGui") or LocalPlayer:WaitForChild("PlayerGui", 15)
        return "PlayerGui"
    end

    ---------------------------------------------- report
    function Compat.report()
        return {
            Executor  = Compat.executor,
            Files     = Compat.canFiles,       -- configs persist on disk (otherwise: this session only)
            Assets    = Compat.canAssets,      -- web images (anime icons / backgrounds / social pictures)
            Http      = Compat.canHttp(),
            Clipboard = Compat.canClip(),
            HiddenUI  = has(gethui),
            CloneRef  = has(cloneref),
        }
    end
end

local Yqantg = {
    Version      = "4.0.0",
    Depth        = 1,        -- 3D intensity (0 = flat, 1 = default, 1.5 = max)
    Parallax     = true,     -- window follows cursor with depth
    BlurEnabled  = true,     -- backdrop blur while a window is open
    PhysicsUI    = true,     -- open / close: everything drops in and falls out with real gravity + bounce
    RandomFX     = true,     -- random premium effect on every click / toggle / tab
    RandomFXHover = true,    -- small random sparkle when hovering a button
    SoundEnabled = true,
    SoundVolume  = 1,        -- 0..1.5 multiplier for all sound cues
    Tooltips     = true,
    Tiles        = true,     -- consecutive toggles / buttons share a row (2-up tiles)
    AutoLoad     = true,     -- apply the saved auto-load config once the script has built its UI
    BlockInput   = true,     -- sink camera / game input while the pointer is over the UI
    Decor        = false,     -- outer HUD (photo cards / brackets / sparks outside the window)
    AnimeGender  = "Both",   -- "Both" | "Girl" | "Boy" | "Flower" | "Space" | "Scenery" | "City" | "Mix"
    AnimeCustom  = { Girl = {}, Boy = {}, Flower = {}, Space = {}, Scenery = {}, City = {} },  -- your own pictures (rbxassetid / url)
    GalleryRotate   = true,  -- outer photo cards swap pictures by themselves
    GalleryInterval = 30,    -- seconds between swaps
    ConfigPerGame   = false, -- true = profiles are stored per PlaceId
    AnimeIcons   = false,     -- random anime-girl images for notify icons / orb (needs writefile + getcustomasset)
    Icons        = {},       -- Icons.Notify / Icons.Orb = id | url | {list} | false (off) ; nil = random anime
    ImageFolder  = "YqantgUI/img",
    SoundIds     = { Click = "rbxassetid://6895079853",   -- every click / interaction in the UI
                     Tab   = "rbxassetid://6895079853" },  -- tab switch (own id optional; default = Click id, higher pitch)
    IntroSounds  = {                                       -- Black Flash intro (swap for your own ids; set a key to false to mute it)
        Crack   = "rbxasset://sounds/swordslash.wav",           -- lightning cracking (strikes + ambient)
        Impact  = "rbxasset://sounds/impact_explosion_03.mp3",  -- the big boom when the title slams in / final strike
        Shard   = "rbxasset://sounds/electronicpingshort.wav",  -- tiny pitched-up pings = glass shards raining down
        Slash   = "rbxasset://sounds/swordslash.wav",           -- the diagonal slash that splits the screen
    },
    Flags        = {},
    Options      = {},
    Windows      = {},
    CurrentTheme = "System",
    Style        = "HyperOS",   -- "Float" (no frame, luxe) | "HyperOS" (soft light glass islands) | "Classic" (old neon look)
    TapOutsideToClose = false,
    Island       = true,      -- Dynamic Island pill at the top of the screen
    ConfigFolder = "YqantgUI",
    _themed  = {},
    _refresh = {},
    _conns   = {},
}

----------------------------------------------------------------------
-- Themes
----------------------------------------------------------------------
Yqantg.Themes = {
    System = {
        Accent = Color3.fromRGB(245, 245, 245), Accent2 = Color3.fromRGB(105, 105, 110),
        Glow1  = Color3.fromRGB(255, 255, 255), Glow2   = Color3.fromRGB(0, 0, 0),
        Btn1   = Color3.fromRGB(78, 78, 82),    Btn2    = Color3.fromRGB(12, 12, 13),
        Bg     = Color3.fromRGB(7, 7, 8),       Side    = Color3.fromRGB(13, 13, 14),
        Panel  = Color3.fromRGB(20, 20, 22),    Element = Color3.fromRGB(31, 31, 34),
        Stroke = Color3.fromRGB(110, 110, 116), Text    = Color3.fromRGB(246, 246, 248),
        SubText= Color3.fromRGB(158, 158, 164),
    },
    Onyx = {
        Accent = Color3.fromRGB(252, 252, 254), Accent2 = Color3.fromRGB(158, 160, 170),
        Glow1  = Color3.fromRGB(255, 255, 255), Glow2   = Color3.fromRGB(0, 0, 0),
        Btn1   = Color3.fromRGB(84, 84, 92),    Btn2    = Color3.fromRGB(15, 15, 18),
        Bg     = Color3.fromRGB(6, 6, 7),       Side    = Color3.fromRGB(11, 11, 13),
        Panel  = Color3.fromRGB(16, 16, 18),    Element = Color3.fromRGB(25, 25, 28),
        Stroke = Color3.fromRGB(62, 62, 68),    Text    = Color3.fromRGB(246, 246, 248),
        SubText= Color3.fromRGB(140, 140, 148),
    },
    Steel = {
        Accent = Color3.fromRGB(232, 235, 241), Accent2 = Color3.fromRGB(118, 124, 138),
        Glow1  = Color3.fromRGB(240, 244, 252), Glow2   = Color3.fromRGB(2, 3, 6),
        Btn1   = Color3.fromRGB(74, 78, 90),    Btn2    = Color3.fromRGB(17, 18, 22),
        Bg     = Color3.fromRGB(9, 10, 12),     Side    = Color3.fromRGB(14, 15, 18),
        Panel  = Color3.fromRGB(20, 21, 25),    Element = Color3.fromRGB(29, 30, 35),
        Stroke = Color3.fromRGB(68, 72, 82),    Text    = Color3.fromRGB(240, 242, 246),
        SubText= Color3.fromRGB(144, 149, 162),
    },
    Obsidian = {
        Accent = Color3.fromRGB(255, 255, 255), Accent2 = Color3.fromRGB(125, 125, 130),
        Glow1  = Color3.fromRGB(255, 255, 255), Glow2   = Color3.fromRGB(0, 0, 0),
        Btn1   = Color3.fromRGB(62, 62, 68),    Btn2    = Color3.fromRGB(14, 14, 16),
        Bg     = Color3.fromRGB(8, 8, 9),       Side    = Color3.fromRGB(13, 13, 15),
        Panel  = Color3.fromRGB(18, 18, 20),    Element = Color3.fromRGB(26, 26, 29),
        Stroke = Color3.fromRGB(62, 62, 68),    Text    = Color3.fromRGB(245, 245, 247),
        SubText= Color3.fromRGB(140, 140, 148),
    },
    Eclipse = {
        Accent = Color3.fromRGB(240, 240, 240), Accent2 = Color3.fromRGB(90, 90, 94),
        Glow1  = Color3.fromRGB(255, 255, 255), Glow2   = Color3.fromRGB(0, 0, 0),
        Btn1   = Color3.fromRGB(44, 44, 48),    Btn2    = Color3.fromRGB(0, 0, 0),
        Bg     = Color3.fromRGB(0, 0, 0),       Side    = Color3.fromRGB(6, 6, 7),
        Panel  = Color3.fromRGB(11, 11, 12),    Element = Color3.fromRGB(18, 18, 20),
        Stroke = Color3.fromRGB(48, 48, 52),    Text    = Color3.fromRGB(255, 255, 255),
        SubText= Color3.fromRGB(120, 120, 126),
    },
    Graphite = {
        Accent = Color3.fromRGB(228, 228, 231), Accent2 = Color3.fromRGB(110, 110, 116),
        Glow1  = Color3.fromRGB(240, 240, 244), Glow2   = Color3.fromRGB(22, 22, 25),
        Btn1   = Color3.fromRGB(80, 80, 86),    Btn2    = Color3.fromRGB(30, 30, 33),
        Bg     = Color3.fromRGB(20, 20, 23),    Side    = Color3.fromRGB(26, 26, 30),
        Panel  = Color3.fromRGB(32, 32, 36),    Element = Color3.fromRGB(41, 41, 46),
        Stroke = Color3.fromRGB(80, 80, 88),    Text    = Color3.fromRGB(240, 240, 243),
        SubText= Color3.fromRGB(158, 158, 168),
    },
    Crimson = {
        Accent = Color3.fromRGB(255, 82, 96), Accent2 = Color3.fromRGB(200, 50, 70),
        Glow1  = Color3.fromRGB(255, 110, 120), Glow2   = Color3.fromRGB(20, 0, 2),
        Btn1   = Color3.fromRGB(96, 28, 38), Btn2    = Color3.fromRGB(22, 6, 9),
        Bg     = Color3.fromRGB(10, 5, 6), Side    = Color3.fromRGB(17, 8, 10),
        Panel  = Color3.fromRGB(24, 11, 14), Element = Color3.fromRGB(34, 16, 20),
        Stroke = Color3.fromRGB(84, 36, 44), Text    = Color3.fromRGB(255, 240, 241),
        SubText= Color3.fromRGB(170, 128, 134),
    },
    Ocean = {
        Accent = Color3.fromRGB(64, 170, 255), Accent2 = Color3.fromRGB(50, 120, 220),
        Glow1  = Color3.fromRGB(110, 200, 255), Glow2   = Color3.fromRGB(0, 6, 18),
        Btn1   = Color3.fromRGB(24, 60, 104), Btn2    = Color3.fromRGB(6, 14, 28),
        Bg     = Color3.fromRGB(5, 9, 15), Side    = Color3.fromRGB(8, 14, 23),
        Panel  = Color3.fromRGB(11, 20, 32), Element = Color3.fromRGB(16, 28, 44),
        Stroke = Color3.fromRGB(34, 62, 98), Text    = Color3.fromRGB(236, 246, 255),
        SubText= Color3.fromRGB(124, 148, 176),
    },
    Emerald = {
        Accent = Color3.fromRGB(52, 225, 140), Accent2 = Color3.fromRGB(30, 160, 100),
        Glow1  = Color3.fromRGB(110, 255, 184), Glow2   = Color3.fromRGB(0, 14, 8),
        Btn1   = Color3.fromRGB(20, 84, 56), Btn2    = Color3.fromRGB(5, 22, 14),
        Bg     = Color3.fromRGB(4, 10, 8), Side    = Color3.fromRGB(7, 17, 13),
        Panel  = Color3.fromRGB(10, 24, 18), Element = Color3.fromRGB(15, 34, 26),
        Stroke = Color3.fromRGB(32, 78, 58), Text    = Color3.fromRGB(234, 255, 244),
        SubText= Color3.fromRGB(122, 166, 142),
    },
    Violet = {
        Accent = Color3.fromRGB(170, 110, 255), Accent2 = Color3.fromRGB(120, 70, 220),
        Glow1  = Color3.fromRGB(200, 150, 255), Glow2   = Color3.fromRGB(10, 0, 22),
        Btn1   = Color3.fromRGB(60, 34, 110), Btn2    = Color3.fromRGB(14, 8, 28),
        Bg     = Color3.fromRGB(8, 6, 14), Side    = Color3.fromRGB(13, 9, 22),
        Panel  = Color3.fromRGB(19, 13, 32), Element = Color3.fromRGB(28, 19, 46),
        Stroke = Color3.fromRGB(66, 46, 108), Text    = Color3.fromRGB(246, 240, 255),
        SubText= Color3.fromRGB(150, 132, 182),
    },
    Sunset = {
        Accent = Color3.fromRGB(255, 150, 70), Accent2 = Color3.fromRGB(230, 80, 100),
        Glow1  = Color3.fromRGB(255, 190, 100), Glow2   = Color3.fromRGB(22, 4, 8),
        Btn1   = Color3.fromRGB(112, 44, 40), Btn2    = Color3.fromRGB(26, 10, 10),
        Bg     = Color3.fromRGB(12, 7, 7), Side    = Color3.fromRGB(20, 11, 10),
        Panel  = Color3.fromRGB(28, 15, 14), Element = Color3.fromRGB(40, 22, 20),
        Stroke = Color3.fromRGB(96, 54, 46), Text    = Color3.fromRGB(255, 243, 236),
        SubText= Color3.fromRGB(178, 140, 126),
    },
    Sakura = {
        Accent = Color3.fromRGB(255, 150, 200), Accent2 = Color3.fromRGB(220, 100, 160),
        Glow1  = Color3.fromRGB(255, 190, 226), Glow2   = Color3.fromRGB(22, 4, 14),
        Btn1   = Color3.fromRGB(104, 40, 76), Btn2    = Color3.fromRGB(26, 9, 19),
        Bg     = Color3.fromRGB(12, 6, 9), Side    = Color3.fromRGB(20, 10, 15),
        Panel  = Color3.fromRGB(28, 14, 21), Element = Color3.fromRGB(40, 20, 30),
        Stroke = Color3.fromRGB(96, 48, 74), Text    = Color3.fromRGB(255, 240, 248),
        SubText= Color3.fromRGB(176, 132, 152),
    },
    Gold = {
        Accent = Color3.fromRGB(255, 206, 84), Accent2 = Color3.fromRGB(214, 150, 40),
        Glow1  = Color3.fromRGB(255, 226, 140), Glow2   = Color3.fromRGB(20, 12, 0),
        Btn1   = Color3.fromRGB(100, 72, 18), Btn2    = Color3.fromRGB(24, 17, 4),
        Bg     = Color3.fromRGB(11, 9, 5), Side    = Color3.fromRGB(18, 14, 8),
        Panel  = Color3.fromRGB(26, 21, 12), Element = Color3.fromRGB(37, 30, 17),
        Stroke = Color3.fromRGB(92, 74, 34), Text    = Color3.fromRGB(255, 248, 232),
        SubText= Color3.fromRGB(176, 160, 124),
    },
    Cyber = {
        Accent = Color3.fromRGB(0, 255, 230), Accent2 = Color3.fromRGB(200, 30, 170),
        Glow1  = Color3.fromRGB(0, 255, 230), Glow2   = Color3.fromRGB(30, 0, 24),
        Btn1   = Color3.fromRGB(14, 70, 80), Btn2    = Color3.fromRGB(6, 8, 20),
        Bg     = Color3.fromRGB(5, 6, 13), Side    = Color3.fromRGB(8, 10, 21),
        Panel  = Color3.fromRGB(12, 14, 30), Element = Color3.fromRGB(18, 20, 42),
        Stroke = Color3.fromRGB(36, 60, 90), Text    = Color3.fromRGB(232, 255, 252),
        SubText= Color3.fromRGB(120, 160, 168),
    },
    Midnight = {
        Accent = Color3.fromRGB(120, 140, 255), Accent2 = Color3.fromRGB(90, 100, 220),
        Glow1  = Color3.fromRGB(160, 176, 255), Glow2   = Color3.fromRGB(0, 0, 16),
        Btn1   = Color3.fromRGB(34, 40, 96), Btn2    = Color3.fromRGB(8, 10, 28),
        Bg     = Color3.fromRGB(6, 7, 16), Side    = Color3.fromRGB(10, 12, 26),
        Panel  = Color3.fromRGB(14, 17, 36), Element = Color3.fromRGB(21, 25, 52),
        Stroke = Color3.fromRGB(44, 52, 110), Text    = Color3.fromRGB(238, 240, 255),
        SubText= Color3.fromRGB(130, 138, 182),
    },
    Mint = {
        Accent = Color3.fromRGB(140, 255, 214), Accent2 = Color3.fromRGB(60, 190, 175),
        Glow1  = Color3.fromRGB(180, 255, 232), Glow2   = Color3.fromRGB(0, 16, 14),
        Btn1   = Color3.fromRGB(24, 88, 84), Btn2    = Color3.fromRGB(6, 22, 22),
        Bg     = Color3.fromRGB(5, 11, 11), Side    = Color3.fromRGB(8, 18, 18),
        Panel  = Color3.fromRGB(12, 26, 26), Element = Color3.fromRGB(17, 37, 37),
        Stroke = Color3.fromRGB(36, 84, 82), Text    = Color3.fromRGB(236, 255, 252),
        SubText= Color3.fromRGB(124, 168, 164),
    },
}
local function th(a, a2, g1, g2, b1, b2, bg, side, panel, el, st, tx, sub)
    return { Accent = a, Accent2 = a2, Glow1 = g1, Glow2 = g2, Btn1 = b1, Btn2 = b2, Bg = bg, Side = side,
             Panel = panel, Element = el, Stroke = st, Text = tx, SubText = sub }
end
local C = Color3.fromRGB
Yqantg.Themes.Kurenai = th(C(255, 72, 140), C(150, 70, 255), C(255, 100, 170), C(22, 0, 14), C(170, 30, 90), C(28, 8, 20),
    C(8, 6, 12), C(13, 9, 18), C(19, 13, 26), C(28, 19, 38), C(84, 42, 98), C(252, 240, 248), C(166, 138, 176))
Yqantg.Themes.Shinobi = th(C(56, 225, 255), C(88, 110, 255), C(100, 240, 255), C(0, 10, 24), C(20, 90, 150), C(6, 14, 30),
    C(5, 8, 14), C(9, 13, 22), C(13, 19, 31), C(19, 28, 44), C(34, 74, 116), C(234, 248, 255), C(120, 152, 180))
Yqantg.Themes.Raiden = th(C(186, 104, 255), C(255, 214, 90), C(215, 150, 255), C(14, 4, 26), C(100, 50, 170), C(18, 10, 32),
    C(8, 5, 14), C(13, 9, 21), C(19, 14, 30), C(27, 20, 42), C(76, 52, 110), C(246, 240, 255), C(150, 134, 176))
Yqantg.Themes.Oni = th(C(255, 62, 62), C(255, 150, 40), C(255, 110, 70), C(26, 2, 2), C(160, 28, 28), C(26, 8, 8),
    C(9, 5, 5), C(15, 8, 8), C(22, 12, 12), C(32, 18, 18), C(96, 44, 40), C(255, 242, 238), C(176, 140, 134))
-- Luxe: black glass + champagne gold
Yqantg.Themes.Luxe = th(C(236, 206, 150), C(184, 144, 84), C(255, 240, 206), C(112, 86, 42), C(122, 94, 46), C(30, 24, 12),
    C(8, 8, 10), C(12, 12, 14), C(16, 16, 19), C(22, 22, 26), C(160, 130, 76), C(250, 246, 238), C(164, 156, 142))
-- Black Crimson: void-black glass, blood-red light, wine shadows (the default look)
Yqantg.Themes["Black Crimson"] = th(C(232, 30, 58), C(132, 6, 30), C(255, 62, 86), C(16, 0, 4), C(112, 10, 30), C(14, 2, 5),
    C(5, 2, 3), C(10, 4, 6), C(16, 7, 10), C(25, 10, 14), C(104, 24, 40), C(255, 240, 242), C(184, 126, 136))
-- HyperOS 4 "soft light glass" themes
Yqantg.Themes.HyperOS = th(C(122, 172, 255), C(196, 142, 255), C(255, 255, 255), C(96, 116, 180), C(74, 112, 224), C(30, 40, 92),
    C(14, 18, 34), C(20, 26, 48), C(30, 38, 66), C(42, 52, 86), C(120, 140, 200), C(244, 247, 255), C(152, 166, 204))
Yqantg.Themes["HyperOS Rose"] = th(C(255, 134, 184), C(255, 178, 130), C(255, 255, 255), C(170, 100, 140), C(224, 84, 140), C(80, 28, 56),
    C(26, 14, 24), C(36, 20, 34), C(50, 30, 48), C(66, 42, 64), C(190, 130, 168), C(255, 244, 250), C(196, 156, 184))
Yqantg.Themes["HyperOS Mint"] = th(C(112, 236, 204), C(112, 190, 255), C(255, 255, 255), C(90, 160, 150), C(52, 190, 160), C(18, 64, 70),
    C(10, 22, 26), C(14, 32, 38), C(22, 46, 54), C(32, 62, 72), C(100, 170, 170), C(240, 255, 252), C(140, 186, 184))
-- order shown in Settings > THEME (themes added later by you are appended alphabetically)
Yqantg.ThemeOrder = { "Black Crimson", "Luxe", "HyperOS", "HyperOS Rose", "HyperOS Mint", "Kurenai", "Shinobi", "Raiden", "Oni", "Onyx", "Steel", "Obsidian", "Eclipse", "Graphite", "Crimson", "Ocean", "Emerald", "Violet", "Sunset", "Sakura", "Gold", "Cyber", "Midnight", "Mint" }

-- status = shades of white / grey (the icons tell them apart)
local Status = {
    Success = { Color3.fromRGB(72, 240, 170), "check", "SUCCESS" },
    Error   = { Color3.fromRGB(255, 84, 128), "cross", "ERROR" },
    Warning = { Color3.fromRGB(255, 196, 80), "!", "WARNING" },
    Info    = { Color3.fromRGB(0, 224, 255), "i", "INFO" },
}

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------
local WHITE = Color3.new(1, 1, 1)

local function create(class, props, kids)
    local o = Instance.new(class)
    local parent
    for k, v in pairs(props or {}) do
        if k == "Parent" then parent = v else o[k] = v end
    end
    for _, c in ipairs(kids or {}) do c.Parent = o end
    if parent then o.Parent = parent end
    return o
end

local function resolve(key)
    local th = Yqantg.Themes[Yqantg.CurrentTheme]
    if key == "AccentGrad" then
        return ColorSequence.new(th.Accent, th.Accent2)
    elseif key == "GlowGrad" then
        -- comet: bright head fading into black (sharp, rotating border)
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0, th.Glow1),
            ColorSequenceKeypoint.new(0.35, th.Glow2),
            ColorSequenceKeypoint.new(0.65, th.Glow2),
            ColorSequenceKeypoint.new(1, th.Glow1),
        })
    elseif key == "TextGrad" then
        return ColorSequence.new({
            ColorSequenceKeypoint.new(0, th.Accent),
            ColorSequenceKeypoint.new(0.5, th.Accent2),
            ColorSequenceKeypoint.new(1, th.Accent),
        })
    elseif key == "BtnGrad" then
        return ColorSequence.new(th.Btn1, th.Btn2)
    end
    return th[key]
end

local function bind(inst, prop, key)
    inst[prop] = resolve(key)
    table.insert(Yqantg._themed, { inst, prop, key })
    return inst
end

local function onTheme(fn)
    table.insert(Yqantg._refresh, fn)
end

local function tween(o, t, p, style, dir)
    -- the text path no longer lives in CanvasGroups (they rasterise the UI to a low-res texture = blurry text);
    -- GroupTransparency only exists on a CanvasGroup, so it is dropped for plain frames
    if p.GroupTransparency ~= nil and not o:IsA("CanvasGroup") then
        local q = {}
        for k2, v2 in pairs(p) do if k2 ~= "GroupTransparency" then q[k2] = v2 end end
        p = q
    end
    local tw = TweenService:Create(o, TweenInfo.new(t, style or Enum.EasingStyle.Quint, dir or Enum.EasingDirection.Out), p)
    tw:Play()
    return tw
end

local function gt(o, v)          -- set GroupTransparency only where it exists
    if o:IsA("CanvasGroup") then o.GroupTransparency = v end
end

local function connect(signal, fn)
    local c = signal:Connect(fn)
    table.insert(Yqantg._conns, c)
    return c
end


local BLACK = Color3.new(0, 0, 0)
local SHADOW_IMG = "rbxassetid://6014261993"

-- soft drop shadow (9-slice). parent must NOT use a layout.
local function softShadow(parent, o)
    o = o or {}
    return create("ImageLabel", {
        Name = "Shadow", BackgroundTransparency = 1, Image = SHADOW_IMG, ImageColor3 = BLACK,
        ImageTransparency = o.transparency or 0.5, ScaleType = Enum.ScaleType.Slice,
        SliceCenter = Rect.new(49, 49, 450, 450), AnchorPoint = Vector2.new(.5, .5),
        Position = UDim2.new(.5, 0, .5, o.offset or 6),
        Size = UDim2.new(1, o.spread or 30, 1, o.spread or 30), ZIndex = o.z or 0, Parent = parent,
    })
end

-- light-on-top / dark-on-bottom edge (gives strokes a bevel)
local function bevelGrad(st)
    return create("UIGradient", { Color = ColorSequence.new(WHITE, Color3.fromRGB(105, 105, 110)), Rotation = 90, Parent = st })
end

-- sound cues
function Yqantg:_sfx(kind)
    if not self.SoundEnabled or not self._gui then return end
    local id = self.SoundIds[kind] or self.SoundIds.Click
    if not id then return end
    self._sfxN = (self._sfxN or 0) + 1   -- counts every cue (the global click hook uses it to avoid double sounds)
    local speed = ({ Click = 1, Toggle = 1.25, Open = 0.85, Close = 0.7, Notify = 1.5, Tab = 1.4 })[kind] or 1
    local snd = create("Sound", { SoundId = id, Volume = 0.9 * (self.SoundVolume or 1), PlaybackSpeed = speed, Parent = self._gui })
    pcall(function() snd:Play() end)
    task.delay(2.5, function() snd:Destroy() end)
end

-- backdrop blur
function Yqantg:_blur(size)
    if self.Panel3D then
        -- cinematic focus: the world melts out of focus and loses colour; closing brings it back slowly
        local on = (self.BlurEnabled and (size or 0) > 0) and true or false
        local L = game:GetService("Lighting")
        if on then
            if not (self._dof and self._dof.Parent) then
                self._dof = create("DepthOfFieldEffect", { FocusDistance = 6, InFocusRadius = 3, NearIntensity = 0,
                    FarIntensity = 0, Parent = L })
            end
            if not (self._cc and self._cc.Parent) then self._cc = create("ColorCorrectionEffect", { Parent = L }) end
            self._dof.Enabled, self._cc.Enabled = true, true
        end
        local dof, cc, t = self._dof, self._cc, on and 0.8 or 1.2
        if dof then tween(dof, t, { FarIntensity = on and 1 or 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut) end
        if cc then
            local tw = tween(cc, t, { Brightness = on and -0.08 or 0, Contrast = on and 0.08 or 0,
                Saturation = on and -0.65 or 0 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
            tw.Completed:Connect(function(state)
                if not on and state == Enum.PlaybackState.Completed then
                    cc.Enabled = false
                    if dof then dof.Enabled = false end
                end
            end)
        end
    end
    if not self.BlurEnabled or self.Panel3D then size = 0 end
    if not self._blurFx or not self._blurFx.Parent then
        local b = Instance.new("BlurEffect")
        b.Name = "YqantgBlur"; b.Size = 0
        pcall(function() b.Parent = Lighting end)
        self._blurFx = b
    end
    tween(self._blurFx, 0.45, { Size = size }, Enum.EasingStyle.Quad)
end

-- blur only while at least one window is open AND not minimized
function Yqantg:_syncBlur()
    local on = false
    for _, w in ipairs(self.Windows) do
        if w.Visible and not w.Minimized then on = true; break end
    end
    self:_blur(on and (self.Style == "Float" and 22 or 14) or 0)
    if self._syncScrim then self:_syncScrim(on) end
end

-- Float style: full-screen dim layer. It is an Active button, so touches / swipes that start outside
-- the menu land on it (not on the camera), plus the global input sink while it is up.
function Yqantg:_syncScrim(on)
    local want = on and self.Style == "Float"
    local gui = self:_ensureGui()
    if not self._scrim or not self._scrim.Parent then
        local sc = Instance.new("TextButton")
        sc.Name = "YqantgScrim"; sc.Text = ""; sc.AutoButtonColor = false; sc.BorderSizePixel = 0
        sc.BackgroundColor3 = Color3.fromRGB(10, 0, 3); sc.BackgroundTransparency = 1
        sc.AnchorPoint = Vector2.new(0, 0); sc.Position = UDim2.new(0, 0, 0, -120); sc.Size = UDim2.new(1, 0, 1, 240)
        sc.ZIndex = 0; sc.Active = false; sc.Visible = false
        sc.Parent = gui
        sc.MouseButton1Click:Connect(function()
            if self.TapOutsideToClose then
                for _, w in ipairs(self.Windows) do
                    if w.Visible and not w.Minimized and w.Close then w:Close() end
                end
            end
        end)
        self._scrim = sc
    end
    local sc = self._scrim
    self._scrimTok = (self._scrimTok or 0) + 1
    local my = self._scrimTok
    if want then
        sc.Visible = true; sc.Active = true
        tween(sc, 0.35, { BackgroundTransparency = 0.4 }, Enum.EasingStyle.Quad)
    else
        sc.Active = false
        tween(sc, 0.3, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
        task.delay(0.32, function() if self._scrimTok == my and sc.Parent then sc.Visible = false end end)
    end
    self:_lock("scrim", want)
end

-- input sink: while any lock is held, camera / game actions don't receive the input
function Yqantg:_lock(key, on)
    self._locks = self._locks or {}
    self._locks[key] = on and true or nil
    local want = self.BlockInput and next(self._locks) ~= nil
    if want and not self._sinking then
        self._sinking = true
        pcall(function()
            ContextActionService:BindActionAtPriority("YqantgSink", function()
                return Enum.ContextActionResult.Sink
            end, false, Enum.ContextActionPriority.High.Value + 100,
                Enum.UserInputType.Touch, Enum.UserInputType.MouseButton1,
                Enum.UserInputType.MouseButton2, Enum.UserInputType.MouseWheel)
        end)
    elseif not want and self._sinking then
        self._sinking = false
        pcall(function() ContextActionService:UnbindAction("YqantgSink") end)
    end
end

-- images from the web (executor needs writefile + getcustomasset) ---------
local httpGet = Compat.get

local imgCache, imgN = {}, 0
function Yqantg:_download(url)
    if imgCache[url] then return imgCache[url] end
    local toAsset = getcustomasset or getsynasset
    if not (Compat.canAssets and toAsset) then return nil end
    local body = httpGet(url)
    if not body then return nil end
    Compat.makefolder(self.ImageFolder)
    imgN = imgN + 1
    local ext = (url:match("%.(%a+)$") or url:match("%.(%a+)%?") or "png"):lower()
    local path = ("%s/img_%d_%d.%s"):format(self.ImageFolder, os.time(), imgN, ext)
    if not pcall(writefile, path, body) then return nil end
    local ok, asset = pcall(toAsset, path)
    if ok and asset then imgCache[url] = asset; return asset end
end

-- ===== anime pool: GIRL / BOY / FLOWER / SPACE / SCENERY / CITY / MIX ================
-- Yqantg.AnimeGender = "Both" (girl+boy) | "Girl" | "Boy" | "Flower" | "Space" | "Scenery" | "City" | "Mix"
--   filters notify icons / orb / backgrounds / outer photo cards
-- Yqantg.AnimeCustom = { Girl = {id|url}, Boy = {...}, Flower = {...}, Space = {...}, Scenery = {...}, City = {...} }
--   your own pictures (rbxassetid / numeric ids work on every executor, urls need writefile + getcustomasset)
local function nb(j) return j.results and j.results[1] and j.results[1].url end
local function wp(j) return j.url end
local function wh(j)   -- wallhaven (SFW only)
    local d = j.data
    if type(d) ~= "table" or #d == 0 then return nil end
    local e = d[math.random(#d)]
    return (e.thumbs and e.thumbs.large) or e.path
end
local function nasa(j) local e = j[1]; return e and e.media_type == "image" and e.url or nil end
local function WH(q) return { "https://wallhaven.cc/api/v1/search?q=" .. q .. "&categories=010&purity=100&sorting=random", wh } end
local function RAW(u) return { u, false } end   -- the url itself is the picture
local ANIME_SRC = {
    Girl = {
        { "https://api.waifu.pics/sfw/waifu", wp }, { "https://api.waifu.pics/sfw/shinobu", wp },
        { "https://api.waifu.pics/sfw/megumin", wp }, { "https://api.waifu.pics/sfw/neko", wp },
        { "https://nekos.best/api/v2/waifu", nb }, { "https://nekos.best/api/v2/neko", nb },
        { "https://nekos.best/api/v2/kitsune", nb }, WH("anime+girl"),
    },
    Boy = {
        { "https://nekos.best/api/v2/husbando", nb }, WH("anime+boy"), WH("anime+guy"), WH("anime+boy+cool"),
    },
    Flower = {
        WH("anime+flowers"), WH("anime+sakura"), WH("anime+flower+field"), WH("anime+cherry+blossom"),
        RAW("https://loremflickr.com/720/960/flower"),
    },
    Space = {
        WH("anime+galaxy"), WH("anime+space+stars"), WH("anime+night+sky"), WH("anime+nebula"),
        { "https://api.nasa.gov/planetary/apod?api_key=DEMO_KEY&count=1", nasa },
        RAW("https://loremflickr.com/720/960/galaxy"),
    },
    Scenery = {
        WH("anime+scenery"), WH("anime+landscape"), WH("anime+mountain+lake"), WH("anime+sunset"),
    },
    City = {
        WH("anime+city+night"), WH("cyberpunk+anime+city"), WH("anime+neon"), WH("anime+tokyo"),
    },
}
local CAT_LIST = { "Girl", "Boy", "Flower", "Space", "Scenery", "City" }
local CAT_LOWER = { mix = "Mix", both = "Both" }
for _, n in ipairs(CAT_LIST) do CAT_LOWER[n:lower()] = n end

local function resolveGender(self, g)
    if g and ANIME_SRC[g] then return g end
    if g == "Mix" then return CAT_LIST[math.random(#CAT_LIST)] end
    local pref = self.AnimeGender
    if pref and ANIME_SRC[pref] then return pref end
    if pref == "Mix" then return CAT_LIST[math.random(#CAT_LIST)] end
    return (math.random() < 0.5) and "Girl" or "Boy"
end

local function isDirectId(v)
    return type(v) == "number" or (type(v) == "string" and (v:match("^%d+$") or v:match("^rbxassetid://")))
end

-- a custom picture that needs no download (numeric id / rbxassetid)
local function directCustom(self, g)
    local list = self.AnimeCustom and self.AnimeCustom[g]
    if type(list) ~= "table" then return nil end
    local ids = {}
    for _, v in ipairs(list) do if isDirectId(v) then ids[#ids + 1] = v end end
    if #ids == 0 then return nil end
    local v = ids[math.random(#ids)]
    if type(v) == "number" or v:match("^%d+$") then return "rbxassetid://" .. v end
    return v
end

function Yqantg:_randomAnime(gender)
    local g = resolveGender(self, gender)
    local custom = self.AnimeCustom and self.AnimeCustom[g]
    if type(custom) == "table" and #custom > 0 and math.random() < 0.5 then
        local url = tostring(custom[math.random(#custom)])
        if url:match("^https?://") then
            local a = self:_download(url)
            if a then return a, g end
        end
    end
    local list = ANIME_SRC[g]
    for _ = 1, 6 do
        if self._unloaded then return nil end
        local api = list[math.random(#list)]
        if api[2] == false then
            local a = self:_download(api[1] .. "?random=" .. math.random(1, 1000000000))
            if a then return a, g end
        end
        local raw = api[2] and httpGet(api[1])
        if raw then
            local ok, j = pcall(HttpService.JSONDecode, HttpService, raw)
            local url = ok and type(j) == "table" and api[2](j)
            if type(url) == "string" then
                local l = url:lower()
                if not l:find("%.gif") and not l:find("%.webp") then   -- Roblox can't show those
                    local a = self:_download(url)
                    if a then return a, g end
                end
            end
        end
    end
end

function Yqantg:_warmPool(n, gender)
    if self._warming or not self.AnimeIcons or not Compat.canAssets then return end
    self._warming = true
    self._pool = self._pool or {}
    self._waiters = self._waiters or {}
    task.spawn(function()
        local got = 0
        for i = 1, n do
            if self._unloaded then break end
            local g = gender
            if not g then
                local pref = self.AnimeGender
                if pref and ANIME_SRC[pref] then g = pref
                elseif pref == "Mix" then g = CAT_LIST[math.random(#CAT_LIST)]
                else g = (i % 2 == 1) and "Girl" or "Boy" end
            end
            local a = self:_randomAnime(g)
            if a then
                got = got + 1
                self._pool[g] = self._pool[g] or {}
                local pool = self._pool[g]
                table.insert(pool, a)
                if #pool > 24 then table.remove(pool, 1) end
                local w = self._waiters[g] or {}
                self._waiters[g] = {}
                for _, cb in ipairs(w) do pcall(cb, pool[math.random(#pool)]) end
            end
        end
        self._warming = false
        self._warmFail = (got == 0) and ((self._warmFail or 0) + 1) or 0
        if not self._unloaded and (self._warmFail or 0) < 3 then
            for g2, w in pairs(self._waiters) do
                if #w > 0 then self:_warmPool(2, g2); break end
            end
        end
    end)
end

local function pickAnime(self, cb, gender)
    local g = resolveGender(self, gender)
    local pool = self._pool and self._pool[g]
    if pool and #pool > 0 then cb(pool[math.random(#pool)]); return end
    self._waiters = self._waiters or {}
    self._waiters[g] = self._waiters[g] or {}
    table.insert(self._waiters[g], cb)
    self:_warmPool(4, g)
end

-- src: number / "123" / "rbxassetid://.." / "https://.." / {list}
--      nil | "anime" (random, follows AnimeGender) / "girl" / "boy" / false (none)
function Yqantg:_image(src, cb)
    if src == false then return end
    if type(src) == "table" then src = src[math.random(#src)] end
    local g
    if src == nil or src == true or src == "anime" then
        g = "Both"
    elseif type(src) == "string" and CAT_LOWER[src:lower()] then
        g = CAT_LOWER[src:lower()]
    end
    if g then
        g = resolveGender(self, g)
        local direct = directCustom(self, g)
        if direct then cb(direct); return end
        if self.AnimeIcons and Compat.canAssets then pickAnime(self, cb, g) end
        return
    end
    if type(src) == "number" or (type(src) == "string" and src:match("^%d+$")) then
        cb("rbxassetid://" .. src); return
    end
    if type(src) == "string" and src:match("^https?://") then
        task.spawn(function()
            local a = self:_download(src)
            if a then cb(a) end
        end)
        return
    end
    cb(src)
end

function Yqantg:SetDepth(v) self.Depth = math.clamp(tonumber(v) or 1, 0, 1.5) end

-- tooltips
local function addTip(inst, str)
    if not str or str == "" then return end
    inst.MouseEnter:Connect(function() Yqantg:_showTip(str) end)
    inst.MouseLeave:Connect(function() Yqantg:_hideTip() end)
    inst.MouseMoved:Connect(function(x, y) Yqantg:_moveTip(x, y) end)
end

-- row "press into the screen" feedback (rows register their UIScale here)
local ROWPOP = setmetatable({}, { __mode = "k" })
local function pressDepth(hit, row)
    local pp = ROWPOP[row]
    if not pp then return end
    hit.MouseButton1Down:Connect(function() tween(pp, 0.08, { Scale = 0.982 }) end)
    hit.MouseButton1Up:Connect(function() tween(pp, 0.4, { Scale = 1.01 }, Enum.EasingStyle.Back) end)
end

----------------------------------------------------------------------
-- Entrance FX: everything that "arrives" after the boot intro / when a window opens / when a tab opens
--   FX.shine    light band sweeps once across an element
--   FX.ping     accent ring that flashes and fades around an element
--   FX.typeText label writes itself letter by letter
-- (kept in one table so the file stays far away from Lua's local-variable limit)
----------------------------------------------------------------------
local FX = {}

-- the object that actually clips (rows clip themselves, a button's wrapper does not -> its inner button does)
function FX.host(inst)
    if inst.ClipsDescendants then return inst end
    for _, c in ipairs(inst:GetChildren()) do
        if c:IsA("GuiObject") and c.ClipsDescendants then return c end
    end
    return inst
end

function FX.shine(host, strength)
    if not (host and host.Parent) then return end
    local band = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(-0.2, 0, .5, 0), Size = UDim2.new(0.24, 0, 2.6, 0),
        Rotation = 20, BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 40, Parent = host,
    })
    local mid = 1 - 0.75 * (strength or 0.6)
    create("UIGradient", {
        Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, mid), NumberSequenceKeypoint.new(1, 1),
        }),
        Parent = band,
    })
    tween(band, 0.7, { Position = UDim2.new(1.2, 0, .5, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
    task.delay(0.8, function() band:Destroy() end)
end

function FX.ping(host, thick)
    if not (host and host.Parent) then return end
    local st = create("UIStroke", {
        Color = resolve("Accent"), Thickness = thick or 1.5, Transparency = 0.15,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = host,
    })
    tween(st, 0.85, { Transparency = 1, Thickness = 0.5 }, Enum.EasingStyle.Quad)
    task.delay(0.9, function() st:Destroy() end)
end

function FX.typeText(lbl, delay)
    if not lbl then return end
    local n = utf8.len(lbl.Text) or #lbl.Text
    local id = (lbl:GetAttribute("_tw") or 0) + 1
    lbl:SetAttribute("_tw", id)
    lbl.MaxVisibleGraphemes = 0
    task.spawn(function()
        task.wait(delay or 0)
        local step = math.clamp(0.4 / math.max(n, 1), 0.012, 0.035)
        for g = 1, n do
            if lbl:GetAttribute("_tw") ~= id or not lbl.Parent then return end
            lbl.MaxVisibleGraphemes = g
            task.wait(step)
        end
        if lbl:GetAttribute("_tw") == id and lbl.Parent then lbl.MaxVisibleGraphemes = -1 end
    end)
end

-- heartbeat curve 0..1 (lub-dub, ~48 bpm): drives the blood mist, status dots and anything that should "breathe"
function FX.beat(t)
    local p = (t % 1.25) / 1.25
    local a, b = (p - 0.08) * 22, (p - 0.27) * 20
    return math.min(1, math.exp(-a * a) + 0.55 * math.exp(-b * b))
end

-- little spark burst (toggle ON, success moments): n dots fly out of (ox, oy) in the host's own pixels and fade
function FX.sparks(host, ox, oy, n, spread)
    if not (host and host.Parent) then return end
    n, spread = n or 7, spread or 26
    for i = 1, n do
        local ang = (i / n) * math.pi * 2 + math.random() * 0.7
        local dist = spread * (0.6 + math.random() * 0.8)
        local sz = math.random(2, 3)
        local dot = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromOffset(ox, oy), Size = UDim2.fromOffset(sz, sz),
            BackgroundColor3 = resolve("Accent"), BorderSizePixel = 0, ZIndex = 30, Parent = host,
        })
        create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dot })
        tween(dot, 0.45 + math.random() * 0.25, {
            Position = UDim2.fromOffset(ox + math.cos(ang) * dist, oy + math.sin(ang) * dist),
            BackgroundTransparency = 1, Size = UDim2.fromOffset(0, 0),
        }, Enum.EasingStyle.Quart)
        task.delay(0.8, function() dot:Destroy() end)
    end
end

-- typing bloom: every keystroke makes the box "pop" (tiny scale bounce), flashes an accent bloom inside it
-- and puffs a few sparks at the end of the text. One UIScale / stroke / bloom per box, reused (no spam).
function FX.typePop(box, opts)
    if not box then return end
    opts = opts or {}
    local scale = create("UIScale", { Scale = 1, Parent = box })
    local glow = create("UIStroke", {
        Color = resolve("Accent"), Thickness = 0, Transparency = 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = box,
    })
    local bloom = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = resolve("Accent"), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 0, Parent = box,
    })
    local rad = box:FindFirstChildWhichIsA("UICorner")
    create("UICorner", { CornerRadius = rad and rad.CornerRadius or UDim.new(0, 8), Parent = bloom })
    local last, lastLen = 0, #box.Text
    box:GetPropertyChangedSignal("Text"):Connect(function()
        if not box:IsFocused() then lastLen = #box.Text; return end
        local now = os.clock()
        local adding = #box.Text >= lastLen
        lastLen = #box.Text
        glow.Color = resolve("Accent"); bloom.BackgroundColor3 = resolve("Accent")
        -- pop: snap bigger, spring back (Back easing = the "bouncy" feel)
        scale.Scale = adding and 1.035 or 0.985
        tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
        -- bloom: accent haze + glow ring that expands and fades
        bloom.Size = UDim2.fromScale(0.92, 0.7); bloom.BackgroundTransparency = adding and 0.8 or 0.9
        tween(bloom, 0.45, { Size = UDim2.fromScale(1.05, 1.1), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
        glow.Thickness = adding and 2.2 or 1.2; glow.Transparency = 0.25
        tween(glow, 0.5, { Thickness = 0, Transparency = 1 }, Enum.EasingStyle.Quad)
        -- a few sparks at the text end (throttled)
        if adding and opts.sparks ~= false and now - last > 0.06 then
            last = now
            local x = math.clamp(box.TextBounds.X + 10, 6, math.max(box.AbsoluteSize.X - 6, 6))
            FX.sparks(box, x, box.AbsoluteSize.Y * 0.5, 3, 14)
        end
    end)
end

do   -- scoped: keeps the new helpers out of the main chunk local limit
-- ======================================================================
-- RANDOM INTERACTION FX  (premium pack)
-- every click picks a DIFFERENT effect from a shuffled bag (never the same one twice in a row),
-- coloured with the live theme. FX.autoAttach() hooks every button in the UI automatically.
--   Yqantg.RandomFX = false       -> turn everything off
--   Yqantg.RandomFXHover = false  -> only clicks, no hover sparkles
--   button:SetAttribute("NoFX", true) -> exclude one button
-- ======================================================================
local FXBAG, FXLAST = {}, nil

local function fxCol()
    local a, b, r = resolve("Accent"), resolve("Accent2"), math.random()
    return r < 0.4 and a or (r < 0.8 and b or a:Lerp(WHITE, 0.6))
end

local function fxScaleOf(inst)
    local s, p = 1, inst
    while p do
        local u = p:FindFirstChildOfClass("UIScale")
        if u then s = s * u.Scale end
        p = p.Parent
    end
    return (s > 0) and s or 1
end

local function fxPart(host, props, round)
    props.BorderSizePixel = 0
    props.ZIndex = 45
    props.Parent = host
    props.AnchorPoint = props.AnchorPoint or Vector2.new(.5, .5)
    props.BackgroundTransparency = props.BackgroundTransparency or 0
    local f = create("Frame", props)
    if round then create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = f }) end
    return f
end

local function fxKill(inst, t) task.delay(t, function() if inst and inst.Parent then inst:Destroy() end end) end
local IN, BACK = Enum.EasingDirection.In, Enum.EasingStyle.Back

local FXLIST = {}

-- 1. shockwave: two expanding neon rings
FXLIST[1] = function(host, w, h, x, y)
    for i = 1, 2 do
        task.delay((i - 1) * 0.09, function()
            if not host.Parent then return end
            local r = fxPart(host, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 1 }, true)
            local st = create("UIStroke", { Color = fxCol(), Thickness = 2.6, Transparency = 0.05, Parent = r })
            local d = math.max(w, h) * (1.3 + i * 0.55)
            tween(r, 0.65, { Size = UDim2.fromOffset(d, d) }, Enum.EasingStyle.Quart)
            tween(st, 0.65, { Transparency = 1, Thickness = 0.4 }, Enum.EasingStyle.Quad)
            fxKill(r, 0.7)
        end)
    end
end

-- 2. confetti: little shards pop up and fall
FXLIST[2] = function(host, w, h, x, y)
    for _ = 1, 16 do
        local ang = -math.pi / 2 + (math.random() - 0.5) * math.pi * 1.5
        local dist = 16 + math.random() * 36
        local sz = math.random(3, 5)
        local p = fxPart(host, {
            Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(sz, sz * math.random(1, 2)),
            BackgroundColor3 = fxCol(), Rotation = math.random(0, 360),
        })
        local tx, ty = x + math.cos(ang) * dist, y + math.sin(ang) * dist
        tween(p, 0.3, { Position = UDim2.fromOffset(tx, ty), Rotation = p.Rotation + math.random(-220, 220) }, Enum.EasingStyle.Quad)
        task.delay(0.28, function()
            if p.Parent then tween(p, 0.5, { Position = UDim2.fromOffset(tx + (math.random() - 0.5) * 16, ty + 24), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, IN) end
        end)
        fxKill(p, 0.85)
    end
end

-- 3. rays: thin light streaks burst outward
FXLIST[3] = function(host, w, h, x, y)
    local n = 12
    for i = 1, n do
        local ang = (i / n) * math.pi * 2 + math.random() * 0.2
        local L = 6 + math.random() * 8
        local p = fxPart(host, {
            Position = UDim2.fromOffset(x + math.cos(ang) * 6, y + math.sin(ang) * 6), Size = UDim2.fromOffset(2, L),
            Rotation = math.deg(ang) - 90, BackgroundColor3 = fxCol(),
        })
        local d = 22 + math.random() * 22
        tween(p, 0.45, { Position = UDim2.fromOffset(x + math.cos(ang) * d, y + math.sin(ang) * d), Size = UDim2.fromOffset(1, 1), BackgroundTransparency = 1 }, Enum.EasingStyle.Quart)
        fxKill(p, 0.5)
    end
end

-- 4. diamonds: rotated squares expand and spin
FXLIST[4] = function(host, w, h, x, y)
    for i = 1, 3 do
        task.delay((i - 1) * 0.07, function()
            if not host.Parent then return end
            local d = fxPart(host, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(4, 4), Rotation = 45, BackgroundTransparency = 1 })
            local st = create("UIStroke", { Color = fxCol(), Thickness = 1.8, Transparency = 0.1, Parent = d })
            local sz = 30 + i * 20
            tween(d, 0.6, { Size = UDim2.fromOffset(sz, sz), Rotation = 45 + (i % 2 == 0 and 90 or -90) }, Enum.EasingStyle.Quart)
            tween(st, 0.6, { Transparency = 1 }, Enum.EasingStyle.Quad)
            fxKill(d, 0.65)
        end)
    end
end

-- 5. glitch: RGB-split stripes flicker across the button
FXLIST[5] = function(host, w, h, x, y)
    local cols = { Color3.fromRGB(255, 40, 90), Color3.fromRGB(40, 240, 255), resolve("Accent") }
    local made = {}
    for k = 1, 3 do
        task.delay((k - 1) * 0.05, function()
            if not host.Parent then return end
            for _ = 1, 4 do
                local bw = w * (0.2 + math.random() * 0.6)
                local b = fxPart(host, {
                    AnchorPoint = Vector2.new(0, .5),
                    Position = UDim2.fromOffset(math.random(-4, math.max(w - bw, 1)), math.random() * h),
                    Size = UDim2.fromOffset(bw, math.random(2, math.max(3, math.floor(h / 5)))),
                    BackgroundColor3 = cols[math.random(1, 3)], BackgroundTransparency = 0.35,
                })
                made[#made + 1] = b
                tween(b, 0.14, { BackgroundTransparency = 1, Position = UDim2.fromOffset(b.Position.X.Offset + math.random(-10, 10), b.Position.Y.Offset) }, Enum.EasingStyle.Linear)
                fxKill(b, 0.2)
            end
        end)
    end
end

-- 6. beam: a glowing bar splits and flies left + right
FXLIST[6] = function(host, w, h, x, y)
    for dir = -1, 1, 2 do
        local b = fxPart(host, { Position = UDim2.fromOffset(x, h / 2), Size = UDim2.fromOffset(18, h * 1.6), BackgroundColor3 = WHITE, Rotation = 14 })
        create("UIGradient", {
            Color = ColorSequence.new(fxCol(), fxCol()),
            Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 1) }),
            Parent = b,
        })
        tween(b, 0.5, { Position = UDim2.fromOffset(x + dir * (w * 0.7 + 20), h / 2) }, Enum.EasingStyle.Quart)
        fxKill(b, 0.55)
    end
end

-- 7. bubbles: hollow bubbles float up and pop
FXLIST[7] = function(host, w, h, x, y)
    for _ = 1, 7 do
        local sz = math.random(5, 11)
        local bx = x + (math.random() - 0.5) * 46
        local b = fxPart(host, { Position = UDim2.fromOffset(bx, y + h * 0.3), Size = UDim2.fromOffset(sz, sz), BackgroundTransparency = 1 }, true)
        local st = create("UIStroke", { Color = fxCol(), Thickness = 1.4, Transparency = 0.1, Parent = b })
        local t = 0.45 + math.random() * 0.3
        tween(b, t, { Position = UDim2.fromOffset(bx + (math.random() - 0.5) * 20, y - h * 0.6 - math.random(4, 16)), Size = UDim2.fromOffset(sz * 1.5, sz * 1.5) }, Enum.EasingStyle.Quad)
        tween(st, t, { Transparency = 1 }, Enum.EasingStyle.Quad, IN)
        fxKill(b, t + 0.05)
    end
end

-- 8. neon flash: the whole button blinks with an accent wash and a rim pulse
FXLIST[8] = function(host, w, h, x, y)
    local f = fxPart(host, { AnchorPoint = Vector2.new(0, 0), Position = UDim2.fromScale(0, 0), Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.55 })
    local cr = host:FindFirstChildWhichIsA("UICorner")
    create("UICorner", { CornerRadius = cr and cr.CornerRadius or UDim.new(0, 6), Parent = f })
    local g = create("UIGradient", { Color = ColorSequence.new(fxCol(), fxCol()), Rotation = math.random(0, 180), Parent = f })
    local st = create("UIStroke", { Color = resolve("Accent"), Thickness = 2.4, Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
    tween(f, 0.5, { BackgroundTransparency = 1 }, Enum.EasingStyle.Quad)
    tween(st, 0.5, { Transparency = 1, Thickness = 0.5 }, Enum.EasingStyle.Quad)
    fxKill(f, 0.55)
end

-- 9. sparkles: 4-point stars twinkle in and out around the cursor
FXLIST[9] = function(host, w, h, x, y)
    for i = 1, 4 do
        task.delay((i - 1) * 0.06, function()
            if not host.Parent then return end
            local sx = x + (math.random() - 0.5) * math.max(40, w * 0.35)
            local sy = y + (math.random() - 0.5) * math.max(h, 24) * 0.9
            local c = fxCol()
            local big = math.random(9, 15)
            local holder = fxPart(host, { Position = UDim2.fromOffset(sx, sy), Size = UDim2.fromOffset(0, 0), BackgroundTransparency = 1, Rotation = 0 })
            local v = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(2, 16), BackgroundColor3 = c, BorderSizePixel = 0, ZIndex = 45, Parent = holder })
            local hz = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(16, 2), BackgroundColor3 = c, BorderSizePixel = 0, ZIndex = 45, Parent = holder })
            v.Size = UDim2.fromOffset(2, 0); hz.Size = UDim2.fromOffset(0, 2)
            tween(v, 0.2, { Size = UDim2.fromOffset(2, big) }, BACK)
            tween(hz, 0.2, { Size = UDim2.fromOffset(big, 2) }, BACK)
            tween(holder, 0.55, { Rotation = 90 }, Enum.EasingStyle.Quad)
            task.delay(0.22, function()
                if holder.Parent then
                    tween(v, 0.3, { Size = UDim2.fromOffset(2, 0), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, IN)
                    tween(hz, 0.3, { Size = UDim2.fromOffset(0, 2), BackgroundTransparency = 1 }, Enum.EasingStyle.Quad, IN)
                end
            end)
            fxKill(holder, 0.6)
        end)
    end
end

-- 10. classic shine + spark burst
FXLIST[10] = function(host, w, h, x, y)
    FX.shine(host, 0.75)
    FX.sparks(host, x, y, 10, 34)
end

-- 11. liquid ripple: soft filled wave from the cursor with a trailing ring
FXLIST[11] = function(host, w, h, x, y)
    local d = math.max(w, h) * 2.6
    local r = fxPart(host, { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(0, 0), BackgroundColor3 = fxCol(), BackgroundTransparency = 0.6 }, true)
    tween(r, 0.7, { Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1 }, Enum.EasingStyle.Quart)
    fxKill(r, 0.75)
    FXLIST[1](host, w, h, x, y)
end

-- 12. comet trail: three streaks shoot along the button
FXLIST[12] = function(host, w, h, x, y)
    for i = 1, 3 do
        local dir = (x > w / 2) and -1 or 1
        local yy = h * (0.25 + 0.25 * i)
        local c = fxPart(host, { Position = UDim2.fromOffset(x, yy), Size = UDim2.fromOffset(4, 2), BackgroundColor3 = fxCol() })
        create("UIGradient", { Transparency = NumberSequence.new(dir == 1 and 0 or 1, dir == 1 and 1 or 0), Parent = c })
        tween(c, 0.4 + i * 0.05, { Position = UDim2.fromOffset(x + dir * (w * 0.6 + 16), yy), Size = UDim2.fromOffset(46 + i * 10, 2), BackgroundTransparency = 1 }, Enum.EasingStyle.Quart)
        fxKill(c, 0.6)
    end
end

-- bounce the button itself (only for real filled buttons that have no UIScale of their own)
local function fxBounce(host)
    if host.BackgroundTransparency > 0.9 or host:FindFirstChildOfClass("UIScale") then return end
    local u = create("UIScale", { Name = "_FXScale", Scale = 0.94, Parent = host })
    tween(u, 0.45, { Scale = 1 }, BACK)
    task.delay(0.5, function() if u.Parent then u:Destroy() end end)
end

local function fxPointer(host, s, x, y)
    local ok, m = pcall(function() return Yqantg.P3D.mouse(host) end)
    if ok and m then x, y = m.X, m.Y end
    local w, h = host.AbsoluteSize.X / s, host.AbsoluteSize.Y / s
    local lx = x and math.clamp((x - host.AbsolutePosition.X) / s, 0, w) or w / 2
    local ly = y and math.clamp((y - host.AbsolutePosition.Y) / s, 0, h) or h / 2
    return w, h, lx, ly
end

function FX.random(host, x, y)
    if not (host and host.Parent) or Yqantg.RandomFX == false then return end
    local now = os.clock()
    local last = host:GetAttribute("_fxT")
    if last and now - last < 0.08 then return end
    host:SetAttribute("_fxT", now)
    local s = fxScaleOf(host)
    local w, h, lx, ly = fxPointer(host, s, x, y)
    if w * h > 560 * 300 or w < 8 or h < 8 then return end     -- skip window-sized overlays / drag handles
    if #FXBAG == 0 then
        for i = 1, #FXLIST do FXBAG[i] = i end
        for i = #FXBAG, 2, -1 do local j = math.random(i); FXBAG[i], FXBAG[j] = FXBAG[j], FXBAG[i] end
        if FXBAG[#FXBAG] == FXLAST then FXBAG[#FXBAG], FXBAG[1] = FXBAG[1], FXBAG[#FXBAG] end
    end
    local idx = table.remove(FXBAG)
    FXLAST = idx
    pcall(FXLIST[idx], host, w, h, lx, ly)
    if math.random() < 0.35 then            -- sometimes stack a light second layer
        local extra = ({ 8, 9, 1, 3 })[math.random(1, 4)]
        if extra ~= idx then pcall(FXLIST[extra], host, w, h, lx, ly) end
    end
    if math.random() < 0.5 then pcall(fxBounce, host) end
end

-- hover: one small twinkle, throttled
function FX.hover(host)
    if not (host and host.Parent) or Yqantg.RandomFX == false or Yqantg.RandomFXHover == false then return end
    local now = os.clock()
    local last = host:GetAttribute("_fxH")
    if last and now - last < 0.9 then return end
    host:SetAttribute("_fxH", now)
    local s = fxScaleOf(host)
    local w, h, lx, ly = fxPointer(host, s)
    if w * h > 560 * 300 or w < 8 or h < 8 then return end
    local pick = math.random(1, 3)
    if pick == 1 then pcall(FX.sparks, host, lx, ly, 4, 16)
    elseif pick == 2 then pcall(FX.shine, host, 0.3)
    else pcall(FXLIST[9], host, w, h, lx, ly) end
end

local function fxAttach(b)
    if not b:IsA("GuiButton") or b:GetAttribute("_fxA") then return end
    b:SetAttribute("_fxA", true)
    b.MouseButton1Click:Connect(function()
        if b:GetAttribute("NoFX") then return end
        FX.random(b)
    end)
    b.MouseEnter:Connect(function()
        if b:GetAttribute("NoFX") then return end
        FX.hover(b)
    end)
end

function FX.autoAttach(gui)
    for _, d in ipairs(gui:GetDescendants()) do fxAttach(d) end
    gui.DescendantAdded:Connect(function(d) fxAttach(d) end)
end

-- ======================================================================
-- PHYSICS UI: a tiny rigid-body sim (gravity, bounce, spin, squash) for the open / close choreography.
--   PH.drop(inst, o)  falls in from above, bounces, wobbles and settles exactly on its slot
--   PH.fall(inst, o)  hops up, then drops out of the screen spinning
-- Children of a UIListLayout ignore Position, so they are moved through AnchorPoint instead
-- (shift = anchor * own size); everything else is moved through Position. One Heartbeat drives all bodies
-- and disconnects itself when nothing is left to simulate.
--   Yqantg.PhysicsUI = false -> classic tween open / close
-- ======================================================================
local PH = { anchorOK = true }
FX.phys = PH
local LIST, CONN = {}, nil
local LAYOUTS = { UIListLayout = true, UIGridLayout = true, UITableLayout = true, UIPageLayout = true }

function PH.on() return Yqantg.PhysicsUI ~= false end

local function inLayout(inst)
    local par = inst.Parent
    if not par then return false end
    for _, c in ipairs(par:GetChildren()) do
        if LAYOUTS[c.ClassName] then return true end
    end
    return false
end

local function measure(inst, axis, fb)
    local ok, v = pcall(function() return inst.AbsoluteSize[axis] / fxScaleOf(inst) end)
    if not ok or not v or v ~= v or v < 8 then
        local o = inst.Size[axis].Offset
        v = (o and o > 8) and o or fb
    end
    return math.clamp(v, 12, 700)
end

-- write the body's current state onto the instance (false = somebody else took over, stop simulating)
local function put(b)
    local i = b.inst
    if not i.Parent then return false end
    if b.free then
        if b.last and i.Position ~= b.last then return false end      -- the user dragged the window meanwhile
        local u = UDim2.new(b.p0.X.Scale, math.floor(b.p0.X.Offset + b.x + 0.5), b.p0.Y.Scale, math.floor(b.p0.Y.Offset + b.y + 0.5))
        i.Position = u; b.last = u
    elseif PH.anchorOK ~= false then
        i.AnchorPoint = Vector2.new(b.a0.X - b.x / b.w, b.a0.Y - b.y / b.h)
    end
    i.Rotation = b.r0 + b.rot
    if b.pop and b.pop.Parent then b.pop.Scale = b.sc end
    return true
end

local function restoreBody(b)
    local i = b.inst
    pcall(function()
        if b.free then
            if not b.aborted then i.Position = b.p0 end
        else
            i.AnchorPoint = b.a0
        end
        i.Rotation = b.r0
        if b.pop and b.pop.Parent then b.pop.Scale = 1 end
    end)
end

function PH.release(inst, restore)
    local b = LIST[inst]
    if not b then return end
    LIST[inst] = nil
    b.dead = true
    if restore then restoreBody(b) end
end

function PH.restoreAll()
    for inst, b in pairs(LIST) do
        b.dead = true
        LIST[inst] = nil
        restoreBody(b)
    end
end

local function newBody(inst, o, mode)
    PH.release(inst, true)
    local free = o.free
    if free == nil then free = not inLayout(inst) end
    local b = {
        inst = inst, mode = mode, pop = o.pop, free = free, age = 0,
        a0 = inst.AnchorPoint, p0 = inst.Position, r0 = inst.Rotation,
        h = o.h or measure(inst, "Y", o.hfb or 36), w = o.w or measure(inst, "X", 200),
        x = 0, y = 0, vx = 0, vy = 0, rot = 0, vrot = 0, sc = 1, vsc = 0,
    }
    b.moves = free or PH.anchorOK ~= false
    return b
end

local function simIn(b, dt)
    b.vy = b.vy + b.g * dt
    b.y = b.y + b.vy * dt
    if b.y >= 0 then
        local imp = b.vy
        b.y = 0
        if imp > 130 then
            b.vy = -imp * b.e
            b.vsc = b.vsc - math.min(imp / 240, 4) * b.sq                      -- squash on impact
            b.vrot = b.vrot + (math.random() - 0.5) * imp / 30                 -- and a little kick sideways
            if b.land and imp > 480 and not b.landed then
                b.landed = true
                pcall(FX.ping, FX.host(b.inst), 1.3)
            end
        else
            b.vy = 0; b.resting = true
        end
    end
    b.vrot = b.vrot + (-b.kr * b.rot - b.cr * b.vrot) * dt                      -- damped springs: wobble + jelly
    b.rot = b.rot + b.vrot * dt
    b.vsc = b.vsc + (-b.ks * (b.sc - 1) - b.cs * b.vsc) * dt
    b.sc = math.clamp(b.sc + b.vsc * dt, 0.4, 1.25)
    b.x = b.x * (1 - math.min(1, 10 * dt))
end

local function simOut(b, dt)
    b.vy = b.vy + b.g * dt
    b.y = b.y + b.vy * dt
    b.x = b.x + b.vx * dt
    b.vrot = b.vrot * (1 + 0.8 * dt)
    b.rot = math.clamp(b.rot + b.vrot * dt, -140, 140)
    if not b.moves then b.sc = math.max(0.001, 1 - math.max(0, b.y) / b.fall * 1.15) end
end

local function ensure()
    if CONN then return end
    CONN = RunService.Heartbeat:Connect(function(dt)
        dt = math.min(dt, 1 / 20)
        local live = false
        for inst, b in pairs(LIST) do
            if b.dead or not inst.Parent then
                LIST[inst] = nil
            elseif not b.parked then
                live = true
                b.age = b.age + dt
                if b.mode == "in" then
                    simIn(b, dt / 2); simIn(b, dt / 2)
                    local still = b.resting and math.abs(b.rot) < 0.06 and math.abs(b.vrot) < 0.8
                        and math.abs(b.sc - 1) < 0.003 and math.abs(b.vsc) < 0.08
                    if still or b.age > 2.6 then
                        LIST[inst] = nil; restoreBody(b)
                    elseif not put(b) then
                        b.aborted = true; LIST[inst] = nil
                    end
                else
                    local go = true
                    if not b.started then
                        b.wait = b.wait - dt
                        if b.wait > 0 then go = false
                        else
                            b.started = true
                            b.vy = -(90 + math.random() * 140)                  -- anticipation hop
                            b.vx = (math.random() - 0.5) * 110
                            b.vrot = (math.random() - 0.5) * 2 * b.spin
                        end
                    end
                    if go then
                        simOut(b, dt / 2); simOut(b, dt / 2)
                        if b.y >= b.fall then
                            b.parked = true
                            if b.pop and b.pop.Parent then b.pop.Scale = 0.001 end
                            if b.free then put(b) end
                        elseif not put(b) then
                            b.aborted = true; LIST[inst] = nil
                        end
                    end
                end
            end
        end
        if not live then CONN:Disconnect(); CONN = nil end
    end)
end

function PH.drop(inst, o)
    if not (inst and inst.Parent) then return end
    o = o or {}
    local b = newBody(inst, o, "in")
    b.g, b.e = o.g or 2800, o.bounce or 0.34
    b.kr, b.cr, b.ks, b.cs = o.kr or 150, o.cr or 9, 420, 15
    b.sq, b.land = o.sq or 1, o.land
    b.y = -(o.drop or 56)
    b.vy = math.random() * 60
    b.rot = (math.random() - 0.5) * 2 * (o.tilt or 5)
    b.sc = b.moves and 1 or 0.55          -- no translation available -> pure jelly pop instead
    if not put(b) then return end
    LIST[inst] = b
    ensure()
end

function PH.fall(inst, o)
    if not (inst and inst.Parent) then return end
    o = o or {}
    local b = newBody(inst, o, "out")
    b.g, b.fall, b.wait, b.spin = o.g or 2400, o.fall or 480, o.wait or 0, o.spin or 40
    LIST[inst] = b
    ensure()
end

-- one-time self test: does this client honour AnchorPoint on UIListLayout children? (if not, fall back to jelly pops)
function PH.calibrate(gui)
    task.spawn(function()
        local holder = create("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(20, 60), Position = UDim2.fromOffset(-100, -100), Parent = gui })
        create("UIListLayout", { Parent = holder })
        local c = create("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(20, 20), Parent = holder })
        RunService.Heartbeat:Wait(); RunService.Heartbeat:Wait()
        if c.AbsoluteSize.X < 1 then holder:Destroy(); return end            -- not laid out yet: inconclusive, keep default
        local y0 = c.AbsolutePosition.Y
        c.AnchorPoint = Vector2.new(0, 1)
        RunService.Heartbeat:Wait(); RunService.Heartbeat:Wait()
        PH.anchorOK = math.abs(c.AbsolutePosition.Y - (y0 - 20)) < 2
        holder:Destroy()
    end)
end
end

-- Central animator: ONE Heartbeat connection drives every looping effect.
-- Runs at ~30Hz and skips anything whose window / tab is hidden -> no FPS cost.
local ANIM = {}

local function animate(inst, fn, gate)
    local e = { inst = inst, fn = fn, gate = gate }
    ANIM[#ANIM + 1] = e
    return { entry = e, Disconnect = function() e.dead = true end }
end

function Yqantg:_startAnimator()
    if self._animConn then return end
    local acc, clean = 0, 0
    self._animConn = connect(RunService.Heartbeat, function(dt)
        acc = acc + dt
        if acc < 1 / 30 then return end
        acc = 0
        local t = os.clock()
        for i = 1, #ANIM do
            local e = ANIM[i]
            if not e.dead and e.on ~= false then
                -- every effect runs isolated: an error in one gate / effect can no longer stop the others
                local okg, go = true, true
                if e.gate then okg, go = pcall(e.gate) end
                if okg and go then
                    if pcall(e.fn, t) then e.err = 0
                    else
                        e.err = (e.err or 0) + 1
                        if e.err >= 8 then e.dead = true end   -- keeps failing -> retire it quietly
                    end
                end
            end
        end
        clean = clean + 1
        if clean >= 60 then
            clean = 0
            for i = #ANIM, 1, -1 do
                local e = ANIM[i]
                if e.dead or not e.inst:FindFirstAncestorWhichIsA("LayerCollector") then table.remove(ANIM, i) end
            end
        end
    end)
end

local function HY() return Yqantg.Style ~= "Classic" end
local function FL() return Yqantg.Style == "Float" end

local function corner(p, r)
    r = r or 8
    -- HyperOS = bigger, softer squircle corners (full circles / pills are left alone)
    if HY() and r <= 20 then r = math.min(math.floor(r * 1.75 + 0.5), 22) end
    return create("UICorner", { CornerRadius = UDim.new(0, r), Parent = p })
end

local function stroke(p, key, thickness, transparency)
    local s = create("UIStroke", { Thickness = thickness or 1, Transparency = transparency or 0.4, Parent = p })
    bind(s, "Color", key or "Stroke")
    return s
end

local function text(parent, str, size, key, font)
    local l = create("TextLabel", {
        BackgroundTransparency = 1, Text = str, TextSize = size or 13,
        Font = font or Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = parent,
    })
    bind(l, "TextColor3", key or "Text")
    return l
end

local function isPress(i)
    return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch
end

local function isMove(i)
    return i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch
end

-- touch-only device (phone): GetMouseLocation() follows whichever finger moved last,
-- so anything driven by it (parallax / hover) would jitter when a 2nd finger swipes elsewhere.
local function touchOnly()
    return UserInputService.TouchEnabled and not UserInputService.MouseEnabled
end

-- vector icons built from frames (no font glyphs -> never shows the "[]" missing-glyph box)
-- kind: check | cross | down | right | grip | lock
-- o.size = number | UDim2, o.color = Color3 | theme key, o.thick, o.pos, o.anchor, o.z
local function paintTo(inst, prop, color)
    if type(color) == "string" then bind(inst, prop, color) else inst[prop] = color end
end

local function drawIcon(parent, kind, o)
    o = o or {}
    local sz = o.size or 14
    if type(sz) == "number" then sz = UDim2.fromOffset(sz, sz) end
    local th, color, z = o.thick or 2, o.color or WHITE, o.z or 1
    local root = create("CanvasGroup", {
        Name = "Icon_" .. kind, BackgroundTransparency = 1, BorderSizePixel = 0,
        AnchorPoint = o.anchor or Vector2.new(.5, .5), Position = o.pos or UDim2.fromScale(.5, .5),
        Size = sz, ZIndex = z, Parent = parent,
    })
    local function bar(cx, cy, len, rot)
        local b = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(cx, cy),
            Size = UDim2.new(len, 0, 0, th), Rotation = rot, BorderSizePixel = 0, ZIndex = z, Parent = root,
        })
        create("UICorner", { CornerRadius = UDim.new(0, 2), Parent = b })
        paintTo(b, "BackgroundColor3", color)
    end
    if kind == "check" then
        bar(.29, .63, .31, 45); bar(.62, .51, .64, -46)
    elseif kind == "cross" then
        bar(.5, .5, .8, 45); bar(.5, .5, .8, -45)
    elseif kind == "down" then
        bar(.34, .52, .5, 45); bar(.66, .52, .5, -45)
    elseif kind == "right" then
        bar(.52, .34, .5, 45); bar(.52, .66, .5, -45)
    elseif kind == "grip" then
        bar(.78, .78, .16, -45); bar(.62, .62, .46, -45); bar(.46, .46, .76, -45)
    elseif kind == "lock" then
        local sh = create("Frame", {
            AnchorPoint = Vector2.new(.5, 0), Position = UDim2.fromScale(.5, .06), Size = UDim2.fromScale(.44, .56),
            BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = z, Parent = root,
        })
        create("UICorner", { CornerRadius = UDim.new(0, 99), Parent = sh })
        local ss = create("UIStroke", { Thickness = th, Parent = sh })
        paintTo(ss, "Color", color)
        local body = create("Frame", {
            AnchorPoint = Vector2.new(.5, 0), Position = UDim2.fromScale(.5, .46), Size = UDim2.fromScale(.74, .5),
            BorderSizePixel = 0, ZIndex = z, Parent = root,
        })
        create("UICorner", { CornerRadius = UDim.new(0, 2), Parent = body })
        paintTo(body, "BackgroundColor3", color)
    end
    return root
end

local function iconTween(root, t, color)
    for _, d in ipairs(root:GetDescendants()) do
        if d:IsA("Frame") and d.BackgroundTransparency < 1 then
            tween(d, t, { BackgroundColor3 = color })
        elseif d:IsA("UIStroke") then
            tween(d, t, { Color = color })
        end
    end
end

-- status glyph: drawn icon for check / cross, plain text for "!" and "i"
local DRAWN = { check = true, cross = true }
local function statusGlyph(parent, glyph, textSize, color, z, alpha, frac)
    if DRAWN[glyph] then
        local g = drawIcon(parent, glyph, { size = UDim2.fromScale(frac or .5, frac or .5), color = color, z = z, thick = 2 })
        g.GroupTransparency = alpha or 0
        return g
    end
    return create("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = glyph, TextTransparency = alpha or 0,
        TextColor3 = color, TextSize = textSize, Font = Enum.Font.GothamBlack, ZIndex = z, Parent = parent,
    })
end
local function fadeGlyph(g, t, a)
    if g:IsA("CanvasGroup") then tween(g, t, { GroupTransparency = a }) else tween(g, t, { TextTransparency = a }) end
end

-- multi-touch safe tracking: a drag only follows the finger (InputObject) that started it.
-- mouse: any MouseMovement / MouseButton1 counts.
-- anti-misswipe for sliders: a finger only grabs a slider after a clear HORIZONTAL swipe (or a 0.3 s hold).
-- Vertical swipes fall through to page scrolling and plain taps do nothing. Mouse = immediate.
-- Turn off with  Yqantg.SliderGuard = false
local function guardTouch(input, arm, abort)
    if Yqantg.Live3D or input.UserInputType ~= Enum.UserInputType.Touch or Yqantg.SliderGuard == false then arm(); return end
    local sx, sy = input.Position.X, input.Position.Y
    local settled, conn = false, nil
    local function finish() settled = true; if conn then conn:Disconnect(); conn = nil end end
    conn = UserInputService.InputChanged:Connect(function(i)
        if settled or i ~= input then return end
        local dx, dy = math.abs(i.Position.X - sx), math.abs(i.Position.Y - sy)
        if dx > 8 and dx > dy * 1.5 then finish(); arm()
        elseif dy > 8 then finish(); abort() end
    end)
    input.Changed:Connect(function()
        if input.UserInputState == Enum.UserInputState.End and not settled then finish(); abort() end
    end)
    task.delay(0.3, function()
        if settled then return end
        if math.abs(input.Position.X - sx) < 8 and math.abs(input.Position.Y - sy) < 8
            and input.UserInputState ~= Enum.UserInputState.End then
            finish(); arm()
        end
    end)
end

local function ownsMove(tracked, i)
    if not tracked then return false end
    if Yqantg.Live3D then   -- match by kind, not by identity
        return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement
    end
    if tracked.UserInputType == Enum.UserInputType.Touch then return i == tracked end
    return i.UserInputType == Enum.UserInputType.MouseMovement
end
local function ownsEnd(tracked, i)
    if not tracked then return false end
    if Yqantg.Live3D then
        return i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1
    end
    if tracked.UserInputType == Enum.UserInputType.Touch then return i == tracked end
    return i.UserInputType == Enum.UserInputType.MouseButton1
end

local function gradient(p, key, transparency)
    local g = create("UIGradient", { Parent = p })
    bind(g, "Color", key or "AccentGrad")
    if transparency then g.Transparency = transparency end
    return g
end

-- subtle white -> gray glass sheen (multiplies the frame colour)
local function sheen(p, rot, level)
    local d = level or 175
    return create("UIGradient", {
        Color = ColorSequence.new(WHITE, Color3.fromRGB(d, d, d)),
        Rotation = rot or 90, Parent = p,
    })
end

-- rotating black/white comet border (driven by the central animator)
-- opt.idle = only spins when entry.on = true (hover) · opt.gate = visibility check
local function glowStroke(p, thick, speed, tr, opt)
    opt = opt or {}
    local s = create("UIStroke", {
        Thickness = thick or 1, Color = WHITE, Transparency = tr or 0,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = p,
    })
    local g = gradient(s, "GlowGrad")
    local base = tr or 0
    local h = animate(p, function(t)
        g.Rotation = (t * (speed or 60)) % 360
        -- opt.pulse = "breathing" glow (only for strokes whose Transparency is not tweened elsewhere)
        if opt.pulse then s.Transparency = math.clamp(base + math.sin(t * 3.5) * 0.15, 0.02, 0.8) end
    end, opt.gate)
    if opt.idle then h.entry.on = false end
    return s, g, h
end

----------------------------------------------------------------------
-- Liquid Glass - Black Crimson (smoky wine glass, blood-red rim light, never white)
-- The whole look is driven by Yqantg.Glass, so it can be tuned from one place:
--   Tint  = colour of the frost            Hi   = light that catches the top edge (soft gray)
--   Lo    = depth at the bottom            Edge = refraction rim
--   Gloss = 0 (fully matte) .. 1 (glossy)  Body = how solid the smoky gray is (0 clear .. 1 solid)
--   Veil  = transparency of the extra frost veil on hosts that have their own fill
----------------------------------------------------------------------
do
    local def = {
        Tint  = Color3.fromRGB(22, 19, 34),
        Hi    = Color3.fromRGB(30, 26, 46),
        Lo    = Color3.fromRGB(18, 15, 28),
        Edge  = Color3.fromRGB(98, 82, 150),
        Gloss = 0,
        Body  = 0.9,
        Veil  = 0.9,
    }
    Yqantg.Glass = Yqantg.Glass or {}
    for k, v in pairs(def) do if Yqantg.Glass[k] == nil then Yqantg.Glass[k] = v end end
end

-- stop a themed property from being reset by theme changes (glass owns its own colours)
local function unbind(inst, prop)
    local list = Yqantg._themed
    for i = #list, 1, -1 do
        local e = list[i]
        if e[1] == inst and e[2] == prop then table.remove(list, i) end
    end
end

-- colour / opacity / rim sequences shared by both glass builders
local function glassSeqs(st, gloss)
    local G = Yqantg.Glass
    local function T(v) return 1 - (1 - v) * st end          -- scale an alpha by the strength
    local b = math.clamp(G.Body, 0.05, 0.9)                    -- how solid the smoky body is
    local topA = math.clamp(0.14 + 0.26 * gloss, 0, 0.9)       -- opacity of the soft light along the top edge
    local col = ColorSequence.new({
        ColorSequenceKeypoint.new(0, G.Hi),
        ColorSequenceKeypoint.new(0.18, G.Tint),
        ColorSequenceKeypoint.new(0.72, G.Tint:Lerp(G.Lo, 0.5)),
        ColorSequenceKeypoint.new(1, G.Lo),
    })
    local alpha = NumberSequence.new({
        NumberSequenceKeypoint.new(0, T(1 - topA)),
        NumberSequenceKeypoint.new(0.18, T(1 - b)),
        NumberSequenceKeypoint.new(0.72, T(1 - b * 0.95)),
        NumberSequenceKeypoint.new(1, T(1 - math.min(b * 1.15, 0.95))),
    })
    local c = 0.3 + (1 - gloss) * 0.25                         -- brightest point of the rim (matte = dimmer)
    local rim = NumberSequence.new({
        NumberSequenceKeypoint.new(0, T(c)),
        NumberSequenceKeypoint.new(0.3, T(0.84)),
        NumberSequenceKeypoint.new(0.62, T(0.92)),
        NumberSequenceKeypoint.new(1, T(math.min(c + 0.08, 1))),
    })
    return col, alpha, rim, T
end

-- Liquid Glass built from child frames (use on hosts WITHOUT a UIListLayout: buttons, pills, cards)
-- o.radius = corner radius (default full pill) - o.nobg = leave the host's own fill alone
-- o.strength = 0..1 (softer) - o.gloss = override Yqantg.Glass.Gloss - o.lite = no bottom light line
local function liquidGlass(f, o)
    o = o or {}
    local G = Yqantg.Glass
    local st = o.strength or 1
    local gloss = o.gloss or G.Gloss
    local R = UDim.new(0, o.radius or 500)
    local z = math.max((o.z or f.ZIndex) - 1, 0)               -- glass sits UNDER the host's content
    local col, alpha, rimA, T = glassSeqs(st, gloss)
    if not o.nobg then
        f.BackgroundColor3 = G.Tint
        f.BackgroundTransparency = o.alpha or G.Veil
    end
    -- lens body: soft gray light at the top fading to a darker bottom
    local body = create("Frame", { Name = "GlassBody", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0, BorderSizePixel = 0, ZIndex = z, Parent = f })
    create("UICorner", { CornerRadius = R, Parent = body })
    create("UIGradient", { Rotation = 90, Color = col, Transparency = alpha, Parent = body })
    -- faint top sheen (gray, not white)
    local spec = create("Frame", {
        Name = "GlassSpec", AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 1.5), Size = UDim2.new(1, -14, 0.4, 0),
        BackgroundColor3 = G.Hi, BorderSizePixel = 0, ZIndex = z, Parent = f,
    })
    create("UICorner", { CornerRadius = R, Parent = spec })
    create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(T(1 - (0.04 + 0.14 * gloss)), 1), Parent = spec })
    -- thin light caught on the bottom inner edge (the "liquid" look)
    if not o.lite then
        local floor = create("Frame", {
            Name = "GlassFloor", AnchorPoint = Vector2.new(.5, 1), Position = UDim2.new(.5, 0, 1, -1.5), Size = UDim2.new(0.6, 0, 0, 1.5),
            BackgroundColor3 = G.Hi, BorderSizePixel = 0, ZIndex = z, Parent = f,
        })
        create("UIGradient", { Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, T(0.82)), NumberSequenceKeypoint.new(1, 1),
        }), Parent = floor })
    end
    -- refraction rim: lit corners, quiet middle
    local rim = create("UIStroke", { Name = "GlassRim", Thickness = o.rim or 1.2, Color = G.Edge, Transparency = 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
    create("UIGradient", { Rotation = 35, Transparency = rimA, Parent = rim })
    return body, spec, rim
end

-- The same look built ONLY from the host's own properties (no child frames), so it is safe on hosts that
-- use a UIListLayout / UIPadding: sections, element rows, docks, the top capsule.
-- o.grad / o.stroke / o.strokeGrad = reuse the host's existing gradient / stroke / stroke gradient
local function glassSkin(f, o)
    o = o or {}
    local G = Yqantg.Glass
    local st = o.strength or 1
    local gloss = o.gloss or G.Gloss
    local col, alpha, rimA = glassSeqs(st, gloss)
    unbind(f, "BackgroundColor3")
    f.BackgroundColor3 = WHITE
    f.BackgroundTransparency = 0
    local g = o.grad
    if not (g and g.Parent) then g = create("UIGradient", { Parent = f }) end
    g.Name = "GlassShade"; g.Rotation = o.rotation or 90; g.Offset = Vector2.new(0, 0)
    g.Color = col; g.Transparency = alpha
    local s = o.stroke or f:FindFirstChildOfClass("UIStroke")
    if s then
        unbind(s, "Color")
        s.Color = G.Edge
        s.Transparency = 0
        local sg = o.strokeGrad
        if not (sg and sg.Parent) then sg = create("UIGradient", { Parent = s }) end
        sg.Color = ColorSequence.new(WHITE)
        sg.Rotation = 35
        sg.Transparency = rimA
    end
    return g, s
end

-- click ripple (host must not use a UIListLayout and should clip descendants)
-- v2: soft bloom + a thinner accent ring that trails behind it
local function ripple(host, x, scaleObj, alpha)
    if not (host and host.Parent) then return end
    local s = scaleObj and scaleObj.Scale or 1
    if not s or s <= 0 then s = 1 end
    local w, h = host.AbsoluteSize.X / s, host.AbsoluteSize.Y / s
    local rx = math.clamp((x - host.AbsolutePosition.X) / s, 0, w)
    local d = math.max(w, h) * 2.8
    local r = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromOffset(rx, h / 2), Size = UDim2.fromOffset(0, 0),
        BackgroundColor3 = resolve("Accent"):Lerp(WHITE, 0.3), BackgroundTransparency = alpha or 0.75, BorderSizePixel = 0, ZIndex = 2, Parent = host,
    })
    corner(r, 500)
    tween(r, 0.55, { Size = UDim2.fromOffset(d, d), BackgroundTransparency = 1 }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    local ring = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromOffset(rx, h / 2), Size = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2, Parent = host,
    })
    corner(ring, 500)
    local rs = create("UIStroke", { Thickness = 2, Color = resolve("Accent"), Transparency = 0.45, Parent = ring })
    tween(ring, 0.8, { Size = UDim2.fromOffset(d * 0.8, d * 0.8) }, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
    tween(rs, 0.8, { Transparency = 1, Thickness = 0.5 }, Enum.EasingStyle.Quad)
    task.delay(0.85, function() r:Destroy(); ring:Destroy() end)
end

-- keep: "window" (top bar always reachable) | "full" (fully on-screen) | nil
local function makeDraggable(handle, target, getScale, onMove, keep)
    local dragging, dragStart, startPos, startAbs, track = false, nil, nil, nil, nil
    local startRaw, isMoving = nil, false
    local function stop()
        if dragging then dragging = false; Yqantg:_lock("drag", false) end
    end
    handle.InputBegan:Connect(function(i)
        if isPress(i) then
            if dragging then return end   -- already held by another finger
            dragging, dragStart, startPos, startAbs, track = true, nil, target.Position, target.AbsolutePosition, i
            startRaw, isMoving = Vector2.new(i.Position.X, i.Position.Y), false
            Yqantg:_lock("drag", true)
            i.Changed:Connect(function()
                if i.UserInputState == Enum.UserInputState.End then stop() end
            end)
        end
    end)
    connect(UserInputService.InputEnded, function(i) if dragging and ownsEnd(track, i) then stop() end end)
    connect(UserInputService.InputChanged, function(i)
        if dragging and ownsMove(track, i) then
            if not isMoving then
                if (Vector2.new(i.Position.X, i.Position.Y) - startRaw).Magnitude < 8 then return end
                isMoving, dragStart = true, Yqantg.P3D.pos(i, target)   -- anchor here: no jump
            end
            local p = Yqantg.P3D.pos(i, target)
            local d = p - dragStart
            local s = getScale and getScale() or 1
            local par = target.Parent
            if keep and par then
                local vp, sz = par.AbsoluteSize, target.AbsoluteSize
                local nx, ny = startAbs.X + d.X, startAbs.Y + d.Y
                if keep == "full" then
                    nx = math.clamp(nx, 0, math.max(vp.X - sz.X, 0))
                    ny = math.clamp(ny, 0, math.max(vp.Y - sz.Y, 0))
                else
                    nx = math.clamp(nx, 80 - sz.X, vp.X - 80)
                    ny = math.clamp(ny, 0, vp.Y - 44)
                end
                d = Vector2.new(nx - startAbs.X, ny - startAbs.Y)
            end
            if onMove then onMove(d) end
            target.Position = UDim2.new(
                startPos.X.Scale, startPos.X.Offset + d.X / s,
                startPos.Y.Scale, startPos.Y.Offset + d.Y / s)
        end
    end)
end

----------------------------------------------------------------------
-- Theme switching
----------------------------------------------------------------------
function Yqantg:SetTheme(name)
    if not self.Themes[name] then return end
    self.CurrentTheme = name
    for i = #self._themed, 1, -1 do
        local e = self._themed[i]
        if e[1] and e[1].Parent then
            local v = resolve(e[3])
            if typeof(v) == "Color3" then
                tween(e[1], 0.3, { [e[2]] = v }, Enum.EasingStyle.Quad)
            else
                e[1][e[2]] = v
            end
        else
            table.remove(self._themed, i)
        end
    end
    for _, fn in ipairs(self._refresh) do pcall(fn) end
end

-- rainbow accent: cycles the active theme's Accent (originals are restored when turned off)
function Yqantg:ToggleRGBFlow(state)
    if self.Panel3D then state = false end
    if self._rgbConn then self._rgbConn:Disconnect(); self._rgbConn = nil end
    local th = self.Themes[self.CurrentTheme]
    if self._rgbSaved then
        for name, c in pairs(self._rgbSaved) do if self.Themes[name] then self.Themes[name].Accent = c end end
        self._rgbSaved = nil
        self:SetTheme(self.CurrentTheme)
    end
    if not state or not th then return end
    self._rgbSaved = { [self.CurrentTheme] = th.Accent }
    local hue, acc = 0, 0
    self._rgbConn = connect(RunService.Heartbeat, function(dt)
        acc = acc + dt
        if acc < 0.12 then return end          -- ~8 Hz: SetTheme re-tints every themed element
        hue = (hue + acc * 0.12) % 1; acc = 0
        local cur = self.Themes[self.CurrentTheme]
        if cur then
            if not self._rgbSaved[self.CurrentTheme] then self._rgbSaved[self.CurrentTheme] = cur.Accent end
            cur.Accent = Color3.fromHSV(hue, 0.8, 1)
            self:SetTheme(self.CurrentTheme)
        end
    end)
end

----------------------------------------------------------------------
-- Root gui + notifications
----------------------------------------------------------------------
function Yqantg:_ensureGui()
    if self._gui and self._gui.Parent then return self._gui end

    local g = create("ScreenGui", {
        Name = "YqantgUI_" .. HttpService:GenerateGUID(false):sub(1, 6),
        ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 999,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Archivable = false,  -- blocks SaveInstance / :Clone() ripping the built UI
    })
    g.DescendantAdded:Connect(function(d) pcall(function() d.Archivable = false end) end)  -- every element we build stays unclonable
    Compat.mountGui(g)

    self._gui = g
    -- global click sound: every button / textbox in the UI clicks, even ones with no explicit _sfx call.
    -- Deferred so a specific cue (Toggle, Tab, Close...) played by the element itself wins and nothing doubles.
    do
        local function hookSfx(d)
            if d:IsA("GuiButton") then
                d.MouseButton1Click:Connect(function()
                    if d:GetAttribute("NoSfx") then return end
                    local n = self._sfxN or 0
                    task.defer(function()
                        if (self._sfxN or 0) == n then self:_sfx("Click") end
                    end)
                end)
            elseif d:IsA("TextBox") then
                d.Focused:Connect(function() self:_sfx("Click") end)
            end
        end
        g.DescendantAdded:Connect(function(d) pcall(hookSfx, d) end)
        for _, d in ipairs(g:GetDescendants()) do pcall(hookSfx, d) end
        self._hookSfx = hookSfx
    end
    self:_startAnimator()
    FX.autoAttach(g)
    FX.phys.calibrate(g)
    self._notifHolder = create("Frame", {
        Name = "Notifications", BackgroundTransparency = 1,
        AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 12),
        Size = UDim2.new(0, 300, 1, -24), ZIndex = 100, Parent = g,
    }, {
        create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
    })
    self:_buildTip(g)
    if self.AnimeIcons and (self.Icons.Notify == nil or self.Icons.Orb == nil) then self:_warmPool(4) end
    return g
end

function Yqantg:_buildTip(g)
    local tip = create("CanvasGroup", {
        Name = "Tooltip", AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0),
        BackgroundColor3 = Color3.fromRGB(14, 4, 7), BorderSizePixel = 0, GroupTransparency = 1,
        Visible = false, ZIndex = 180, Parent = g,
    })
    create("UICorner", { CornerRadius = UDim.new(0, 7), Parent = tip })
    create("UIStroke", { Thickness = 1, Color = Color3.fromRGB(160, 38, 58), Transparency = 0.25, Parent = tip })
    create("UIPadding", { PaddingTop = UDim.new(0, 5), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 9), Parent = tip })
    local lbl = create("TextLabel", {
        BackgroundTransparency = 1, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.fromOffset(0, 0),
        Text = "", TextSize = 11, Font = Enum.Font.GothamMedium, TextColor3 = Color3.fromRGB(235, 235, 240),
        TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 181, Parent = tip,
    })
    create("UISizeConstraint", { MaxSize = Vector2.new(230, math.huge), Parent = lbl })
    local sc = create("UIScale", { Scale = 0.9, Parent = tip })
    self._tip = { frame = tip, label = lbl, scale = sc, tok = 0 }
end

function Yqantg:_showTip(str)
    if self.Tooltips == false then return end
    local t = self._tip
    if not t then return end
    t.tok = t.tok + 1
    local my = t.tok
    t.label.Text = str
    task.delay(0.35, function()
        if my ~= t.tok then return end
        t.frame.Visible = true
        t.scale.Scale = 0.9
        tween(t.frame, 0.18, { GroupTransparency = 0 })
        tween(t.scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
    end)
end

function Yqantg:_hideTip()
    local t = self._tip
    if not t then return end
    t.tok = t.tok + 1
    local my = t.tok
    tween(t.frame, 0.12, { GroupTransparency = 1 })
    task.delay(0.13, function() if my == t.tok then t.frame.Visible = false end end)
end

function Yqantg:_moveTip(x, y)
    local t = self._tip
    if not t then return end
    local cam = workspace.CurrentCamera
    local vp = cam and cam.ViewportSize or Vector2.new(1920, 1080)
    local px = math.min(x + 14, vp.X - t.frame.AbsoluteSize.X - 8)
    t.frame.Position = UDim2.fromOffset(px, y + 18)
end

function Yqantg:Notify(o)
    o = o or {}
    self:_ensureGui()
    self:_sfx("Notify")
    local st = Status[o.Type or "Info"] or Status.Info
    if self.Island ~= false and HY() then
        pcall(function() self:IslandShow(o.Title or st[3], o.Content or "", math.min(o.Duration or 4, 3.5), o.Type or "Info") end)
    end
    local duration = math.max(tonumber(o.Duration) or 4, 0.2)
    self._notifCount = (self._notifCount or 0) + 1
    local BLACK = Color3.new(0, 0, 0)

    local wrap = create("Frame", {
        BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 68),
        LayoutOrder = self._notifCount, Parent = self._notifHolder,
    })
    -- 3D: card lives on a "slide" layer with its own soft shadow, swings in with a tilt
    local slide = create("Frame", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Position = UDim2.fromOffset(330, 0),
        Rotation = 9, Parent = wrap,
    })
    softShadow(slide, { offset = 7, spread = 36, transparency = 0.35 })
    local card = create("Frame", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = resolve("Side"),
        BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 2, Parent = slide,
    })
    corner(card, 14)
    sheen(card, 20, 190)
    liquidGlass(card, { nobg = true, radius = 14, strength = 0.85, lite = true })     -- notification = glass
    local _, _, spin = glowStroke(card, 1.2, 90, 0.2)

    local icon = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(0, 0), Position = UDim2.fromOffset(28, 34),
        BackgroundColor3 = st[1], BorderSizePixel = 0, Parent = card,
    })
    corner(icon, 18)
    local iconTxt = statusGlyph(icon, st[2], 18, BLACK, 1, 1, 0.5)
    -- anime picture inside the icon (status glyph moves to a small badge)
    local hasPic = false
    local pic = create("ImageLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(2, 2), Size = UDim2.new(1, -4, 1, -4),
        ImageTransparency = 1, ScaleType = Enum.ScaleType.Crop, ZIndex = 2, Parent = icon,
    })
    corner(pic, 18)
    local badge = create("Frame", {
        AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, 3, 1, 3), Size = UDim2.fromOffset(15, 15),
        BackgroundColor3 = st[1], BorderSizePixel = 0, Visible = false, ZIndex = 4, Parent = icon,
    })
    corner(badge, 8)
    create("UIStroke", { Thickness = 1.5, Color = resolve("Side"), Parent = badge })
    statusGlyph(badge, st[2], 10, BLACK, 5, 0, 0.62)
    self:_image(self.Icons.Notify, function(asset)
        if not pic.Parent then return end
        hasPic = true
        pic.Image = asset
        tween(pic, 0.35, { ImageTransparency = 0 })
        fadeGlyph(iconTxt, 0.2, 1)
        badge.Visible = true
    end)

    -- status dot is drawn (a "●" glyph can render as an empty box on some fonts) and breathes softly
    local tagDot = create("Frame", {
        Position = UDim2.fromOffset(56, 10), Size = UDim2.fromOffset(6, 6), BackgroundColor3 = st[1], BorderSizePixel = 0, Parent = card,
    })
    create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = tagDot })
    animate(tagDot, function(t) tagDot.BackgroundTransparency = math.clamp(0.6 - 0.55 * FX.beat(t), 0, 1) end)
    local tag = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(67, 7), Size = UDim2.new(1, -120, 0, 12),
        Text = st[3], TextColor3 = st[1], TextSize = 9, Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Left, Parent = card,
    })
    local title = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(56, 21), Size = UDim2.new(1, -66, 0, 16),
        Text = o.Title or "Notification", TextColor3 = Color3.fromRGB(250, 250, 252), TextSize = 13,
        Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = card,
    })
    local body = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(56, 38), Size = UDim2.new(1, -66, 0, 14),
        Text = o.Content or "", TextColor3 = Color3.fromRGB(184, 128, 138), TextSize = 11,
        Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, Parent = card,
    })
    local clock = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.new(1, -62, 0, 7), Size = UDim2.fromOffset(34, 12),
        Text = os.date("%H:%M"), TextColor3 = Color3.fromRGB(150, 84, 98), TextSize = 10,
        Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Right, Parent = card,
    })

    local close = create("TextButton", {
        BackgroundTransparency = 1, Position = UDim2.new(1, -24, 0, 4), Size = UDim2.fromOffset(20, 18),
        Text = "X", TextColor3 = Color3.fromRGB(196, 110, 124), TextSize = 11, Font = Enum.Font.GothamBold, Parent = card,
    })

    local bar = create("Frame", {
        Position = UDim2.new(0, 0, 1, -3), Size = UDim2.new(1, 0, 0, 3),
        BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = card,
    })
    gradient(bar, "AccentGrad")

    local cardScale = create("UIScale", { Parent = card })
    card.MouseEnter:Connect(function() tween(cardScale, 0.25, { Scale = 1.035 }, Enum.EasingStyle.Back) end)
    card.MouseLeave:Connect(function() tween(cardScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back) end)
    local dead = false
    local function dismiss()
        if dead then return end
        dead = true
        tween(slide, 0.3, { Position = UDim2.fromOffset(330, 0), Rotation = -10 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
        task.delay(0.3, function()
            spin:Disconnect()
            -- the cards below glide up instead of jumping
            if wrap.Parent then tween(wrap, 0.22, { Size = UDim2.new(1, 0, 0, 0) }, Enum.EasingStyle.Quint) end
            task.delay(0.24, function() wrap:Destroy() end)
        end)
    end
    close.MouseButton1Click:Connect(dismiss)

    -- interactive buttons: Notify({ Buttons = { { Text = "Yes", Callback = fn }, { Text = "No" } } })
    if type(o.Buttons) == "table" and #o.Buttons > 0 then
        wrap.Size = UDim2.new(1, 0, 0, 98)
        local btnHolder = create("Frame", {
            Position = UDim2.fromOffset(56, 60), Size = UDim2.new(1, -66, 0, 24),
            BackgroundTransparency = 1, Parent = card,
        })
        create("UIListLayout", {
            FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 6),
            SortOrder = Enum.SortOrder.LayoutOrder, Parent = btnHolder,
        })
        for idx, bInfo in ipairs(o.Buttons) do
            local b = create("TextButton", {
                Size = UDim2.new(0, 72, 1, 0), BackgroundColor3 = Color3.fromRGB(38, 10, 16),
                Text = bInfo.Text or "Button", TextSize = 10, Font = Enum.Font.GothamBold,
                TextColor3 = WHITE, AutoButtonColor = false, LayoutOrder = idx, Parent = btnHolder,
            })
            corner(b, 6)
            create("UIStroke", { Thickness = 1, Color = Color3.fromRGB(150, 36, 56), Transparency = 0.3, Parent = b })
            b.MouseEnter:Connect(function() tween(b, 0.15, { BackgroundColor3 = Color3.fromRGB(92, 18, 32) }) end)
            b.MouseLeave:Connect(function() tween(b, 0.15, { BackgroundColor3 = Color3.fromRGB(38, 10, 16) }) end)
            b.MouseButton1Click:Connect(function()
                Yqantg:_sfx("Click")
                if bInfo.Callback then task.spawn(bInfo.Callback) end
                dismiss()
            end)
        end
    end

    tween(slide, 0.7, { Position = UDim2.fromOffset(0, 0), Rotation = 0 }, Enum.EasingStyle.Back)
    task.delay(0.2, function()
        tween(icon, 0.5, { Size = UDim2.fromOffset(36, 36) }, Enum.EasingStyle.Back)
        if not hasPic then fadeGlyph(iconTxt, 0.3, 0) end
    end)
    -- countdown pauses while the card is hovered / held (capped, so a stuck touch can never pin it forever)
    local hovered, held = false, 0
    card.MouseEnter:Connect(function() hovered = true end)
    card.MouseLeave:Connect(function() hovered = false end)
    task.spawn(function()
        local left = duration
        while left > 0 and not dead do
            local dt = task.wait(0.05)
            if hovered and held < 6 then held = held + dt else left = left - dt end
            if bar.Parent then bar.Size = UDim2.new(math.max(left / duration, 0), 0, 0, 3) end
        end
        dismiss()
    end)
    task.delay(0.5, function()
        if card.Parent and not dead then FX.shine(card, 0.45); FX.ping(icon, 1.5) end
    end)
end

----------------------------------------------------------------------
-- Boot intro (baked into the library)
-- Plays automatically once, the moment the library is loaded, and
-- blocks the loader until it finishes. Scripts that use the library
-- cannot remove, skip or customise it.  Yqantg:Splash() is kept only
-- for backwards compatibility: it just waits for the intro to end.
----------------------------------------------------------------------
local Intro = { running = false, done = false }
local MENU_BG, INTRO_BG = 99906811224227, 87857413763120

local function art(parent, id, z, transparency)
    return create("ImageLabel", { Name = "Art", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = z,
        Image = "rbxthumb://type=Asset&id=" .. id .. "&w=420&h=420", ImageTransparency = transparency,
        ScaleType = Enum.ScaleType.Crop, Parent = parent })
end

local function playIntro(self)
    if Intro.running or Intro.done then return end
    Intro.running = true
    self:_ensureGui()

    local g = create("ScreenGui", { Name = "YqantgIntro_" .. HttpService:GenerateGUID(false):sub(1, 6),
        ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 2147483000,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Archivable = false })
    pcall(function() g.ScreenInsets = Enum.ScreenInsets.None end)
    Compat.mountGui(g)

    -- ===== HOLO SUMMON: your 3D avatar is scanned in on a hologram pad inside a HUD (tap = skip)
    local VIOLET, PINK = Color3.fromRGB(168, 112, 255), Color3.fromRGB(0, 224, 255)
    local CYAN, WHITE, DARK = Color3.fromRGB(255, 255, 255), Color3.new(1, 1, 1), Color3.fromRGB(0, 0, 0)
    local DUR = 8
    local conn, skipConn
    local skip = false

    local function sfx(key, vol, speed)
        local id = self.IntroSounds and self.IntroSounds[key]
        if not (self.SoundEnabled and id) then return end
        local s = create("Sound", { SoundId = id, Volume = vol * (self.SoundVolume or 1), PlaybackSpeed = speed, Parent = g })
        pcall(function() s:Play() end)
    end

    local function body()                              -- the intro IS the menu: built with the real HexUI parts
        local H = Yqantg.HexUI
        if not self.CurrentTheme or self.CurrentTheme ~= "Hex HUD" then self:SetTheme("Hex HUD") end
        local root = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0),
            BorderSizePixel = 0, Active = true, Parent = g })
        art(root, INTRO_BG, -3, .3)
        for _, o in ipairs({ {-5,0}, {5,0}, {0,-5}, {0,5}, {-4,-4}, {4,4}, {-4,4}, {4,-4} }) do
            art(root, INTRO_BG, -2, .82).Position = UDim2.fromOffset(o[1], o[2])
        end
        local drops = {}                               -- thin streaks of light falling in the dark
        for i = 1, 30 do
            local d = create("Frame", { Size = UDim2.fromOffset(1, math.random(30, 120)), BorderSizePixel = 0,
                BackgroundColor3 = WHITE, BackgroundTransparency = math.random(75, 93) / 100, Parent = root })
            drops[i] = { f = d, x = math.random(), y = math.random(), v = .15 + math.random() * .5 }
        end

        -- same size / scale as the real window, so the dissolve lines up
        local cam0 = workspace.CurrentCamera
        local vp = cam0 and cam0.ViewportSize or Vector2.new(1280, 720)
        local base = math.clamp(math.min(vp.X / 760, vp.Y / 480), 0.5, 1)
        base = math.max(0.5, math.floor(base * 20) / 20)
        base = math.min(base, vp.X * 0.84 / 720, vp.Y * 0.76 / 440)

        local win = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
            Size = UDim2.fromOffset(720, 440), BorderSizePixel = 0, Parent = root })
        bind(win, "BackgroundColor3", "Bg")
        local sc = create("UIScale", { Scale = base * .9, Parent = win })
        H.scale = sc
        create("UIStroke", { Color = WHITE, Thickness = 1, Transparency = .6, Parent = win })
        art(win, MENU_BG, -1, .15)
        H.frame(win, 72)

        local blocks = {}                              -- { object, dx, dy }, revealed one by one
        local function queue(o, dx, dy) o.Visible = false; blocks[#blocks + 1] = { o, o.Position, dx, dy } end
        local function frame(x, y, w, h, parent)
            return create("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h),
                BackgroundTransparency = 1, Parent = parent or win })
        end

        -- header (identical to the menu)
        local top = frame(0, 0, 720, 72)
        local avatar = create("ImageLabel", { BorderSizePixel = 0, Parent = top,
            Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150" })
        bind(avatar, "BackgroundColor3", "Element")
        create("UICorner", { Parent = avatar })
        local title = text(top, "Yqantg Hub", 19, "Text", Enum.Font.GothamBold)
        local subtitle = text(top, LocalPlayer.Name, 11, "SubText", Enum.Font.Gotham)
        local dot = create("Frame", { Size = UDim2.fromOffset(6, 6), BorderSizePixel = 0, Parent = top })
        create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dot })
        bind(dot, "BackgroundColor3", "Accent")
        local gear = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
            Size = UDim2.fromOffset(32, 32), BorderSizePixel = 0, Parent = top })
        bind(gear, "BackgroundColor3", "Element")
        create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = gear })
        local cog = text(gear, utf8.char(0x2699), 18, "Text", Enum.Font.GothamBold)
        cog.Size, cog.TextXAlignment, cog.ZIndex = UDim2.fromScale(1, 1), Enum.TextXAlignment.Center, 5
        H.header(top, win, avatar, title, subtitle, dot, gear)
        queue(top, 0, -30)

        -- hexagonal tabs
        for i, name in ipairs({ "Info", "Main", "More", "Dev", "Config", "Console" }) do
            local tab = frame(18, i == 6 and 398 or 80 + (i - 1) * 38, 154, 32)
            H.tab(tab, name, 154)(i == 1)
            local lab = text(tab, name, 13, i == 1 and "Text" or "SubText", Enum.Font.GothamBold)
            lab.Position, lab.Size, lab.ZIndex = UDim2.fromOffset(40, 0), UDim2.new(1, -60, 1, 0), 3
            queue(tab, -60, 0)
        end

        -- the real Info board: welcome card, owner, socials, hologram pad + your 3D avatar
        local page = frame(188, 82, 520, 262)
        H.info({ Body = page })
        queue(page, 50, 0)

        -- stats plates
        local values = {}
        for i, name in ipairs({ "FPS", "PLAYERS", "ACCOUNT AGE" }) do
            local plate = frame(188 + (i - 1) * 176, 354, 168, 52)
            H.poly(plate, 168, 52, { { 0, 14, 0 }, { 1, 0, 0 }, { 1, -14, 1 }, { 0, 0, 1 } }, { z = 1 })
            local t = text(plate, name, 9, "Accent", Enum.Font.GothamBold)
            t.Position, t.Size, t.ZIndex = UDim2.fromOffset(22, 7), UDim2.fromOffset(130, 12), 3
            local v = text(plate, "--", 19, "Text", Enum.Font.GothamBlack)
            v.Position, v.Size, v.ZIndex = UDim2.fromOffset(22, 21), UDim2.fromOffset(130, 24), 3
            values[i] = v
            queue(plate, 0, 30)
        end
        values[2].Text = #Players:GetPlayers() .. "/" .. Players.MaxPlayers
        values[3].Text = LocalPlayer.AccountAge .. " days"

        local status = text(win, "", 10, "SubText", Enum.Font.Code)
        status.Position, status.Size = UDim2.fromOffset(188, 414), UDim2.fromOffset(300, 14)
        local bar = create("Frame", { Position = UDim2.fromOffset(188, 431), Size = UDim2.fromOffset(0, 2),
            BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = win })

        local t0, frames = os.clock(), 0
        skipConn = UserInputService.InputBegan:Connect(function(i)
            local t = i.UserInputType
            if os.clock() - t0 > .8 and (t == Enum.UserInputType.Touch or t == Enum.UserInputType.MouseButton1
                or t == Enum.UserInputType.Keyboard) then skip = true end
        end)
        conn = RunService.RenderStepped:Connect(function(dt)
            local t = os.clock() - t0
            frames = frames + 1
            if frames % 15 == 0 then values[1].Text = tostring(math.floor(1 / math.max(dt, 1e-3))) end
            for _, d in ipairs(drops) do d.f.Position = UDim2.fromScale(d.x, (d.y + t * d.v) % 1.2 - .2) end
        end)

        -- soft fade: hide an object tree now, return a function that fades it back in
        local function fader(obj, skipSet)
            local items = {}
            local function add(o)
                if skipSet and skipSet[o] then return end
                local props = {}
                if o:IsA("GuiObject") then props[#props + 1] = "BackgroundTransparency" end
                if o:IsA("TextLabel") or o:IsA("TextButton") then props[#props + 1] = "TextTransparency" end
                if o:IsA("ImageLabel") or o:IsA("ViewportFrame") then props[#props + 1] = "ImageTransparency" end
                if o:IsA("UIStroke") then props[#props + 1] = "Transparency" end
                for _, p in ipairs(props) do
                    if o[p] < 1 then items[#items + 1] = { o, p, o[p] }; o[p] = 1 end
                end
                for _, c in ipairs(o:GetChildren()) do add(c) end
            end
            add(obj)
            return function(dur)
                for _, it in ipairs(items) do tween(it[1], dur, { [it[2]] = it[3] }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut) end
            end
        end
        local isBlock = {}
        for _, q in ipairs(blocks) do isBlock[q[1]] = true; q[5] = fader(q[1]) end
        local backdrop = fader(root, isBlock)          -- screen, artwork and empty window

        local shown = 0
        local function reveal()
            shown = shown + 1
            local q = blocks[shown]
            local o, home = q[1], q[2]
            o.Position = home + UDim2.fromOffset(q[3] * .5, q[4] * .5)
            o.Visible = true
            tween(o, 1.3, { Position = home }, Enum.EasingStyle.Quint)
            q[5](.9)
        end
        sfx("Slash", .5, .6)
        backdrop(1.3)
        sc.Scale = base * .94
        tween(sc, 2, { Scale = base }, Enum.EasingStyle.Quint)
        sfx("Impact", .7, .7)
        while not skip and os.clock() - t0 < DUR do
            local t = os.clock() - t0
            while shown < #blocks and t > .9 + shown * .24 do reveal(); sfx("Shard", .2, 1.2) end
            local a = math.clamp(t / (DUR - .5), 0, 1)
            bar.Size = UDim2.fromOffset(520 * a, 2)
            status.Text = a < 1 and ("> loading " .. math.floor(a * 100) .. "%") or ("> welcome, " .. LocalPlayer.DisplayName)
            RunService.Heartbeat:Wait()
        end
        while shown < #blocks do reveal() end
        sfx("Slash", .9, .8)
    end

    pcall(function()                                  -- an intro error can never break the library
        local ok, err = pcall(body)
        if not ok then warn("[Yqantg] intro: " .. tostring(err)) end
    end)
    if skipConn then skipConn:Disconnect() end
    Intro.running = false
    Intro.done = true

    -- cross-dissolve: the intro stays on top while the real menu comes in underneath
    task.spawn(function()
        local t1 = os.clock()
        while not Yqantg._menuShown and os.clock() - t1 < 3 do task.wait() end
        pcall(function()
            local items = {}
            for _, o in ipairs(g:GetDescendants()) do
                local props = {}
                if o:IsA("GuiObject") then o.Active = false; props[#props + 1] = "BackgroundTransparency" end
                if o:IsA("TextLabel") then props[#props + 1] = "TextTransparency" end
                if o:IsA("ImageLabel") or o:IsA("ViewportFrame") then props[#props + 1] = "ImageTransparency" end
                if o:IsA("UIStroke") then props[#props + 1] = "Transparency" end
                for _, p in ipairs(props) do items[#items + 1] = { o, p, o[p] } end
            end
            local s0, x = os.clock(), 0
            repeat
                x = math.clamp((os.clock() - s0) / .9, 0, 1)
                local e = x * x * (3 - 2 * x)
                for _, it in ipairs(items) do it[1][it[2]] = it[3] + (1 - it[3]) * e end
                RunService.RenderStepped:Wait()
            until x >= 1
        end)
        if conn then conn:Disconnect() end
        g:Destroy()
    end)
end

-- Compatibility shim: the intro is automatic, so this only waits for it.
function Yqantg:Splash()
    while Intro.running and not Intro.done do task.wait() end
end

----------------------------------------------------------------------
-- Config
----------------------------------------------------------------------
-- ===== CONFIG v3: typed text profiles ==============================================
--   YqantgUI/profiles/<name>.yqcfg      one line per flag:  flag|T|value   (T = b n s k c j)
--   header lines (#YQCFG / #saved / #place / #count / #sum) + checksum, auto .bak backup,
--   share codes ("YQ3:...") via Yqantg:ExportConfig() / Yqantg:ImportConfig(code),
--   old .json configs are still listed + loadable.
--   Yqantg.ConfigPerGame = true  -> profiles are kept per game (PlaceId)
local CFG_VER, CFG_EXT = 3, ".yqcfg"

local function esc(s)
    return (tostring(s):gsub("[%%|\r\n]", function(c) return ("%%%02X"):format(c:byte()) end))
end
local function unesc(s)
    return (s:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64R = {}
for i = 1, 64 do B64R[B64:sub(i, i)] = i - 1 end
local function b64enc(s)
    local out = {}
    for i = 1, #s, 3 do
        local a, b, c = s:byte(i, i + 2)
        local v = a * 65536 + (b or 0) * 256 + (c or 0)
        local i1, i2, i3, i4 = math.floor(v / 262144) % 64, math.floor(v / 4096) % 64, math.floor(v / 64) % 64, v % 64
        out[#out + 1] = B64:sub(i1 + 1, i1 + 1) .. B64:sub(i2 + 1, i2 + 1)
            .. (b and B64:sub(i3 + 1, i3 + 1) or "=") .. (c and B64:sub(i4 + 1, i4 + 1) or "=")
    end
    return table.concat(out)
end
local function b64dec(s)
    s = s:gsub("[^%w%+/=]", "")
    local out = {}
    for i = 1, #s, 4 do
        local c1, c2, c3, c4 = s:sub(i, i), s:sub(i + 1, i + 1), s:sub(i + 2, i + 2), s:sub(i + 3, i + 3)
        local v = (B64R[c1] or 0) * 262144 + (B64R[c2] or 0) * 4096 + (B64R[c3] or 0) * 64 + (B64R[c4] or 0)
        out[#out + 1] = string.char(math.floor(v / 65536) % 256)
        if c3 ~= "=" and c3 ~= "" then out[#out + 1] = string.char(math.floor(v / 256) % 256) end
        if c4 ~= "=" and c4 ~= "" then out[#out + 1] = string.char(v % 256) end
    end
    return table.concat(out)
end

local function checksum(str)
    local a, b = 1, 0
    for i = 1, #str do
        a = (a + str:byte(i)) % 65521
        b = (b + a) % 65521
    end
    return ("%04x%04x"):format(b, a)
end

local function encodeValue(v, opt)
    local tv = typeof(v)
    if tv == "boolean" then return "b|" .. (v and "1" or "0")
    elseif tv == "number" then
        if v ~= v or v == math.huge or v == -math.huge then return nil end
        return "n|" .. ("%.14g"):format(v)
    elseif tv == "string" then return "s|" .. esc(v)
    elseif tv == "EnumItem" then return "k|" .. v.Name
    elseif tv == "Color3" then return "c|" .. ("%.5f,%.5f,%.5f,%.4f"):format(v.R, v.G, v.B, (opt and tonumber(opt.Alpha)) or 0)
    elseif tv == "table" then
        local ok, js = pcall(HttpService.JSONEncode, HttpService, v)
        if ok then return "j|" .. esc(js) end
    end
    return nil
end

local function decodeValue(t, p)
    if t == "b" then return p == "1"
    elseif t == "n" then return tonumber(p)
    elseif t == "s" then return unesc(p)
    elseif t == "k" then return Enum.KeyCode[p]
    elseif t == "c" then
        local r, g, b, a = p:match("^([^,]+),([^,]+),([^,]+),([^,]+)$")
        return Color3.new(tonumber(r), tonumber(g), tonumber(b)), tonumber(a)
    elseif t == "j" then return HttpService:JSONDecode(unesc(p))
    end
end

local function parseConfig(text)
    local meta, vals, body = {}, {}, {}
    for line in (tostring(text) .. "\n"):gmatch("([^\n]*)\n") do
        line = line:gsub("\r$", "")
        if line:sub(1, 1) == "#" then
            local k, v = line:match("^#(%w+)%s?(.*)$")
            if k then meta[k] = v end
        elseif line ~= "" then
            body[#body + 1] = line
            local flag, t, p = line:match("^([^|]*)|(%a)|(.*)$")
            if flag then vals[#vals + 1] = { unesc(flag), t, p } end
        end
    end
    return meta, vals, table.concat(body, "\n")
end

local function cfgDir(self)
    local d = self.ConfigFolder .. "/profiles"
    if self.ConfigPerGame then d = d .. "/" .. tostring(game.PlaceId) end
    return d
end

function Yqantg:_encodeConfig(name)
    local flags = {}
    for flag in pairs(self.Flags) do flags[#flags + 1] = tostring(flag) end
    table.sort(flags)
    local lines = {}
    for _, flag in ipairs(flags) do
        local opt = self.Options[flag]
        if not (opt and opt.NoSave) then
            local enc = encodeValue(self.Flags[flag], opt)
            if enc then lines[#lines + 1] = esc(flag) .. "|" .. enc end
        end
    end
    local body = table.concat(lines, "\n")
    local head = {
        "#YQCFG " .. CFG_VER, "#name " .. esc(name or "export"), "#saved " .. os.time(),
        "#place " .. tostring(game.PlaceId), "#count " .. #lines, "#sum " .. checksum(body),
    }
    return table.concat(head, "\n") .. "\n" .. body, #lines
end

local function applyVals(self, vals, async)
    local n = 0
    local function one(e)
        local opt = self.Options[e[1]]
        if opt then
            local ok = pcall(function()
                local v, alpha = decodeValue(e[2], e[3])
                if v == nil and e[2] ~= "b" then return end
                if e[2] == "c" and alpha and alpha > 0 then opt:Set(v, false, alpha) else opt:Set(v) end
            end)
            if ok then n = n + 1 end
        end
    end
    if not async then
        for _, e in ipairs(vals) do one(e) end
        return n
    end
    -- ASYNC: spread the work over many frames (~3ms budget each) so tweens + callbacks
    -- from dozens of options never land in the same frame (that was the 1-2-3 lag spikes).
    self._applyTok = (self._applyTok or 0) + 1
    local my = self._applyTok
    task.spawn(function()
        local t0 = os.clock()
        for _, e in ipairs(vals) do
            if my ~= self._applyTok or self._unloaded then return end
            one(e)
            if os.clock() - t0 > 0.003 then
                task.wait()
                t0 = os.clock()
            end
        end
    end)
    return #vals
end

-- returns meta, vals, status ("ok" | "corrupt")
local function readProfile(path)
    if not Compat.isfile(path) then return nil end
    local text = Compat.readfile(path)
    if not text then return nil end
    local meta, vals, body = parseConfig(text)
    if meta.sum and meta.sum ~= checksum(body) then return meta, vals, "corrupt" end
    return meta, vals, "ok"
end

function Yqantg:ListConfigs()
    local out, seen = {}, {}
    local function add(n) if n and n ~= "autoload" and not seen[n] then seen[n] = true; out[#out + 1] = n end end
    for _, f in ipairs(Compat.listfiles(cfgDir(self))) do add(tostring(f):match("([^/\\]+)%.yqcfg$")) end
    for _, f in ipairs(Compat.listfiles(self.ConfigFolder)) do add(tostring(f):match("([^/\\]+)%.json$")) end   -- v2 configs
    table.sort(out)
    return out
end

function Yqantg:GetConfigInfo(name)
    if not name then return nil end
    local path = cfgDir(self) .. "/" .. name .. CFG_EXT
    local meta = readProfile(path)
    if meta then
        return { name = name, saved = tonumber(meta.saved), count = tonumber(meta.count), place = meta.place, legacy = false }
    end
    if Compat.isfile(self.ConfigFolder .. "/" .. name .. ".json") then return { name = name, legacy = true } end
end

function Yqantg:SaveConfig(name)
    if not name or name == "" then return false end
    name = tostring(name):gsub("[^%w%-%_ %.]", "_")
    local dir = cfgDir(self)
    Compat.makefolder(dir)
    local path = dir .. "/" .. name .. CFG_EXT
    -- keep the previous version as .bak (used automatically if the new file is ever damaged)
    if Compat.isfile(path) then
        local old = Compat.readfile(path)
        if old then Compat.writefile(path .. ".bak", old) end
    end
    local text = self:_encodeConfig(name)
    local ok = Compat.writefile(path, text)
    return ok and name or false
end

function Yqantg:LoadConfig(name, async)
    if not name then return false end
    local path = cfgDir(self) .. "/" .. name .. CFG_EXT
    local meta, vals, status = readProfile(path)
    if status == "corrupt" then
        local m2, v2, s2 = readProfile(path .. ".bak")
        if s2 == "ok" then meta, vals, status = m2, v2, s2 end
    end
    if vals and status == "ok" then
        applyVals(self, vals, async)
        return true
    end
    -- v2 .json fallback
    local legacy = self.ConfigFolder .. "/" .. name .. ".json"
    if Compat.isfile(legacy) then
        local ok, data = pcall(function() return HttpService:JSONDecode(Compat.readfile(legacy)) end)
        if not ok or type(data) ~= "table" then return false end
        for flag, v in pairs(data) do
            local opt = self.Options[flag]
            if opt then
                pcall(function()
                    local alpha
                    if type(v) == "table" and v.__enum then v = Enum.KeyCode[v.__enum]
                    elseif type(v) == "table" and v.__c3 then alpha = tonumber(v.a); v = Color3.new(v.__c3[1], v.__c3[2], v.__c3[3]) end
                    if alpha then opt:Set(v, false, alpha) else opt:Set(v) end
                end)
            end
        end
        return true
    end
    return false
end

function Yqantg:DeleteConfig(name)
    if not name then return false end
    local path = cfgDir(self) .. "/" .. name .. CFG_EXT
    local any = false
    for _, p in ipairs({ path, path .. ".bak", self.ConfigFolder .. "/" .. name .. ".json" }) do
        if Compat.isfile(p) then Compat.delfile(p); any = true end
    end
    return any
end

-- share code: "YQ3:" + base64(profile text). Copy it, send it, paste it into ImportConfig.
function Yqantg:ExportConfig()
    return "YQ3:" .. b64enc((self:_encodeConfig("shared")))
end

function Yqantg:ImportConfig(code)
    if type(code) ~= "string" then return false end
    code = code:gsub("%s", "")
    if code:sub(1, 4) ~= "YQ3:" then return false end
    local ok, text = pcall(b64dec, code:sub(5))
    if not ok then return false end
    local meta, vals, body = parseConfig(text)
    if meta.sum and meta.sum ~= checksum(body) then return false end
    return applyVals(self, vals) > 0
end

function Yqantg:SetAutoLoad(name)
    local dir = cfgDir(self)
    local path = dir .. "/_autoload"
    Compat.makefolder(dir)
    if name and name ~= "" then
        return (Compat.writefile(path, name))
    end
    if Compat.isfile(path) then Compat.delfile(path) end
    local legacy = self.ConfigFolder .. "/autoload.txt"
    if Compat.isfile(legacy) then Compat.delfile(legacy) end
    return true
end

function Yqantg:GetAutoLoad()
    for _, path in ipairs({ cfgDir(self) .. "/_autoload", self.ConfigFolder .. "/autoload.txt" }) do
        if Compat.isfile(path) then
            local n = Compat.readfile(path)
            if n and n ~= "" then return n end
        end
    end
end

function Yqantg:LoadAuto()
    self._autoDone = true
    local n = self:GetAutoLoad()
    return n and self:LoadConfig(n, true) or false
end

-- runs LoadAuto once, a moment after the last element was created
function Yqantg:_queueAuto()
    if self._autoDone or self._unloaded or self.AutoLoad == false then return end
    self._autoTok = (self._autoTok or 0) + 1
    local my = self._autoTok
    task.spawn(function()
        task.wait(1.5)   -- let intro / open animation / image downloads finish first
        -- then wait until the game is actually running smoothly (12 good frames in a row)
        local good, waited = 0, 0
        while good < 12 and waited < 6 do
            local dt = task.wait()
            waited = waited + dt
            if dt < 0.04 then good = good + 1 else good = 0 end
        end
        if my ~= self._autoTok or self._autoDone or self._unloaded or self.AutoLoad == false then return end
        local n = self:GetAutoLoad()
        if not n then return end
        if self:LoadAuto() then
            self:Notify({ Title = "Auto-load", Content = "Loaded profile: " .. tostring(n), Type = "Success" })
        else
            self:Notify({ Title = "Auto-load failed", Content = "Profile not found: " .. tostring(n), Type = "Warning" })
        end
    end)
end

function Yqantg:Unload()
    if self._dof then self._dof:Destroy(); self._dof = nil end
    if self._cc then self._cc:Destroy(); self._cc = nil end
    self._unloaded = true
    for _, c in ipairs(self._conns) do pcall(function() c:Disconnect() end) end
    self._conns, self._themed, self._refresh = {}, {}, {}
    for i = #ANIM, 1, -1 do ANIM[i] = nil end
    self._animConn = nil
    self.P3D.destroy()
    self.FX3D.stop()
    if self._gui then self._gui:Destroy() end
    if self._blurFx then self._blurFx:Destroy(); self._blurFx = nil end
    self._tip = nil
    self._island = nil
    self._gui = nil
    self._locks = {}
    pcall(function() ContextActionService:UnbindAction("YqantgSink") end)
    self._sinking = false
end

----------------------------------------------------------------------
-- Memory cleaner (RAM / GC / leaks)
--   Yqantg:Track(x)              Connection -> Disconnect, Instance -> Destroy, thread -> task.cancel,
--                                table -> table.clear (cache), function -> cleaner.  Cleared on Yqantg:Clean().
--   Yqantg:NewCache("k"|"v"|"kv") weak table that is also flushed on Clean()
--   Yqantg:RegisterCleaner(name, fn)   your own flush logic (kept, runs every Clean)
--   Yqantg:Clean(onStep, delay)  -> report { Freed(MB), Before, After, Conns, Objects, Tasks, Caches, Dead, GC }
--   Yqantg.AutoClean / AutoCleanInterval
----------------------------------------------------------------------
Yqantg._temp = { conns = {}, objs = {}, tasks = {}, cleaners = {}, caches = setmetatable({}, { __mode = "v" }), cacheN = 0 }
Yqantg.AutoClean = false
Yqantg.AutoCleanInterval = 120

function Yqantg:Track(item)
    local T, t = self._temp, typeof(item)
    if t == "RBXScriptConnection" then T.conns[#T.conns + 1] = item
    elseif t == "Instance" then T.objs[#T.objs + 1] = item
    elseif t == "thread" then T.tasks[#T.tasks + 1] = item
    elseif t == "table" then T.cacheN = T.cacheN + 1; T.caches[T.cacheN] = item
    elseif t == "function" then T.cleaners["fn" .. tostring(#T.cleaners + 1) .. tostring(item)] = item end
    return item
end

function Yqantg:NewCache(mode)
    local c = setmetatable({}, mode and { __mode = mode } or nil)
    return self:Track(c)
end

function Yqantg:RegisterCleaner(name, fn)
    if type(fn) == "function" then self._temp.cleaners[name or tostring(fn)] = fn end
end

function Yqantg:GetPending()
    local T, n = self._temp, 0
    n = #T.conns + #T.objs + #T.tasks
    for _ in pairs(T.caches) do n = n + 1 end
    for _ in pairs(T.cleaners) do n = n + 1 end
    return n
end

function Yqantg:Clean(onStep, delay)
    if self._cleaning then return nil end
    self._cleaning = true
    local T = self._temp
    local rep = { Conns = 0, Objects = 0, Tasks = 0, Caches = 0, Dead = 0, GC = false }
    local before = collectgarbage("count")

    local steps = {
        { "Disconnecting event handlers", function()
            for i = #self._conns, 1, -1 do
                local ok, alive = pcall(function() return self._conns[i].Connected end)
                if ok and alive == false then table.remove(self._conns, i); rep.Dead = rep.Dead + 1 end
            end
            for i = 1, #T.conns do
                pcall(function() T.conns[i]:Disconnect() end)
                rep.Conns = rep.Conns + 1
            end
            table.clear(T.conns)
        end },
        { "Destroying temporary objects", function()
            for i = 1, #T.objs do
                pcall(function() T.objs[i]:Destroy() end)
                rep.Objects = rep.Objects + 1
            end
            table.clear(T.objs)
        end },
        { "Cancelling background tasks", function()
            for i = 1, #T.tasks do
                pcall(task.cancel, T.tasks[i])
                rep.Tasks = rep.Tasks + 1
            end
            table.clear(T.tasks)
        end },
        { "Flushing caches", function()
            for _, c in pairs(T.caches) do
                if type(c) == "table" then table.clear(c); rep.Caches = rep.Caches + 1 end
            end
            for _, fn in pairs(T.cleaners) do
                if pcall(fn) then rep.Caches = rep.Caches + 1 end
            end
            for i = #ANIM, 1, -1 do
                local e = ANIM[i]
                if e.dead or not e.inst:FindFirstAncestorWhichIsA("LayerCollector") then table.remove(ANIM, i) end
            end
            for inst in pairs(ROWPOP) do
                if not inst:IsDescendantOf(game) then ROWPOP[inst] = nil end
            end
        end },
        { "Collecting garbage", function()
            rep.GC = pcall(collectgarbage, "collect")
            if rep.GC then task.wait(); pcall(collectgarbage, "collect") end
        end },
    }

    pcall(function()
        for i, st in ipairs(steps) do
            if onStep then onStep(st[1], i, #steps) end
            pcall(st[2])
            if delay and delay > 0 then task.wait(delay) end
        end
    end)

    local after = collectgarbage("count")
    rep.Before, rep.After = before / 1024, after / 1024
    rep.Freed = math.max(0, before - after) / 1024
    rep.Time = os.clock()
    self.LastClean = rep
    self._cleaning = false
    return rep
end

----------------------------------------------------------------------
-- Element base
----------------------------------------------------------------------
local Section = {}
Section.__index = Section

local function gateOf(sec)
    return function()
        local t = sec.Tab
        local w = t and t.Window
        return w and w.Visible and not w.Minimized and t.Group and t.Group.Visible
    end
end

local function newRow(section, height)
    local row = create("Frame", {
        Size = UDim2.new(1, 0, 0, height), BorderSizePixel = 0, Parent = section.Body,
    })
    bind(row, "BackgroundColor3", "Element")
    row.ClipsDescendants = true
    corner(row, 6)
    if HY() then row.BackgroundTransparency = 0.38 end   -- frosted glass tile
    local sh = sheen(row, 90, 228)
    local st = stroke(row, "Stroke", 1, 0.66)
    local stBev = bevelGrad(st)
    local GL = HY()                                        -- every element row is matte-gray Liquid Glass
    if GL then glassSkin(row, { grad = sh, stroke = st, strokeGrad = stBev, strength = 0.9 }) end
    -- cursor spotlight: a soft light band glides under the pointer (created first so labels always draw above it)
    local beam = create("Frame", {
        Name = "Beam", AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 0), Size = UDim2.new(0, 130, 1, 0),
        BackgroundColor3 = HY() and Yqantg.Glass.Hi or WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = row,
    })
    create("UIGradient", { Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.84), NumberSequenceKeypoint.new(1, 1),
    }), Parent = beam })
    -- HUD speed-lines on the right edge
    for n = 0, (HY() and -1 or 1) do
        local sl = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(1, -10 - n * 8, .5, 0), Size = UDim2.fromOffset(2 - n, 56),
            Rotation = 20, BackgroundTransparency = 0.9 + n * 0.04, BorderSizePixel = 0, Parent = row,
        })
        bind(sl, "BackgroundColor3", "Accent")
    end
    local pop = create("UIScale", { Parent = row })
    ROWPOP[row] = pop
    local pip = create("Frame", {
        AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 0, 0, (height > 0 and height or 34) / 2),
        Size = UDim2.fromOffset(3, 0), BorderSizePixel = 0, ZIndex = 3, LayoutOrder = -1, Parent = row,
    })
    bind(pip, "BackgroundColor3", "Accent")
    row.MouseEnter:Connect(function()
        tween(st, 0.18, { Color = resolve("Accent"), Transparency = GL and 0 or 0.3 })
        tween(pip, 0.25, { Size = UDim2.fromOffset(3, 20) }, Enum.EasingStyle.Back)
        tween(pop, 0.3, { Scale = 1.01 }, Enum.EasingStyle.Back)
        tween(beam, 0.25, { BackgroundTransparency = 0 })
    end)
    row.MouseMoved:Connect(function(x)
        -- the light direction follows the cursor -> surface looks tilted toward it
        local rel = math.clamp((x - row.AbsolutePosition.X) / math.max(row.AbsoluteSize.X, 1), 0, 1)
        sh.Rotation = 90 + (rel - 0.5) * 70 * Yqantg.Depth
        beam.Position = UDim2.new(rel, 0, 0, 0)
    end)
    row.MouseLeave:Connect(function()
        tween(st, 0.2, { Color = GL and Yqantg.Glass.Edge or resolve("Stroke"), Transparency = GL and 0 or 0.66 })
        tween(pip, 0.2, { Size = UDim2.fromOffset(3, 0) })
        tween(pop, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
        tween(sh, 0.35, { Rotation = 90 })
        tween(beam, 0.3, { BackgroundTransparency = 1 })
    end)
    return row
end

local function register(obj, o)
    obj._flag = o.Flag
    obj.NoSave = o.NoSave
    if o.Flag then
        Yqantg.Flags[o.Flag] = obj.Value
        Yqantg.Options[o.Flag] = obj
        Yqantg:_queueAuto()
    end
end

local function changed(obj, o, silent)
    if obj._flag then Yqantg.Flags[obj._flag] = obj.Value end
    if not silent and o.Callback then task.spawn(o.Callback, obj.Value) end
end

-- 2-up tiles: `node` was just parented to section.Body. If the element right before it is an open
-- half-filled pair of the same kind, move it in beside that one; otherwise start a new pair.
local function tileUp(section, node, kind, h)
    if not section.Tiles then return end
    local body = section.Body
    local prev
    local kids = body:GetChildren()
    for i = #kids - 1, 1, -1 do
        if kids[i]:IsA("GuiObject") then prev = kids[i]; break end
    end
    local open = section._pair
    section._pair = nil
    if open and prev == open.frame and open.kind == kind then
        node.Parent = open.frame
        node.Size = UDim2.new(0.5, -2, 1, 0)
        open.first.Size = UDim2.new(0.5, -2, 1, 0)
    else
        local frame = create("Frame", { Name = "Pair", Size = UDim2.new(1, 0, 0, h), BackgroundTransparency = 1, Parent = body })
        create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
        node.Parent = frame
        node.Size = UDim2.new(1, 0, 1, 0)
        section._pair = { frame = frame, kind = kind, first = node }
    end
    if section._recount then task.defer(section._recount) end
end

local function hoverable(btn, target, base, over)
    btn.MouseEnter:Connect(function() tween(target, 0.15, { BackgroundTransparency = over }) end)
    btn.MouseLeave:Connect(function() tween(target, 0.15, { BackgroundTransparency = base }) end)
end

---------------------------------------------------------------- Label
function Section:AddLabel(str)
    local obj = { Type = "Label" }
    local row = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = self.Body })
    local l = text(row, str or "", 12, "SubText", Enum.Font.Gotham)
    l.Size = UDim2.new(1, -20, 0, 0); l.Position = UDim2.fromOffset(10, 0)
    l.AutomaticSize = Enum.AutomaticSize.Y; l.TextWrapped = true; l.TextTruncate = Enum.TextTruncate.None
    function obj:Set(s) l.Text = s end
    function obj:SetVisible(b) row.Visible = b end
    return obj
end

---------------------------------------------------------------- Paragraph
function Section:AddParagraph(o)
    o = o or {}
    local obj = { Type = "Paragraph" }
    local row = newRow(self, 0)
    row.AutomaticSize = Enum.AutomaticSize.Y
    -- newRow adds rotated "speed-line" frames (56px tall); inside a list layout they were stacked
    -- vertically and made the paragraph huge -> drop them here, the stroke + pip are enough
    for _, ch in ipairs(row:GetChildren()) do
        if ch:IsA("Frame") and ch.Rotation ~= 0 then ch:Destroy() end
    end
    create("UISizeConstraint", { MinSize = Vector2.new(0, 34), Parent = row })
    -- content lives in its own holder so only the text decides the height
    local holder = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = row })
    local pad = create("UIPadding", { PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = holder })
    create("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = holder })
    local t = text(holder, o.Title or "", 13, "Text", Enum.Font.GothamBold)
    t.Size = UDim2.new(1, 0, 0, 16); t.LayoutOrder = 1
    local c = text(holder, o.Content or "", 11, "SubText", Enum.Font.Gotham)
    c.Size = UDim2.new(1, 0, 0, 0); c.AutomaticSize = Enum.AutomaticSize.Y; c.LayoutOrder = 2
    c.TextWrapped = true; c.TextTruncate = Enum.TextTruncate.None
    local function fit()
        local empty = (c.Text == "")
        c.Visible = not empty
        local v = empty and 9 or 7           -- title-only paragraph = same height as a normal button
        pad.PaddingTop, pad.PaddingBottom = UDim.new(0, v), UDim.new(0, v)
    end
    fit()
    function obj:Set(title, content) t.Text = title or t.Text; c.Text = content or c.Text; fit() end
    function obj:SetVisible(b) row.Visible = b end
    return obj
end

---------------------------------------------------------------- Divider
function Section:AddDivider()
    local d = create("Frame", { Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundTransparency = 0.5, Parent = self.Body })
    bind(d, "BackgroundColor3", "Stroke")
end

---------------------------------------------------------------- Button (neon slash)
function Section:AddButton(o)
    local obj = { Type = "Button" }
    local wrap = create("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Parent = self.Body })
    tileUp(self, wrap, "button", 34)
    local btn = create("TextButton", {
        Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, AutoButtonColor = false, Text = "",
        ClipsDescendants = true, ZIndex = 2, Parent = wrap,
    })
    corner(btn, 500)
    liquidGlass(btn)                                   -- liquid glass pill
    local bst, _, bh = glowStroke(btn, 1.2, 80, 1, { idle = true, gate = gateOf(self) })   -- accent rim only shows on hover
    local bs = create("UIScale", { Parent = btn })
    ROWPOP[wrap] = bs

    -- accent fill that sweeps in from the left on hover
    local fill = create("Frame", { Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = WHITE, BackgroundTransparency = 0.8, BorderSizePixel = 0, ZIndex = 2, Parent = btn })
    corner(fill, 500); gradient(fill, "AccentGrad")

    -- slashed accent plate with the chevron
    local plate = create("Frame", { Size = UDim2.new(0, 30, 1, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3, Parent = btn })
    gradient(plate, "AccentGrad").Rotation = 90
    local cut = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(1, 0, .5, 0), Size = UDim2.new(0, 10, 2, 0),
        Rotation = 18, BorderSizePixel = 0, ZIndex = 4, Parent = plate,
    })
    bind(cut, "BackgroundColor3", "Element")
    local CX0, CX1 = 12, 16
    if HY() then
        -- HyperOS: no slash plate, a round accent badge with the chevron instead
        plate.BackgroundTransparency = 1
        cut.Visible = false
        CX0, CX1 = 19, 22
        local badge = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 8, .5, 0), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 4, Parent = plate })
        corner(badge, 100)
        gradient(badge, "AccentGrad").Rotation = 45
    end
    local chev = drawIcon(plate, "right", { size = 10, color = HY() and WHITE or BLACK, pos = UDim2.new(0, CX0, .5, 0), thick = 1.9, z = 5 })

    -- speed lines on the right (decoration)
    for n = 0, (HY() and -1 or 2) do
        local sl = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(1, -14 - n * 7, .5, 0), Size = UDim2.new(0, 2, 1.6, 0),
            Rotation = 18, BackgroundColor3 = WHITE, BackgroundTransparency = 0.9 - n * 0.02, BorderSizePixel = 0, ZIndex = 3, Parent = btn,
        })
        bind(sl, "BackgroundColor3", "Accent")
    end

    local l = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(44, 0), Size = UDim2.new(1, -60, 1, 0), Text = o.Name or "Button",
        TextSize = 13, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 5, Parent = btn,
    })
    bind(l, "TextColor3", "Text")

    local sc = self.Tab.Window._scaleObj
    btn.MouseEnter:Connect(function()
        bh.entry.on = true
        tween(bst, 0.2, { Transparency = 0.35 })
        tween(fill, 0.35, { Size = UDim2.new(1, 0, 1, 0) }, Enum.EasingStyle.Quint)
        tween(plate, 0.25, { Size = UDim2.new(0, 38, 1, 0) }, Enum.EasingStyle.Back)
        tween(chev, 0.25, { Position = UDim2.new(0, CX1, .5, 0) }, Enum.EasingStyle.Back)
        tween(l, 0.25, { Position = UDim2.fromOffset(50, 0) }, Enum.EasingStyle.Back)
    end)
    btn.MouseLeave:Connect(function()
        bh.entry.on = false
        tween(bst, 0.25, { Transparency = 1 })
        tween(fill, 0.3, { Size = UDim2.new(0, 0, 1, 0) }, Enum.EasingStyle.Quint)
        tween(plate, 0.25, { Size = UDim2.new(0, 30, 1, 0) }, Enum.EasingStyle.Back)
        tween(chev, 0.25, { Position = UDim2.new(0, CX0, .5, 0) }, Enum.EasingStyle.Back)
        tween(l, 0.25, { Position = UDim2.fromOffset(44, 0) }, Enum.EasingStyle.Back)
        tween(bs, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
    end)
    btn.MouseButton1Down:Connect(function(x)
        tween(bs, 0.08, { Scale = 0.965 })
        ripple(btn, x, sc, 0.7)
    end)
    btn.MouseButton1Up:Connect(function() tween(bs, 0.35, { Scale = 1 }, Enum.EasingStyle.Back) end)
    btn.MouseButton1Click:Connect(function()
        Yqantg:_sfx("Click")
        FX.shine(btn, 0.55)
        if o.Callback then task.spawn(o.Callback) end
    end)
    addTip(btn, o.Tooltip)
    function obj:SetText(s) l.Text = s end
    function obj:SetVisible(b) wrap.Visible = b end
    return obj
end

---------------------------------------------------------------- Toggle (neon capsule + lit row)
function Section:AddToggle(o)
    local obj = { Type = "Toggle", Value = o.Default == true }
    local row = newRow(self, 34)
    tileUp(self, row, "toggle", 34)
    local tiles = self.Tiles == true
    local fxOn = gateOf(self)

    -- lit row: accent wash + bright left edge when ON
    local tint = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = row })
    gradient(tint, "AccentGrad", NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 1) }))
    local edge = create("Frame", { Size = UDim2.new(0, 3, 1, 0), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = row })
    gradient(edge, "AccentGrad").Rotation = 90
    if HY() then edge.Visible = false end

    local l = text(row, o.Name or "Toggle", 13)
    l.Position = UDim2.fromOffset(12, 0); l.Size = UDim2.new(1, tiles and -62 or -108, 1, 0)

    local track = create("Frame", {
        AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -10, .5, 0),
        Size = HY() and UDim2.fromOffset(44, 24) or UDim2.fromOffset(38, 18), BorderSizePixel = 0, Parent = row,
    })
    bind(track, "BackgroundColor3", "Panel")
    corner(track, HY() and 100 or 4)
    local tfill = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = track })
    corner(tfill, HY() and 100 or 4)
    gradient(tfill, "AccentGrad")
    local ts = stroke(track, "Stroke", 1, 0.2)
    local knob = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(0, HY() and 14 or 11, .5, 0),
        Size = HY() and UDim2.fromOffset(18, 18) or UDim2.fromOffset(10, 10),
        Rotation = HY() and 0 or 45, BorderSizePixel = 0, ZIndex = 2, Parent = track,
    })
    corner(knob, HY() and 100 or 2)

    local tag = text(row, "", 10, "SubText", Enum.Font.GothamBold)
    tag.AnchorPoint = Vector2.new(1, .5); tag.Position = UDim2.new(1, -56, .5, 0)
    tag.Size = UDim2.fromOffset(34, 14); tag.TextXAlignment = Enum.TextXAlignment.Right
    tag.Visible = not tiles
    local click = create("TextButton", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "", ZIndex = 5, Parent = row })

    local function render(anim)
        local on = obj.Value
        local d = anim and 0.25 or 0
        tween(tfill, d, { BackgroundTransparency = on and 0 or 1 })
        tween(tint, d, { BackgroundTransparency = on and 0 or 1 })
        tween(edge, d, { BackgroundTransparency = on and 0 or 1 })
        tween(ts, d, { Color = on and resolve("Accent") or resolve("Stroke"), Transparency = on and 0.05 or 0.2 })
        tag.Text = on and "ON" or "OFF"
        tween(tag, d, { TextColor3 = on and resolve("Accent") or resolve("SubText") })
        tween(l, d, { TextColor3 = on and resolve("Accent") or resolve("Text") })
        local k = HY() and 14 or 11
        tween(knob, anim and 0.4 or 0, {
            Position = on and UDim2.new(1, -k, .5, 0) or UDim2.new(0, k, .5, 0),
            BackgroundColor3 = HY() and WHITE or (on and BLACK or resolve("SubText")),
            Rotation = HY() and 0 or (on and 225 or 45),
        }, Enum.EasingStyle.Back)
        if anim and fxOn() then
            if HY() then
                -- gooey knob: stretches while it travels, then snaps back round
                tween(knob, 0.12, { Size = UDim2.fromOffset(27, 15) }, Enum.EasingStyle.Quad)
                task.delay(0.12, function()
                    if knob.Parent then tween(knob, 0.38, { Size = UDim2.fromOffset(18, 18) }, Enum.EasingStyle.Back) end
                end)
            end
            if on then
                FX.ping(track, 1.6)
                FX.sparks(track, (HY() and 44 or 38) - k, HY() and 12 or 9, 8, 24)
            end
        end
    end
    onTheme(function() render(false) end)

    function obj:Set(v, silent)
        obj.Value = v and true or false
        render(true); changed(obj, o, silent)
    end
    function obj:Get() return obj.Value end
    function obj:SetVisible(b) row.Visible = b end
    click.MouseButton1Click:Connect(function() Yqantg:_sfx("Toggle"); obj:Set(not obj.Value) end)
    addTip(click, o.Tooltip); pressDepth(click, row)
    click.MouseButton1Down:Connect(function(x) ripple(row, x, self.Tab.Window._scaleObj) end)

    register(obj, o); render(false)
    return obj
end

---------------------------------------------------------------- Slider
function Section:AddSlider(o)
    local min, max, inc = o.Min or 0, o.Max or 100, o.Increment or 1
    if not (tonumber(inc) and inc > 0) then inc = 1 end   -- Increment = 0 used to divide by zero (NaN value)
    local obj = { Type = "Slider", Value = math.clamp(o.Default or min, min, max) }
    local decimals = #((tostring(inc):match("%.(%d+)")) or "")

    local row = newRow(self, 42)
    local l = text(row, o.Name or "Slider", 13)
    l.Position = UDim2.fromOffset(10, 6); l.Size = UDim2.new(1, -90, 0, 16)
    local v = text(row, "", 12, "SubText", Enum.Font.GothamBold)
    v.AnchorPoint = Vector2.new(1, 0); v.Position = UDim2.new(1, -10, 0, 6)
    v.Size = UDim2.fromOffset(80, 16); v.TextXAlignment = Enum.TextXAlignment.Right

    local track = create("Frame", { Position = UDim2.new(0, 10, 0, 29), Size = UDim2.new(1, -20, 0, 5), BorderSizePixel = 0, Parent = row })
    bind(track, "BackgroundColor3", "Panel")
    corner(track, 3)
    local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = track })
    corner(fill, 3)
    gradient(fill, "AccentGrad")
    fill.ClipsDescendants = true
    -- liquid flow: a light band streams through the filled part while hovered / dragged
    local flow = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(-.3, .5), Size = UDim2.fromScale(.4, 2.4), Rotation = 18,
        BackgroundColor3 = WHITE, BorderSizePixel = 0, Visible = false, ZIndex = 2, Parent = fill,
    })
    create("UIGradient", { Transparency = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.5), NumberSequenceKeypoint.new(1, 1),
    }), Parent = flow })
    local knob = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(12, 12),
        BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = track,
    })
    corner(knob, 6)
    create("UIGradient", { Color = ColorSequence.new(WHITE, Color3.fromRGB(165, 165, 165)), Rotation = 90, Parent = knob })
    stroke(knob, "Bg", 2, 0)
    local halo = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(0, 0),
        BackgroundColor3 = WHITE, BackgroundTransparency = 0.85, BorderSizePixel = 0, Parent = knob,
    })
    corner(halo, 100)
    local hit = create("TextButton", { BackgroundTransparency = 1, Text = "", Position = UDim2.fromOffset(0, 20), Size = UDim2.new(1, 0, 0, 22), Parent = row })

    local function fmt(x)
        if decimals > 0 then return string.format("%." .. decimals .. "f", x) end
        return tostring(math.floor(x + 0.5))
    end
    local function render(animate)
        local a = (obj.Value - min) / math.max(max - min, 1e-9)
        local t = animate and 0.1 or 0
        tween(fill, t, { Size = UDim2.fromScale(a, 1) }, Enum.EasingStyle.Sine)
        tween(knob, t, { Position = UDim2.fromScale(a, .5) }, Enum.EasingStyle.Sine)
        v.Text = fmt(obj.Value) .. (o.Suffix or "")
    end

    function obj:Set(x, silent)
        x = tonumber(x); if not x then return end
        x = math.clamp(math.floor((x - min) / inc + 0.5) * inc + min, min, max)
        if decimals > 0 then x = tonumber(string.format("%." .. decimals .. "f", x)) end
        obj.Value = x
        render(true); changed(obj, o, silent)
    end
    function obj:Get() return obj.Value end
    function obj:SetVisible(b) row.Visible = b end

    addTip(hit, o.Tooltip)
    local dragging = false
    local function fromInput(pos)
        local a = math.clamp((pos.X - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        obj:Set(min + (max - min) * a)
    end
    local hovering, sTrack = false, nil
    local flowGate = gateOf(self)
    animate(flow, function(t)
        local on = dragging or hovering
        if flow.Visible ~= on then flow.Visible = on end
        if on then flow.Position = UDim2.fromScale(((t * 0.9) % 1.8) - 0.3, .5) end
    end, function() return flowGate() end)
    local function knobSize(n) tween(knob, 0.2, { Size = UDim2.fromOffset(n, n) }, Enum.EasingStyle.Back) end
    hit.MouseEnter:Connect(function() hovering = true; if not dragging then knobSize(15) end end)
    hit.MouseLeave:Connect(function() hovering = false; if not dragging then knobSize(12) end end)
    local armed = false
    hit.InputBegan:Connect(function(i)
        if isPress(i) and not dragging then
            dragging = true; sTrack = i; armed = false
            guardTouch(i, function()
                if sTrack ~= i then return end
                armed = true
                knobSize(18)
                tween(halo, 0.3, { Size = UDim2.fromOffset(36, 36) }, Enum.EasingStyle.Back)
                tween(v, 0.15, { TextColor3 = resolve("Accent"), TextSize = 14 })
                self.Tab.Page.ScrollingEnabled = false
                fromInput(Yqantg.P3D.pos(i, track))
            end, function()
                if sTrack == i then dragging = false; armed = false; sTrack = nil end
            end)
        end
    end)
    connect(UserInputService.InputChanged, function(i) if dragging and armed and ownsMove(sTrack, i) then fromInput(Yqantg.P3D.pos(i, track)) end end)
    connect(UserInputService.InputEnded, function(i)
        if dragging and ownsEnd(sTrack, i) then
            dragging = false; armed = false
            self.Tab.Page.ScrollingEnabled = true
            knobSize(hovering and 15 or 12)
            tween(halo, 0.25, { Size = UDim2.fromOffset(0, 0) })
            tween(v, 0.2, { TextColor3 = resolve("SubText"), TextSize = 12 })
        end
    end)

    register(obj, o); render(false)
    return obj
end

---------------------------------------------------------------- Input
function Section:AddInput(o)
    local obj = { Type = "Input", Value = o.Default or "" }
    local row = newRow(self, 34)
    local l = text(row, o.Name or "Input", 13)
    l.Position = UDim2.fromOffset(10, 0); l.Size = UDim2.new(0.4, -10, 1, 0)

    local box = create("TextBox", {
        AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -6, .5, 0), Size = UDim2.new(0.58, 0, 0, 24), BorderSizePixel = 0,
        Text = obj.Value, PlaceholderText = o.Placeholder or "Type here...", TextSize = 13,
        Font = Enum.Font.GothamMedium, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left, Parent = row,
    })
    bind(box, "BackgroundColor3", "Panel"); bind(box, "TextColor3", "Text"); bind(box, "PlaceholderColor3", "SubText")
    corner(box, 8)
    create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = box })
    local bs = stroke(box, "Stroke", 1, 0.5)
    addTip(box, o.Tooltip)
    box.ClipsDescendants = true
    local ul = create("Frame", {
        AnchorPoint = Vector2.new(.5, 1), Position = UDim2.new(.5, 0, 1, 0), Size = UDim2.new(0, 0, 0, 2),
        BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = box,
    })
    gradient(ul, "AccentGrad")
    FX.typePop(box)
    box.Focused:Connect(function()
        bs.Color = resolve("Accent"); bs.Transparency = 0
        tween(ul, 0.35, { Size = UDim2.new(1, 0, 0, 2) }, Enum.EasingStyle.Quint)
        FX.ping(box, 1.6)
        tween(l, 0.2, { TextColor3 = resolve("Accent") })
    end)
    box.FocusLost:Connect(function()
        bs.Color = resolve("Stroke"); bs.Transparency = 0.5
        tween(ul, 0.25, { Size = UDim2.new(0, 0, 0, 2) })
        tween(l, 0.25, { TextColor3 = resolve("Text") })
        if o.Numeric then
            local n = tonumber(box.Text)
            if not n then box.Text = tostring(obj.Value); return end
            box.Text = tostring(n)
        end
        obj.Value = o.Numeric and tonumber(box.Text) or box.Text
        changed(obj, o, false)
    end)

    function obj:Set(s, silent)
        obj.Value = s; box.Text = tostring(s); changed(obj, o, silent)
    end
    function obj:Get() return obj.Value end
    function obj:SetVisible(b) row.Visible = b end
    register(obj, o)
    return obj
end

---------------------------------------------------------------- Keybind (keycap + capture overlay)
-- click the keycap -> a scanning "PRESS A KEY" strip covers the row with a 5 s countdown
--   any key = bind · Esc = cancel · Backspace / Delete = clear · right-click keycap = clear
local KEYNAMES = {
    LeftShift = "L-SHIFT", RightShift = "R-SHIFT", LeftControl = "L-CTRL", RightControl = "R-CTRL",
    LeftAlt = "L-ALT", RightAlt = "R-ALT", Return = "ENTER", Backspace = "BKSP", Space = "SPACE",
    Zero = "0", One = "1", Two = "2", Three = "3", Four = "4", Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
    Backquote = "`", Minus = "-", Equals = "=", LeftBracket = "[", RightBracket = "]", Semicolon = ";",
    Quote = "'", Comma = ",", Period = ".", Slash = "/", BackSlash = "\\", CapsLock = "CAPS",
    PageUp = "PG-UP", PageDown = "PG-DN", Insert = "INS", Delete = "DEL",
}
local function keyLabel(k)
    if not k or k == Enum.KeyCode.Unknown then return "NONE" end
    return KEYNAMES[k.Name] or k.Name:upper()
end

function Section:AddKeybind(o)
    local obj = { Type = "Keybind", Value = o.Default or Enum.KeyCode.Unknown, Listening = false }
    local row = newRow(self, 34)
    local l = text(row, o.Name or "Keybind", 13)
    l.Position = UDim2.fromOffset(12, 0); l.Size = UDim2.new(1, -110, 1, 0)

    -- physical keycap: dark base (the "side") + face that sinks when pressed
    local capW = 56
    local cap = create("Frame", {
        AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -10, .5, 0), Size = UDim2.fromOffset(capW, 24),
        BackgroundTransparency = 1, Parent = row,
    })
    local capBase = create("Frame", { Position = UDim2.fromOffset(0, 2), Size = UDim2.new(1, 0, 1, -2), BorderSizePixel = 0, Parent = cap })
    bind(capBase, "BackgroundColor3", "Stroke"); corner(capBase, 5)
    local btn = create("TextButton", {
        Size = UDim2.new(1, 0, 1, -2), BorderSizePixel = 0, AutoButtonColor = false, TextSize = 11,
        Font = Enum.Font.GothamBold, Text = "", ZIndex = 2, Parent = cap,
    })
    bind(btn, "BackgroundColor3", "Panel"); bind(btn, "TextColor3", "Accent")
    corner(btn, 5)
    local capStroke = stroke(btn, "Accent", 1, 0.55)

    -- capture overlay (covers the whole row while listening)
    local ov = create("TextButton", {
        Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, AutoButtonColor = false, Text = "",
        Visible = false, ZIndex = 20, Parent = row,
    })
    bind(ov, "BackgroundColor3", "Side")
    local tint = create("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, BackgroundColor3 = WHITE, ZIndex = 21, Parent = ov })
    gradient(tint, "AccentGrad", NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.78), NumberSequenceKeypoint.new(1, 0.94) }))
    local scan = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(0, 0, .5, 0), Size = UDim2.new(0, 36, 2, 0),
        Rotation = 18, BorderSizePixel = 0, BackgroundTransparency = 0.8, ZIndex = 21, Parent = ov,
    })
    bind(scan, "BackgroundColor3", "Accent")
    local ovTxt = create("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "", TextSize = 12,
        Font = Enum.Font.GothamBold, ZIndex = 23, Parent = ov,
    })
    bind(ovTxt, "TextColor3", "Text")
    local ovSub = create("TextLabel", {
        BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -8, .5, 0), Size = UDim2.fromOffset(120, 12),
        Text = "ESC cancel · DEL clear", TextSize = 8, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 23, Parent = ov,
    })
    bind(ovSub, "TextColor3", "SubText")
    local bar = create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 0, 1, 0), Size = UDim2.new(1, 0, 0, 2), BorderSizePixel = 0, ZIndex = 24, Parent = ov })
    bind(bar, "BackgroundColor3", "Accent")
    local ovStroke = stroke(ov, "Accent", 1.2, 0.2)

    local listenTok = 0
    local function render()
        local lbl = keyLabel(obj.Value)
        btn.Text = lbl
        local w = math.clamp(#lbl * 7 + 20, 44, 120)
        tween(cap, 0.2, { Size = UDim2.fromOffset(w, 24) }, Enum.EasingStyle.Back)
        l.Size = UDim2.new(1, -(w + 30), 1, 0)
        tween(btn, 0.2, { TextTransparency = (obj.Value == Enum.KeyCode.Unknown) and 0.5 or 0 })
        ov.Visible = obj.Listening
    end
    onTheme(render)

    local function stopListening()
        listenTok = listenTok + 1
        obj.Listening = false
        render()
    end
    local function startListening()
        listenTok = listenTok + 1
        local my = listenTok
        obj.Listening = true
        ovTxt.Text = "PRESS A KEY  ·  " .. (o.Name or "Keybind")
        ov.Visible = true
        bar.Size = UDim2.new(1, 0, 0, 2)
        tween(bar, 5, { Size = UDim2.new(0, 0, 0, 2) }, Enum.EasingStyle.Linear)
        task.delay(5, function() if listenTok == my and obj.Listening then stopListening() end end)
    end
    animate(scan, function(t)
        local w = ov.AbsoluteSize.X
        if w <= 1 then return end
        scan.Position = UDim2.new(((t * 0.55) % 1.3) - 0.15, 0, .5, 0)
        ovStroke.Transparency = 0.25 + math.sin(t * 8) * 0.15
    end, function() return obj.Listening end)

    function obj:Set(k, silent)
        if type(k) == "string" then
            local ok, e = pcall(function() return Enum.KeyCode[k] end)
            k = ok and e or Enum.KeyCode.Unknown
        end
        obj.Value = k or Enum.KeyCode.Unknown
        if obj._flag then Yqantg.Flags[obj._flag] = obj.Value end
        render()
        if not silent and o.ChangedCallback then task.spawn(o.ChangedCallback, obj.Value) end
    end
    function obj:Get() return obj.Value end
    function obj:SetVisible(b) row.Visible = b end

    addTip(btn, o.Tooltip); pressDepth(btn, row)
    local hovering, justBound = false, nil
    ov.MouseEnter:Connect(function() hovering = true end)
    ov.MouseLeave:Connect(function() hovering = false end)
    btn.MouseButton1Down:Connect(function() tween(btn, 0.06, { Position = UDim2.fromOffset(0, 2) }) end)
    btn.MouseButton1Up:Connect(function() tween(btn, 0.25, { Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Back) end)
    btn.MouseEnter:Connect(function() tween(capStroke, 0.15, { Transparency = 0 }) end)
    btn.MouseLeave:Connect(function() tween(capStroke, 0.2, { Transparency = 0.55 }) end)
    btn.MouseButton1Click:Connect(function()
        Yqantg:_sfx("Click")
        startListening()
    end)
    btn.MouseButton2Click:Connect(function() obj:Set(Enum.KeyCode.Unknown) end)
    ov.MouseButton1Click:Connect(function() stopListening() end)

    connect(UserInputService.InputBegan, function(i, gp)
        if obj.Listening then
            local t = i.UserInputType
            if t == Enum.UserInputType.Keyboard then
                local k = i.KeyCode
                if k == Enum.KeyCode.Escape then
                    stopListening()
                elseif k == Enum.KeyCode.Backspace or k == Enum.KeyCode.Delete then
                    stopListening(); obj:Set(Enum.KeyCode.Unknown)
                else
                    justBound = k
                    ovTxt.Text = "BOUND:  " .. keyLabel(k)
                    obj:Set(k)
                    listenTok = listenTok + 1
                    local my = listenTok
                    task.delay(0.28, function() if listenTok == my then stopListening() end end)
                    obj.Listening = false   -- stop capturing immediately, overlay closes after the flash
                    ov.Visible = true
                end
            elseif (t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch) and not hovering then
                stopListening()
            end
            return
        end
        if not gp and obj.Value ~= Enum.KeyCode.Unknown and i.KeyCode == obj.Value then
            if o.Callback then task.spawn(o.Callback, true) end
        end
    end)
    connect(UserInputService.InputEnded, function(i)
        if justBound and i.KeyCode == justBound then justBound = nil; return end
        if o.Hold and not obj.Listening and obj.Value ~= Enum.KeyCode.Unknown and i.KeyCode == obj.Value and o.Callback then
            task.spawn(o.Callback, false)
        end
    end)

    register(obj, o); render()
    return obj
end

---------------------------------------------------------------- Dropdown
function Section:AddDropdown(o)
    local obj = { Type = "Dropdown", Multi = o.Multi == true, Options = o.Options or {}, Open = false }
    if obj.Multi then
        obj.Value = {}
        if type(o.Default) == "table" then for _, k in ipairs(o.Default) do obj.Value[k] = true end end
    else
        obj.Value = o.Default
    end

    local dsec = self
    local root = newRow(self, 34)
    root.AutomaticSize = Enum.AutomaticSize.Y
    root.ClipsDescendants = true
    local inner = create("Frame", { Name = "Inner", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = root })
    create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = inner })

    local head = create("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Text = "", LayoutOrder = 1, Parent = inner })
    local l = text(head, o.Name or "Dropdown", 13)
    l.Position = UDim2.fromOffset(10, 0); l.Size = UDim2.new(0.45, -10, 1, 0)
    local cur = text(head, "", 12, "Accent", Enum.Font.GothamBold)
    cur.Position = UDim2.new(0.45, 0, 0, 0); cur.Size = UDim2.new(0.55, -30, 1, 0)
    cur.TextXAlignment = Enum.TextXAlignment.Right
    local arrow = drawIcon(head, "down", { size = 12, color = "SubText", pos = UDim2.new(1, -16, .5, 0), thick = 2 })

    local wrap = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Visible = false, LayoutOrder = 2, Parent = inner })
    create("UIListLayout", { Padding = UDim.new(0, 4), Parent = wrap })
    create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6), Parent = wrap })

    local search
    if #obj.Options > 7 then
        search = create("TextBox", {
            Size = UDim2.new(1, 0, 0, 24), BorderSizePixel = 0, Text = "", PlaceholderText = "Search...",
            TextSize = 12, Font = Enum.Font.Gotham, ClearTextOnFocus = false, TextXAlignment = Enum.TextXAlignment.Left,
            LayoutOrder = 1, Parent = wrap,
        })
        bind(search, "BackgroundColor3", "Panel"); bind(search, "TextColor3", "Text"); bind(search, "PlaceholderColor3", "SubText")
        corner(search, 6)
        create("UIPadding", { PaddingLeft = UDim.new(0, 8), Parent = search })
        FX.typePop(search, { sparks = false })
    end

    local scroll = create("ScrollingFrame", {
        Size = UDim2.new(1, 0, 0, 100), BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = 2,
        ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = wrap,
    })
    bind(scroll, "ScrollBarImageColor3", "Accent")
    create("UIListLayout", { Padding = UDim.new(0, 2), Parent = scroll })

    local items = {}
    local function display()
        if obj.Multi then
            local t = {}
            for _, k in ipairs(obj.Options) do if obj.Value[k] then t[#t + 1] = tostring(k) end end
            return #t > 0 and table.concat(t, ", ") or "None"
        end
        return obj.Value ~= nil and tostring(obj.Value) or "None"
    end
    local function paint()
        cur.Text = display()
        for k, it in pairs(items) do
            local sel = obj.Multi and obj.Value[k] or (not obj.Multi and obj.Value == k)
            tween(it[1], 0.15, { BackgroundTransparency = sel and 0.86 or 1 })
            it[2].TextColor3 = sel and resolve("Text") or resolve("SubText")
        end
    end
    onTheme(paint)

    local function choose(k)
        Yqantg:_sfx("Click")
        if obj.Multi then obj.Value[k] = (not obj.Value[k]) or nil
        else obj.Value = k end
        paint(); changed(obj, o, false)
        if not obj.Multi then obj:Toggle(false) end
    end

    local function build()
        for _, c in ipairs(scroll:GetChildren()) do if c:IsA("TextButton") then c:Destroy() end end
        items = {}
        for n, k in ipairs(obj.Options) do
            local b = create("TextButton", { Size = UDim2.new(1, 0, 0, 26), AutoButtonColor = false, Text = "", BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = n, Parent = scroll })
            bind(b, "BackgroundColor3", "Accent")
            corner(b, 6)
            local t = text(b, tostring(k), 12, "SubText")
            t.Position = UDim2.fromOffset(8, 0); t.Size = UDim2.new(1, -16, 1, 0)
            b.MouseButton1Click:Connect(function() choose(k) end)
            b.MouseEnter:Connect(function()
                local sel = obj.Multi and obj.Value[k] or (not obj.Multi and obj.Value == k)
                if not sel then tween(b, 0.15, { BackgroundTransparency = 0.93 }) end
                tween(t, 0.2, { Position = UDim2.fromOffset(13, 0) })
            end)
            b.MouseLeave:Connect(function()
                local sel = obj.Multi and obj.Value[k] or (not obj.Multi and obj.Value == k)
                tween(b, 0.15, { BackgroundTransparency = sel and 0.86 or 1 })
                tween(t, 0.2, { Position = UDim2.fromOffset(8, 0) })
            end)
            items[k] = { b, t }
        end
        scroll.Size = UDim2.new(1, 0, 0, math.clamp(#obj.Options * 28, 28, 140))
        paint()
    end

    if search then
        search:GetPropertyChangedSignal("Text"):Connect(function()
            local q = search.Text:lower()
            for k, it in pairs(items) do it[1].Visible = q == "" or tostring(k):lower():find(q, 1, true) ~= nil end
        end)
    end

    local lastH
    local function cascadeItems()
        local n = 0
        for _, k in ipairs(obj.Options) do
            local it = items[k]
            if it then
                n = n + 1
                it[2].TextTransparency = 1
                it[2].Position = UDim2.fromOffset(-8, 0)
                task.delay(math.min(0.03 * n, 0.33), function()
                    tween(it[2], 0.3, { TextTransparency = 0, Position = UDim2.fromOffset(8, 0) }, Enum.EasingStyle.Back)
                end)
            end
        end
    end
    local tok = 0
    function obj:Toggle(state)
        if state == nil then state = not obj.Open end
        if state == obj.Open then return end
        obj.Open = state
        tok = tok + 1
        local my = tok
        local sc = dsec.Tab.Window._scaleObj and dsec.Tab.Window._scaleObj.Scale or 1
        tween(arrow, 0.3, { Rotation = state and 180 or 0 }, Enum.EasingStyle.Back)
        wrap.ClipsDescendants = true
        if state then
            local h = (search and 28 or 0) + scroll.Size.Y.Offset + 6
            wrap.AutomaticSize = Enum.AutomaticSize.None
            wrap.Size = UDim2.new(1, 0, 0, 0)
            lastH = h
            cascadeItems()
            wrap.Visible = true
            tween(wrap, 0.32, { Size = UDim2.new(1, 0, 0, h) }, Enum.EasingStyle.Quint).Completed:Connect(function()
                if my == tok then
                    wrap.AutomaticSize = Enum.AutomaticSize.Y
                    wrap.Size = UDim2.new(1, 0, 0, 0)
                    wrap.ClipsDescendants = false
                end
            end)
        else
            wrap.AutomaticSize = Enum.AutomaticSize.None
            wrap.Size = UDim2.new(1, 0, 0, lastH or wrap.AbsoluteSize.Y / sc)
            tween(wrap, 0.25, { Size = UDim2.new(1, 0, 0, 0) }, Enum.EasingStyle.Quint).Completed:Connect(function()
                if my == tok then
                    wrap.Visible = false
                    wrap.AutomaticSize = Enum.AutomaticSize.Y
                    wrap.Size = UDim2.new(1, 0, 0, 0)
                end
            end)
        end
    end
    function obj:Set(v, silent)
        if obj.Multi then
            obj.Value = {}
            if type(v) == "table" then
                for k, val in pairs(v) do
                    if type(k) == "number" then obj.Value[val] = true elseif val then obj.Value[k] = true end
                end
            end
        else obj.Value = v end
        paint(); changed(obj, o, silent)
    end
    function obj:Get() return obj.Value end
    function obj:SetOptions(list) obj.Options = list or {}; build() end
    function obj:SetVisible(b) root.Visible = b end

    addTip(head, o.Tooltip); pressDepth(head, root)
    head.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); obj:Toggle() end)
    head.ClipsDescendants = true
    corner(head, 8)
    head.MouseButton1Down:Connect(function(x) ripple(head, x, dsec.Tab.Window._scaleObj, 0.9) end)
    register(obj, o); build()
    return obj
end

---------------------------------------------------------------- Progress
function Section:AddProgress(o)
    o = o or {}
    local min, max = o.Min or 0, o.Max or 100
    local obj = { Type = "Progress", Value = math.clamp(o.Default or min, min, max) }
    local row = newRow(self, 40)
    local l = text(row, o.Name or "Progress", 13)
    l.Position = UDim2.fromOffset(10, 6); l.Size = UDim2.new(1, -90, 0, 16)
    local v = text(row, "", 12, "SubText", Enum.Font.GothamBold)
    v.AnchorPoint = Vector2.new(1, 0); v.Position = UDim2.new(1, -10, 0, 6)
    v.Size = UDim2.fromOffset(80, 16); v.TextXAlignment = Enum.TextXAlignment.Right

    local track = create("Frame", { Position = UDim2.new(0, 10, 0, 27), Size = UDim2.new(1, -20, 0, 8), BorderSizePixel = 0, Parent = row })
    bind(track, "BackgroundColor3", "Panel")
    corner(track, 4)
    local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ClipsDescendants = true, Parent = track })
    corner(fill, 4)
    gradient(fill, "AccentGrad")
    -- moving gloss inside the filled part
    local gloss = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(-.3, .5), Size = UDim2.new(0, 30, 3, 0),
        Rotation = 20, BackgroundColor3 = WHITE, BackgroundTransparency = 0.65, BorderSizePixel = 0, Parent = fill,
    })
    animate(track, function(t) gloss.Position = UDim2.fromScale((t * 0.7) % 1.8 - 0.3, .5) end, gateOf(self))

    local function render(anim)
        local a = (obj.Value - min) / math.max(max - min, 1e-9)
        tween(fill, anim and 0.5 or 0, { Size = UDim2.fromScale(a, 1) }, Enum.EasingStyle.Quint)
        v.Text = (o.Percent == false) and (tostring(math.floor(obj.Value * 100 + 0.5) / 100) .. (o.Suffix or ""))
            or (math.floor(a * 100 + 0.5) .. "%")
    end
    function obj:Set(x, silent)
        x = tonumber(x); if not x then return end
        obj.Value = math.clamp(x, min, max)
        render(true); changed(obj, o, silent)
    end
    function obj:Get() return obj.Value end
    function obj:SetVisible(b) row.Visible = b end
    addTip(row, o.Tooltip)
    register(obj, o); render(false)
    return obj
end

---------------------------------------------------------------- Segment (sliding pill)
function Section:AddSegment(o)
    o = o or {}
    local opts = o.Options or {}
    local obj = { Type = "Segment", Value = o.Default or opts[1] }
    local row = newRow(self, 58)
    local l = text(row, o.Name or "Segment", 13)
    l.Position = UDim2.fromOffset(10, 4); l.Size = UDim2.new(1, -20, 0, 16)

    local bar = create("Frame", { Position = UDim2.fromOffset(10, 24), Size = UDim2.new(1, -20, 0, 27), BorderSizePixel = 0, Parent = row })
    bind(bar, "BackgroundColor3", "Panel")
    corner(bar, 8)
    local n = math.max(#opts, 1)
    local pill = create("Frame", { Position = UDim2.new(0, 2, 0, 2), Size = UDim2.new(1 / n, -4, 1, -4), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = bar })
    corner(pill, 6)
    gradient(pill, "AccentGrad").Rotation = 90

    local btns = {}
    for i, k in ipairs(opts) do
        local b = create("TextButton", {
            Position = UDim2.new((i - 1) / n, 0, 0, 0), Size = UDim2.new(1 / n, 0, 1, 0), BackgroundTransparency = 1,
            Text = tostring(k), TextSize = 12, Font = Enum.Font.GothamBold, AutoButtonColor = false, ZIndex = 3, Parent = bar,
        })
        btns[i] = { b, k }
        b.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); obj:Set(k) end)
        addTip(b, o.Tooltip)
    end
    local function render(anim)
        local idx = 1
        for i, e in ipairs(btns) do if e[2] == obj.Value then idx = i end end
        tween(pill, anim and 0.45 or 0, { Position = UDim2.new((idx - 1) / n, 2, 0, 2) }, Enum.EasingStyle.Back)
        if anim then
            -- squash & stretch while travelling
            pill.Size = UDim2.new(1 / n, 4, 1, -4)
            tween(pill, 0.4, { Size = UDim2.new(1 / n, -4, 1, -4) }, Enum.EasingStyle.Back)
        end
        for i, e in ipairs(btns) do
            tween(e[1], 0.25, { TextColor3 = i == idx and Color3.fromRGB(10, 10, 12) or resolve("SubText") })
        end
    end
    onTheme(function() render(false) end)
    function obj:Set(v, silent) obj.Value = v; render(true); changed(obj, o, silent) end
    function obj:Get() return obj.Value end
    function obj:SetVisible(b) row.Visible = b end
    register(obj, o); render(false)
    return obj
end

---------------------------------------------------------------- Color picker
function Section:AddColorPicker(o)
    o = o or {}
    local def = o.Default or Color3.fromRGB(255, 255, 255)
    local obj = { Type = "ColorPicker", Value = def, Open = false }
    local h, s, v = def:ToHSV()
    local alpha = math.clamp(o.AlphaDefault or o.Alpha or 1, 0, 1)
    obj.Alpha = alpha

    local root = newRow(self, 34)
    root.AutomaticSize = Enum.AutomaticSize.Y
    local inner = create("Frame", { Name = "Inner", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, BorderSizePixel = 0, Parent = root })
    create("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder, Parent = inner })
    local head = create("TextButton", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, Text = "", LayoutOrder = 1, Parent = inner })
    local l = text(head, o.Name or "Color", 13)
    l.Position = UDim2.fromOffset(10, 0); l.Size = UDim2.new(1, -176, 1, 0)
    local hex = text(head, "", 11, "SubText", Enum.Font.Code)
    hex.AnchorPoint = Vector2.new(1, 0); hex.Position = UDim2.new(1, -54, 0, 0)
    hex.Size = UDim2.fromOffset(120, 34); hex.TextXAlignment = Enum.TextXAlignment.Right
    local sw = create("Frame", { AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -10, .5, 0), Size = UDim2.fromOffset(34, 18), BackgroundColor3 = def, BorderSizePixel = 0, Parent = head })
    corner(sw, 6)
    stroke(sw, "Accent", 1, 0.5)
    local swScale = create("UIScale", { Parent = sw })

    local H = 134
    local wrap = create("Frame", { Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, ClipsDescendants = true, Visible = false, LayoutOrder = 2, Parent = inner })

    local svBox = create("Frame", { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 78), BackgroundColor3 = Color3.fromHSV(h, 1, 1), BorderSizePixel = 0, Parent = wrap })
    corner(svBox, 6)
    local white = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = svBox })
    corner(white, 6)
    create("UIGradient", { Transparency = NumberSequence.new(0, 1), Parent = white })
    local black = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BorderSizePixel = 0, Parent = svBox })
    corner(black, 6)
    create("UIGradient", { Transparency = NumberSequence.new(1, 0), Rotation = 90, Parent = black })
    local cur = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(10, 10), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 3, Parent = svBox })
    corner(cur, 7)
    create("UIStroke", { Thickness = 2, Color = WHITE, Parent = cur })

    local hue = create("Frame", { Position = UDim2.fromOffset(10, 92), Size = UDim2.new(1, -20, 0, 12), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = wrap })
    corner(hue, 6)
    local kps = {}
    for i = 0, 6 do kps[#kps + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6, 1, 1)) end
    create("UIGradient", { Color = ColorSequence.new(kps), Parent = hue })
    local hknob = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(6, 16), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3, Parent = hue })
    corner(hknob, 3)
    stroke(hknob, "Bg", 1, 0)

    -- alpha (transparency) bar
    local alphaBar = create("Frame", { Position = UDim2.fromOffset(10, 112), Size = UDim2.new(1, -20, 0, 12), BackgroundColor3 = def, BorderSizePixel = 0, Parent = wrap })
    corner(alphaBar, 6)
    create("UIGradient", { Transparency = NumberSequence.new(1, 0), Parent = alphaBar })
    stroke(alphaBar, "Stroke", 1, 0.4)
    local aKnob = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(6, 16), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3, Parent = alphaBar })
    corner(aKnob, 3)
    stroke(aKnob, "Bg", 1, 0)

    local function refresh(silent)
        local c = Color3.fromHSV(h, s, v)
        obj.Value = c; obj.Alpha = alpha
        svBox.BackgroundColor3 = Color3.fromHSV(h, 1, 1)
        cur.Position = UDim2.fromScale(s, 1 - v)
        hknob.Position = UDim2.fromScale(h, .5)
        sw.BackgroundColor3 = c; sw.BackgroundTransparency = 1 - alpha
        alphaBar.BackgroundColor3 = c
        aKnob.Position = UDim2.fromScale(alpha, .5)
        hex.Text = "#" .. c:ToHex():upper() .. " (" .. math.floor(alpha * 100 + 0.5) .. "%)"
        if obj._flag then Yqantg.Flags[obj._flag] = obj.Value end
        if not silent and o.Callback then task.spawn(o.Callback, obj.Value, alpha) end
    end

    local dragSV, dragH, dragA, cTrack = false, false, false, nil
    local function svFrom(pos)
        s = math.clamp((pos.X - svBox.AbsolutePosition.X) / math.max(svBox.AbsoluteSize.X, 1), 0, 1)
        v = 1 - math.clamp((pos.Y - svBox.AbsolutePosition.Y) / math.max(svBox.AbsoluteSize.Y, 1), 0, 1)
        refresh()
    end
    local function hFrom(pos)
        h = math.clamp((pos.X - hue.AbsolutePosition.X) / math.max(hue.AbsoluteSize.X, 1), 0, 1)
        refresh()
    end
    local function aFrom(pos)
        alpha = math.clamp((pos.X - alphaBar.AbsolutePosition.X) / math.max(alphaBar.AbsoluteSize.X, 1), 0, 1)
        refresh()
    end
    local svHit = create("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = svBox })
    local hHit = create("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = hue })
    svHit.InputBegan:Connect(function(i)
        if isPress(i) and not (dragSV or dragH or dragA) then
            dragSV = true; cTrack = i; self.Tab.Page.ScrollingEnabled = false
            tween(cur, 0.2, { Size = UDim2.fromOffset(16, 16) }, Enum.EasingStyle.Back)
            svFrom(Yqantg.P3D.pos(i, svBox))
        end
    end)
    hHit.InputBegan:Connect(function(i)
        if isPress(i) and not (dragSV or dragH or dragA) then
            dragH = true; cTrack = i; self.Tab.Page.ScrollingEnabled = false
            tween(hknob, 0.2, { Size = UDim2.fromOffset(8, 20) }, Enum.EasingStyle.Back)
            hFrom(Yqantg.P3D.pos(i, hue))
        end
    end)
    local aHit = create("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = alphaBar })
    aHit.InputBegan:Connect(function(i)
        if isPress(i) and not (dragSV or dragH or dragA) then
            dragA = true; cTrack = i; self.Tab.Page.ScrollingEnabled = false
            tween(aKnob, 0.2, { Size = UDim2.fromOffset(8, 20) }, Enum.EasingStyle.Back)
            aFrom(Yqantg.P3D.pos(i, alphaBar))
        end
    end)
    connect(UserInputService.InputChanged, function(i)
        if (dragSV or dragH or dragA) and ownsMove(cTrack, i) then
            if dragSV then svFrom(Yqantg.P3D.pos(i, svBox)) elseif dragH then hFrom(Yqantg.P3D.pos(i, hue)) else aFrom(Yqantg.P3D.pos(i, alphaBar)) end
        end
    end)
    connect(UserInputService.InputEnded, function(i)
        if (dragSV or dragH or dragA) and ownsEnd(cTrack, i) then
            dragSV, dragH, dragA = false, false, false
            tween(aKnob, 0.25, { Size = UDim2.fromOffset(6, 16) }, Enum.EasingStyle.Back)
            self.Tab.Page.ScrollingEnabled = true
            tween(cur, 0.25, { Size = UDim2.fromOffset(10, 10) }, Enum.EasingStyle.Back)
            tween(hknob, 0.25, { Size = UDim2.fromOffset(6, 16) }, Enum.EasingStyle.Back)
        end
    end)

    function obj:Toggle(state)
        if state == nil then state = not obj.Open end
        obj.Open = state
        tween(swScale, 0.35, { Scale = state and 1.18 or 1 }, Enum.EasingStyle.Back)
        if state then
            wrap.Visible = true
            tween(wrap, 0.38, { Size = UDim2.new(1, 0, 0, H) }, Enum.EasingStyle.Quint)
        else
            tween(wrap, 0.28, { Size = UDim2.new(1, 0, 0, 0) }, Enum.EasingStyle.Quint).Completed:Connect(function()
                if not obj.Open then wrap.Visible = false end
            end)
        end
    end
    function obj:Set(c, silent, a)
        if typeof(c) ~= "Color3" then return end
        h, s, v = c:ToHSV()
        if a then alpha = math.clamp(a, 0, 1) end
        refresh(silent)
    end
    function obj:Get() return obj.Value, alpha end
    function obj:SetAlpha(a, silent) alpha = math.clamp(a, 0, 1); refresh(silent) end
    function obj:SetVisible(b) root.Visible = b end

    head.ClipsDescendants = true
    corner(head, 8)
    head.MouseButton1Down:Connect(function(x) ripple(head, x, self.Tab.Window._scaleObj, 0.9) end)
    head.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); obj:Toggle() end)
    addTip(head, o.Tooltip); pressDepth(head, root)
    register(obj, o); refresh(true)
    return obj
end

---------------------------------------------------------------- Range slider (min / max)
function Section:AddRangeSlider(o)
    o = o or {}
    local lo, hi, inc = o.Min or 0, o.Max or 100, o.Increment or 1
    local span = math.max(hi - lo, 1e-9)
    local suffix = o.Suffix or ""
    local a = math.clamp(o.DefaultMin or lo, lo, hi)
    local b = math.clamp(o.DefaultMax or hi, lo, hi)
    local obj = { Type = "RangeSlider", Value = { Min = a, Max = b } }

    local row = newRow(self, 42)
    local l = text(row, o.Name or "Range", 13)
    l.Position = UDim2.fromOffset(10, 6); l.Size = UDim2.new(1, -120, 0, 16)
    local vl = text(row, "", 12, "SubText", Enum.Font.GothamBold)
    vl.AnchorPoint = Vector2.new(1, 0); vl.Position = UDim2.new(1, -10, 0, 6)
    vl.Size = UDim2.fromOffset(110, 16); vl.TextXAlignment = Enum.TextXAlignment.Right

    local hit = create("TextButton", {
        Position = UDim2.fromOffset(10, 21), Size = UDim2.new(1, -20, 0, 20),
        BackgroundTransparency = 1, Text = "", AutoButtonColor = false, Parent = row,
    })
    local track = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 0, .5, 0), Size = UDim2.new(1, 0, 0, 6), BorderSizePixel = 0, Parent = hit })
    bind(track, "BackgroundColor3", "Panel")
    corner(track, 3)
    local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = track })
    corner(fill, 3)
    gradient(fill, "AccentGrad")
    local function knob()
        local k = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3, Parent = track })
        corner(k, 8)
        create("UIStroke", { Thickness = 2, Color = BLACK, Transparency = 0.55, Parent = k })
        return k, create("UIScale", { Parent = k })
    end
    local k1, s1 = knob()
    local k2, s2 = knob()

    local function render()
        local fa, fb = (a - lo) / span, (b - lo) / span
        fill.Position = UDim2.fromScale(fa, 0); fill.Size = UDim2.fromScale(fb - fa, 1)
        k1.Position = UDim2.fromScale(fa, .5); k2.Position = UDim2.fromScale(fb, .5)
        vl.Text = a .. suffix .. "  -  " .. b .. suffix
    end
    local function commit(silent)
        obj.Value = { Min = a, Max = b }
        if obj._flag then Yqantg.Flags[obj._flag] = obj.Value end
        render()
        if not silent and o.Callback then task.spawn(o.Callback, a, b) end
    end
    local function snap(x)
        local t = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
        return math.clamp(math.floor((lo + t * span) / inc + 0.5) * inc, lo, hi)
    end

    local tracked, which
    local rArmed = false
    local function move(x)
        local val = snap(x)
        if which == 1 then a = math.min(val, b) else b = math.max(val, a) end
        commit()
    end
    local function release()
        if not tracked then return end
        tracked = nil
        self.Tab.Page.ScrollingEnabled = true
        tween(s1, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
        tween(s2, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
    end
    hit.InputBegan:Connect(function(i)
        if isPress(i) and not tracked then
            tracked = i; rArmed = false
            guardTouch(i, function()
            if tracked ~= i then return end
            rArmed = true
            local val = snap(Yqantg.P3D.pos(i, track).X)
            -- grab the nearer handle (if both overlap, pick by side)
            local da, db = math.abs(val - a), math.abs(val - b)
            if da == db then which = (val <= a) and 1 or 2 else which = (da < db) and 1 or 2 end
            self.Tab.Page.ScrollingEnabled = false
            tween(which == 1 and s1 or s2, 0.15, { Scale = 1.25 }, Enum.EasingStyle.Back)
            move(Yqantg.P3D.pos(i, track).X)
            end, function()
                if tracked == i then tracked = nil; rArmed = false end
            end)
        end
    end)
    connect(UserInputService.InputChanged, function(i) if tracked and rArmed and ownsMove(tracked, i) then move(Yqantg.P3D.pos(i, track).X) end end)
    connect(UserInputService.InputEnded, function(i) if tracked and ownsEnd(tracked, i) then release() end end)

    function obj:Set(v, silent)
        if type(v) ~= "table" then return end
        local na = tonumber(v.Min or v[1]); local nb = tonumber(v.Max or v[2])
        if not (na and nb) then return end
        a = math.clamp(math.min(na, nb), lo, hi); b = math.clamp(math.max(na, nb), lo, hi)
        commit(silent)
    end
    function obj:Get() return obj.Value end
    function obj:SetVisible(x) row.Visible = x end
    addTip(row, o.Tooltip)
    register(obj, o); render()
    return obj
end

---------------------------------------------------------------- Console / terminal log
function Section:AddConsole(o)
    o = o or {}
    local obj = { Type = "Console", NoSave = true, _n = 0, _max = o.MaxLines or 200, _lines = {} }
    local row = newRow(self, o.Height or 120)
    local inset = create("Frame", {
        Position = UDim2.fromOffset(6, 6), Size = UDim2.new(1, -12, 1, -12),
        BackgroundColor3 = BLACK, BackgroundTransparency = 0.5, BorderSizePixel = 0, ClipsDescendants = true, Parent = row,
    })
    corner(inset, 6)
    local scroll = create("ScrollingFrame", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 2, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(),
        ScrollingDirection = Enum.ScrollingDirection.Y, Parent = inset,
    })
    create("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), Parent = scroll })
    create("UIListLayout", { Padding = UDim.new(0, 2), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })
    local COLORS = {
        Error = Color3.fromRGB(226, 226, 232), Success = Color3.fromRGB(255, 255, 255),
        Warning = Color3.fromRGB(180, 180, 190), Info = Color3.fromRGB(140, 140, 150),
    }
    function obj:Log(msg, kind)
        obj._n = obj._n + 1
        local lbl = create("TextLabel", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 14), AutomaticSize = Enum.AutomaticSize.Y,
            Text = os.date("[%H:%M:%S] ") .. tostring(msg), TextColor3 = COLORS[kind or "Info"] or COLORS.Info,
            TextSize = 11, Font = Enum.Font.Code, TextXAlignment = Enum.TextXAlignment.Left,
            TextWrapped = true, LayoutOrder = obj._n, Parent = scroll,
        })
        obj._lines[#obj._lines + 1] = lbl
        if #obj._lines > obj._max then table.remove(obj._lines, 1):Destroy() end
        task.defer(function()
            scroll.CanvasPosition = Vector2.new(0, math.max(0, scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteWindowSize.Y))
        end)
    end
    function obj:Clear()
        for _, lbl in ipairs(obj._lines) do lbl:Destroy() end
        table.clear(obj._lines)
    end
    function obj:Get()
        local t = {}
        for i, lbl in ipairs(obj._lines) do t[i] = lbl.Text end
        return t
    end
    function obj:SetVisible(x) row.Visible = x end
    return obj
end

---------------------------------------------------------------- Info cards: compact + stacked + no scroll
-- An "info" tab (profile / owner / YouTube / Discord / stats / overview) is stacked in ONE column and
-- fitted to the window so everything is visible without scrolling. The scrollbar only comes back
-- if the content is still taller than the window (tiny window / many extra elements).
-- Opt out / force with Window:AddTab({ Name = "Main", Fit = false | true }).
local function markInfo(sec)
    local tab = sec.Tab
    if not tab or tab.Fit == false then return end
    if tab.Fit == nil then tab._info = true end
    if sec.Frame and tab.Full and sec.Frame.Parent ~= tab.Full then
        sec.Frame.Parent = tab.Full
        tab.FullPad.PaddingBottom = UDim.new(0, 8)
    end
    if tab._fitUpdate then tab._fitUpdate() end
end

---------------------------------------------------------------- Profile card
function Section:AddProfile()
    markInfo(self)
    local row = newRow(self, 52)

    local av = create("ImageLabel", {
        Position = UDim2.fromOffset(10, 8), Size = UDim2.fromOffset(36, 36), BorderSizePixel = 0,
        Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150", Parent = row,
    })
    bind(av, "BackgroundColor3", "Panel")
    corner(av, 18)
    local ring = create("UIStroke", { Thickness = 2, Color = WHITE, Parent = av })
    local ringG = gradient(ring, "GlowGrad")
    animate(ring, function(t) ringG.Rotation = (t * 80) % 360 end, gateOf(self))

    local dot = create("Frame", { Position = UDim2.fromOffset(37, 37), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = Status.Success[1], BorderSizePixel = 0, ZIndex = 3, Parent = row })
    corner(dot, 5)
    stroke(dot, "Element", 2, 0)
    TweenService:Create(dot, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.45 }):Play()

    local tag = text(row, "WELCOME BACK", 8, "Accent", Enum.Font.GothamBold)
    tag.Position = UDim2.fromOffset(58, 6); tag.Size = UDim2.new(1, -254, 0, 10)
    local nm = text(row, LocalPlayer.DisplayName, 15, "Text", Enum.Font.GothamBold)
    nm.Position = UDim2.fromOffset(58, 15); nm.Size = UDim2.new(1, -254, 0, 18)
    local un = text(row, "@" .. LocalPlayer.Name, 10, "SubText", Enum.Font.Gotham)
    un.Position = UDim2.fromOffset(58, 33); un.Size = UDim2.new(1, -254, 0, 12)

    local function pill(y, str)
        local p = create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -80, 0, y), Size = UDim2.fromOffset(104, 18), BorderSizePixel = 0, Parent = row })
        bind(p, "BackgroundColor3", "Panel")
        corner(p, 9)
        stroke(p, "Stroke", 1, 0.3)
        local t = text(p, str, 10, "SubText", Enum.Font.GothamBold)
        t.Size = UDim2.fromScale(1, 1); t.TextXAlignment = Enum.TextXAlignment.Center
    end
    pill(7, "ID " .. LocalPlayer.UserId)
    pill(27, LocalPlayer.AccountAge .. " days old")

    local box = create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 6), Size = UDim2.fromOffset(64, 40), BorderSizePixel = 0, Parent = row })
    bind(box, "BackgroundColor3", "Panel")
    corner(box, 10)
    stroke(box, "Accent", 1, 0.55)
    local pt = text(box, "PLAYERS", 8, "SubText", Enum.Font.GothamBold)
    pt.Size = UDim2.new(1, 0, 0, 10); pt.Position = UDim2.fromOffset(0, 5); pt.TextXAlignment = Enum.TextXAlignment.Center
    local pn = text(box, "", 16, "Text", Enum.Font.GothamBlack)
    pn.Size = UDim2.new(1, 0, 0, 20); pn.Position = UDim2.fromOffset(0, 16); pn.TextXAlignment = Enum.TextXAlignment.Center
    local function upd() pn.Text = #Players:GetPlayers() .. "/" .. Players.MaxPlayers end
    upd()
    connect(Players.PlayerAdded, upd)
    connect(Players.PlayerRemoving, function() task.defer(upd) end)
    return { Type = "Profile", SetVisible = function(_, b) row.Visible = b end }
end

---------------------------------------------------------------- 3D avatar (spinning)
-- Section:AddAvatar3D({ Height = 150, Speed = 40, Name = true, UserId = LocalPlayer.UserId })
-- Clones your character (or builds one from the UserId) into a ViewportFrame and spins it.
-- Drag with the mouse / finger to rotate it by hand.
function Section:AddAvatar3D(o)
    o = o or {}
    markInfo(self)
    local height = o.Height or 150
    local uid    = o.UserId or LocalPlayer.UserId
    local obj    = { Type = "Avatar3D", Speed = o.Speed or 40 }
    local row    = newRow(self, height)

    local frame = create("Frame", {
        Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(height - 12, height - 12), BorderSizePixel = 0, Parent = row,
    })
    bind(frame, "BackgroundColor3", "Panel")
    corner(frame, 14)
    stroke(frame, "Accent", 1, 0.55)

    local vp = create("ViewportFrame", {
        Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Ambient = Color3.fromRGB(170, 170, 185),
        LightColor = Color3.fromRGB(255, 255, 255), LightDirection = Vector3.new(-0.4, -0.6, -0.7), Active = true, Parent = frame,
    })
    local cam = create("Camera", { FieldOfView = 30, Parent = vp })
    vp.CurrentCamera = cam

    local loading = text(frame, "loading...", 11, "SubText")
    loading.Size = UDim2.fromScale(1, 1); loading.TextXAlignment = Enum.TextXAlignment.Center

    if o.Name ~= false then
        local tag = text(row, "YOUR AVATAR", 8, "Accent", Enum.Font.GothamBold)
        tag.Position = UDim2.fromOffset(height + 6, height / 2 - 26); tag.Size = UDim2.new(1, -(height + 14), 0, 10)
        local nm = text(row, LocalPlayer.DisplayName, 16, "Text", Enum.Font.GothamBold)
        nm.Position = UDim2.fromOffset(height + 6, height / 2 - 15); nm.Size = UDim2.new(1, -(height + 14), 0, 20)
        local un = text(row, "@" .. LocalPlayer.Name, 11, "SubText", Enum.Font.Gotham)
        un.Position = UDim2.fromOffset(height + 6, height / 2 + 5); un.Size = UDim2.new(1, -(height + 14), 0, 14)
        local hint = text(row, "drag to rotate", 9, "SubText", Enum.Font.Gotham)
        hint.Position = UDim2.fromOffset(height + 6, height / 2 + 22); hint.Size = UDim2.new(1, -(height + 14), 0, 12)
    end

    local model, center, ang, dragging, lastX = nil, Vector3.zero, 0, false, 0

    local function build()
        if model then model:Destroy(); model = nil end
        local src
        local char = LocalPlayer.Character
        if uid == LocalPlayer.UserId and char then
            local ok, c = pcall(function()
                local old = char.Archivable
                char.Archivable = true
                local cl = char:Clone()
                char.Archivable = old
                return cl
            end)
            if ok then src = c end
        end
        if not src then
            local ok, m = pcall(function() return Players:CreateHumanoidModelFromUserId(uid) end)
            if ok then src = m end
        end
        if not src then loading.Text = "avatar unavailable"; return end

        for _, d in ipairs(src:GetDescendants()) do
            if d:IsA("BaseScript") or d:IsA("Sound") then d:Destroy()
            elseif d:IsA("BasePart") then d.Anchored = true; d.CanCollide = false end
        end
        local hum = src:FindFirstChildOfClass("Humanoid")
        if hum then hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
        src.Parent = vp
        src:PivotTo(CFrame.new(0, 0, 0))
        local cf, size = src:GetBoundingBox()
        center = cf.Position
        local dist = (size.Y / 2) / math.tan(math.rad(cam.FieldOfView / 2)) * 1.12 + size.Z
        cam.CFrame = CFrame.lookAt(center + Vector3.new(0, size.Y * 0.04, dist), center)
        model = src
        loading.Visible = false
    end
    task.spawn(function()
        if uid == LocalPlayer.UserId and not LocalPlayer.Character then
            local t0 = os.clock()
            while not LocalPlayer.Character and os.clock() - t0 < 5 do task.wait(0.2) end
        end
        build()
    end)

    -- drag to rotate
    vp.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging = true; lastX = i.Position.X
        end
    end)
    connect(UserInputService.InputChanged, function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            ang = ang + math.rad(i.Position.X - lastX) * 0.9
            lastX = i.Position.X
        end
    end)
    connect(UserInputService.InputEnded, function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then dragging = false end
    end)

    local last = os.clock()
    animate(row, function(t)
        local dt = t - last; last = t
        if not model then return end
        if not dragging then ang = ang + math.rad(obj.Speed) * dt end
        model:PivotTo(CFrame.new(center) * CFrame.Angles(0, ang, 0) * CFrame.new(-center))
    end, gateOf(self))

    function obj:Refresh() build() end
    function obj:SetSpeed(v) obj.Speed = tonumber(v) or obj.Speed end
    function obj:SetVisible(b) row.Visible = b end
    return obj
end

---------------------------------------------------------------- Owner card
function Section:AddOwner(o)
    o = o or {}
    markInfo(self)
    local row = newRow(self, 46)

    local icon = create("Frame", { Position = UDim2.fromOffset(10, 7), Size = UDim2.fromOffset(32, 32), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = row })
    corner(icon, 10)
    local ig = gradient(icon, "AccentGrad")
    ig.Rotation = 45
    create("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = (o.Name or "Y"):sub(1, 1):upper(),
        TextColor3 = Color3.new(0, 0, 0), TextSize = 19, Font = Enum.Font.GothamBlack, Parent = icon,
    })
    animate(icon, function(t) ig.Rotation = 45 + math.sin(t * 1.5) * 40 end, gateOf(self))

    local tag = text(row, "UI LIBRARY OWNER", 8, "SubText", Enum.Font.GothamBold)
    tag.Position = UDim2.fromOffset(54, 4); tag.Size = UDim2.new(1, -64, 0, 10)

    local name = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(54, 13), Size = UDim2.new(1, -64, 0, 20),
        Text = o.Name or "Yqantg Hub", TextColor3 = WHITE, TextSize = 16, Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
    })
    local ng = create("UIGradient", { Parent = name })
    bind(ng, "Color", "TextGrad")
    animate(name, function(t) ng.Offset = Vector2.new(math.sin(t * 1.3) * 0.65, 0) end, gateOf(self))

    drawIcon(row, "check", { size = 9, color = Status.Success[1], anchor = Vector2.new(0, .5), pos = UDim2.fromOffset(54, 37), thick = 1.6 })
    create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(67, 31), Size = UDim2.new(1, -76, 0, 12),
        Text = "Verified  ·  " .. (o.Subtitle or o.Link or ""), TextColor3 = Status.Success[1], TextSize = 9,
        Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = row,
    })

    -- (COPY LINK button hidden on the owner card)
    -- YouTube + Discord cards stacked under the owner card (o.Socials = false to hide, o.YouTube / o.Discord = link | false)
    local rows = { row }
    if o.Socials ~= false then
        local yt = o.YouTube == nil and "https://youtube.com/@yqantg" or o.YouTube
        local dc = o.Discord == nil and "https://discord.gg/yurKERvexU" or o.Discord
        if yt then rows[#rows + 1] = self:AddSocial({ Kind = "YouTube", Link = yt, Image = o.YouTubeImage }).Row end
        if dc then rows[#rows + 1] = self:AddSocial({ Kind = "Discord", Link = dc, Image = o.DiscordImage }).Row end
    end
    return { Type = "Owner", SetVisible = function(_, b) for _, r in ipairs(rows) do r.Visible = b end end }
end

-- same ping the Roblox performance HUD shows (Stats.PerformanceStats.Ping), with fallbacks
local function readPing()
    local Stats = game:GetService("Stats")
    local ok, v = pcall(function()
        local ps = Stats:FindFirstChild("PerformanceStats")
        if not ps then return nil end
        -- the HUD row is called "NetworkPing": read that one first, then any other *Ping item
        for _, n in ipairs({ "NetworkPing", "Ping" }) do
            local it = ps:FindFirstChild(n)
            if it then return it:GetValue() end
        end
        for _, it in ipairs(ps:GetChildren()) do
            if it.Name:lower():find("ping") then return it:GetValue() end
        end
    end)
    if ok and type(v) == "number" and v > 0 then return v end
    ok, v = pcall(function() return Stats.Network.ServerStatsItem["Data Ping"]:GetValue() end)
    if ok and type(v) == "number" and v > 0 then return v end
    ok, v = pcall(function() return LocalPlayer:GetNetworkPing() * 2000 end)
    if ok and type(v) == "number" then return v end
    return 0
end

---------------------------------------------------------------- Social card (YouTube / Discord)
-- o.Kind = "YouTube" | "Discord" · o.Link · o.Title · o.Subtitle · o.Image = id | url (banner / avatar, optional)
local function playShape(parent, w, h, color, z)
    local holder = create("Frame", {
        BackgroundTransparency = 1, AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.53, .5),
        Size = UDim2.fromOffset(w, h), ZIndex = z, Parent = parent,
    })
    local n = 14
    for i = 0, n - 1 do
        local mid = (i + 0.5) / n
        local frac = 1 - math.abs(mid - 0.5) * 2
        create("Frame", {
            Position = UDim2.fromScale(0, i / n), Size = UDim2.new(frac, 0, 1 / n, 1),
            BackgroundColor3 = color, BorderSizePixel = 0, ZIndex = z, Parent = holder,
        })
    end
end

function Section:AddSocial(o)
    o = o or {}
    markInfo(self)
    local isYT = tostring(o.Kind or "YouTube"):lower():find("you", 1, true) ~= nil
    local brand = isYT and Color3.fromRGB(196, 196, 204) or Color3.fromRGB(122, 124, 136)
    local link = o.Link or (isYT and "https://youtube.com/@yqantg" or "https://discord.gg/yurKERvexU")
    local row = newRow(self, 46)

    local thumb = create("Frame", {
        Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(60, 34), BackgroundColor3 = WHITE,
        BorderSizePixel = 0, ClipsDescendants = true, Parent = row,
    })
    corner(thumb, 8)
    local tg = create("UIGradient", {
        Color = ColorSequence.new(brand:Lerp(BLACK, 0.45), Color3.fromRGB(12, 12, 14)), Rotation = 35, Parent = thumb,
    })
    animate(thumb, function(t) tg.Rotation = 35 + math.sin(t * 1.2) * 20 end, gateOf(self))
    local glow = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(50, 30),
        BackgroundColor3 = brand, BackgroundTransparency = 0.8, BorderSizePixel = 0, ZIndex = 1, Parent = thumb,
    })
    corner(glow, 12)
    local logo = create("Frame", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), BackgroundTransparency = 1,
        Size = UDim2.fromOffset(40, 26), ZIndex = 2, Parent = thumb,
    })
    if isYT then
        local plate = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(36, 24),
            BackgroundColor3 = Color3.fromRGB(44, 44, 50), BorderSizePixel = 0, ZIndex = 2, Parent = logo,
        })
        corner(plate, 8)
        create("UIStroke", { Thickness = 1.5, Color = WHITE, Transparency = 0.35, Parent = plate })
        playShape(plate, 10, 11, WHITE, 3)
    else
        local head = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(30, 22),
            BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Parent = logo,
        })
        corner(head, 9)
        for _, x in ipairs({ .32, .68 }) do
            local eye = create("Frame", {
                AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(x, .46), Size = UDim2.fromOffset(5, 8),
                BackgroundColor3 = brand, BorderSizePixel = 0, ZIndex = 3, Parent = head,
            })
            corner(eye, 3)
        end
    end
    -- optional real picture (banner / avatar) fades in over the drawn logo
    local pic = create("ImageLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ScaleType = Enum.ScaleType.Crop,
        ImageTransparency = 1, ZIndex = 4, Parent = thumb,
    })
    if o.Image ~= nil and o.Image ~= false then
        Yqantg:_image(o.Image, function(asset)
            if not pic.Parent then return end
            pic.Image = asset
            tween(pic, 0.4, { ImageTransparency = 0 })
            logo.Visible = false; glow.Visible = false
        end)
    end

    local tag = text(row, isYT and "YOUTUBE" or "DISCORD", 8, "SubText", Enum.Font.GothamBold)
    tag.Position = UDim2.fromOffset(80, 5); tag.Size = UDim2.new(1, -186, 0, 10)
    local name = text(row, o.Title or (isYT and "@yqantg" or "Yqantg Community"), 15, "Text", Enum.Font.GothamBlack)
    name.Position = UDim2.fromOffset(80, 14); name.Size = UDim2.new(1, -186, 0, 18)
    local sub = text(row, o.Subtitle or (isYT and "Subscribe for updates" or "Join the community"), 9, "SubText", Enum.Font.GothamMedium)
    sub.Position = UDim2.fromOffset(80, 32); sub.Size = UDim2.new(1, -186, 0, 11)

    local btn = create("TextButton", {
        AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -10, .5, 0), Size = UDim2.fromOffset(80, 26),
        BackgroundColor3 = WHITE, BorderSizePixel = 0, AutoButtonColor = false, Text = "", ClipsDescendants = true, Parent = row,
    })
    corner(btn, 500)
    liquidGlass(btn)
    local _, _, bh = glowStroke(btn, 1.2, 70, 0.55, { idle = true, gate = gateOf(self) })
    local btnL = create("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "COPY LINK", ZIndex = 4,
        TextColor3 = WHITE, TextSize = 10, Font = Enum.Font.GothamBold, Parent = btn,
    })
    btn.MouseEnter:Connect(function() bh.entry.on = true; tween(btn, 0.2, { Size = UDim2.fromOffset(85, 28) }, Enum.EasingStyle.Back) end)
    btn.MouseLeave:Connect(function() bh.entry.on = false; tween(btn, 0.2, { Size = UDim2.fromOffset(80, 26) }, Enum.EasingStyle.Back) end)
    btn.MouseButton1Click:Connect(function()
        local copied = Compat.copy(link)
        btnL.Text = copied and "COPIED!" or "SEE LINK"
        Yqantg:Notify({
            Title = copied and (isYT and "YouTube link copied" or "Discord link copied") or "Clipboard not supported",
            Content = link, Type = copied and "Success" or "Warning", Duration = copied and 2.5 or 6,
        })
        task.delay(1.6, function() btnL.Text = "COPY LINK" end)
        if o.Callback then task.spawn(o.Callback) end
    end)
    return { Type = "Social", Row = row, SetVisible = function(_, b) row.Visible = b end }
end

---------------------------------------------------------------- Live stats (FPS / ping / server)
function Section:AddStats()
    markInfo(self)
    local row = newRow(self, 52)
    local function stat(x, title)
        local t = text(row, title, 8, "Accent", Enum.Font.GothamBold)
        t.Position = UDim2.fromOffset(x, 5); t.Size = UDim2.fromOffset(70, 10)
        local v = text(row, "--", 20, "Text", Enum.Font.GothamBlack)
        v.Position = UDim2.fromOffset(x, 14); v.Size = UDim2.fromOffset(70, 24)
        return v
    end
    local fpsL, pingL = stat(12, "FPS"), stat(84, "PING (MS)")
    local sid = text(row, "SERVER ID  " .. tostring(game.JobId):sub(1, 8), 9, "SubText", Enum.Font.Code)
    sid.Position = UDim2.fromOffset(170, 8); sid.Size = UDim2.new(1, -182, 0, 12)
    local fillT = text(row, "SERVER FILL", 8, "SubText", Enum.Font.GothamBold)
    fillT.Position = UDim2.fromOffset(170, 23); fillT.Size = UDim2.fromOffset(100, 10)
    local track = create("Frame", { Position = UDim2.new(0, 12, 0, 42), Size = UDim2.new(1, -24, 0, 5), BorderSizePixel = 0, Parent = row })
    bind(track, "BackgroundColor3", "Panel")
    corner(track, 3)
    local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = track })
    corner(fill, 3)
    gradient(fill, "AccentGrad")

    local frames, acc = 0, 0
    local statGate = gateOf(self)
    connect(RunService.Heartbeat, function(dt)
        if not statGate() then frames, acc = 0, 0; return end
        frames = frames + 1; acc = acc + dt
        if acc >= 0.5 then
            local fps = math.floor(frames / acc + 0.5)
            frames, acc = 0, 0
            fpsL.Text = tostring(fps)
            tween(fpsL, 0.3, { TextColor3 = fps >= 50 and Status.Success[1] or (fps >= 30 and Status.Warning[1] or Status.Error[1]) })
            local ping = math.floor(readPing() + 0.5)
            pingL.Text = tostring(ping)
            tween(pingL, 0.3, { TextColor3 = ping < 100 and Status.Success[1] or (ping < 200 and Status.Warning[1] or Status.Error[1]) })
            tween(fill, 0.4, { Size = UDim2.fromScale(math.clamp(#Players:GetPlayers() / math.max(Players.MaxPlayers, 1), 0, 1), 1) })
        end
    end)
    return { Type = "Stats", SetVisible = function(_, b) row.Visible = b end }
end

---------------------------------------------------------------- Overview (compact info panel: fits the window, no scrolling)
-- one call = profile + owner + YouTube/Discord + live stats + detected executor
-- o.Owner / o.OwnerSubtitle / o.OwnerLink · o.YouTube / o.Discord (links) · o.Executor (name override)
-- o.Support = { { "Drawing", true }, ... }  extra capability chips (max 4 chips shown)
function Section:AddOverview(o)
    o = o or {}
    markInfo(self)
    local rows = {}
    local function row(h) local r = newRow(self, h); rows[#rows + 1] = r; return r end
    local function lbl(parent, str, size, key, font, x, y, w, h)
        local l = text(parent, str, size, key, font)
        l.Position = UDim2.fromOffset(x, y); l.Size = w; l.Size = UDim2.new(w.X.Scale, w.X.Offset, 0, h)
        return l
    end
    local function copyBtn(parent, label, w, link, what)
        local btn = create("TextButton", {
            AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -10, .5, 0), Size = UDim2.fromOffset(w, 26),
            BackgroundColor3 = WHITE, BorderSizePixel = 0, AutoButtonColor = false, Text = "", ClipsDescendants = true, Parent = parent,
        })
        corner(btn, 500)
        liquidGlass(btn)
        local _, _, bh = glowStroke(btn, 1.2, 70, 0.55, { idle = true, gate = gateOf(self) })
        local bl = create("TextLabel", {
            BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = label, ZIndex = 4,
            TextColor3 = WHITE, TextSize = 10, Font = Enum.Font.GothamBold, Parent = btn,
        })
        btn.MouseEnter:Connect(function() bh.entry.on = true; tween(btn, 0.2, { Size = UDim2.fromOffset(w + 5, 28) }, Enum.EasingStyle.Back) end)
        btn.MouseLeave:Connect(function() bh.entry.on = false; tween(btn, 0.2, { Size = UDim2.fromOffset(w, 26) }, Enum.EasingStyle.Back) end)
        btn.MouseButton1Click:Connect(function()
            local copied = link ~= nil and Compat.copy(link)
            bl.Text = copied and "COPIED!" or "SEE LINK"
            Yqantg:Notify({
                Title = copied and (what .. " link copied") or "Clipboard not supported", Content = link or "",
                Type = copied and "Success" or "Warning", Duration = copied and 2.5 or 6,
            })
            task.delay(1.6, function() bl.Text = label end)
        end)
        return btn
    end

    -- 1 · profile ----------------------------------------------------
    local r1 = row(56)
    local av = create("ImageLabel", {
        Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(44, 44), BorderSizePixel = 0,
        Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150", Parent = r1,
    })
    bind(av, "BackgroundColor3", "Panel")
    corner(av, 22)
    local ring = create("UIStroke", { Thickness = 2, Color = WHITE, Parent = av })
    local ringG = gradient(ring, "GlowGrad")
    animate(ring, function(t) ringG.Rotation = (t * 80) % 360 end, gateOf(self))
    local dot = create("Frame", { Position = UDim2.fromOffset(42, 39), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = Status.Success[1], BorderSizePixel = 0, ZIndex = 3, Parent = r1 })
    corner(dot, 5)
    stroke(dot, "Element", 2, 0)
    TweenService:Create(dot, TweenInfo.new(1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { BackgroundTransparency = 0.45 }):Play()
    lbl(r1, "WELCOME BACK", 8, "Accent", Enum.Font.GothamBold, 64, 5, UDim2.fromOffset(140, 0), 11)
    lbl(r1, LocalPlayer.DisplayName, 15, "Text", Enum.Font.GothamBold, 64, 16, UDim2.fromOffset(140, 0), 20)
    lbl(r1, "@" .. LocalPlayer.Name, 10, "SubText", Enum.Font.Gotham, 64, 37, UDim2.fromOffset(140, 0), 13)
    local function pill(y, str)
        local p = create("Frame", { Position = UDim2.fromOffset(212, y), Size = UDim2.fromOffset(104, 18), BorderSizePixel = 0, Parent = r1 })
        bind(p, "BackgroundColor3", "Panel")
        corner(p, 9)
        stroke(p, "Stroke", 1, 0.3)
        local t = text(p, str, 10, "SubText", Enum.Font.GothamBold)
        t.Size = UDim2.fromScale(1, 1); t.TextXAlignment = Enum.TextXAlignment.Center
    end
    pill(7, "ID " .. LocalPlayer.UserId)
    pill(31, LocalPlayer.AccountAge .. " days old")
    local box = create("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 6), Size = UDim2.fromOffset(72, 44), BorderSizePixel = 0, Parent = r1 })
    bind(box, "BackgroundColor3", "Panel")
    corner(box, 10)
    stroke(box, "Accent", 1, 0.55)
    local pt = text(box, "PLAYERS", 8, "SubText", Enum.Font.GothamBold)
    pt.Size = UDim2.new(1, 0, 0, 10); pt.Position = UDim2.fromOffset(0, 6); pt.TextXAlignment = Enum.TextXAlignment.Center
    local pn = text(box, "", 18, "Text", Enum.Font.GothamBlack)
    pn.Size = UDim2.new(1, 0, 0, 22); pn.Position = UDim2.fromOffset(0, 17); pn.TextXAlignment = Enum.TextXAlignment.Center
    local function updPlayers() pn.Text = #Players:GetPlayers() .. "/" .. Players.MaxPlayers end
    updPlayers()
    connect(Players.PlayerAdded, updPlayers)
    connect(Players.PlayerRemoving, function() task.defer(updPlayers) end)

    -- 2 · owner ------------------------------------------------------
    local r2 = row(46)
    local icon = create("Frame", { Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = r2 })
    corner(icon, 10)
    local ig = gradient(icon, "AccentGrad")
    ig.Rotation = 45
    create("TextLabel", {
        BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = (o.Owner or "Yqantg Hub"):sub(1, 1):upper(),
        TextColor3 = Color3.new(0, 0, 0), TextSize = 20, Font = Enum.Font.GothamBlack, Parent = icon,
    })
    animate(icon, function(t) ig.Rotation = 45 + math.sin(t * 1.5) * 40 end, gateOf(self))
    lbl(r2, "UI LIBRARY OWNER", 8, "SubText", Enum.Font.GothamBold, 54, 4, UDim2.new(1, -160, 0, 0), 10)
    local oname = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(54, 13), Size = UDim2.new(1, -160, 0, 20),
        Text = o.Owner or "Yqantg Hub", TextColor3 = WHITE, TextSize = 15, Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r2,
    })
    local ng = create("UIGradient", { Parent = oname })
    bind(ng, "Color", "TextGrad")
    animate(oname, function(t) ng.Offset = Vector2.new(math.sin(t * 1.3) * 0.65, 0) end, gateOf(self))
    create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(54, 33), Size = UDim2.new(1, -160, 0, 12),
        Text = "Verified  ·  " .. (o.OwnerSubtitle or "Official owner"), TextColor3 = Status.Success[1], TextSize = 9,
        Font = Enum.Font.GothamMedium, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = r2,
    })
    local ytLink = o.YouTube == nil and "https://youtube.com/@yqantg" or o.YouTube
    local dcLink = o.Discord == nil and "https://discord.gg/yurKERvexU" or o.Discord
    copyBtn(r2, "COPY LINK", 86, o.OwnerLink or dcLink or ytLink, "Hub")

    -- 3 · YouTube | Discord (side by side) -----------------------------
    if ytLink or dcLink then
        local r3 = row(46)
        local function half(idx, kind, link, title)
            local isYT = kind == "YouTube"
            local brand = isYT and Color3.fromRGB(196, 196, 204) or Color3.fromRGB(122, 124, 136)
            local h = create("Frame", { BackgroundTransparency = 1, Position = UDim2.fromScale(idx * 0.5, 0), Size = UDim2.fromScale(0.5, 1), Parent = r3 })
            local badgeF = create("Frame", { Position = UDim2.fromOffset(10, 6), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = h })
            corner(badgeF, 10)
            create("UIGradient", { Color = ColorSequence.new(brand:Lerp(BLACK, 0.45), Color3.fromRGB(12, 12, 14)), Rotation = 35, Parent = badgeF })
            local logo = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), BackgroundTransparency = 1, Size = UDim2.fromOffset(26, 20), ZIndex = 2, Parent = badgeF })
            if isYT then
                local plate = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(24, 17), BackgroundColor3 = Color3.fromRGB(44, 44, 50), BorderSizePixel = 0, ZIndex = 2, Parent = logo })
                corner(plate, 6)
                playShape(plate, 8, 9, WHITE, 3)
            else
                local head = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(22, 16), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Parent = logo })
                corner(head, 7)
                for _, x in ipairs({ .32, .68 }) do
                    local eye = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(x, .46), Size = UDim2.fromOffset(3, 6), BackgroundColor3 = brand, BorderSizePixel = 0, ZIndex = 3, Parent = head })
                    corner(eye, 2)
                end
            end
            lbl(h, isYT and "YOUTUBE" or "DISCORD", 8, "SubText", Enum.Font.GothamBold, 52, 6, UDim2.new(1, -118, 0, 0), 10)
            lbl(h, title, 13, "Text", Enum.Font.GothamBlack, 52, 18, UDim2.new(1, -118, 0, 0), 18)
            copyBtn(h, "COPY", 52, link, kind)
        end
        if ytLink then half(0, "YouTube", ytLink, o.YouTubeTitle or "@yqantg") end
        if dcLink then half(ytLink and 1 or 0, "Discord", dcLink, o.DiscordTitle or "Community") end
        if ytLink and dcLink then
            local div = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.new(0, 1, 1, -20), BackgroundTransparency = 0.4, BorderSizePixel = 0, Parent = r3 })
            bind(div, "BackgroundColor3", "Stroke")
        end
    end

    -- 4 · live stats -------------------------------------------------
    local r4 = row(54)
    local function stat(x, title)
        lbl(r4, title, 8, "Accent", Enum.Font.GothamBold, x, 4, UDim2.fromOffset(70, 0), 10)
        local v = text(r4, "--", 20, "Text", Enum.Font.GothamBlack)
        v.Position = UDim2.fromOffset(x, 14); v.Size = UDim2.fromOffset(70, 26)
        return v
    end
    local fpsL, pingL = stat(12, "FPS"), stat(84, "PING (MS)")
    lbl(r4, "SERVER ID  " .. tostring(game.JobId):sub(1, 8), 9, "SubText", Enum.Font.Code, 170, 7, UDim2.new(1, -182, 0, 0), 12)
    local fillT = lbl(r4, "SERVER FILL", 8, "SubText", Enum.Font.GothamBold, 170, 25, UDim2.fromOffset(100, 0), 10)
    local track = create("Frame", { Position = UDim2.new(0, 12, 0, 44), Size = UDim2.new(1, -24, 0, 5), BorderSizePixel = 0, Parent = r4 })
    bind(track, "BackgroundColor3", "Panel")
    corner(track, 3)
    local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = track })
    corner(fill, 3)
    gradient(fill, "AccentGrad")
    local frames, acc = 0, 0
    local statGate = gateOf(self)
    connect(RunService.Heartbeat, function(dt)
        if not statGate() then frames, acc = 0, 0; return end
        frames = frames + 1; acc = acc + dt
        if acc >= 0.5 then
            local fps = math.floor(frames / acc + 0.5)
            frames, acc = 0, 0
            fpsL.Text = tostring(fps)
            tween(fpsL, 0.3, { TextColor3 = fps >= 50 and Status.Success[1] or (fps >= 30 and Status.Warning[1] or Status.Error[1]) })
            local ping = math.floor(readPing() + 0.5)
            pingL.Text = tostring(ping)
            tween(pingL, 0.3, { TextColor3 = ping < 100 and Status.Success[1] or (ping < 200 and Status.Warning[1] or Status.Error[1]) })
            tween(fill, 0.4, { Size = UDim2.fromScale(math.clamp(#Players:GetPlayers() / math.max(Players.MaxPlayers, 1), 0, 1), 1) })
        end
    end)

    -- 5 · detected executor + capability chips -------------------------
    local r5 = row(40)
    local rep = Compat.report()
    lbl(r5, "EXECUTOR", 8, "Accent", Enum.Font.GothamBold, 12, 5, UDim2.new(1, -336, 0, 0), 10)
    lbl(r5, tostring(o.Executor or rep.Executor or "Unknown"), 13, "Text", Enum.Font.GothamBold, 12, 17, UDim2.new(1, -336, 0, 0), 18)
    local items = {}
    for _, it in ipairs(o.Support or {}) do items[#items + 1] = it end
    items[#items + 1] = { "Clipboard", rep.Clipboard }
    items[#items + 1] = { "Files", rep.Files }
    items[#items + 1] = { "Http", rep.Http }
    while #items > 4 do table.remove(items) end
    local chips = create("Frame", { AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -10, .5, 0), Size = UDim2.fromOffset(316, 18), BackgroundTransparency = 1, Parent = r5 })
    create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Right, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = chips })
    for i, it in ipairs(items) do
        local c = create("Frame", { Size = UDim2.fromOffset(76, 18), BorderSizePixel = 0, LayoutOrder = i, Parent = chips })
        bind(c, "BackgroundColor3", "Panel")
        corner(c, 9)
        stroke(c, "Stroke", 1, 0.3)
        local d = create("Frame", {
            Position = UDim2.fromOffset(8, 5), Size = UDim2.fromOffset(8, 8), BorderSizePixel = 0, Parent = c,
            BackgroundColor3 = it[2] and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(88, 88, 96),
        })
        corner(d, 4)
        local t = text(c, it[1], 9, "SubText", Enum.Font.GothamBold)
        t.Position = UDim2.fromOffset(20, 0); t.Size = UDim2.new(1, -22, 1, 0)
    end

    return { Type = "Overview", SetVisible = function(_, b) for _, r in ipairs(rows) do r.Visible = b end end }
end

----------------------------------------------------------------------
-- Tab
----------------------------------------------------------------------
-- ===== BUILT-IN INFO TAB (locked) =====================================================
-- The library always creates its own "Info" tab (profile / owner / YouTube / Discord / avatar / stats).
-- Scripts cannot edit it, and anything that duplicates it is swallowed:
--   * Window:AddTab("Info") (or "Information")  -> ignored (a ghost tab that accepts any call and shows nothing)
--   * info cards (AddProfile / AddOwner / AddSocial / AddStats / AddAvatar3D / AddOverview) on any other tab -> ignored
local SEAL = { build = false }
local function ghost()
    local g
    g = setmetatable({}, { __index = function(_, k) if k == "Value" then return nil end return function() return g end end })
    return g
end
for _, m in ipairs({ "AddProfile", "AddOwner", "AddSocial", "AddStats", "AddAvatar3D", "AddOverview" }) do
    local orig = Section[m]
    if orig then
        Section[m] = function(self, ...)
            if SEAL.build then return orig(self, ...) end
            return ghost()   -- the source's Info tab already shows this
        end
    end
end

local Tab = {}
Tab.__index = Tab

-- Entrance: every section grows out of the page (Back overshoot, section titles type themselves) and every
-- row / button inside it pops in one after another: scale from nothing + a light sweep + an accent ring.
-- every section card + row of this tab, top to bottom (used by the physics open / close)
function Tab:_bodies()
    local out = {}
    for _, sec in ipairs(self._secObjs or {}) do
        if sec.Frame and sec.Scaler then out[#out + 1] = { inst = sec.Frame, pop = sec.Scaler, kind = "sec" } end
        if sec.Body then
            local function add(e)
                local pop = ROWPOP[e]
                if pop and pop.Parent then out[#out + 1] = { inst = e, pop = pop, kind = "row" } end
            end
            for _, c in ipairs(sec.Body:GetChildren()) do
                if c:IsA("GuiObject") then
                    if c.Name == "Pair" then
                        for _, c2 in ipairs(c:GetChildren()) do if c2:IsA("GuiObject") then add(c2) end end
                    else
                        add(c)
                    end
                end
            end
        end
    end
    return out
end

function Tab:_cascade(delay0)
    self._ctok = (self._ctok or 0) + 1
    local my = self._ctok
    local function alive() return my == self._ctok end
    delay0 = delay0 or 0
    local PHY = FX.phys.on()
    local objs = self._secObjs or {}
    local rows, lastT = {}, delay0
    for si, sec in ipairs(objs) do
        local sd = delay0 + math.min(si - 1, 6) * 0.1
        sec.Scaler.Scale = 0.001
        if sd + (PHY and 1.2 or 0.6) > lastT then lastT = sd + (PHY and 1.2 or 0.6) end
        task.delay(sd, function()
            if not alive() then return end
            if PHY then
                FX.phys.drop(sec.Frame, { pop = sec.Scaler, drop = 64 + math.random(0, 20), bounce = 0.18, tilt = 1.4, sq = 0.35, g = 2600, hfb = 140 })
            else
                tween(sec.Scaler, 0.65, { Scale = 1 }, Enum.EasingStyle.Back)
            end
            if sec.Head then
                FX.ping(sec.Frame, 2)
                FX.shine(sec.Head, 0.5)
                FX.typeText(sec.TitleLabel, 0.12)
            end
        end)
        local k = 0
        local function add(e)
            local pop = ROWPOP[e]
            if not (pop and pop.Parent) then return end
            k = k + 1
            local idx = k
            rows[#rows + 1] = { e, pop }
            e:SetAttribute("_enter", true)                  -- the scroll-edge FX leaves this row alone meanwhile
            pop.Scale = 0.001
            local rd = sd + 0.16 + math.min(idx, 16) * 0.05 + math.max(idx - 16, 0) * 0.015
            if rd + (PHY and 1.4 or 0.7) > lastT then lastT = rd + (PHY and 1.4 or 0.7) end
            task.delay(rd, function()
                if not alive() then return end
                if PHY then
                    FX.phys.drop(e, { pop = pop, drop = 44 + math.random(0, 36), bounce = 0.34, tilt = 5, land = idx <= 14 })
                else
                    tween(pop, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)
                end
                if idx <= 20 then
                    local host = FX.host(e)
                    FX.shine(host, 0.6)
                    FX.ping(host, 1.5)
                end
            end)
        end
        if sec.Body then
            for _, c in ipairs(sec.Body:GetChildren()) do
                if c:IsA("GuiObject") then
                    if c.Name == "Pair" then
                        for _, c2 in ipairs(c:GetChildren()) do
                            if c2:IsA("GuiObject") then add(c2) end
                        end
                    else
                        add(c)
                    end
                end
            end
        end
    end
    -- settle: exact final state, then let the scroll-edge FX re-apply itself
    task.delay(lastT + 0.1, function()
        if not alive() then return end
        for _, sec in ipairs(objs) do
            if PHY then FX.phys.release(sec.Frame, true) end
            sec.Scaler.Scale = 1
        end
        for _, r in ipairs(rows) do
            if PHY then FX.phys.release(r[1], true) end
            if r[2].Parent then r[2].Scale = 1 end
            r[1]:SetAttribute("_enter", nil)
        end
        if self._fxReset then self._fxReset() end
    end)
end

function Tab:AddSection(o)
    if self._sealed and not SEAL.build then return ghost() end
    if type(o) == "string" then o = { Name = o } end
    o = o or {}
    self._sectionCount = (self._sectionCount or 0) + 1

    local col
    if o.Side == "Full" then
        col = self.Full
        self.FullPad.PaddingBottom = UDim.new(0, 8)
    else
        self._colCount = (self._colCount or 0) + 1
        col = (o.Side == "Right" or (o.Side == nil and self._colCount % 2 == 0)) and self.Right or self.Left
    end

    local sec = setmetatable({ Tab = self, Tiles = (o.Tiles == nil) and (Yqantg.Tiles ~= false) or (o.Tiles == true) }, Section)
    local frame = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0,
        LayoutOrder = self._sectionCount, Parent = col,
    })
    bind(frame, "BackgroundColor3", "Panel")
    if self.Window and self.Window._panels then
        table.insert(self.Window._panels, { frame = frame, clear = o.NoHeader == true, glass = HY() and o.NoHeader ~= true })
        if self.Window._glass and not o.NoHeader then self.Window:_glass() end
    end
    corner(frame, 8)
    local fst = stroke(frame, "Stroke", 1, 0.55)
    local fbev = bevelGrad(fst)
    local fsh = sheen(frame, 90, 218)
    if HY() and not o.NoHeader then glassSkin(frame, { grad = fsh, stroke = fst, strokeGrad = fbev, strength = 0.7 }) end   -- section card = glass
    local fscale = create("UIScale", { Parent = frame })
    if Yqantg._hold then fscale.Scale = 0.001 end          -- first boot: stays hidden until the entrance plays
    self._secs = self._secs or {}
    self._secs[#self._secs + 1] = fscale
    self._sections = self._sections or {}
    if o.Side ~= "Full" then self._sections[#self._sections + 1] = { frame = frame, right = (col == self.Right) } end
    sec.Frame = frame
    local pad = create("UIPadding", { PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 7), PaddingLeft = UDim.new(0, 7), PaddingRight = UDim.new(0, 7), Parent = frame })
    create("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder, Parent = frame })
    if o.NoHeader then
        frame.BackgroundTransparency = 1
        fst:Destroy()
        pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 0), UDim.new(0, 0), UDim.new(0, 0), UDim.new(0, 0)
    end

    local head, arrow, tl
    if not o.NoHeader then
        head = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = WHITE, BorderSizePixel = 0,
            AutoButtonColor = false, Text = "", LayoutOrder = 1, Parent = frame,
        })
        corner(head, 5)
        local hg = gradient(head, "AccentGrad", NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.86), NumberSequenceKeypoint.new(1, 1) }))
        local pip = create("Frame", { Position = UDim2.fromOffset(8, 7), Size = UDim2.fromOffset(3, 14), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = head })
        corner(pip, 2)
        tl = create("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 0), Size = UDim2.new(1, -74, 1, 0),
            Text = string.upper(o.Name or "Section"), TextColor3 = WHITE, TextSize = 12, Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Left, Parent = head,
        })
        arrow = drawIcon(head, "down", { size = 12, color = WHITE, pos = UDim2.new(1, -16, .5, 0), thick = 2 })
        -- hover: header brightens, pip stretches
        head.MouseEnter:Connect(function()
            tween(hg, 0.25, { Offset = Vector2.new(0.25, 0) })
            tween(pip, 0.25, { Size = UDim2.fromOffset(3, 20), Position = UDim2.fromOffset(8, 4) }, Enum.EasingStyle.Back)
        end)
        head.MouseLeave:Connect(function()
            tween(hg, 0.25, { Offset = Vector2.new(0, 0) })
            tween(pip, 0.25, { Size = UDim2.fromOffset(3, 14), Position = UDim2.fromOffset(8, 7) }, Enum.EasingStyle.Back)
        end)
    end

    local body = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = frame })
    local layout = create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = body })
    sec.Body = body
    if head then
        local badge = create("Frame", {
            AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -36, .5, 0), Size = UDim2.fromOffset(22, 16),
            BackgroundTransparency = 0.82, BorderSizePixel = 0, Visible = false, ZIndex = 3, Parent = head,
        })
        bind(badge, "BackgroundColor3", "Accent")
        corner(badge, 8)
        local cnt = text(badge, "0", 10, "Accent", Enum.Font.GothamBold)
        cnt.Size = UDim2.fromScale(1, 1); cnt.TextXAlignment = Enum.TextXAlignment.Center; cnt.ZIndex = 4
        local function recount()
            local n = 0
            for _, c in ipairs(body:GetChildren()) do
                if c:IsA("GuiObject") then
                    if c.Name == "Pair" then
                        for _, k in ipairs(c:GetChildren()) do if k:IsA("GuiObject") then n = n + 1 end end
                    elseif c.Size.Y.Offset ~= 1 then
                        n = n + 1
                    end
                end
            end
            cnt.Text = tostring(n); badge.Visible = n > 0
        end
        sec._recount = recount
        body.ChildAdded:Connect(function() task.defer(recount) end)
        body.ChildRemoved:Connect(function() task.defer(recount) end)
    end

    -- smooth collapse / expand
    local open = o.Collapsed ~= true
    local fullH, busy = 0, 0
    local function sc() return self.Window._scaleObj and self.Window._scaleObj.Scale or 1 end
    layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(function()
        if body.AutomaticSize == Enum.AutomaticSize.Y then fullH = layout.AbsoluteContentSize.Y / sc() end
    end)

    local function apply(animate)
        if arrow then tween(arrow, 0.3, { Rotation = open and 0 or -90 }, Enum.EasingStyle.Back) end
        busy = busy + 1
        local my = busy
        if not animate then body.Visible = open; return end
        if open then
            body.Visible = true
            if fullH <= 1 then body.AutomaticSize = Enum.AutomaticSize.Y; return end
            body.ClipsDescendants = true
            body.AutomaticSize = Enum.AutomaticSize.None
            body.Size = UDim2.new(1, 0, 0, 0)
            tween(body, 0.35, { Size = UDim2.new(1, 0, 0, fullH) }, Enum.EasingStyle.Quint).Completed:Connect(function()
                if my == busy then
                    body.AutomaticSize = Enum.AutomaticSize.Y
                    body.ClipsDescendants = false
                    body.Size = UDim2.new(1, 0, 0, 0)
                end
            end)
        else
            fullH = layout.AbsoluteContentSize.Y / sc()
            body.ClipsDescendants = true
            body.AutomaticSize = Enum.AutomaticSize.None
            body.Size = UDim2.new(1, 0, 0, fullH)
            tween(body, 0.3, { Size = UDim2.new(1, 0, 0, 0) }, Enum.EasingStyle.Quint).Completed:Connect(function()
                if my == busy then
                    body.Visible = false
                    body.AutomaticSize = Enum.AutomaticSize.Y
                    body.Size = UDim2.new(1, 0, 0, 0)
                end
            end)
        end
    end
    if head then
        head.ClipsDescendants = true
        head.MouseButton1Down:Connect(function(x) ripple(head, x, self.Window._scaleObj, 0.88) end)
        head.MouseButton1Click:Connect(function() open = not open; apply(true); FX.shine(head, 0.4) end)
    end
    apply(false)
    if self._relayout then self._relayout(true) end

    sec.Head, sec.TitleLabel, sec.Scaler = head, tl, fscale
    self._secObjs = self._secObjs or {}
    self._secObjs[#self._secObjs + 1] = sec

    function sec:SetName(str) if tl then tl.Text = string.upper(tostring(str)) end end
    function sec:Toggle(state) if state == nil then state = not open end; open = state; apply(true) end
    return sec
end

----------------------------------------------------------------------
-- Window
----------------------------------------------------------------------
----------------------------------------------------------------------
-- Dynamic Island v2 ("Status Island"): black pill at the top centre of the screen.
--   · idle      = pulsing dot + live clock, soft halo, rim lights up on hover
--   · notify    = morphs (width / height / corner radius) into a card sized to the text (NO cut-off text:
--                 the card grows and wraps), colour-coded icon (Success / Error / Warning / Info),
--                 countdown bar, rotating rim light, springy "bump" when a new message replaces the old one
--   · tap       = live status card (FPS · ping · clock), tap again (or swipe up) to fold it back
--   · press     = squish + ripple
----------------------------------------------------------------------
function Yqantg:_buildIsland()
    if self._islandKilled then return nil end
    if self._island and self._island.pill.Parent then return self._island end
    local gui = self:_ensureGui()
    local connStart = #self._conns
    local TextService = game:GetService("TextService")
    local IW, IH = 118, 34
    local BLK = Color3.new(0, 0, 0)

    local pill = create("TextButton", {
        Name = "YqantgIsland", AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 10),
        Size = UDim2.fromOffset(IW, IH), BackgroundColor3 = WHITE, BorderSizePixel = 0,
        AutoButtonColor = false, Text = "", ClipsDescendants = true, ZIndex = 80, Parent = gui,
    })
    local pcorner = create("UICorner", { CornerRadius = UDim.new(0, 100), Parent = pill })
    create("UIGradient", { Color = ColorSequence.new(Color3.fromRGB(30, 30, 35), BLK), Rotation = 90, Parent = pill })
    local ps = create("UIScale", { Parent = pill })
    -- rim light: a comet that only circles while the island is open / hovered
    local pst, _, pstH = glowStroke(pill, 1.3, 110, 0.82, { idle = true })

    -- idle: pulsing accent dot + halo ring + live time
    local halo = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(0, 17, .5, 0), Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 81, Parent = pill })
    create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = halo })
    local haloS = create("UIStroke", { Thickness = 1.4, Transparency = 0.4, Parent = halo })
    bind(haloS, "Color", "Accent")
    local dot = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(0, 17, .5, 0), Size = UDim2.fromOffset(8, 8), BorderSizePixel = 0, ZIndex = 82, Parent = pill })
    bind(dot, "BackgroundColor3", "Accent"); create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = dot })
    local clock = create("TextLabel", {
        AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -14, .5, 0), Size = UDim2.fromOffset(70, 20), BackgroundTransparency = 1,
        Text = "", TextColor3 = WHITE, TextSize = 14, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Right, ZIndex = 81, Parent = pill,
    })

    -- expanded: round colour-coded icon + title + text (+ countdown bar)
    local icon = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 14, .5, -1), Size = UDim2.fromOffset(34, 34), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 81, Parent = pill })
    create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = icon })
    local glyphs = {
        check = drawIcon(icon, "check", { size = 16, thick = 2.6, color = BLK, z = 83 }),
        cross = drawIcon(icon, "cross", { size = 14, thick = 2.6, color = BLK, z = 83 }),
    }
    for k, ch in pairs({ bang = "!", info = "i" }) do
        glyphs[k] = create("TextLabel", {
            BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = ch, TextColor3 = BLK, TextSize = 19,
            Font = Enum.Font.GothamBlack, ZIndex = 83, Parent = icon,
        })
    end
    for _, g in pairs(glyphs) do g.Visible = false end

    local ttl = create("TextLabel", {
        Position = UDim2.fromOffset(60, 11), Size = UDim2.fromOffset(180, 18), BackgroundTransparency = 1, Text = "", TextTransparency = 1,
        TextColor3 = WHITE, TextSize = 14, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true, ZIndex = 81, Parent = pill,
    })
    local body = create("TextLabel", {
        Position = UDim2.fromOffset(60, 30), Size = UDim2.fromOffset(180, 16), BackgroundTransparency = 1, Text = "", TextTransparency = 1,
        TextColor3 = Color3.fromRGB(176, 180, 192), TextSize = 12, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
        TextWrapped = true, ZIndex = 81, Parent = pill,
    })
    local prog = create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 18, 1, -6), Size = UDim2.fromOffset(10, 2), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 82, Parent = pill })
    create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = prog })

    local I = { pill = pill, open = false, tok = 0, live = false, hover = false, swiped = false }
    self._island = I

    -- cheap FPS counter (only a counter on Heartbeat)
    local fps, fpsN, fpsT = 60, 0, os.clock()
    connect(RunService.Heartbeat, function()
        fpsN = fpsN + 1
        local now = os.clock()
        if now - fpsT >= 0.5 then fps = math.floor(fpsN / (now - fpsT) + 0.5); fpsN = 0; fpsT = now end
    end)
    local function liveText()
        local ping = 0
        pcall(function() ping = math.floor(readPing() + 0.5) end)
        return string.format("FPS %d  ·  Ping %d ms  ·  %s", fps, ping, os.date("%H:%M:%S"))
    end

    local KINDS = {
        Success = { "check", Color3.fromRGB(120, 226, 160) },
        Error   = { "cross", Color3.fromRGB(255, 112, 112) },
        Warning = { "bang",  Color3.fromRGB(255, 198, 96) },
        Info    = { "info",  nil },
    }

    -- size the card to its text: grows wider first, then wraps (never cuts text off)
    local function measure(t, b, sample)
        local cam = workspace.CurrentCamera
        local vpx = cam and cam.ViewportSize.X or 800
        local maxW = math.clamp(vpx - 24, 220, 420)
        local LEFT, RIGHT = 60, 18
        local tw, bw = 0, 0
        pcall(function()
            tw = TextService:GetTextSize(t, 14, Enum.Font.GothamBold, Vector2.new(2000, 40)).X
            if b ~= "" then bw = TextService:GetTextSize(sample or b, 12, Enum.Font.Gotham, Vector2.new(2000, 40)).X end
        end)
        local w = math.clamp(math.max(tw, bw) + LEFT + RIGHT + 4, 210, maxW)
        local avail = w - LEFT - RIGHT
        local th, bh = 18, 0
        pcall(function()
            th = TextService:GetTextSize(t, 14, Enum.Font.GothamBold, Vector2.new(avail, 400)).Y
            if b ~= "" then bh = TextService:GetTextSize(b, 12, Enum.Font.Gotham, Vector2.new(avail, 400)).Y end
        end)
        local h = math.max(54, 11 + th + (bh > 0 and (bh + 3) or 0) + 16)
        return math.floor(w), math.floor(h), avail, th, bh
    end

    local function setOpen(on, t, b, secs, kind, live)
        local wasOpen = I.open
        I.open = on
        I.tok = I.tok + 1
        local my = I.tok
        if on then
            t, b = tostring(t or ""), tostring(b or "")
            I.live = live == true
            if I.live then b = liveText() end
            local K = KINDS[kind or "Info"] or KINDS.Info
            local col = K[2] or resolve("Accent")
            local w, h, avail, th, bh = measure(t, b, I.live and "FPS 000  ·  Ping 0000 ms  ·  00:00:00" or nil)
            ttl.Text, body.Text = t, b
            ttl.Size = UDim2.fromOffset(avail, th); body.Size = UDim2.fromOffset(avail, math.max(bh, 1))
            ttl.Position = UDim2.fromOffset(60, bh > 0 and 11 or math.floor((h - th) / 2) - 1)
            body.Position = UDim2.fromOffset(60, 11 + th + 3)
            icon.BackgroundColor3 = col
            for k, g in pairs(glyphs) do g.Visible = (k == K[1]) end
            prog.BackgroundColor3 = col
            prog.Size = UDim2.fromOffset(w - 36, 2); prog.BackgroundTransparency = 1
            ttl.TextTransparency = 1; body.TextTransparency = 1

            -- morph: size springs, corners relax from a full pill into a soft squircle
            tween(pill, wasOpen and 0.42 or 0.6, { Size = UDim2.fromOffset(w, h) }, Enum.EasingStyle.Back)
            tween(pcorner, 0.45, { CornerRadius = UDim.new(0, math.min(30, math.floor(h / 2))) })
            tween(pst, 0.3, { Transparency = 0.4 }); pstH.entry.on = true
            tween(clock, 0.12, { TextTransparency = 1 }); tween(dot, 0.12, { BackgroundTransparency = 1 })
            haloS.Transparency = 1
            tween(icon, 0.3, { BackgroundTransparency = 0 }, Enum.EasingStyle.Back)
            if wasOpen then   -- a new message replaced the old one: little bump
                ps.Scale = 1.07
                tween(ps, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
            end
            task.delay(wasOpen and 0.06 or 0.16, function()
                if I.tok ~= my then return end
                tween(ttl, 0.25, { TextTransparency = 0 }); tween(body, 0.3, { TextTransparency = 0 })
                prog.BackgroundTransparency = 0.25
                tween(prog, secs or 2.5, { Size = UDim2.fromOffset(0, 2) }, Enum.EasingStyle.Linear)
            end)
            task.delay(secs or 2.5, function() if I.tok == my then setOpen(false) end end)
        else
            I.live = false
            tween(ttl, 0.12, { TextTransparency = 1 }); tween(body, 0.12, { TextTransparency = 1 })
            tween(icon, 0.2, { BackgroundTransparency = 1 })
            tween(prog, 0.12, { BackgroundTransparency = 1 })
            tween(pill, 0.5, { Size = UDim2.fromOffset(IW, IH) }, Enum.EasingStyle.Back)
            tween(pcorner, 0.4, { CornerRadius = UDim.new(0, 100) })
            tween(pst, 0.3, { Transparency = I.hover and 0.5 or 0.82 })
            task.delay(0.22, function()
                if I.tok ~= my then return end
                pstH.entry.on = I.hover
                for _, g in pairs(glyphs) do g.Visible = false end
                tween(clock, 0.25, { TextTransparency = 0 }); tween(dot, 0.25, { BackgroundTransparency = 0 })
            end)
        end
    end
    function I.Show(t, b, secs, kind, live) setOpen(true, t, b, secs, kind, live) end
    function I.Hide() setOpen(false) end

    -- tap: live status card (title, FPS, ping, clock) · tap again: fold back
    pill.MouseButton1Click:Connect(function()
        if I.swiped then I.swiped = false; return end
        self:_sfx("Click")
        if I.open then setOpen(false)
        else setOpen(true, "Yqantg Hub  v" .. tostring(self.Version), "", 5, "Info", true) end
    end)
    -- hover (mouse): the pill leans in and its rim light starts circling
    pill.MouseEnter:Connect(function()
        I.hover = true
        if not I.open then tween(ps, 0.25, { Scale = 1.07 }, Enum.EasingStyle.Back); tween(pst, 0.25, { Transparency = 0.5 }); pstH.entry.on = true end
    end)
    pill.MouseLeave:Connect(function()
        I.hover = false
        if not I.open then tween(ps, 0.3, { Scale = 1 }, Enum.EasingStyle.Back); tween(pst, 0.3, { Transparency = 0.82 }); pstH.entry.on = false end
    end)
    -- press: squish + ripple, release springs back
    pill.MouseButton1Down:Connect(function(x)
        tween(ps, 0.1, { Scale = 0.93 })
        pcall(ripple, pill, x, ps, 0.86)
    end)
    pill.MouseButton1Up:Connect(function() tween(ps, 0.35, { Scale = I.hover and not I.open and 1.07 or 1 }, Enum.EasingStyle.Back) end)
    -- swipe up on the open island to dismiss it
    local swTrack, swY
    pill.InputBegan:Connect(function(i)
        if isPress(i) then swTrack, swY = i, i.Position.Y; I.swiped = false end
    end)
    connect(UserInputService.InputChanged, function(i)
        if swTrack and I.open and ownsMove(swTrack, i) and (swY - i.Position.Y) > 22 then
            I.swiped = true; swTrack = nil; setOpen(false)
        end
    end)
    connect(UserInputService.InputEnded, function(i) if swTrack and ownsEnd(swTrack, i) then swTrack = nil end end)

    local last, lastLive = "", 0
    animate(pill, function(t)
        local now = os.date("%H:%M")
        if now ~= last then last = now; clock.Text = now end
        local on = self.Island ~= false and HY()
        if pill.Visible ~= on then pill.Visible = on end
        if not on then return end
        if not I.open then
            -- idle: the halo ring breathes outwards from the dot
            local k = (t % 1.8) / 1.8
            local d = 8 + 14 * k
            halo.Size = UDim2.fromOffset(d, d)
            haloS.Transparency = 0.25 + 0.75 * k
        elseif I.live and t - lastLive > 0.5 then
            lastLive = t
            body.Text = liveText()
        end
    end)
    clock.Text = os.date("%H:%M")
    -- remember every connection the island made so _destroyIsland can drop them all
    I.conns = {}
    for i = connStart + 1, #self._conns do I.conns[#I.conns + 1] = self._conns[i] end
    -- pop in on load
    ps.Scale = 0.2
    tween(ps, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)
    return I
end

function Yqantg:IslandShow(title, text, secs, kind)
    if self.Island == false or self._islandKilled then return end
    local I = self:_buildIsland()
    if not I then return end
    I.Show(tostring(title or ""), text and tostring(text) or "", secs, kind)
end

-- fully remove the Dynamic Island (pill + every connection); it will not come back until a new window is created
function Yqantg:_destroyIsland()
    self._islandKilled = true
    local I = self._island
    self._island = nil
    if not I then return end
    I.tok = (I.tok or 0) + 1
    for _, c in ipairs(I.conns or {}) do pcall(function() c:Disconnect() end) end
    I.conns = nil
    local pill = I.pill
    if pill and pill.Parent then
        local sc = pill:FindFirstChildOfClass("UIScale")
        if sc then tween(sc, 0.22, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In) end
        task.delay(0.26, function() pcall(function() pill:Destroy() end) end)
    end
end


----------------------------------------------------------------------
-- 3D "System window": SurfaceGui on a Part, rotated by CFrame, held in front of the camera
-- Off: set Yqantg.Panel3D = false before CreateWindow
----------------------------------------------------------------------
Yqantg.Panel3D = false
Yqantg.Live3D = true     -- menu lives on the tilted Part (false = flat 2D menu)
Yqantg.P3D = {}
;(function()   -- own function: does not use up main-chunk local registers
    local P = Yqantg.P3D
    local A, sin = CFrame.Angles, math.sin
    local function deg(x, y, z) return A(math.rad(x), math.rad(y), math.rad(z or 0)) end
    P.styles = {   -- { name, pose(time, mouseX, mouseY) }
        { "Default",     function(_, mx, my) return deg(2 - my * 7, -6 + mx * 9) end },
        { "Flat",     function() return CFrame.new() end },
        { "Tilt Left", function() return deg(1, 16) end },
        { "Tilt Right", function() return deg(1, -16) end },
        { "Cockpit",   function() return deg(-18, 0) end },
        { "Canopy",  function() return deg(17, 0) end },
        { "Hover",   function(t) return CFrame.new(0, sin(t * 1.5) * 0.12, 0) * deg(sin(t * 1.1) * 3, sin(t * 0.8) * 5) end },
        { "Pendulum",   function(t) return deg(0, sin(t * 1.2) * 4, sin(t * 1.7) * 3.5) end },
        { "Sweep",      function(t) return deg(3, sin(t * 0.7) * 17) end },
        { "Far",        function() return CFrame.new(0, 0, -1.6) * deg(3, -9) end },
        { "Near",       function() return CFrame.new(0, 0, 0.45) * deg(1, -4) end },
        { "Follow",  function(_, mx, my) return deg(-my * 30, mx * 34) end },
        { "Skewed",  function() return deg(9, -14, 4) end },
    }
    local DIST = 6                       -- studs from the camera
    local TILT_X, TILT_Y = 2, -6         -- resting tilt (degrees)
    local CYAN = Color3.fromRGB(240, 240, 240)
    local surface, panel, folder, root
    local edges, open = {}, 0
    local decor = { plates = {}, rings = {}, gems = {} }
    local veiled = false
    local pose = CFrame.new()

    local function part(name, transparency)
        local p = Instance.new("Part")
        p.Name, p.Anchored, p.CanCollide, p.CanTouch, p.CastShadow = name, true, false, false, false
        p.Material, p.Color, p.Transparency = Enum.Material.Neon, CYAN, transparency
        p.Parent = folder
        return p
    end

    -- screen (viewport) point -> canvas pixel, by ray / plane intersection
    local function toCanvas(x, y)
        local ray = workspace.CurrentCamera:ViewportPointToRay(x, y)
        local cf, size = panel.CFrame, panel.Size
        local n = cf.ZVector
        local denom = ray.Direction:Dot(n)
        if math.abs(denom) < 1e-5 then return Vector2.new(-1e5, -1e5) end
        local hit = ray.Origin + ray.Direction * ((cf.Position - ray.Origin):Dot(n) / denom)
        local l = cf:PointToObjectSpace(hit)
        return Vector2.new((l.X / size.X + 0.5) * surface.CanvasSize.X, (0.5 - l.Y / size.Y) * surface.CanvasSize.Y)
    end

    local function on3D(obj)
        return surface ~= nil and obj ~= nil and obj:IsDescendantOf(surface)
    end
    function P.pos(input, obj)
        local p = Vector2.new(input.Position.X, input.Position.Y)
        if not on3D(obj) then return p end
        local inset = game:GetService("GuiService"):GetGuiInset()
        return toCanvas(p.X + inset.X, p.Y + inset.Y)
    end
    function P.mouse(obj)
        local m = UserInputService:GetMouseLocation()
        if on3D(obj) then return toCanvas(m.X, m.Y) end
        return m
    end

    local function place(p, cf, px, x, y, w, h, z, depth)
        local v = surface.CanvasSize
        p.Size = Vector3.new(math.max(w * px, 0.01), math.max(h * px, 0.01), depth)
        p.CFrame = cf * CFrame.new((x - v.X / 2) * px, (v.Y / 2 - y) * px, z)
    end

    local function buildDecor()
        for _, list in pairs(decor) do table.clear(list) end
        local function make(name, material, transparency)
            local p = part(name, transparency)
            p.CanQuery, p.Material = false, material
            return p
        end
        -- 3 stacked plates receding behind the menu (4 rim bars each)
        for n = 1, 3 do
            local rim = {}
            for i = 1, 4 do rim[i] = make("Plate", Enum.Material.Neon, 0.2 + n * 0.18) end
            decor.plates[n] = rim
        end
        -- 2 gyroscope rings + floating crystals
        for n = 1, 2 do
            local segs = {}
            for i = 1, 36 do segs[i] = make("Ring", Enum.Material.Neon, n == 1 and 0.15 or 0.45) end
            decor.rings[n] = segs
        end
        for n = 1, 10 do decor.gems[n] = make("Gem", Enum.Material.Glass, 0.25) end
    end

    local function stepDecor(cf, px, cx, cy, w, h, e, show)
        local t = os.clock()
        local accent = resolve("Accent")
        local v = surface.CanvasSize
        local centre = cf * CFrame.new((cx - v.X / 2) * px, (v.Y / 2 - cy) * px, 0)
        local W, H = w * px, h * px
        local k = math.clamp(Yqantg.Depth, 0, 1.5)
        local function set(p, size, at)
            p.LocalTransparencyModifier = show and 0 or 1
            p.Size, p.CFrame, p.Color = size, at, accent
        end
        for n, rim in ipairs(decor.plates) do
            local grow = 1 + n * 0.075 * e
            local at = centre * CFrame.new(0, 0, -0.45 - n * 0.42 * k * e)
            local pw, ph, th = W * grow, H * grow, 0.035
            set(rim[1], Vector3.new(pw, th, th), at * CFrame.new(0, ph / 2, 0))
            set(rim[2], Vector3.new(pw, th, th), at * CFrame.new(0, -ph / 2, 0))
            set(rim[3], Vector3.new(th, ph, th), at * CFrame.new(-pw / 2, 0, 0))
            set(rim[4], Vector3.new(th, ph, th), at * CFrame.new(pw / 2, 0, 0))
        end
        for n, segs in ipairs(decor.rings) do
            local radius = math.max(W, H) * (0.58 + n * 0.09) * e
            local dir = n == 1 and 1 or -1
            local base = centre * CFrame.new(0, 0, -2.2) * CFrame.Angles(math.sin(t * 0.4 + n) * 0.5, math.sin(t * 0.3 + n * 2) * 0.6, t * 0.25 * dir)
            for i, p in ipairs(segs) do
                local long = i % 9 == 0
                set(p, Vector3.new(long and 0.16 or 0.04, radius * 0.11, 0.04), base * CFrame.Angles(0, 0, i / 36 * math.pi * 2) * CFrame.new(radius, 0, 0))
            end
        end
        for n, p in ipairs(decor.gems) do
            local side = n % 2 == 0 and 1 or -1
            local row = (math.ceil(n / 2) - 3) / 5
            local x = side * (W / 2 + 0.25 + (n % 3) * 0.16)
            local y = row * H * 1.1 + math.sin(t * 1.1 + n) * 0.12
            local sz = 0.09 + (n % 3) * 0.045
            set(p, Vector3.new(sz, sz * 2.2, sz), centre * CFrame.new(x * e, y, -0.35 + math.sin(t * 0.7 + n * 2) * 0.35 * k)
                * CFrame.Angles(t * 0.6 + n, t * 0.9, 0.6))
        end
    end

    local function step(dt)
        local cam = workspace.CurrentCamera
        if not cam or not panel then return end
        local vp = cam.ViewportSize
        local h = 2 * DIST * math.tan(math.rad(cam.FieldOfView) / 2)
        panel.Size = Vector3.new(h * vp.X / vp.Y, h, 0.05)
        surface.CanvasSize = vp          -- untilted: 1 canvas pixel = 1 screen pixel

        local shown = root and root.Parent and root.Visible
        open = shown and math.min(open + dt * 2.2, 1) or 0
        local e = 1 - (1 - open) ^ 3     -- ease out
        local m = UserInputService:GetMouseLocation()
        local mx, my = 0, 0
        if Yqantg.Parallax and (UserInputService.MouseEnabled or Yqantg.Style3D == 12) then
            mx = math.clamp(m.X / vp.X - 0.5, -0.5, 0.5)
            my = math.clamp(m.Y / vp.Y - 0.5, -0.5, 0.5)
        end
        local k = Yqantg.Depth
        P.zoom = (P.zoom or 0) + ((math.clamp(k, 0, 1.5) - 1) * 0.8 - (P.zoom or 0)) * math.min(dt * 10, 1)
        if Yqantg.Parallax and not UserInputService.MouseEnabled and Yqantg.Style3D ~= 12 then
            mx, my = math.sin(os.clock() * 0.7) * 0.22, math.cos(os.clock() * 0.5) * 0.14    -- no cursor: gentle float
        end
        local cf = cam.CFrame
            * CFrame.new(0, 0, -DIST + P.zoom - (1 - e) * 3)
            * CFrame.Angles(0, math.rad((1 - e) * 65), 0)
            * CFrame.new():Lerp((P.styles[Yqantg.Style3D or 1] or P.styles[1])[2](os.clock(), mx, my), math.clamp(k, 0, 1.5))
            * CFrame.Angles(Yqantg.Parallax and -my * 0.12 or 0, Yqantg.Parallax and -mx * 0.18 or 0, 0)
        pose = cf
        panel.CFrame = veiled and cf * CFrame.new(0, 0, 200) or cf

        for _, p in ipairs(edges) do p.LocalTransparencyModifier = (shown and not veiled and (Yqantg.Layout3D or 1) == 1) and 0 or 1 end
        local whole = shown and not veiled and (Yqantg.Layout3D or 1) == 1 and Yqantg.Depth > 0.05
        if not shown then
            for _, group in pairs(decor) do
                for _, item in ipairs(group) do
                    for _, p in ipairs(type(item) == "table" and item or { item }) do p.LocalTransparencyModifier = 1 end
                end
            end
            return
        end
        local a, sz, px = root.AbsolutePosition, root.AbsoluteSize, h / vp.Y
        local cx, cy = a.X + sz.X / 2, a.Y + sz.Y / 2
        local W, H, L = sz.X + 16, sz.Y + 16, 34
        stepDecor(cf, px, cx, cy, sz.X, sz.Y, e, whole)
        for n = 2, #edges do edges[n].Color = resolve("Accent") end
        -- back plate (real depth), top / bottom light bars, 4 floating corner brackets
        place(edges[1], cf, px, cx, cy, sz.X, sz.Y, -0.24, 0.4)   -- front face sits just behind the gui
        place(edges[2], cf, px, cx, cy - H / 2, W * e, 2, 0.05, 0.03)
        place(edges[3], cf, px, cx, cy + H / 2, W * e, 2, 0.05, 0.03)
        local i = 4
        for _, sx in ipairs({ -1, 1 }) do
            for _, sy in ipairs({ -1, 1 }) do
                local x, y = cx + sx * (W / 2 + 7), cy + sy * (H / 2 + 7)
                place(edges[i], cf, px, x - sx * L / 2, y, L, 5, 0.25, 0.06)
                place(edges[i + 1], cf, px, x, y - sy * L / 2, 5, L, 0.25, 0.06)
                i = i + 2
            end
        end
    end

    -- returns the gui a window should be built in
    function P.attach(screen)
        if not (Yqantg.Panel3D and Yqantg.Live3D) then return screen end
        if surface and surface.Parent then return surface end
        folder = Instance.new("Folder")
        folder.Name = "YqantgPanel"
        folder.Parent = workspace
        panel = part("Panel", 1)         -- CanQuery stays on so the SurfaceGui gets clicks
        table.clear(edges)
        for n = 1, 11 do
            edges[n] = part("Edge", n == 1 and 0 or 0.15)
            edges[n].CanQuery = false
        end
        edges[1].Material, edges[1].Color = Enum.Material.SmoothPlastic, Color3.fromRGB(22, 22, 24)
        buildDecor()
        surface = Instance.new("SurfaceGui")
        surface.Name = screen.Name .. "_3D"
        surface.Adornee, surface.Face = panel, Enum.NormalId.Back
        surface.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
        surface.AlwaysOnTop, surface.LightInfluence, surface.ResetOnSpawn = true, 0, false
        surface.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        surface.Archivable = false
        -- gethui() may be a ScreenGui, where a SurfaceGui does not render
        if not pcall(function() surface.Parent = CoreGui end) or not surface.Parent then
            surface.Parent = LocalPlayer:WaitForChild("PlayerGui")
        end
        surface.DescendantAdded:Connect(function(d)
            pcall(function() d.Archivable = false end)
            if Yqantg._hookSfx then pcall(Yqantg._hookSfx, d) end
        end)
        FX.autoAttach(surface)
        open = 0
        RunService:BindToRenderStep("Yqantg3D", Enum.RenderPriority.Camera.Value + 1, step)
        step(0)
        return surface
    end
    function P.setRoot(r) root = r end

    -- hide the window while the pieces fly, without stopping its layout
    function P.isVeiled() return veiled end
    function P.veil(on)
        veiled = on
        if not surface and root then root.Parent.Position = UDim2.fromOffset(0, on and 20000 or 0) end
    end

    -- draw the part of the window that falls inside one quarter (flat copy, cut by math)
    local function slice(holder, origin, half, textScale)
        local count = 0
        local function add(obj, clipA, clipB)
            if not obj:IsA("GuiObject") or not obj.Visible or count >= 700 then return end
            local a, sz = obj.AbsolutePosition, obj.AbsoluteSize
            local b = a + sz
            local x0, y0 = math.max(a.X, clipA.X), math.max(a.Y, clipA.Y)
            local x1, y1 = math.min(b.X, clipB.X), math.min(b.Y, clipB.Y)
            local inside = x1 - x0 >= 2 and y1 - y0 >= 2
            local whole = inside and x0 <= a.X + 1 and y0 <= a.Y + 1 and x1 >= b.X - 1 and y1 >= b.Y - 1
            if inside then
                local solid = obj.BackgroundTransparency < 0.9
                local text = (obj:IsA("TextLabel") or obj:IsA("TextButton")) and obj.Text ~= "" and obj.TextTransparency < 0.9
                local image = (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) and obj.Image ~= "" and obj.ImageTransparency < 0.9
                if solid or text or image then
                    count = count + 1
                    local f = Instance.new("Frame")
                    f.ClipsDescendants = text or image
                    local round = whole and obj:FindFirstChildOfClass("UICorner")
                    if round then local c = Instance.new("UICorner"); c.CornerRadius, c.Parent = round.CornerRadius, f end
                    f.Position = UDim2.fromOffset(x0 - origin.X, y0 - origin.Y)
                    f.Size = UDim2.fromOffset(x1 - x0, y1 - y0)
                    f.BorderSizePixel, f.ZIndex, f.Rotation = 0, count, obj.Rotation
                    f.BackgroundColor3 = obj.BackgroundColor3
                    f.BackgroundTransparency = solid and obj.BackgroundTransparency or 1
                    if text or image then
                        local t = Instance.new(text and "TextLabel" or "ImageLabel")
                        t.BackgroundTransparency, t.BorderSizePixel = 1, 0
                        t.Position, t.Size = UDim2.fromOffset(a.X - x0, a.Y - y0), UDim2.fromOffset(sz.X, sz.Y)
                        if text then
                            t.Text, t.Font, t.TextColor3 = obj.Text, obj.Font, obj.TextColor3
                            t.TextSize = obj.TextSize * textScale
                            t.TextXAlignment, t.TextYAlignment = obj.TextXAlignment, obj.TextYAlignment
                        else
                            t.Image, t.ScaleType = obj.Image, obj.ScaleType
                        end
                        t.Parent = f
                    end
                    local grad = obj:FindFirstChildOfClass("UIGradient")
                    if grad and solid then
                        local g = Instance.new("UIGradient")
                        g.Color, g.Rotation, g.Transparency = grad.Color, grad.Rotation, grad.Transparency
                        g.Parent = f
                    end
                    f.Parent = holder
                end
            end
            if obj.ClipsDescendants or obj:IsA("ScrollingFrame") or obj:IsA("CanvasGroup") then
                if not inside then return end
                clipA, clipB = Vector2.new(x0, y0), Vector2.new(x1, y1)
            end
            local kids = obj:GetChildren()
            local order = {}
            for n, k in ipairs(kids) do order[k] = n end
            table.sort(kids, function(p, q)
                local pz = p:IsA("GuiObject") and p.ZIndex or 0
                local qz = q:IsA("GuiObject") and q.ZIndex or 0
                if pz ~= qz then return pz < qz end
                return order[p] < order[q]
            end)
            for _, k in ipairs(kids) do add(k, clipA, clipB) end
        end
        add(root, origin, origin + half)
    end

    -- cut the window into 4 pieces that swirl in and lock together
    function P.assemble(textScale, fade)
        local cam = workspace.CurrentCamera
        if not (cam and root and root.Visible) then return P.veil(false) end
        local pieces = {}
        local ok, err = pcall(function()
            local a, half = root.AbsolutePosition, root.AbsoluteSize / 3
            local v = cam.ViewportSize
            local real = a - root.Parent.AbsolutePosition   -- position inside the wrapper = on screen
            if not surface then
                folder = Instance.new("Folder")
                folder.Name = "YqantgPanel"
                folder.Parent = workspace
            end
            for n, q in ipairs({ {0,0}, {1,0}, {2,0}, {0,1}, {1,1}, {2,1}, {0,2}, {1,2}, {2,2} }) do
                local origin = a + Vector2.new(q[1] * half.X, q[2] * half.Y)
                local p = part("Piece", 1)
                p.CanQuery = false
                local g = Instance.new("SurfaceGui")
                g.Adornee, g.Face = p, Enum.NormalId.Back
                g.SizingMode, g.CanvasSize = Enum.SurfaceGuiSizingMode.FixedSize, half
                g.AlwaysOnTop, g.LightInfluence, g.ResetOnSpawn = true, 0, false
                g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
                local holder = Instance.new("Frame")
                holder.Size, holder.BorderSizePixel = UDim2.fromScale(1, 1), 0
                holder.BackgroundColor3 = Color3.fromRGB(10, 10, 11)
                local st = Instance.new("UIStroke")
                st.Color, st.Thickness, st.Parent = Color3.new(1, 1, 1), 1, holder
                local sg = Instance.new("UIGradient")
                sg.Color, sg.Rotation, sg.Parent = ColorSequence.new(Color3.new(1, 1, 1), Color3.new(0, 0, 0)), 45, st
                slice(holder, origin, half, textScale or 1)
                holder.Parent = g
                if not pcall(function() g.Parent = CoreGui end) or not g.Parent then
                    g.Parent = LocalPlayer:WaitForChild("PlayerGui")
                end
                pieces[n] = { wave = math.abs(q[1] - 1) + math.abs(q[2] - 1), edge = st, part = p, gui = g, mid = real + Vector2.new(q[1] * half.X, q[2] * half.Y) + half / 2 }
            end

            local DUR, GAP = 1.5, 0.11
            local T, t = DUR + GAP * 2, 0
            Yqantg.FX3D.portal()
            repeat
                local px = 2 * DIST * math.tan(math.rad(cam.FieldOfView) / 2) / v.Y
                local base = surface and pose or cam.CFrame * CFrame.new(0, 0, -DIST)
                for n, pc in ipairs(pieces) do
                    local x = math.clamp((t - pc.wave * GAP) / DUR, 0, 1)
                    local e = x * x * x * (x * (x * 6 - 15) + 10)     -- smootherstep: no jerk at either end
                    local k = 1 - e
                    local home = Vector3.new((pc.mid.X - v.X / 2) * px, (v.Y / 2 - pc.mid.Y) * px, 0)
                    local off = Vector3.new((n - 1) % 3 - 1, 1 - math.floor((n - 1) / 3), 0)   -- outward from centre
                    local swirl = CFrame.Angles(0, 0, k * 1.2)        -- curved, spiralling path
                    local away = swirl:VectorToWorldSpace(off * 2.2 * k) + Vector3.new(0, 0, (pc.wave == 0 and -1.5 or 1.2) * k)
                    local grow = 0.35 + 0.65 * e
                    pc.gui.Enabled = x > 0
                    pc.edge.Transparency = e ^ 6                      -- seams melt as pieces lock
                    pc.part.Size = Vector3.new(half.X * px * grow, half.Y * px * grow, 0.05)
                    pc.part.CFrame = base * CFrame.new(home + away)
                        * CFrame.Angles(-off.Y * k * 0.9, off.X * k * 0.9, k * 0.5)
                end
                -- clamp the step so one slow frame cannot make the pieces jump
                t = t + math.min(RunService.RenderStepped:Wait(), 1 / 30)
            until t >= T or not (root and root.Visible)
        end)
        open = 1          -- already in place: skip the swing-in
        Yqantg.FX3D.impact()
        -- cross-fade: the real window melts in over the joined pieces
        if fade then pcall(fade, 0) end
        P.veil(false)
        if fade then
            local f = 0
            while f < 1 and root and root.Visible do
                f = math.min(f + math.min(RunService.RenderStepped:Wait(), 1 / 30) / 0.45, 1)
                pcall(fade, f * f * (3 - 2 * f))
            end
            pcall(fade, 1)        -- never leave the window see-through
        end
        for _, pc in ipairs(pieces) do pc.gui:Destroy(); pc.part:Destroy() end
        if not surface and folder then folder:Destroy(); folder = nil end
        if not ok then warn("[Yqantg] assemble: " .. tostring(err)) end
    end
    function P.destroy()
        pcall(function() RunService:UnbindFromRenderStep("Yqantg3D") end)
        if surface then surface:Destroy() end
        if folder then folder:Destroy() end
        surface, panel, folder, root = nil, nil, nil, nil
    end
end)()

----------------------------------------------------------------------
-- 3D effects show: real parts around the (2D) menu.  Off: Yqantg.Effects3D = false
----------------------------------------------------------------------
Yqantg.Effects3D = true
Yqantg.FX3D = {}
;(function()
    local E = Yqantg.FX3D
    local D = 5                                  -- studs from the camera
    local CYAN, BLUE, WHITE3 = Color3.fromRGB(235, 235, 235), Color3.fromRGB(18, 18, 20), Color3.fromRGB(255, 255, 255)
    local folder, root, tapConn
    local live, rings, gems, motes = {}, {}, {}, {}
    local shown, fade, nLive = false, 0, 0

    local function part(size, color, shape)
        local p = Instance.new("Part")
        p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
        p.Material, p.Color, p.Size = color.R > 0.4 and Enum.Material.Neon or Enum.Material.SmoothPlastic, color, size
        if shape then p.Shape = shape end
        p.Transparency = 1
        p.Parent = folder
        return p
    end

    -- screen pixel -> camera space, plus "studs per pixel" at that depth
    local function at(x, y, depth)
        local cam = workspace.CurrentCamera
        local v = cam.ViewportSize
        local px = 2 * depth * math.tan(math.rad(cam.FieldOfView) / 2) / v.Y
        return CFrame.new((x - v.X / 2) * px, (v.Y / 2 - y) * px, -depth), px
    end

    -- short-lived effect: update(part, progress 0..1, camera cframe)
    local function spawnFx(size, color, life, update, delay, shape)
        if not folder or nLive >= 140 then return end
        nLive = nLive + 1
        live[{ p = part(size, color, shape), t = -(delay or 0), life = life, update = update }] = true
    end

    local function ringFx(x, y, r0, r1, life, color, delay)
        for i = 1, 24 do
            local a = i / 24 * math.pi * 2
            spawnFx(Vector3.one * 0.05, WHITE3:Lerp(Color3.new(0, 0, 0), 0.5 - 0.5 * math.cos(a)), life, function(p, k, cf)
                local c, px = at(x, y, D)
                local r = (r0 + (r1 - r0) * (1 - (1 - k) ^ 3)) * px
                p.Size = Vector3.new(math.max(r * 0.2, 0.02), 0.025 * (1 - k) + 0.004, 0.02)
                p.CFrame = cf * c * CFrame.new(math.cos(a) * r, math.sin(a) * r, 0) * CFrame.Angles(0, 0, a + math.pi / 2)
                p.Transparency = k * k
            end, delay)
        end
    end

    local function shards(x, y, count, reach, life, size)
        for i = 1, count do
            local a, v, spin = math.random() * math.pi * 2, 0.35 + math.random() * 0.65, math.random() * 10
            spawnFx(Vector3.one * 0.05, i % 3 == 0 and WHITE3 or (i % 2 == 0 and CYAN or BLUE), life, function(p, k, cf)
                local c, px = at(x, y, D)
                local r = reach * v * (1 - (1 - k) ^ 2) * px
                p.Size = Vector3.new(size, size * 2.6, size * 0.4) * px * (1 - k)
                p.CFrame = cf * c * CFrame.new(math.cos(a) * r, math.sin(a) * r - k * k * reach * 0.4 * px, math.sin(spin) * k)
                    * CFrame.Angles(spin * k, spin * k * 0.7, a)
                p.Transparency = k
            end)
        end
    end

    local function middle()
        local v = workspace.CurrentCamera.ViewportSize
        return v.X / 2, v.Y / 2
    end

    -- summoning gate: rings closing in + pillars of light, while the 4 pieces fly
    function E.portal()
        if Yqantg.Effects3D == false or not folder then return end
        local x, y = middle()
        local h = workspace.CurrentCamera.ViewportSize.Y
        for n = 0, 3 do ringFx(x, y, h * 0.75, h * 0.08, 1.2, n % 2 == 0 and CYAN or BLUE, n * 0.3) end
        for i = 1, 14 do
            local ox = (math.random() - 0.5) * h * 1.7
            spawnFx(Vector3.one * 0.05, i % 2 == 0 and CYAN or BLUE, 1.1, function(p, k, cf)
                local c, px = at(x + ox, y + h * 0.6 - k * h * 1.2, D)
                p.Size = Vector3.new(4, h * 0.3 * math.sin(k * math.pi) + 1, 2) * px
                p.CFrame = cf * c
                p.Transparency = 0.25 + k * 0.75
            end, math.random() * 1.1)
        end
    end

    function E.impact()
        if Yqantg.Effects3D == false or not folder then return end
        local x, y = middle()
        local h = workspace.CurrentCamera.ViewportSize.Y
        for n = 0, 2 do ringFx(x, y, h * 0.2, h * (0.9 + n * 0.15), 0.8, n == 0 and WHITE3 or CYAN, n * 0.1) end
        shards(x, y, 42, h, 1.1, 9)
    end

    -- three random ways to fold into the mini avatar
    local function fold(x, y)
        local v = workspace.CurrentCamera.ViewportSize
        local tx, ty, kind = 40, v.Y / 2, math.random(3)
        for i = 1, 40 do
            local ox, oy = (math.random() - 0.5) * v.X * 0.5, (math.random() - 0.5) * v.Y * 0.7
            spawnFx(Vector3.one * 0.05, i % 3 == 0 and BLUE or WHITE3, 0.75, function(p, k, cf)
                local q = k * k
                local sx, sy = x + ox + (tx - x - ox) * q, y + oy + (ty - y - oy) * q
                if kind == 1 then              -- vortex
                    sx, sy = sx + math.cos(k * 9 + i) * (1 - k) * 130, sy + math.sin(k * 9 + i) * (1 - k) * 130
                elseif kind == 2 then          -- arc
                    sy = sy - math.sin(k * math.pi) * (90 + i * 5)
                else                           -- glitch streaks
                    sy = y + oy + (ty - y - oy) * math.clamp(k * 2 - 1, 0, 1)
                end
                local c, px = at(sx, sy, D)
                p.Size = Vector3.new(kind == 3 and 60 * (1 - k) + 6 or 11, kind == 3 and 3 or 11, 3) * px
                p.CFrame = cf * c * CFrame.Angles(0, 0, kind == 3 and 0 or k * 8 + i)
                p.Transparency = k ^ 4
            end, i * 0.006)
        end
        ringFx(tx, ty, 120, 10, 0.5, WHITE3, 0.6)
    end

    local function step(dt)
        local cam = workspace.CurrentCamera
        if not cam or not folder then return end
        local cf, t = cam.CFrame, os.clock()
        for f in pairs(live) do
            f.t = f.t + dt
            if f.t >= f.life then
                f.p:Destroy(); live[f] = nil; nLive = nLive - 1
            elseif f.t >= 0 then
                f.update(f.p, f.t / f.life, cf)
            end
        end

        local on = Yqantg.Effects3D ~= false and root ~= nil and root.Parent ~= nil
            and root.Visible and not Yqantg.P3D.isVeiled()
        if on ~= shown then
            shown = on
            local x, y = middle()
            local h = cam.ViewportSize.Y
            if on then ringFx(x, y, h * 0.1, h * 0.8, 0.6, CYAN) elseif not Yqantg.P3D.isVeiled() then fold(x, y) end
        end
        fade = math.clamp(fade + (on and dt * 2 or -dt * 4), 0, 1)
        local see = 1 - fade
        if fade == 0 then
            for _, list in ipairs({ rings, gems, motes }) do
                for _, o in ipairs(list) do o.p.Transparency = 1 end
            end
            return
        end
        local a, sz = root.AbsolutePosition, root.AbsoluteSize
        local mid = a + sz / 2
        local c, px = at(mid.X, mid.Y, D + 0.8)
        local rx, ry = sz.X * px / 2, sz.Y * px / 2
        -- two gyroscope rings orbiting the window
        for _, o in ipairs(rings) do
            local ang = o.a + t * o.speed
            local tilt = CFrame.Angles(math.sin(t * 0.5) * 0.25 * o.dir, math.cos(t * 0.4) * 0.35 * o.dir, 0)
            o.p.Size = Vector3.new(rx * 0.09, 0.018, 0.018)
            o.p.CFrame = cf * c * tilt * CFrame.new(math.cos(ang) * rx * o.r, math.sin(ang) * ry * o.r * 1.1, 0)
                * CFrame.Angles(0, 0, math.atan2(math.cos(ang) * ry, -math.sin(ang) * rx))
            o.p.Transparency = see + fade * (0.15 + 0.6 * (0.5 + 0.5 * math.sin(ang * 3 + t * 3)))
        end
        for i, o in ipairs(gems) do
            local side = i % 2 == 0 and 1 or -1
            local row = math.floor((i - 1) / 2) - 1.5
            local s = (10 + i % 3 * 4) * px
            o.p.Size = Vector3.new(s, s, s)
            o.p.CFrame = cf * c * CFrame.new(side * (rx + 28 * px + math.sin(t + i) * 8 * px), row * ry * 0.55 + math.sin(t * 1.7 + i) * 10 * px, 0.4)
                * CFrame.Angles(t + i, t * 1.3, math.pi / 4)
            o.p.Transparency = see + fade * 0.2
        end
        for i, o in ipairs(motes) do
            local k = (t * o.speed + i / #motes) % 1
            o.p.Size = Vector3.one * (3 + i % 4) * px
            o.p.CFrame = cf * c * CFrame.new(o.x * rx * 1.5, (k * 2.6 - 1.3) * ry, math.sin(t + i) * 0.3)
            o.p.Transparency = see + fade * (1 - math.sin(k * math.pi) * 0.85)
        end
    end

    function E.start(window)
        root = window
        if folder then return end
        folder = Instance.new("Folder")
        folder.Name = "YqantgFX3D"
        folder.Parent = workspace
        for n, dir in ipairs({ 1, -1 }) do
            for i = 1, 28 do
                rings[#rings + 1] = { p = part(Vector3.one * 0.05, WHITE3:Lerp(Color3.new(0, 0, 0), 0.5 - 0.5 * math.cos(i / 28 * math.pi * 2 + n * math.pi))),
                    a = i / 28 * math.pi * 2, speed = 0.45 * dir, dir = dir, r = 1.12 + n * 0.1 }
            end
        end
        for i = 1, 8 do gems[i] = { p = part(Vector3.one * 0.1, i % 3 == 0 and WHITE3 or CYAN) } end
        for i = 1, 20 do
            motes[i] = { p = part(Vector3.one * 0.05, CYAN, Enum.PartType.Ball), x = math.random() * 2 - 1, speed = 0.08 + math.random() * 0.14 }
        end
        -- every tap throws a small 3D burst
        tapConn = UserInputService.InputBegan:Connect(function(i)
            if not shown then return end
            if i.UserInputType ~= Enum.UserInputType.Touch and i.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
            local inset = game:GetService("GuiService"):GetGuiInset()
            local x, y = i.Position.X + inset.X, i.Position.Y + inset.Y
            ringFx(x, y, 6, 46, 0.4, CYAN)
            shards(x, y, 7, 80, 0.5, 6)
        end)
        RunService:BindToRenderStep("YqantgFX3D", Enum.RenderPriority.Camera.Value + 2, step)
    end

    function E.stop()
        pcall(function() RunService:UnbindFromRenderStep("YqantgFX3D") end)
        if tapConn then tapConn:Disconnect(); tapConn = nil end
        if folder then folder:Destroy(); folder = nil end
        table.clear(live); table.clear(rings); table.clear(gems); table.clear(motes)
        root, shown, fade, nLive = nil, false, 0, 0
    end
end)()

----------------------------------------------------------------------
-- HEX HUD skin (violet hexagonal HUD).  Off: set Yqantg.Hex = false before CreateWindow
----------------------------------------------------------------------
Yqantg.Hex = false
Yqantg.Themes["Hex HUD"] = th(C(168, 112, 255), C(0, 224, 255), C(214, 170, 255), C(20, 4, 48), C(108, 52, 210), C(24, 12, 54),
    C(9, 6, 20), C(14, 9, 30), C(21, 14, 44), C(34, 23, 68), C(128, 92, 230), C(246, 242, 255), C(170, 160, 210))
table.insert(Yqantg.ThemeOrder, 1, "Hex HUD")
Yqantg.HexUI = {}
;(function()
    local H = Yqantg.HexUI

    -- convex polygon: pts = { {xFraction, xPixels, yFraction}, ... } clockwise, drawn for a w x h pixel box
    function H.poly(parent, w, h, pts, o)
        o = o or {}
        local holder = create("Frame", { Name = "Poly", BackgroundTransparency = 1, Size = o.size or UDim2.fromOffset(w, h),
            Position = o.pos or UDim2.new(), ZIndex = o.z or 0, Parent = parent })
        local function draw()
            holder:ClearAllChildren()
            local P = {}
            for i, q in ipairs(pts) do P[i] = Vector2.new(q[1] * w + q[2], q[3] * h) end
            local fill, line = resolve(o.fill or "Element"), resolve(o.line or "Stroke")
            local rows = math.max(1, math.floor(h / 2))
            for r = 0, rows - 1 do
                local y, lo, hi = (r + 0.5) * h / rows, math.huge, -math.huge
                for i = 1, #P do
                    local a, b = P[i], P[i % #P + 1]
                    if a.Y ~= b.Y and y >= math.min(a.Y, b.Y) and y <= math.max(a.Y, b.Y) then
                        local x = a.X + (b.X - a.X) * (y - a.Y) / (b.Y - a.Y)
                        lo, hi = math.min(lo, x), math.max(hi, x)
                    end
                end
                if hi > lo and o.fill ~= false then
                    create("Frame", { Position = UDim2.fromOffset(lo, r * h / rows), Size = UDim2.fromOffset(hi - lo, math.ceil(h / rows)),
                        BackgroundColor3 = fill, BackgroundTransparency = o.fade or 0, BorderSizePixel = 0, ZIndex = o.z or 0, Parent = holder })
                end
            end
            for i = 1, #P do
                local a, b = P[i], P[i % #P + 1]
                local d, mid = b - a, (a + b) / 2
                create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromOffset(mid.X, mid.Y),
                    Size = UDim2.fromOffset(d.Magnitude + 1, o.thick or 1.4), Rotation = math.deg(math.atan2(d.Y, d.X)),
                    BackgroundColor3 = line, BorderSizePixel = 0, ZIndex = (o.z or 0), Parent = holder })
            end
        end
        draw()
        onTheme(draw)
        return holder, function(nw) w = nw; draw() end
    end

    function H.line(parent, x0, y0, x1, y1, thick, z)
        local d = Vector2.new(x1 - x0, y1 - y0)
        local f = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromOffset((x0 + x1) / 2, (y0 + y1) / 2),
            Size = UDim2.fromOffset(d.Magnitude + 1, thick), Rotation = math.deg(math.atan2(d.Y, d.X)),
            BorderSizePixel = 0, ZIndex = z or 1, Parent = parent })
        bind(f, "BackgroundColor3", "Accent")
        return f
    end

    local HEXA = { { 0, 12, 0 }, { 1, -12, 0 }, { 1, 0, .5 }, { 1, -12, 1 }, { 0, 12, 1 }, { 0, 0, .5 } }
    local AVA = { { .25, 0, 0 }, { .75, 0, 0 }, { 1, 0, .5 }, { .75, 0, 1 }, { .25, 0, 1 }, { 0, 0, .5 } }

    local function headshot(parent, x, y, size, z)
        local a = create("ImageLabel", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(size, size), BorderSizePixel = 0, ZIndex = z or 2,
            Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150", Parent = parent })
        bind(a, "BackgroundColor3", "Panel")
        create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = a })
        return a
    end
    local function label(parent, str, size, x, y, w, key, font, z)
        local l = text(parent, str, size, key or "Text", font or Enum.Font.GothamBold)
        l.Position = UDim2.fromOffset(x, y); l.Size = UDim2.fromOffset(w, size + 4); l.ZIndex = z or 3
        l.TextTruncate = Enum.TextTruncate.AtEnd
        return l
    end

    -- header: hex avatar + title plate, ringed gear in the middle, stats plate on the right
    function H.header(top, root, avatar, title, subtitle, dot, gearBtn)
        top.BackgroundTransparency = 1
        for _, c in ipairs(top:GetChildren()) do if c:IsA("UIGradient") then c:Destroy() end end
        local half = function() return root.Size.X.Offset / 2 end
        local _, left = H.poly(top, half() - 66, 54, { { 0, 0, 0 }, { 1, 0, 0 }, { 1, -22, .5 }, { 1, 0, 1 }, { 0, 0, 1 } },
            { pos = UDim2.fromOffset(32, 9), fade = .4 })
        local right, redrawR = H.poly(top, half() - 86, 54, { { 0, 0, 0 }, { 1, -22, 0 }, { 1, 0, .5 }, { 1, -22, 1 }, { 0, 0, 1 }, { 0, 22, .5 } },
            { pos = UDim2.new(.5, 36, 0, 9), fade = .4 })
        root:GetPropertyChangedSignal("Size"):Connect(function() left(half() - 66); redrawR(half() - 86) end)
        H.poly(top, 66, 60, AVA, { pos = UDim2.fromOffset(12, 6), line = "Accent", fill = "Panel", thick = 3, z = 1 })
        avatar.Position, avatar.Size, avatar.ZIndex = UDim2.fromOffset(21, 12), UDim2.fromOffset(48, 48), 2
        avatar:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
        title.Position, title.Size, title.ZIndex = UDim2.fromOffset(88, 17), UDim2.new(.5, -130, 0, 22), 3
        subtitle.Position, subtitle.Size, subtitle.ZIndex = UDim2.fromOffset(100, 41), UDim2.new(.5, -142, 0, 14), 3
        dot.Position, dot.ZIndex = UDim2.fromOffset(89, 45), 3
        label(top, "ID: " .. LocalPlayer.UserId, 10, 0, 16, 96, "SubText", Enum.Font.Gotham).Position = UDim2.new(.5, 72, 0, 16)
        label(top, LocalPlayer.AccountAge .. " days", 17, 0, 32, 96).Position = UDim2.new(.5, 72, 0, 32)
        label(top, "Players:", 10, 0, 16, 60, "SubText", Enum.Font.Gotham).Position = UDim2.new(.5, 182, 0, 16)
        local n = label(top, "", 17, 0, 32, 60)
        n.Position = UDim2.new(.5, 182, 0, 32)
        local function upd() n.Text = #Players:GetPlayers() .. "/" .. Players.MaxPlayers end
        upd()
        connect(Players.PlayerAdded, upd)
        connect(Players.PlayerRemoving, function() task.defer(upd) end)
        gearBtn.ZIndex = 4
        for i, d in ipairs({ { 46, 2, 60 }, { 60, 3, -40 }, { 70, 1, 25 } }) do
            local ring = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5),
                Size = UDim2.fromOffset(d[1], d[1]), BackgroundTransparency = 1, ZIndex = 3, Parent = top })
            create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
            local st = create("UIStroke", { Thickness = d[2], Color = WHITE, Parent = ring })
            bind(st, "Color", i == 2 and "Glow1" or "Accent")
            local g = create("UIGradient", { Parent = st, Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(.35, 0), NumberSequenceKeypoint.new(.5, 1),
                NumberSequenceKeypoint.new(.65, 0), NumberSequenceKeypoint.new(1, .7) }) })
            animate(ring, function(t) g.Rotation = (t * d[3]) % 360 end)
        end
    end

    -- big side brackets + faint grid behind everything
    function H.frame(main, top)
        for x = 34, 1100, 44 do
            local f = create("Frame", { Position = UDim2.fromOffset(x, 0), Size = UDim2.new(0, 1, 1, 0), BorderSizePixel = 0, BackgroundTransparency = .82, ZIndex = 0, Parent = main })
            bind(f, "BackgroundColor3", "Stroke")
        end
        for y = 30, 760, 44 do
            local f = create("Frame", { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, BackgroundTransparency = .82, ZIndex = 0, Parent = main })
            bind(f, "BackgroundColor3", "Stroke")
        end
        for _, sx in ipairs({ 0, 1 }) do
            local box = create("Frame", { AnchorPoint = Vector2.new(sx, .5), Position = UDim2.new(sx, sx == 0 and 3 or -3, .5, top / 2),
                Size = UDim2.fromOffset(12, 260), BackgroundTransparency = 1, Active = false, ZIndex = 5, Parent = main })
            local function X(v) return sx == 0 and v or 12 - v end
            H.line(box, X(12), 0, X(6), 14, 3); H.line(box, X(6), 14, X(6), 100, 3)
            H.line(box, X(9), 108, X(1), 130, 4); H.line(box, X(1), 130, X(9), 152, 4)
            H.line(box, X(6), 160, X(6), 246, 3); H.line(box, X(6), 246, X(12), 260, 3)
        end
    end

    local function tabIcon(parent, name)
        local n = name:lower()
        local box = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 15, .5, 0), Size = UDim2.fromOffset(16, 16),
            BackgroundTransparency = 1, ZIndex = 3, Parent = parent })
        local function dot(x, y, w, h, r)
            local f = create("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BorderSizePixel = 0, ZIndex = 3, Parent = box })
            bind(f, "BackgroundColor3", "Text")
            if r then create("UICorner", { CornerRadius = UDim.new(0, r), Parent = f }) end
        end
        local function glyph(str, size)
            local l = text(box, str, size, "Text", Enum.Font.GothamBold)
            l.Size = UDim2.fromScale(1, 1); l.TextXAlignment = Enum.TextXAlignment.Center; l.ZIndex = 3
            return l
        end
        if n == "info" then
            local l = glyph("i", 11)
            create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = l })
            local st = create("UIStroke", { Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = l })
            bind(st, "Color", "Text")
        elseif n == "main" or n == "home" then
            H.line(box, 1, 8, 8, 1, 2.5, 3); H.line(box, 8, 1, 15, 8, 2.5, 3); dot(3, 8, 10, 7)
        elseif n == "more" then
            for i = 0, 2 do dot(1 + i * 5, 7, 3, 3, 2) end
        elseif n == "dev" then
            glyph("</>", 10)
        elseif n == "premium" then
            H.poly(box, 14, 16, { { 0, 0, 0 }, { 1, 0, 0 }, { 1, 0, .6 }, { .5, 0, 1 }, { 0, 0, .6 } }, { pos = UDim2.fromOffset(1, 0), fill = "Text", line = "Text", z = 3 })
        elseif n:find("config") or n:find("setting") then
            for i = 0, 3 do H.line(box, 8 - 7 * math.cos(i * math.pi / 4), 8 - 7 * math.sin(i * math.pi / 4), 8 + 7 * math.cos(i * math.pi / 4), 8 + 7 * math.sin(i * math.pi / 4), 2.5, 3) end
            dot(4, 4, 8, 8, 8)
        elseif n == "console" then
            local l = glyph(">_", 9)
            local st = create("UIStroke", { Thickness = 1.2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = l })
            bind(st, "Color", "Text")
        else
            dot(5, 5, 6, 6, 1)
        end
    end

    -- hexagonal tab button; returns a function that lights it up
    function H.tab(button, name, width)
        local off = H.poly(button, width, 32, HEXA, { z = 1, fade = .4 })
        local on = H.poly(button, width, 32, HEXA, { fill = "Btn1", line = "Glow1", thick = 2.4, z = 1 })
        on.Visible = false
        tabIcon(button, name)
        return function(state) on.Visible, off.Visible = state, not state end
    end

    -- Info tab, laid out on a 520 x 262 board and scaled to the page width
    function H.info(sec)
        markInfo(sec)
        local body = sec.Body
        local holder = create("Frame", { Size = UDim2.new(1, 0, 0, 262), BackgroundTransparency = 1, Parent = body })
        local board = create("Frame", { Size = UDim2.fromOffset(520, 262), BackgroundTransparency = 1, Parent = holder })
        local sc = create("UIScale", { Parent = board })
        local function fit()
            local w = holder.AbsoluteSize.X
            local own = Yqantg.HexUI.scale and Yqantg.HexUI.scale.Scale or 1
            if w <= 1 or own <= 0.05 then return end
            sc.Scale = math.clamp(w / own / 520, 0.5, 1.5)
            holder.Size = UDim2.new(1, 0, 0, 262 * sc.Scale)
        end
        holder:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
        task.delay(0.2, fit); task.delay(1.2, fit)

        local function card(x, y, w, h, pts, accent)
            local f = create("Frame", { Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, h), BackgroundTransparency = 1, Parent = board })
            H.poly(f, w, h, pts, { z = 1, fade = .3 })
            if accent then       -- glowing slanted edges on both ends
                H.line(f, 24, 0, 0, h, 4, 2); H.line(f, 0, h, 34, h, 3, 2)
                H.line(f, w - 30, 0, w, 0, 3, 2); H.line(f, w, 0, w - 8, h * .3, 4, 2)
                H.line(f, w - 14, h * .65, w - 24, h, 4, 2)
            end
            return f
        end
        local SLANT = { { 0, 24, 0 }, { 1, 0, 0 }, { 1, -24, 1 }, { 0, 0, 1 } }

        local me = card(14, 4, 312, 74, SLANT, true)
        headshot(me, 36, 11, 52, 3)
        label(me, "WELCOME BACK", 9, 100, 12, 180, "SubText")
        label(me, LocalPlayer.DisplayName, 16, 100, 27, 180)
        label(me, "@" .. LocalPlayer.Name, 11, 100, 49, 180, "SubText", Enum.Font.Gotham)

        local own = card(334, 4, 184, 74, { { 0, 20, 0 }, { 1, -22, 0 }, { 1, 0, .5 }, { 1, -22, 1 }, { 0, 0, 1 } })
        local badge = create("Frame", { Position = UDim2.fromOffset(20, 22), Size = UDim2.fromOffset(30, 30), BorderSizePixel = 0, ZIndex = 3, Parent = own })
        bind(badge, "BackgroundColor3", "Accent")
        create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = badge })
        drawIcon(badge, "check", { size = 15, color = WHITE, z = 4, thick = 3 })
        label(own, "UI LIBRARY OWNER", 9, 58, 12, 108, "SubText")
        label(own, "Verified", 16, 58, 27, 100)
        label(own, "Official owner", 11, 58, 49, 100, "SubText", Enum.Font.Gotham)

        local function social(y, x, kind, name, sub, link)
            local f = card(x, y, 316, 78, SLANT, true)
            local tile = create("Frame", { Position = UDim2.fromOffset(36, 15), Size = UDim2.fromOffset(48, 48), BorderSizePixel = 0, ZIndex = 3, Parent = f })
            bind(tile, "BackgroundColor3", "Btn1")
            create("UICorner", { CornerRadius = UDim.new(0, 12), Parent = tile })
            if kind == "YOUTUBE" then
                H.poly(tile, 16, 20, { { 0, 0, 0 }, { 1, 0, .5 }, { 0, 0, 1 } }, { pos = UDim2.fromOffset(18, 14), fill = "Text", line = "Text", z = 4 })
            else
                H.poly(tile, 28, 24, { { 0, 0, 0 }, { 1, 0, 0 }, { 1, 0, .7 }, { .4, 0, .7 }, { .1, 0, 1 }, { .15, 0, .7 }, { 0, 0, .7 } },
                    { pos = UDim2.fromOffset(10, 13), fill = "Text", line = "Text", z = 4 })
            end
            label(f, kind, 9, 98, 12, 180, "SubText")
            label(f, name, 16, 98, 28, 184)
            local s2 = label(f, sub, 11, 98, 52, 184, "SubText", Enum.Font.Gotham)
            local hit = create("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 6, Parent = f })
            hit.MouseButton1Click:Connect(function()
                Yqantg:_sfx("Click")
                local copied = Compat.copy(link)
                s2.Text = copied and "Link copied!" or link
                if not copied then Yqantg:Notify({ Title = "Clipboard not supported", Content = link, Type = "Warning", Duration = 6 }) end
                task.delay(1.8, function() s2.Text = sub end)
            end)
        end
        social(88, 6, "YOUTUBE", "@yqantg", "Tap to copy the channel link", "https://youtube.com/@yqantg")
        social(176, -6, "DISCORD", "Yqantg Community", "Tap to copy the invite", "https://discord.gg/yurKERvexU")

        -- hologram pad + your avatar
        local function disc(cx, cy, rx, ry, fill, line, fade, z)
            local pts = {}
            for i = 0, 23 do
                local a = i / 24 * math.pi * 2
                pts[#pts + 1] = { .5 + math.cos(a) * .5, 0, .5 + math.sin(a) * .5 }
            end
            H.poly(board, rx * 2, ry * 2, pts, { pos = UDim2.fromOffset(cx - rx, cy - ry), fill = fill, line = line, fade = fade, z = z, thick = 2 })
        end
        disc(420, 236, 92, 24, "Element", "Stroke", 0, 1)
        disc(420, 229, 74, 18, "Btn1", "Glow1", 0, 2)
        disc(420, 227, 46, 11, "Accent", "Glow1", .35, 3)
        H.line(board, 364, 118, 384, 222, 1, 2); H.line(board, 476, 118, 456, 222, 1, 2)
        for i = 0, 3 do
            H.line(board, 336, 110 + i * 9, 362 - i * 4, 110 + i * 9, 2, 2)
            H.line(board, 478 + i * 4, 110 + i * 9, 506, 110 + i * 9, 2, 2)
        end
        local view = create("ViewportFrame", { Position = UDim2.fromOffset(350, 84), Size = UDim2.fromOffset(140, 150), BackgroundTransparency = 1,
            Ambient = Color3.fromRGB(150, 150, 158), LightColor = WHITE, LightDirection = Vector3.new(-.4, -.6, -.7), ZIndex = 4, Active = true, Parent = board })
        local cam = create("Camera", { FieldOfView = 30, Parent = view })
        view.CurrentCamera = cam

        -- drag to rotate (mouse / finger)
        local ang, dragging, lastX = 0, false, 0
        local function isDrag(i, kind)
            return i.UserInputType == kind or i.UserInputType == Enum.UserInputType.Touch
        end
        view.InputBegan:Connect(function(i)
            if isDrag(i, Enum.UserInputType.MouseButton1) then dragging, lastX = true, i.Position.X end
        end)
        connect(UserInputService.InputChanged, function(i)
            if dragging and isDrag(i, Enum.UserInputType.MouseMovement) then
                ang = ang + math.rad(i.Position.X - lastX) * 0.9
                lastX = i.Position.X
            end
        end)
        connect(UserInputService.InputEnded, function(i)
            if isDrag(i, Enum.UserInputType.MouseButton1) then dragging = false end
        end)

        task.spawn(function()
            local t0 = os.clock()
            while not LocalPlayer.Character and os.clock() - t0 < 5 do task.wait(.2) end
            task.wait(1)
            local ok, model = pcall(function()
                local ch = LocalPlayer.Character
                local old = ch.Archivable
                ch.Archivable = true
                local c = ch:Clone()
                ch.Archivable = old
                return c
            end)
            if not ok or not model then return end
            for _, d in ipairs(model:GetDescendants()) do
                if d:IsA("BaseScript") or d:IsA("Sound") then d:Destroy()
                elseif d:IsA("BasePart") then d.Anchored = true end
            end
            model.Parent = view
            local cf, size = model:GetBoundingBox()
            local dist = size.Y / 2 / math.tan(math.rad(15)) * 1.1 + size.Z
            local face = model:GetPivot().LookVector
            face = Vector3.new(face.X, 0, face.Z).Unit
            local center = cf.Position
            cam.CFrame = CFrame.lookAt(center + face * dist, center)
            -- own loop: animate() drops anything outside self._gui (the 3D panel is a SurfaceGui)
            connect(RunService.Heartbeat, function(dt)
                if not view.Parent then return end
                if not dragging then ang = ang + math.rad(40) * dt end   -- full 360 spin
                local dir = CFrame.Angles(0, -ang, 0):VectorToWorldSpace(face)
                cam.CFrame = CFrame.lookAt(center + dir * dist, center)   -- camera orbits the full circle
            end)
            print("[Yqantg] avatar 360 v3")
        end)
    end
end)()

-- WHEEL SKIN: half wheel on the right edge replaces the sidebar. Off: Yqantg.Wheel = false
Yqantg.Wheel = true
function Yqantg._wheelSkin(Window, gui, Root, Main, top, side, content)
    local R, STEP, WHITE = 138, 34, Color3.new(1, 1, 1)
    local VIOLET, CYAN, DARK = Color3.fromRGB(168, 112, 255), Color3.fromRGB(0, 224, 255), Color3.fromRGB(14, 9, 30)
    local function new(class, props)
        local o = Instance.new(class)
        for k, v in pairs(props) do if k ~= "Parent" then o[k] = v end end
        o.Parent = props.Parent
        return o
    end
    local function round(o) new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = o }) end
    local function neon(o, thick)
        local st = new("UIStroke", { Color = WHITE, Thickness = thick, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = o })
        return st, new("UIGradient", { Color = ColorSequence.new(VIOLET, CYAN), Rotation = 45, Parent = st })
    end
    local function disc(parent, size, alpha, z)
        local f = new("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(size, size),
            BackgroundColor3 = DARK, BackgroundTransparency = alpha, ZIndex = z, Parent = parent })
        round(f)
        return f
    end

    local hub = new("Frame", { Name = "Wheel", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(1, .5),
        Size = UDim2.fromOffset(R * 2, R * 2), BackgroundTransparency = 1, Active = true, ZIndex = 20, Parent = gui })
    local fit = new("UIScale", { Parent = hub })
    local _, spinOuter = neon(disc(hub, R * 2 + 16, 1, 20), 1.5)
    local _, spinMain = neon(disc(hub, R * 2, .12, 21), 3)
    neon(disc(hub, R * 2 - 112, .35, 22), 1.5)
    for i = 0, 35 do
        local a = math.rad(i * 10)
        local d = new("Frame", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(3, 3), BorderSizePixel = 0, ZIndex = 23,
            Position = UDim2.new(.5, math.cos(a) * (R - 7), .5, math.sin(a) * (R - 7)), BackgroundColor3 = CYAN, BackgroundTransparency = .5, Parent = hub })
        round(d)
    end
    local title = new("TextLabel", { AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(.5, -4, .5, 0), Size = UDim2.fromOffset(72, 40),
        BackgroundTransparency = 1, TextColor3 = WHITE, Font = Enum.Font.GothamBlack, TextSize = 13, TextWrapped = true, ZIndex = 24, Parent = hub })

    local nodes, offset, shown, drag = {}, 0, nil, nil
    local function isPress(i) return i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch end
    local function begin(i)
        if isPress(i) then drag = { input = i, y = i.Position.Y, from = offset, moved = false } end
    end
    local lastMoved = false
    local function addNode(n, tab)
        local b = new("TextButton", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(46, 46), BackgroundColor3 = DARK,
            AutoButtonColor = false, Text = tab.Name, TextColor3 = WHITE, TextSize = 10, TextWrapped = true, Font = Enum.Font.GothamBold, ZIndex = 25, Parent = hub })
        round(b)
        local st = neon(b, 1.5)
        b.InputBegan:Connect(begin)
        b.Activated:Connect(function()
            if lastMoved then return end
            if tab.Locked then
                Yqantg:Notify({ Title = "Access Denied", Content = "This tab is locked.", Type = "Error" })
            else
                Window:SelectTab(tab)
            end
        end)
        nodes[n] = { b = b, st = st, tab = tab }
    end
    hub.InputBegan:Connect(begin)
    local c1 = UserInputService.InputChanged:Connect(function(i)
        if not drag then return end
        if i == drag.input or i.UserInputType == Enum.UserInputType.MouseMovement then
            local dy = i.Position.Y - drag.y
            if math.abs(dy) > 8 then drag.moved = true end
            if drag.moved then offset = math.clamp(drag.from - dy * .5, -math.max(#nodes - 1, 0) * STEP, 0) end
        end
    end)
    local c2 = UserInputService.InputEnded:Connect(function(i)
        if drag and (i == drag.input or i.UserInputType == Enum.UserInputType.MouseButton1) then
            lastMoved = drag.moved
            drag = nil
            if lastMoved then offset = math.floor(offset / STEP + .5) * STEP end
            task.delay(.1, function() lastMoved = false end)
        end
    end)

    Root.Position = UDim2.new(.5, -80, .5, 0)
    local function inRows(o)
        return o:FindFirstAncestorWhichIsA("ScrollingFrame") ~= nil
    end
    local lastStrip, lastTheme = 0, nil
    local function stripBox()
        local w, h = Root.AbsoluteSize.X, Root.AbsoluteSize.Y
        if w < 10 then return end
        for _, o in ipairs(Root:GetDescendants()) do
            if o:IsA("GuiObject") and not inRows(o) and o.AbsoluteSize.X >= w * 0.9 and o.AbsoluteSize.Y >= h * 0.7 then
                o.BackgroundTransparency = 1
                if o:IsA("ImageLabel") then o.ImageTransparency = 1 end
                local st = o:FindFirstChildOfClass("UIStroke")
                if st then st.Enabled = false end
            end
        end
    end
    local function paint()
        local th = Yqantg.Themes[Yqantg.CurrentTheme]
        VIOLET = th.Accent:Lerp(DARK, 0.2)
        for _, g in ipairs(hub:GetDescendants()) do
            if g:IsA("UIGradient") then g.Color = ColorSequence.new(th.Accent, th.Accent2) end
        end
        shown = nil
    end
    local conn
    conn = RunService.RenderStepped:Connect(function()
        if not Root.Parent then
            conn:Disconnect(); c1:Disconnect(); c2:Disconnect(); hub:Destroy()
            return
        end
        -- strip the window box: only the title bar and the rows stay floating
        side.Visible = false
        content.Position, content.Size = UDim2.fromOffset(6, 2), UDim2.new(1, -12, 1, -8)
        content.BackgroundTransparency, Main.BackgroundTransparency, top.BackgroundTransparency = 1, 1, 1
        for _, holder in ipairs({ content, Main }) do
            local st = holder:FindFirstChildOfClass("UIStroke")
            if st then st.Enabled = false end
        end

        hub.Visible = Root.Visible and not Window.Minimized
        if not hub.Visible then return end
        if os.clock() - lastStrip > 0.25 then lastStrip = os.clock(); stripBox() end
        fit.Scale = math.min(1, gui.AbsoluteSize.Y / 380)
        for n, tab in ipairs(Window.Tabs) do
            if not nodes[n] then addNode(n, tab) end
        end
        if Yqantg.CurrentTheme ~= lastTheme then lastTheme = Yqantg.CurrentTheme; paint() end
        if Window.ActiveTab ~= shown then
            shown = Window.ActiveTab
            for n, node in ipairs(nodes) do
                local on = node.tab == shown
                if on then offset = -(n - 1) * STEP; title.Text = node.tab.Name end
                node.b.BackgroundColor3 = on and VIOLET or DARK
                node.st.Thickness = on and 3.5 or 1.5
                tween(node.b, .25, { Size = UDim2.fromOffset(on and 60 or 46, on and 60 or 46) })
            end
        end
        for n, node in ipairs(nodes) do
            local deg = 180 + (n - 1) * STEP + offset
            local a = math.rad(deg)
            node.b.Position = UDim2.new(.5, math.cos(a) * (R - 31), .5, math.sin(a) * (R - 31))
            node.b.Visible = math.abs(deg - 180) <= 80
        end
        local t = os.clock() * 40
        spinMain.Rotation, spinOuter.Rotation = t % 360, -t % 360
    end)
end

function Yqantg:CreateWindow(cfg)
    cfg = cfg or {}
    local gui = Yqantg.P3D.attach(self:_ensureGui())
    local Window = { Tabs = {}, Visible = true, Minimized = false, ActiveTab = nil }
    table.insert(self.Windows, Window)
    self._islandKilled = false
    self._hold = true      -- everything built before the entrance plays stays hidden (see Ent in this function)
    local function vgate() return Window.Visible and not Window._busy end

    local fs = cfg.Size or (Yqantg.Wheel and UDim2.fromOffset(440, 320)) or (Yqantg.Hex and UDim2.fromOffset(720, 440)) or UDim2.fromOffset(600, 380)
    local TOP, SIDE = Yqantg.Hex and 72 or 46, Yqantg.Hex and 178 or 152
    if not cfg.Theme then self:SetTheme("Hex HUD") end
    -- FLOAT style = the layout spans the whole screen (below Roblox's own top buttons), no window box
    local FLOAT_TOP = 60
    if FL() then
        local gs = gui.AbsoluteSize
        if gs.X < 50 or gs.Y < 50 then
            local c = workspace.CurrentCamera
            gs = c and c.ViewportSize or Vector2.new(800, 450)
        end
        fs = UDim2.fromOffset(math.floor(gs.X) - 16, math.floor(gs.Y) - FLOAT_TOP - 8)
    end

    -- Root holds the whole 3D stack: shadows -> slabs -> face (Main)
    local Root = create("Frame", {
        Name = "Window", AnchorPoint = Vector2.new(.5, .5), Position = (FL() and UDim2.new(.5, 0, .5, (FLOAT_TOP - 8) / 2)) or cfg.Position or UDim2.fromScale(.5, .5),
        Size = fs, BackgroundTransparency = 1,
        Parent = create("Frame", { Name = "Stage", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = gui }),
    })
    Yqantg.P3D.setRoot(Root)
    Yqantg.FX3D.start(Root)
    task.delay(4, function()
        if not Yqantg._unloaded then
            Yqantg:Notify({ Title = "3D EDITION", Content = Yqantg.Live3D and "3D menu: ON" or "3D menu: OFF", Type = "Info" })
        end
    end)
    local shFar  = softShadow(Root, { offset = 16, spread = 76, transparency = 0.5, z = 0 })
    local shNear = softShadow(Root, { offset = 5, spread = 28, transparency = 0.35, z = 0 })
    local slab2 = create("Frame", { Position = UDim2.fromOffset(8, 13), Size = UDim2.new(1, -16, 1, 0), BorderSizePixel = 0, ZIndex = 1, Parent = Root })
    bind(slab2, "BackgroundColor3", "Panel")
    corner(slab2, 8)
    local slab = create("Frame", { Position = UDim2.fromOffset(0, 7), Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 1, Parent = Root })
    bind(slab, "BackgroundColor3", "Side")
    corner(slab, 8)
    if HY() then slab.Visible = false; slab2.Visible = false; shNear.Visible = false; shFar.Visible = false end
    local Main = create("Frame", { Name = "Face", Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ClipsDescendants = true, ZIndex = 2, Parent = Root })
    bind(Main, "BackgroundColor3", "Bg")
    corner(Main, HY() and 0 or 8)
    local bgImg = create("ImageLabel", {
        Name = "Background", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 0,
        ScaleType = Enum.ScaleType.Crop, ImageTransparency = 1, Visible = false, Parent = Main,
    })
    corner(bgImg, 8)
    local mainSheen = sheen(Main, 65, 190)

    -- depth machinery: introV (0..1 = how "deployed" the stack is), liftV (drag lift)
    local introV = create("NumberValue", { Value = 1, Parent = Root })
    local liftV  = create("NumberValue", { Value = 0, Parent = Root })
    local par = { x = 0, y = 0 }
    local function applyDepth()
        local k, f, lf = Yqantg.Depth, math.clamp(introV.Value, 0, 1.25), liftV.Value
        slab.Position  = UDim2.fromOffset(-par.x * 5 * k, (7 + lf) * k * f)
        slab2.Position = UDim2.fromOffset(8 - par.x * 10 * k, (13 + lf * 1.8) * k * f)
        slab.BackgroundTransparency  = math.clamp(1 - f, 0, 1)
        slab2.BackgroundTransparency = math.clamp(1 - f * 0.6, 0, 1)
        shNear.Position = UDim2.new(.5, -par.x * 8 * k, .5, (5 + lf * 0.6 - par.y * 4) * k)
        shFar.Position  = UDim2.new(.5, -par.x * 18 * k, .5, (16 + lf - par.y * 6) * k)
        shNear.ImageTransparency = math.clamp(1 - 0.65 * f * math.min(k, 1), 0, 1)
        shFar.ImageTransparency  = math.clamp(1 - 0.5 * f * math.min(k, 1), 0, 1)
    end
    introV.Changed:Connect(applyDepth)
    liftV.Changed:Connect(applyDepth)
    applyDepth()

    -- cursor parallax: layers slide against each other, specular light follows the mouse
    local ptx, pty = 0, 0
    animate(Root, function()
        if Yqantg.Parallax and not touchOnly() then
            local m = Yqantg.P3D.mouse(Root)
            local c = Root.AbsolutePosition + Root.AbsoluteSize / 2
            ptx = math.clamp((m.X - c.X) / math.max(Root.AbsoluteSize.X, 1), -1, 1)
            pty = math.clamp((m.Y - c.Y) / math.max(Root.AbsoluteSize.Y, 1), -1, 1)
        else
            ptx, pty = 0, 0
        end
        par.x = par.x + (ptx - par.x) * 0.28
        par.y = par.y + (pty - par.y) * 0.28
        mainSheen.Rotation = 65 + par.x * 24 * Yqantg.Depth
        applyDepth()
    end, vgate)

    -- tap / click ring: a soft ring blooms wherever you touch the menu
    do
        local GuiService = game:GetService("GuiService")
        local alive = 0
        connect(UserInputService.InputBegan, function(i)
            if not isPress(i) or not vgate() or alive >= 8 then return end
            local p
            if i.UserInputType == Enum.UserInputType.Touch then
                local ok, inset = pcall(function() return GuiService:GetGuiInset() end)
                p = Vector2.new(i.Position.X, i.Position.Y) + (ok and inset or Vector2.zero)
            else
                p = UserInputService:GetMouseLocation()
            end
            if gui:IsA("SurfaceGui") then p = i.UserInputType == Enum.UserInputType.Touch and Yqantg.P3D.pos(i, Root) or Yqantg.P3D.mouse(Root) end
            local a, sz = Root.AbsolutePosition, Root.AbsoluteSize
            if p.X < a.X or p.Y < a.Y or p.X > a.X + sz.X or p.Y > a.Y + sz.Y then return end
            alive = alive + 1
            local ring = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromOffset(p.X, p.Y), Size = UDim2.fromOffset(8, 8), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 60, Parent = gui })
            create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
            local st = create("UIStroke", { Thickness = 2.2, Transparency = 0.1, Color = resolve("Accent"), Parent = ring })
            tween(ring, 0.55, { Size = UDim2.fromOffset(70, 70) }, Enum.EasingStyle.Quart)
            tween(st, 0.55, { Transparency = 1, Thickness = 0.4 })
            task.delay(0.6, function() alive = alive - 1; ring:Destroy() end)
        end)
    end

    -- auto-fit to small screens
    local base = 1
    local cam = workspace.CurrentCamera
    if cam then
        local vp = cam.ViewportSize
        base = math.clamp(math.min(vp.X / (fs.X.Offset + 40), vp.Y / (fs.Y.Offset + 40)), 0.5, 1)
    end
    base = math.max(0.5, math.floor(base * 20) / 20)
    if FL() then base = 1 end
    if Yqantg.Panel3D and cam then base = math.min(base, cam.ViewportSize.X * 0.84 / fs.X.Offset, cam.ViewportSize.Y * 0.76 / fs.Y.Offset) end
    local scale = create("UIScale", { Scale = base, Parent = Root })
    Window._scale = base
    Window._scaleObj = scale
    Yqantg.HexUI.scale = scale

    -- animated glow border
    local glow = create("UIStroke", { Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = WHITE, Parent = Main })
    if HY() then glow.Enabled = false end   -- no rectangular outline: every island has its own rim
    local glowG = gradient(glow, "GlowGrad")
    animate(Main, function(t)
        glowG.Rotation = (t * 45) % 360
        glow.Transparency = math.clamp(0.1 + math.sin(t * 3.5) * 0.15, 0, 0.5)   -- neon breathing
    end, vgate)

    -- blood mist: a wine-red haze rising from the bottom edge that throbs with a slow heartbeat  (off: Yqantg.Mist = false)
    if Yqantg.Mist ~= false and not Yqantg.Panel3D then
        local mist = create("Frame", {
            Name = "Mist", Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 0.5,
            BorderSizePixel = 0, ZIndex = 1, Active = false, Parent = Main,
        })
        gradient(mist, "AccentGrad", NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.45, 1), NumberSequenceKeypoint.new(1, 0.72),
        })).Rotation = 90
        animate(mist, function(t) mist.BackgroundTransparency = math.clamp(0.5 - 0.5 * FX.beat(t), 0, 1) end, vgate)
    end

    ------------------------------------------------ OUTER HUD (lives OUTSIDE the window frame)
    -- corner brackets · title plate on top · status tag below · two anime photo stacks
    -- (boy on the left, girl on the right) · drifting sparks in the margins.
    -- Off:  Yqantg.Decor = false   or   CreateWindow({ Decor = false })
    do
    local decor
    local DM, DMY, CW, CH, OV = 132, 52, 112, 172, 8
    Window._cards = {}
    if Yqantg.Decor ~= false and cfg.Decor ~= false and not FL() and not Yqantg.Panel3D then   -- Float: no photo cards / brackets
        pcall(function()
            decor = create("CanvasGroup", {
                Name = "OuterHUD", BackgroundTransparency = 1, BorderSizePixel = 0,
                Position = UDim2.fromOffset(-DM, -DMY), Size = UDim2.new(1, DM * 2, 1, DMY * 2),
                ZIndex = 6, Parent = Root,
            })

            -- corner brackets
            local brackets = {}
            local spots = {
                { 0, 0, UDim2.new(0, DM - 5, 0, DMY - 5) },
                { 1, 0, UDim2.new(1, -(DM - 5), 0, DMY - 5) },
                { 0, 1, UDim2.new(0, DM - 5, 1, -(DMY - 5)) },
                { 1, 1, UDim2.new(1, -(DM - 5), 1, -(DMY - 5)) },
            }
            for _, s in ipairs(spots) do
                local h = create("Frame", { AnchorPoint = Vector2.new(s[1], s[2]), Position = s[3], Size = UDim2.fromOffset(26, 2), BorderSizePixel = 0, Parent = decor })
                local v = create("Frame", { AnchorPoint = Vector2.new(s[1], s[2]), Position = s[3], Size = UDim2.fromOffset(2, 26), BorderSizePixel = 0, Parent = decor })
                bind(h, "BackgroundColor3", "Accent"); bind(v, "BackgroundColor3", "Accent")
                brackets[#brackets + 1] = { h, v }
            end

            -- title plate (above the top edge)
            local plate = create("Frame", {
                Position = UDim2.fromOffset(DM + 16, DMY - 22), Size = UDim2.fromOffset(176, 22),
                BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = decor,
            })
            corner(plate, 4)
            gradient(plate, "AccentGrad")
            local plateLbl = create("TextLabel", {
                BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(1, -14, 1, 0),
                Text = "//  " .. tostring(cfg.Title or "Yqantg"):upper(), TextSize = 11, Font = Enum.Font.GothamBlack,
                TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Parent = plate,
            })
            bind(plateLbl, "TextColor3", "Bg")
            Window._plateLbl = plateLbl
            local ver = create("TextLabel", {
                BackgroundTransparency = 1, Position = UDim2.fromOffset(DM + 198, DMY - 20), Size = UDim2.fromOffset(60, 18),
                Text = "v" .. tostring(Yqantg.Version), TextSize = 10, Font = Enum.Font.GothamBold,
                TextXAlignment = Enum.TextXAlignment.Left, Parent = decor,
            })
            bind(ver, "TextColor3", "Accent")

            -- status tag (below the bottom edge, right side)
            local tagF = create("Frame", {
                AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -(DM + 16), 1, -(DMY - 2)), Size = UDim2.fromOffset(150, 20),
                BorderSizePixel = 0, Parent = decor,
            })
            bind(tagF, "BackgroundColor3", "Side"); corner(tagF, 4); stroke(tagF, "Accent", 1, 0.35)
            local dot = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 8, .5, 0), Size = UDim2.fromOffset(6, 6), BorderSizePixel = 0, Parent = tagF })
            bind(dot, "BackgroundColor3", "Accent"); corner(dot, 3)
            local tagL = text(tagF, "ANIME  EDITION", 9, "SubText", Enum.Font.GothamBold)
            tagL.Position = UDim2.fromOffset(20, 0); tagL.Size = UDim2.new(1, -24, 1, 0)
            if HY() then
                for _, b in ipairs(brackets) do b[1].Visible = false; b[2].Visible = false end
                plate.Visible = false; ver.Visible = false; tagF.Visible = false
            end

            -- photo stacks
            local function cardGender(side)
                local pref = Yqantg.AnimeGender
                if pref == "Both" or pref == nil then return side == "L" and "Boy" or "Girl" end
                return resolveGender(Yqantg, nil)
            end
            local function makeCard(side)
                local left = side == "L"
                local baseX = left and UDim2.new(0, DM - CW + OV, 0, DMY + 34) or UDim2.new(1, -(DM + OV), 1, -(DMY + 34))
                local card = create("Frame", {
                    Name = "Card" .. side, AnchorPoint = left and Vector2.new(0, 0) or Vector2.new(0, 1),
                    Position = baseX, Size = UDim2.fromOffset(CW, CH), BackgroundTransparency = 1, Rotation = left and -3 or 3, Parent = decor,
                })
                local back = create("Frame", {
                    AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(.5, left and -11 or 11, .5, 8),
                    Size = UDim2.fromScale(.94, .94), Rotation = left and -8 or 8, BorderSizePixel = 0, Parent = card,
                })
                bind(back, "BackgroundColor3", "Panel"); corner(back, 6); stroke(back, "Stroke", 1, 0.2)
                local backImg = create("ImageLabel", {
                    Position = UDim2.fromOffset(3, 3), Size = UDim2.new(1, -6, 1, -6), BackgroundTransparency = 1,
                    ScaleType = Enum.ScaleType.Crop, ImageTransparency = 1, ImageColor3 = Color3.fromRGB(140, 140, 150), Parent = back,
                })
                corner(backImg, 4)

                local front = create("TextButton", {
                    Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, AutoButtonColor = false, Text = "", ClipsDescendants = true, ZIndex = 2, Parent = card,
                })
                bind(front, "BackgroundColor3", "Panel"); corner(front, 6)
                local phG = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = front })
                gradient(phG, "AccentGrad").Rotation = 70
                local ph = create("TextLabel", {
                    BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = Compat.canAssets and "LOADING" or "NO IMG",
                    TextSize = 10, Font = Enum.Font.GothamBold, TextColor3 = BLACK, TextTransparency = 0.35, ZIndex = 2, Parent = front,
                })
                local img = create("ImageLabel", {
                    Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ScaleType = Enum.ScaleType.Crop,
                    ImageTransparency = 1, ZIndex = 3, Parent = front,
                })
                corner(img, 6); corner(phG, 6)
                local shade = create("Frame", {
                    AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 56),
                    BackgroundColor3 = BLACK, BorderSizePixel = 0, ZIndex = 4, Parent = front,
                })
                create("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.15) }), Parent = shade })
                corner(shade, 6)
                local nameL = create("TextLabel", {
                    BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -16), Size = UDim2.new(1, -16, 0, 14),
                    Text = "", TextSize = 12, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5, Parent = front,
                })
                bind(nameL, "TextColor3", "Accent")
                local hint = create("TextLabel", {
                    BackgroundTransparency = 1, AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 8, 1, -4), Size = UDim2.new(1, -16, 0, 10),
                    Text = "CLICK  ·  SHUFFLE", TextSize = 8, Font = Enum.Font.GothamBold, TextColor3 = WHITE, TextTransparency = 0.3,
                    TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5, Parent = front,
                })
                local num = create("TextLabel", {
                    BackgroundTransparency = 1, Position = UDim2.fromOffset(8, 6), Size = UDim2.fromOffset(40, 12),
                    Text = left and "01" or "02", TextSize = 10, Font = Enum.Font.GothamBlack, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5, Parent = front,
                })
                bind(num, "TextColor3", "Accent")
                glowStroke(front, 1.8, 55, 0.05, { gate = vgate })

                local c = { frame = card, side = side, gender = cardGender(side) }
                nameL.Text = string.upper(c.gender)
                function c.setImage(asset)
                    if not img.Parent then return end
                    if img.Image ~= "" then backImg.Image = img.Image; backImg.ImageTransparency = 0 end
                    img.ImageTransparency = 1
                    img.Image = asset
                    tween(img, 0.5, { ImageTransparency = 0 })
                    ph.Visible = false; phG.Visible = false
                end
                function c.shuffle()
                    c.gender = cardGender(side)
                    nameL.Text = string.upper(c.gender)
                    Yqantg:_image(string.lower(c.gender), c.setImage)
                end
                local wob = 0
                front.MouseButton1Click:Connect(function()
                    Yqantg:_sfx("Click")
                    wob = 1
                    c.shuffle()
                end)
                local phase = left and 0 or 2.1
                animate(card, function(t)
                    local k = Yqantg.Depth
                    local ox = -par.x * 14 * k
                    local oy = math.sin(t * 1.3 + phase) * 3 - par.y * 7 * k - liftV.Value * 0.6 * k
                    if wob > 0 then wob = math.max(0, wob - 0.06) end
                    card.Position = UDim2.new(baseX.X.Scale, baseX.X.Offset + ox, baseX.Y.Scale, baseX.Y.Offset + oy)
                    card.Rotation = (left and -3 or 3) + math.sin(t * 0.9 + phase) * 1.2 - par.x * 3 + math.sin(wob * math.pi * 4) * wob * 7
                end, vgate)
                Window._cards[side] = c
                c.shuffle()
                return c
            end
            makeCard("L"); makeCard("R")

            -- slow auto-rotation of the pictures (alternating sides)
            local lastRot, nextSide = os.clock(), "L"
            animate(decor, function(t)
                if Yqantg.GalleryRotate == false then return end
                if t - lastRot >= (Yqantg.GalleryInterval or 30) then
                    lastRot = t
                    local c = Window._cards[nextSide]
                    if c then c.shuffle() end
                    nextSide = nextSide == "L" and "R" or "L"
                end
            end, vgate)

            -- drifting sparks in the side margins
            local sparks = {}
            for i = 1, UserInputService.TouchEnabled and 8 or 16 do
                local left = i % 2 == 0
                local sz = math.random(3, 6)
                local f = create("Frame", {
                    Size = UDim2.fromOffset(sz, sz), Rotation = math.random(0, 90), BorderSizePixel = 0,
                    BackgroundTransparency = 0.25, Parent = decor,
                })
                bind(f, "BackgroundColor3", "Accent")
                sparks[i] = { f = f, left = left, x = math.random() * (DM - 14) + 4, y = math.random(), v = math.random(2, 7) / 1000, ph = math.random() * 6.28, sz = sz }
            end
            animate(decor, function(t)
                for _, p in ipairs(sparks) do
                    p.y = p.y - p.v
                    if p.y < -0.03 then p.y = 1.03; p.x = math.random() * (DM - 14) + 4 end
                    local sx = p.x + math.sin(t * 1.4 + p.ph) * 6
                    p.f.Position = p.left and UDim2.new(0, sx, p.y, 0) or UDim2.new(1, -sx - p.sz, p.y, 0)
                    p.f.Rotation = (t * 40 + p.ph * 20) % 360
                    p.f.BackgroundTransparency = 0.35 + math.sin(t * 2 + p.ph) * 0.3
                end
                for i, b in ipairs(brackets) do
                    local a = 0.05 + (math.sin(t * 2.4 + i) + 1) * 0.12
                    b[1].BackgroundTransparency = a; b[2].BackgroundTransparency = a
                end
                dot.BackgroundTransparency = (math.floor(t * 1.6) % 2 == 0) and 0 or 0.7
            end, vgate)

            -- fade with the window: hidden while closed / minimized
            animate(decor, function()
                local want = (Window.Visible and not Window.Minimized and not Window._hideDecor) and 0 or 1
                local cur = decor.GroupTransparency
                local nxt = cur + (want - cur) * 0.3
                if math.abs(want - nxt) < 0.02 then nxt = want end
                decor.GroupTransparency = nxt
                decor.Visible = nxt < 0.99
            end)
            Window._decor = decor
        end)
    end
    function Window:SetDecor(on)
        Window._hideDecor = not on
        if decor and on then decor.Visible = true end
    end
    function Window:SetPortrait(side, asset)
        local c = Window._cards and Window._cards[side == "Right" and "R" or (side == "Left" and "L" or side)]
        if c and asset then c.setImage(asset) end
    end
    function Window._flash()   -- crimson "black flash" pulse when the window opens
        if not decor or not decor.Parent then return end
        pcall(function()
            local ring = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(60, 60), BackgroundTransparency = 1, ZIndex = 0, Parent = decor })
            corner(ring, 500)
            local rs = create("UIStroke", { Thickness = 6, Color = Color3.fromRGB(236, 28, 58), Parent = ring })
            tween(ring, 0.8, { Size = UDim2.fromOffset(980, 980) }, Enum.EasingStyle.Quint)
            tween(rs, 0.8, { Transparency = 1, Thickness = 0.5 })
            for i = 1, 2 do
                local sl = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(0, 3), Rotation = i == 1 and -18 or 22, BackgroundColor3 = i == 1 and Color3.fromRGB(236, 28, 58) or Color3.fromRGB(255, 110, 120), BorderSizePixel = 0, ZIndex = 0, Parent = decor })
                tween(sl, 0.18, { Size = UDim2.fromOffset(900, 3) }, Enum.EasingStyle.Quint)
                task.delay(0.12, function() tween(sl, 0.35, { BackgroundTransparency = 1 }) end)
                task.delay(0.6, function() sl:Destroy() end)
            end
            task.delay(0.9, function() ring:Destroy() end)
        end)
    end
    function Window:ShuffleCards()
        for _, c in pairs(Window._cards or {}) do c.shuffle() end
    end
    end

    -- crimson embers drifting up behind the content (fewer on touch devices).
    -- off:  Yqantg.Embers = false   or   CreateWindow({ Dust = false })
    local dust
    function Window:EnableDustParticles(state)
        if state == false then
            if dust then dust.holder:Destroy(); dust.h.Disconnect(); dust = nil end
            return
        end
        if dust then return end
        local holder = create("Frame", {
            Name = "Dust", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1,
            ZIndex = 1, ClipsDescendants = true, Parent = Main,
        })
        local list = {}
        for i = 1, UserInputService.TouchEnabled and 9 or 20 do
            local sz = math.random(2, 4)
            local f = create("Frame", {
                Size = UDim2.fromOffset(sz, sz), BackgroundColor3 = WHITE, BackgroundTransparency = 0.6, BorderSizePixel = 0,
                Position = UDim2.fromScale(math.random(), math.random()), ZIndex = 1, Parent = holder,
            })
            corner(f, sz)
            bind(f, "BackgroundColor3", (i % 4 == 0) and "Glow1" or "Accent")
            list[i] = { f = f, x = math.random(), y = math.random(), v = math.random(3, 9) / 1000, ph = math.random() * 6.28, fl = 2 + math.random() * 3 }
        end
        local h = animate(holder, function(t)
            for _, p in ipairs(list) do
                p.y = p.y - p.v
                if p.y < -0.02 then p.y = 1.02; p.x = math.random() end
                p.f.Position = UDim2.fromScale(p.x + math.sin(t * 0.8 + p.ph) * 0.02, p.y)
                -- flickers like a real ember and burns out as it rises
                p.f.BackgroundTransparency = math.clamp(0.95 - math.clamp(p.y, 0, 1) * (0.7 - 0.25 * math.sin(t * p.fl + p.ph)), 0.2, 1)
            end
        end, vgate)
        dust = { holder = holder, h = h }
    end
    if cfg.Dust ~= false and Yqantg.Embers ~= false and not Yqantg.Panel3D then Window:EnableDustParticles() end

    ------------------------------------------------ topbar
    local top = create("Frame", { Size = UDim2.new(1, 0, 0, TOP), BorderSizePixel = 0, Parent = Main })
    bind(top, "BackgroundColor3", "Side")
    sheen(top, 0, 205)
    if HY() then
        -- capsule bar: the real top frame turns transparent, a full-radius pill sits behind its content
        local pill = create("Frame", { Name = "Capsule", Position = UDim2.fromOffset(0, 4), Size = UDim2.new(1, 0, 0, 38), BorderSizePixel = 0, ZIndex = 0, Parent = top })
        bind(pill, "BackgroundColor3", "Side")
        corner(pill, 100)
        local pst = stroke(pill, "Stroke", 1, 0.4)
        local pbev = bevelGrad(pst)
        local psh = sheen(pill, 0, 215)
        if Yqantg.Hex then pill.Visible = false else glassSkin(pill, { grad = psh, stroke = pst, strokeGrad = pbev, strength = 0.9 }) end   -- capsule = glass
        Window._pill = pill; Window._pillGlass = true
        if FL() then
            -- champagne hairline under the title row, fading out at both ends
            local hair = create("Frame", { AnchorPoint = Vector2.new(.5, 1), Position = UDim2.new(.5, 0, 1, -1), Size = UDim2.new(1, -24, 0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Parent = top })
            gradient(hair, "AccentGrad", NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.3), NumberSequenceKeypoint.new(1, 1) }))
        end
    end

    local avatar = create("ImageLabel", {
        Position = UDim2.fromOffset(12, 8), Size = UDim2.fromOffset(30, 30), BackgroundTransparency = 0,
        Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150", Parent = top,
    })
    bind(avatar, "BackgroundColor3", "Element")
    corner(avatar, 15)
    glowStroke(avatar, 1.6, 120, 0.1, { gate = vgate, pulse = true })
    local title = text(top, cfg.Title or "Yqantg", 14, "Text", Enum.Font.GothamBold)
    title.Position = UDim2.fromOffset(52, 7); title.Size = UDim2.new(.5, -80, 0, 16)   -- runs up to the gear (was 100px -> "Prime Auto...")
    local ttg = gradient(title, "TextGrad")
    animate(title, function(t) ttg.Offset = Vector2.new(math.sin(t * 1.2) * 0.55, 0) end, vgate)
    local subtitle = text(top, cfg.Subtitle or LocalPlayer.Name, 10, "SubText", Enum.Font.Gotham)
    subtitle.Position = UDim2.fromOffset(64, 24); subtitle.Size = UDim2.new(.5, -92, 0, 14)
    local subDot = create("Frame", { Position = UDim2.fromOffset(52, 29), Size = UDim2.fromOffset(6, 6), BorderSizePixel = 0, Parent = top })
    create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = subDot })
    bind(subDot, "BackgroundColor3", "Accent")
    animate(subDot, function(t) subDot.BackgroundTransparency = math.clamp(0.6 - 0.55 * FX.beat(t), 0, 1) end, vgate)
    -- never cut the header text: shrink the font a little until it fits (min 9 / 8), "..." only as a last resort
    local function fitHeader()
        for _, e in ipairs({ { title, Yqantg.Hex and 19 or 14, 9 }, { subtitle, Yqantg.Hex and 11 or 10, 8 } }) do
            pcall(function()
                local l, s0, mn = e[1], e[2], e[3]
                l.TextSize = s0
                local w = l.AbsoluteSize.X
                if w <= 1 then return end
                while l.TextSize > mn and l.TextBounds.X > w + 0.5 do l.TextSize = l.TextSize - 1 end
            end)
        end
    end
    task.delay(0.15, fitHeader); task.delay(1, fitHeader)
    title:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() task.defer(fitHeader) end)

    local function topButton(xFromRight)
        local b = create("TextButton", {
            AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -xFromRight, .5, 0),
            Size = UDim2.fromOffset(26, 26), BorderSizePixel = 0, AutoButtonColor = false, Text = "", Parent = top,
        })
        bind(b, "BackgroundColor3", "Element")
        corner(b, 500)
        liquidGlass(b)
        b.MouseEnter:Connect(function() tween(b, 0.15, { BackgroundColor3 = resolve("Stroke") }) end)
        b.MouseLeave:Connect(function() tween(b, 0.15, { BackgroundColor3 = resolve("Element") }) end)
        return b
    end
    local function bar(parent, x, y, w, h)
        local f = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.new(.5, x, .5, y), Size = UDim2.fromOffset(w, h), BorderSizePixel = 0, Parent = parent })
        bind(f, "BackgroundColor3", "SubText")
        corner(f, 1)
        return f
    end

    local closeBtn = topButton(10)
    local cx = create("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "X", TextSize = 12, Font = Enum.Font.GothamBold, Parent = closeBtn })
    bind(cx, "TextColor3", "SubText")
    local minBtn = topButton(42)
    bar(minBtn, 0, 0, 10, 2)
    minBtn.Visible = false   -- removed: the X button now folds the menu into the mini avatar
    -- settings gear: centre of the top bar. hover = metallic black/white sheen + spin, hold = fast spin + glow
    local panelOpen, setPanel = false, nil

    local function buildGear(parent, px, color, z)
        local k = px / 26
        local holder = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(px, px),
            BackgroundTransparency = 1, ZIndex = z, Parent = parent,
        })
        for n = 0, 7 do
            local a = math.rad(n * 45)
            local tooth = create("Frame", {
                AnchorPoint = Vector2.new(.5, .5),
                Position = UDim2.new(.5, math.sin(a) * 9.4 * k, .5, -math.cos(a) * 9.4 * k),
                Size = UDim2.fromOffset(4.4 * k, 4 * k), Rotation = n * 45, BorderSizePixel = 0, ZIndex = z, Parent = holder,
            })
            create("UICorner", { CornerRadius = UDim.new(0, 1.2 * k), Parent = tooth })
            paintTo(tooth, "BackgroundColor3", color)
        end
        local ring = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(9 * k, 9 * k),
            BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = z, Parent = holder,
        })
        create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ring })
        local st = create("UIStroke", { Thickness = 3.2 * k, Parent = ring })
        paintTo(st, "Color", color)
        return holder
    end

    local gearBtn = create("TextButton", {
        AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(32, 32),
        BorderSizePixel = 0, AutoButtonColor = false, Text = "", ClipsDescendants = true, Parent = top,
    })
    bind(gearBtn, "BackgroundColor3", "Element")
    corner(gearBtn, 500)   -- always a full circle, also while it grows on hover
    liquidGlass(gearBtn)
    local metal = create("Frame", {
        Size = UDim2.fromScale(1, 1), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 2, Parent = gearBtn,
    })
    corner(metal, 500)     -- ClipsDescendants ignores rounded corners, so round the metal sheen itself
    local metalG = create("UIGradient", {
        Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(0.3, Color3.fromRGB(150, 150, 158)),
            ColorSequenceKeypoint.new(0.55, Color3.fromRGB(248, 248, 250)),
            ColorSequenceKeypoint.new(0.8, Color3.fromRGB(112, 112, 120)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 255, 255)),
        }), Rotation = 45, Parent = metal,
    })
    local gear = buildGear(gearBtn, 26, WHITE, 3)
    local gStroke, _, gSpin = glowStroke(gearBtn, 1.4, 80, 0.45, { idle = true, gate = vgate })

    local hovering, holding, holdTrack = false, false, nil
    local spinV, spinR, lastT = 0, 0, os.clock()
    local function applyGear()
        local active = hovering or holding or panelOpen
        tween(metal, 0.28, { BackgroundTransparency = holding and 0 or (active and 0.1 or 1) })
        iconTween(gear, 0.2, active and BLACK or WHITE)
        tween(gStroke, 0.25, { Thickness = holding and 2.8 or 1.4, Transparency = active and 0 or 0.45 })
        gSpin.entry.on = active
        local sz = holding and 28 or (hovering and 37 or 32)
        tween(gearBtn, 0.3, { Size = UDim2.fromOffset(sz, sz) }, Enum.EasingStyle.Back)
    end
    animate(gearBtn, function(t)
        local dt = math.min(t - lastT, 0.1); lastT = t
        local target = holding and 540 or (hovering and 110 or (panelOpen and 34 or 0))
        spinV = spinV + (target - spinV) * math.min(dt * 6, 1)
        spinR = (spinR + spinV * dt) % 360
        gear.Rotation = spinR
        metalG.Rotation = (t * (holding and 330 or 130)) % 360
    end, vgate)
    gearBtn.MouseEnter:Connect(function() hovering = true; applyGear() end)
    gearBtn.MouseLeave:Connect(function() hovering = false; applyGear() end)
    gearBtn.InputBegan:Connect(function(i)
        if isPress(i) and not holdTrack then holdTrack = i; holding = true; applyGear() end
    end)
    connect(UserInputService.InputEnded, function(i)
        if holdTrack and ownsEnd(holdTrack, i) then
            holdTrack = nil; holding = false
            if i.UserInputType == Enum.UserInputType.Touch then hovering = false end
            applyGear()
        end
    end)
    gearBtn.MouseButton1Click:Connect(function()
        Yqantg:_sfx("Click")
        if setPanel then setPanel(not panelOpen) end
    end)

    closeBtn.MouseEnter:Connect(function() tween(closeBtn, .15, { BackgroundColor3 = WHITE }); cx.TextColor3 = Color3.new(0, 0, 0) end)
    closeBtn.MouseLeave:Connect(function() tween(closeBtn, .15, { BackgroundColor3 = resolve("Element") }); cx.TextColor3 = resolve("SubText") end)

    if not FL() then makeDraggable(top, Root, function() return scale.Scale end, nil, "window") end
    -- window "lifts" off the surface while dragging, drops back with a bounce
    local lifted, liftTrack = false, nil
    top.InputBegan:Connect(function(i)
        if isPress(i) and not lifted then
            lifted = true; liftTrack = i
            tween(glow, 0.2, { Thickness = 3.4 })
            tween(liftV, 0.25, { Value = 12 }, Enum.EasingStyle.Quint)
            tween(scale, 0.25, { Scale = Window._scale * 1.02 }, Enum.EasingStyle.Quint)
        end
    end)
    connect(UserInputService.InputEnded, function(i)
        if lifted and ownsEnd(liftTrack, i) then
            lifted = false
            tween(glow, 0.35, { Thickness = 2 })
            tween(liftV, 0.55, { Value = 0 }, Enum.EasingStyle.Bounce)
            tween(scale, 0.45, { Scale = Window._scale }, Enum.EasingStyle.Back)
        end
    end)

    if Yqantg.Hex then
        Yqantg.HexUI.header(top, Root, avatar, title, subtitle, subDot, gearBtn)
        Yqantg.HexUI.frame(Main, TOP)
        art(Main, MENU_BG, -1, .15)
    end

    -- shimmering line under the topbar
    local line = create("Frame", { Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 2), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = top })
    local lineG = gradient(line, "GlowGrad")
    animate(line, function(t) lineG.Offset = Vector2.new(math.sin(t * 1.1) * 0.7, 0) end, vgate)
    if HY() or Yqantg.Hex then line.Visible = false end

    ------------------------------------------------ body
    local Body = create("Frame", { Position = UDim2.fromOffset(0, TOP), Size = UDim2.new(1, 0, 1, -TOP), BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true, Parent = Main })

    local side = create("Frame", { Size = UDim2.new(0, SIDE, 1, 0), BorderSizePixel = 0, Parent = Body })
    bind(side, "BackgroundColor3", "Side")
    local sideSh = sheen(side, 90, 205)
    if HY() then
        -- floating dock: detached, rounded, gap to the content card
        side.Position = UDim2.fromOffset(FL() and 6 or 0, 2); side.Size = UDim2.new(0, SIDE - 6, 1, -8)
        corner(side, 20)
        local sideSt = stroke(side, "Stroke", 1, 0.4)
        local sideBev = bevelGrad(sideSt)
        if Yqantg.Hex then sideSt.Enabled = false else glassSkin(side, { grad = sideSh, stroke = sideSt, strokeGrad = sideBev, strength = 0.85 }) end   -- dock = glass
        Window._sideGlass = true
        if FL() then
            local vh = create("Frame", { Position = UDim2.new(0, SIDE - 4, 0, 12), Size = UDim2.new(0, 1, 1, -28), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 2, Parent = Body })
            local g = gradient(vh, "AccentGrad", NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 1) }))
            g.Rotation = 90
        end
    end

    local search = create("TextBox", {
        Position = UDim2.fromOffset(8, 8), Size = UDim2.new(1, -16, 0, 26), BorderSizePixel = 0, Text = "",
        PlaceholderText = "Search tabs...", TextSize = 12, Font = Enum.Font.Gotham, ClearTextOnFocus = false,
        TextXAlignment = Enum.TextXAlignment.Left, Parent = side,
    })
    bind(search, "BackgroundColor3", "Element"); bind(search, "TextColor3", "Text"); bind(search, "PlaceholderColor3", "SubText")
    corner(search, 6)
    stroke(search, "Stroke", 1, 0.6)
    create("UIPadding", { PaddingLeft = UDim.new(0, 12), Parent = search })
    FX.typePop(search, { sparks = false })

    -- sliding highlight behind the active tab
    local indicator = create("Frame", {
        Position = UDim2.fromOffset(6, 42), Size = UDim2.new(1, -12, 0, 32), BackgroundColor3 = WHITE,
        BorderSizePixel = 0, Visible = false, Parent = side,
    })
    corner(indicator, 5)
    gradient(indicator, "AccentGrad", NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0.93) }))
    create("UIStroke", { Thickness = 1, Transparency = 0.82, Color = WHITE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = indicator })
    local ipip = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 0, .5, 0), Size = UDim2.fromOffset(3, 16), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = indicator })
    corner(ipip, 2)
    gradient(ipip, "AccentGrad").Rotation = 90

    local tabList = create("ScrollingFrame", {
        Position = UDim2.fromOffset(6, 42), Size = UDim2.new(1, -12, 1, -92), BackgroundTransparency = 1,
        BorderSizePixel = 0, ScrollBarThickness = 0, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = side,
    })
    create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = tabList })
    -- pinned footer: tabs created with { Pinned = true } live here, always visible under the list
    local pinSep = create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -44), Size = UDim2.new(1, -20, 0, 1), BorderSizePixel = 0, BackgroundTransparency = 0.5, Parent = side })
    bind(pinSep, "BackgroundColor3", "Stroke")
    local pinHolder = create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 6, 1, -6), Size = UDim2.new(1, -12, 0, 34), BackgroundTransparency = 1, Parent = side })
    create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = Enum.VerticalAlignment.Bottom, Parent = pinHolder })

    local content = create("Frame", { Position = UDim2.fromOffset(SIDE, 0), Size = UDim2.new(1, -SIDE, 1, 0), BackgroundTransparency = 1, ClipsDescendants = true, Parent = Body })
    if Yqantg.Hex then
        side.BackgroundTransparency = 1
        sideSh:Destroy()
        search.Visible, indicator.Parent, pinSep.Visible = false, nil, false
        tabList.Position, tabList.Size = UDim2.fromOffset(18, 8), UDim2.new(1, -22, 1, -52)
        pinHolder.Position, pinHolder.Size = UDim2.new(0, 18, 1, -6), UDim2.new(1, -22, 0, 34)
        content.Size = UDim2.new(1, -SIDE - 14, 1, 0)
    end
    if HY() then
        -- big rounded glass card; the background picture moves inside it so it is rounded too
        content.Position = UDim2.fromOffset(SIDE + (FL() and 6 or 0), 2); content.Size = UDim2.new(1, -SIDE - (FL() and 12 or 0), 1, -8)
        content.BackgroundTransparency = Yqantg.Hex and 0.9 or 0.3
        bind(content, "BackgroundColor3", "Panel")
        corner(content, 22)
        bevelGrad(stroke(content, "Stroke", 1, 0.4))
        bgImg.Parent = content; bgImg.ZIndex = 0
        local bc = bgImg:FindFirstChildOfClass("UICorner")
        if bc then bc.CornerRadius = UDim.new(0, 22) end
    end

    -- 3D resize grip
    local grip = create("TextButton", {
        AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -3, 1, -3), Size = UDim2.fromOffset(18, 18),
        BackgroundTransparency = 1, Text = "", ZIndex = 40, Parent = Main,
    })
    local gripIcon = drawIcon(grip, "grip", { size = 12, color = "SubText", z = 41, thick = 1.6 })
    local gripScale = create("UIScale", { Parent = grip })
    grip.MouseEnter:Connect(function()
        iconTween(gripIcon, 0.2, resolve("Accent"))
        tween(gripScale, 0.25, { Scale = 1.3 }, Enum.EasingStyle.Back)
    end)
    grip.MouseLeave:Connect(function()
        iconTween(gripIcon, 0.2, resolve("SubText"))
        tween(gripScale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
    end)
    local rz
    grip.InputBegan:Connect(function(i)
        if isPress(i) and not Window.Minimized and not rz then
            rz = { track = i, p = i.Position, w = fs.X.Offset, h = fs.Y.Offset, pos = Root.Position }
            tween(liftV, 0.2, { Value = 8 })
        end
    end)
    connect(UserInputService.InputChanged, function(i)
        if rz and ownsMove(rz.track, i) then
            local sc = scale.Scale
            local d = i.Position - rz.p
            local nw = math.clamp(rz.w + d.X / sc, 420, 1100)
            local nh = math.clamp(rz.h + d.Y / sc, 270, 760)
            fs = UDim2.fromOffset(nw, nh)
            Root.Size = fs
            -- keep the top-left corner pinned (Root is centre-anchored)
            Root.Position = UDim2.new(rz.pos.X.Scale, rz.pos.X.Offset + (nw - rz.w) / 2, rz.pos.Y.Scale, rz.pos.Y.Offset + (nh - rz.h) / 2)
        end
    end)
    connect(UserInputService.InputEnded, function(i)
        if rz and ownsEnd(rz.track, i) then
            rz = nil
            tween(liftV, 0.45, { Value = 0 }, Enum.EasingStyle.Bounce)
        end
    end)

    search:GetPropertyChangedSignal("Text"):Connect(function()
        local q = search.Text:lower()
        for _, t in ipairs(Window.Tabs) do
            t.Button.Visible = q == "" or t.Pinned == true or t.Name:lower():find(q, 1, true) ~= nil
        end
    end)

    ------------------------------------------------ settings panel (opens from the gear)
    local PW = 296
    local refreshers = {}
    local scrim = create("TextButton", {
        Position = UDim2.fromOffset(0, TOP), Size = UDim2.new(1, 0, 1, -TOP), BackgroundTransparency = 1,
        Text = "", AutoButtonColor = false, Visible = false, ZIndex = 28, Parent = Main,
    })
    local panel = create("Frame", {
        AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, TOP + 10), Size = UDim2.fromOffset(PW, 300),
        BorderSizePixel = 0, Visible = false, ClipsDescendants = true, ZIndex = 30, Parent = Main,
    })
    bind(panel, "BackgroundColor3", "Side")
    corner(panel, 8)
    sheen(panel, 70, 150)
    liquidGlass(panel, { nobg = true, radius = HY() and 14 or 8, strength = 0.9 })     -- settings popup = glass
    glowStroke(panel, 1.4, 60, 0.15, { gate = function() return panelOpen end })

    -- header
    local hIcon = create("Frame", {
        Position = UDim2.fromOffset(12, 9), Size = UDim2.fromOffset(28, 28), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 31, Parent = panel,
    })
    corner(hIcon, 9)
    local hg = gradient(hIcon, "AccentGrad")
    local hGear = buildGear(hIcon, 20, BLACK, 32)
    animate(panel, function(t)
        hg.Rotation = 45 + math.sin(t * 1.5) * 40
        hGear.Rotation = (t * 40) % 360
    end, function() return panelOpen end)
    local hTitle = text(panel, "Settings", 15, "Text", Enum.Font.GothamBold)
    hTitle.Position = UDim2.fromOffset(50, 6); hTitle.Size = UDim2.new(1, -96, 0, 18); hTitle.ZIndex = 31
    local hTg = gradient(hTitle, "TextGrad")
    animate(hTitle, function(t) hTg.Offset = Vector2.new(math.sin(t * 1.2) * 0.55, 0) end, function() return panelOpen end)
    local hSub = text(panel, "Customize your interface", 10, "SubText", Enum.Font.Gotham)
    hSub.Position = UDim2.fromOffset(50, 24); hSub.Size = UDim2.new(1, -96, 0, 14); hSub.ZIndex = 31
    local pClose = create("TextButton", {
        AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -10, 0, 22), Size = UDim2.fromOffset(26, 26),
        BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 31, Parent = panel,
    })
    bind(pClose, "BackgroundColor3", "Element")
    corner(pClose, 500)
    liquidGlass(pClose)
    local pcx = drawIcon(pClose, "cross", { size = 11, color = "SubText", z = 32, thick = 1.8 })
    pClose.MouseEnter:Connect(function() tween(pClose, 0.15, { BackgroundColor3 = Yqantg.Glass.Hi, BackgroundTransparency = 0.3 }); iconTween(pcx, 0.15, BLACK) end)
    pClose.MouseLeave:Connect(function() tween(pClose, 0.15, { BackgroundColor3 = resolve("Element"), BackgroundTransparency = 0.86 }); iconTween(pcx, 0.15, resolve("SubText")) end)
    local sep = create("Frame", { Position = UDim2.fromOffset(0, 43), Size = UDim2.new(1, 0, 0, 1), BorderSizePixel = 0, ZIndex = 31, Parent = panel })
    bind(sep, "BackgroundColor3", "Stroke")

    local scroll = create("ScrollingFrame", {
        Position = UDim2.fromOffset(0, 44), Size = UDim2.new(1, 0, 1, -44), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, ScrollBarImageColor3 = Color3.fromRGB(150, 150, 158), AutomaticCanvasSize = Enum.AutomaticSize.Y,
        CanvasSize = UDim2.new(), ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 31, Parent = panel,
    })
    create("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 12), PaddingLeft = UDim.new(0, 12), PaddingRight = UDim.new(0, 12), Parent = scroll })
    create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = scroll })

    local cardOrder, rowN = 0, setmetatable({}, { __mode = "k" })
    local function nextLO(c) rowN[c] = (rowN[c] or 0) + 1; return rowN[c] end
    local function card(title)
        cardOrder = cardOrder + 1
        local c = create("Frame", {
            Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BorderSizePixel = 0,
            LayoutOrder = cardOrder, ZIndex = 32, Parent = scroll,
        })
        bind(c, "BackgroundColor3", "Element")
        corner(c, 6)
        stroke(c, "Stroke", 1, 0.55)
        create("UIPadding", { PaddingTop = UDim.new(0, 9), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = c })
        create("UIListLayout", { Padding = UDim.new(0, 7), SortOrder = Enum.SortOrder.LayoutOrder, Parent = c })
        if title then
            local h = text(c, title, 10, "SubText", Enum.Font.GothamBold)
            h.Size = UDim2.new(1, 0, 0, 12); h.LayoutOrder = nextLO(c); h.ZIndex = 33
        end
        return c
    end

    local function pct(v) return math.floor(v * 100 + 0.5) .. "%" end

    local function toggleRow(c, label, get, set)
        local r = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Text = "", AutoButtonColor = false,
            LayoutOrder = nextLO(c), ZIndex = 33, Parent = c,
        })
        local tl = text(r, label, 12, "Text"); tl.Size = UDim2.new(1, -50, 1, 0); tl.ZIndex = 34
        local tr = create("Frame", { AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, 0, .5, 0), Size = UDim2.fromOffset(36, 20), BorderSizePixel = 0, ZIndex = 34, Parent = r })
        corner(tr, 10)
        local kn = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 3, .5, 0), Size = UDim2.fromOffset(14, 14), BorderSizePixel = 0, ZIndex = 35, Parent = tr })
        corner(kn, 7)
        local function render()
            local on = get()
            tween(tr, 0.2, { BackgroundColor3 = on and WHITE or resolve("Panel") })
            tween(kn, 0.3, {
                Position = on and UDim2.new(1, -17, .5, 0) or UDim2.new(0, 3, .5, 0),
                BackgroundColor3 = on and BLACK or resolve("SubText"),
            }, Enum.EasingStyle.Back)
        end
        onTheme(render); render()
        refreshers[#refreshers + 1] = render
        r.MouseButton1Click:Connect(function() set(not get()); render(); Yqantg:_sfx("Toggle") end)
    end

    -- slider: follows only the finger that started on it (multi-touch safe), scroll is paused while dragging
    local function sliderRow(c, label, lo, hi, step, get, set, fmt, commitOnRelease)
        local r = create("Frame", { Size = UDim2.new(1, 0, 0, 40), BackgroundTransparency = 1, LayoutOrder = nextLO(c), ZIndex = 33, Parent = c })
        local tl = text(r, label, 12, "Text"); tl.Size = UDim2.new(1, -60, 0, 16); tl.ZIndex = 34
        local vl = text(r, "", 11, "Accent", Enum.Font.GothamBold)
        vl.Size = UDim2.fromOffset(56, 16); vl.Position = UDim2.new(1, -56, 0, 0); vl.TextXAlignment = Enum.TextXAlignment.Right; vl.ZIndex = 34
        local hit = create("TextButton", {
            Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 22), BackgroundTransparency = 1, Text = "",
            AutoButtonColor = false, ZIndex = 34, Parent = r,
        })
        local track = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 0, .5, 0), Size = UDim2.new(1, 0, 0, 6), BorderSizePixel = 0, ZIndex = 34, Parent = hit })
        bind(track, "BackgroundColor3", "Panel")
        corner(track, 3)
        local fill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 35, Parent = track })
        corner(fill, 3)
        gradient(fill, "AccentGrad")
        local knob = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(0, .5), Size = UDim2.fromOffset(16, 16), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 36, Parent = track })
        corner(knob, 8)
        create("UIStroke", { Thickness = 2, Color = BLACK, Transparency = 0.55, Parent = knob })
        local kscale = create("UIScale", { Parent = knob })

        local shown
        local function show(v)
            shown = v
            local a = math.clamp((v - lo) / (hi - lo), 0, 1)
            fill.Size = UDim2.fromScale(a, 1)
            knob.Position = UDim2.fromScale(a, .5)
            vl.Text = fmt(v)
        end
        local function render() show(get()) end
        render()
        refreshers[#refreshers + 1] = render

        local tracked, gx, gw
        local function valueAt(x)
            local a = math.clamp((x - gx) / math.max(gw, 1), 0, 1)
            return math.clamp(math.floor((lo + a * (hi - lo)) / step + 0.5) * step, lo, hi)
        end
        local function drag(x)
            local v = valueAt(x)
            show(v)
            if not commitOnRelease then set(v) end
        end
        local function finish()
            if not tracked then return end
            tracked = nil
            scroll.ScrollingEnabled = true
            tween(kscale, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)
            if commitOnRelease and shown ~= nil then set(shown); render() end
        end
        local armed = false
        hit.InputBegan:Connect(function(i)
            if isPress(i) and not tracked then
                tracked = i; armed = false
                guardTouch(i, function()
                    if tracked ~= i then return end
                    armed = true
                    gx, gw = track.AbsolutePosition.X, track.AbsoluteSize.X
                    scroll.ScrollingEnabled = false
                    tween(kscale, 0.15, { Scale = 1.25 }, Enum.EasingStyle.Back)
                    drag(Yqantg.P3D.pos(i, track).X)
                end, function()
                    if tracked == i then tracked = nil; armed = false end
                end)
                i.Changed:Connect(function()
                    if i.UserInputState == Enum.UserInputState.End and tracked == i then finish() end
                end)
            end
        end)
        connect(UserInputService.InputChanged, function(i) if tracked and armed and ownsMove(tracked, i) then drag(Yqantg.P3D.pos(i, track).X) end end)
        connect(UserInputService.InputEnded, function(i) if tracked and ownsEnd(tracked, i) then finish() end end)
    end

    local function buttonRow(c, label, fn)
        local b = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 30), BackgroundColor3 = WHITE, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
            ClipsDescendants = true, LayoutOrder = nextLO(c), ZIndex = 33, Parent = c,
        })
        corner(b, 8)
        gradient(b, "BtnGrad").Rotation = 90
        local _, _, bh = glowStroke(b, 1.2, 70, 0.4, { idle = true, gate = function() return panelOpen end })
        local l = create("TextLabel", {
            BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = label, ZIndex = 35,
            TextColor3 = WHITE, TextSize = 11, Font = Enum.Font.GothamBold, Parent = b,
        })
        b.MouseEnter:Connect(function() bh.entry.on = true end)
        b.MouseLeave:Connect(function() bh.entry.on = false end)
        b.MouseButton1Down:Connect(function(x) ripple(b, x, scale, 0.82) end)
        b.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); fn() end)
        return b
    end

    local function setScale(s)
        Window._scale = math.clamp(math.floor(s * 20 + 0.5) / 20, 0.5, 1.5)
        scale.Scale = Window._scale
    end

    -- THEME (chips)
    local themeNames, seenTheme = {}, {}
    for _, n in ipairs(self.ThemeOrder or {}) do
        if self.Themes[n] and not seenTheme[n] then seenTheme[n] = true; themeNames[#themeNames + 1] = n end
    end
    local extraThemes = {}
    for n in pairs(self.Themes) do if not seenTheme[n] then extraThemes[#extraThemes + 1] = n end end
    table.sort(extraThemes)
    for _, n in ipairs(extraThemes) do themeNames[#themeNames + 1] = n end
    local themeCard = card("THEME")
    -- chips wrap into a 3-column grid so any number of themes fits
    local COLS, CHIP_H, CHIP_GAP = 3, 28, 6
    local rowsT = math.max(math.ceil(#themeNames / COLS), 1)
    local chipRow = create("Frame", { Size = UDim2.new(1, 0, 0, rowsT * CHIP_H + (rowsT - 1) * CHIP_GAP), BackgroundTransparency = 1, LayoutOrder = nextLO(themeCard), ZIndex = 33, Parent = themeCard })
    create("UIGridLayout", {
        CellSize = UDim2.new(1 / COLS, -(CHIP_GAP * (COLS - 1)) / COLS, 0, CHIP_H), CellPadding = UDim2.fromOffset(CHIP_GAP, CHIP_GAP),
        SortOrder = Enum.SortOrder.LayoutOrder, Parent = chipRow,
    })
    local themeBtns = {}
    for idx, n in ipairs(themeNames) do
        local b = create("TextButton", {
            BorderSizePixel = 0, AutoButtonColor = false, Text = "",
            LayoutOrder = idx, ZIndex = 34, Parent = chipRow,
        })
        bind(b, "BackgroundColor3", "Panel")
        corner(b, 8)
        local dot = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 8, .5, 0), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = self.Themes[n].Accent, BorderSizePixel = 0, ZIndex = 35, Parent = b })
        corner(dot, 5)
        create("UIStroke", { Thickness = 1, Color = Color3.fromRGB(120, 120, 128), Transparency = 0.4, Parent = dot })
        local tl = text(b, n, 11, "Text"); tl.Position = UDim2.fromOffset(24, 0); tl.Size = UDim2.new(1, -26, 1, 0); tl.ZIndex = 35
        themeBtns[n] = stroke(b, "Accent", 1.4, 1)
        b.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); Yqantg:SetTheme(n) end)
    end
    local function renderThemes() for n, st in pairs(themeBtns) do st.Transparency = (n == Yqantg.CurrentTheme) and 0.05 or 1 end end
    onTheme(renderThemes); renderThemes()

    -- INTERFACE
    local uiCard = card("INTERFACE")
    sliderRow(uiCard, "UI scale", 0.5, 1.5, 0.05, function() return Window._scale end, setScale, pct)
    sliderRow(uiCard, "3D depth", 0, 1.5, 0.05, function() return Yqantg.Depth end, function(v) Yqantg:SetDepth(v) end, pct)
    toggleRow(uiCard, "3D parallax", function() return Yqantg.Parallax end, function(b) Yqantg.Parallax = b end)
    toggleRow(uiCard, "Backdrop blur", function() return Yqantg.BlurEnabled end, function(b) Yqantg.BlurEnabled = b; Yqantg:_syncBlur() end)
    toggleRow(uiCard, "Tooltips", function() return Yqantg.Tooltips ~= false end, function(b) Yqantg.Tooltips = b end)

    -- SOUND & INPUT
    local sndCard = card("SOUND & INPUT")
    toggleRow(sndCard, "Sound cues", function() return Yqantg.SoundEnabled end, function(b) Yqantg.SoundEnabled = b end)
    toggleRow(sndCard, "Physics open / close", function() return Yqantg.PhysicsUI ~= false end, function(b) Yqantg.PhysicsUI = b end)
    toggleRow(sndCard, "Random click effects", function() return Yqantg.RandomFX ~= false end, function(b) Yqantg.RandomFX = b end)
    toggleRow(sndCard, "Hover sparkles", function() return Yqantg.RandomFXHover ~= false end, function(b) Yqantg.RandomFXHover = b end)
    sliderRow(sndCard, "Volume", 0, 1.5, 0.05, function() return Yqantg.SoundVolume or 1 end, function(v) Yqantg.SoundVolume = v end, pct)
    toggleRow(sndCard, "Block camera drag", function() return Yqantg.BlockInput end, function(b) Yqantg.BlockInput = b; Yqantg:_lock("refresh", false) end)

    -- MEMORY CLEANER
    local memCard = card("MEMORY CLEANER")
    local GREEN = Color3.fromRGB(255, 255, 255)
    local acT = 0
    local function fmtMB(x) return (x >= 10) and ("%.1f MB"):format(x) or ("%.2f MB"):format(x) end

    local memLbl = text(memCard, "", 10, "Text", Enum.Font.Code)
    memLbl.Size = UDim2.new(1, 0, 0, 14); memLbl.LayoutOrder = nextLO(memCard); memLbl.ZIndex = 33
    local pendLbl = text(memCard, "", 10, "SubText", Enum.Font.Code)
    pendLbl.Size = UDim2.new(1, 0, 0, 14); pendLbl.LayoutOrder = nextLO(memCard); pendLbl.ZIndex = 33
    local function memText()
        local lua = collectgarbage("count") / 1024
        local ok, cl = pcall(function() return game:GetService("Stats"):GetTotalMemoryUsageMb() end)
        memLbl.Text = (ok and tonumber(cl)) and ("Lua %s  ·  Client %.0f MB"):format(fmtMB(lua), cl) or ("Lua " .. fmtMB(lua))
        local s = ("Queued: %d"):format(Yqantg:GetPending())
        if Yqantg.AutoClean then s = s .. ("  ·  next auto in %ds"):format(math.max(0, math.ceil((Yqantg.AutoCleanInterval or 120) - acT))) end
        pendLbl.Text = s
    end
    memText()
    local memLast = 0
    animate(memLbl, function(t) if t - memLast >= 1 then memLast = t; memText() end end, function() return panelOpen end)

    -- big clean button: spinner -> checkmark
    local cleanBtn = create("TextButton", {
        Size = UDim2.new(1, 0, 0, 46), BackgroundColor3 = WHITE, BorderSizePixel = 0, AutoButtonColor = false, Text = "",
        ClipsDescendants = true, LayoutOrder = nextLO(memCard), ZIndex = 33, Parent = memCard,
    })
    corner(cleanBtn, 10)
    gradient(cleanBtn, "BtnGrad").Rotation = 90
    local _, _, cbh = glowStroke(cleanBtn, 1.2, 70, 0.4, { idle = true, gate = function() return panelOpen end })
    local flash = create("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = GREEN, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 34, Parent = cleanBtn })
    local slot = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 14, .5, 0), Size = UDim2.fromOffset(26, 26), BackgroundTransparency = 1, ZIndex = 35, Parent = cleanBtn })
    local spin = create("CanvasGroup", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, GroupTransparency = 0.45, ZIndex = 35, Parent = slot })
    for i = 1, 8 do
        local ang = math.rad((i - 1) * 45)
        local d = create("Frame", {
            AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5 + math.cos(ang) * .38, .5 + math.sin(ang) * .38),
            Size = UDim2.fromOffset(4, 4), BackgroundColor3 = WHITE, BackgroundTransparency = (i - 1) / 8 * 0.85,
            BorderSizePixel = 0, ZIndex = 36, Parent = spin,
        })
        corner(d, 2)
    end
    local chk = drawIcon(slot, "check", { size = 24, color = GREEN, z = 37, thick = 3 })
    chk.GroupTransparency = 1
    local chkScale = create("UIScale", { Scale = 0.2, Parent = chk })
    local cbMain = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(52, 7), Size = UDim2.new(1, -62, 0, 18), Text = "CLEAN MEMORY",
        TextColor3 = WHITE, TextSize = 12, Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 35, Parent = cleanBtn,
    })
    local cbSub = create("TextLabel", {
        BackgroundTransparency = 1, Position = UDim2.fromOffset(52, 25), Size = UDim2.new(1, -62, 0, 14), Text = "Free RAM · disconnect leaks · flush caches",
        TextColor3 = Color3.fromRGB(200, 200, 210), TextSize = 9, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left,
        TextTruncate = Enum.TextTruncate.AtEnd, ZIndex = 35, Parent = cleanBtn,
    })
    local prog = create("Frame", { Position = UDim2.new(0, 0, 1, -3), Size = UDim2.new(0, 0, 0, 3), BackgroundColor3 = WHITE, BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 36, Parent = cleanBtn })
    gradient(prog, "AccentGrad")

    local state, busy = "idle", false
    animate(spin, function(t) spin.Rotation = (t * 420) % 360 end, function() return state == "busy" and panelOpen end)

    local function runClean(auto)
        if busy or Yqantg._cleaning then return end
        busy = true; state = "busy"
        local animated = panelOpen
        cbMain.Text = auto and "AUTO CLEANING..." or "CLEANING..."
        tween(spin, 0.2, { GroupTransparency = 0 })
        prog.Size = UDim2.new(0, 0, 0, 3); prog.BackgroundTransparency = 0
        local rep = Yqantg:Clean(function(label, i, n)
            cbSub.Text = label .. "  (" .. i .. "/" .. n .. ")"
            tween(prog, animated and 0.4 or 0.05, { Size = UDim2.new((i - 1) / n + 0.5 / n, 0, 0, 3) })
        end, animated and 0.45 or 0)
        if not rep then busy = false; state = "idle"; return end
        -- done: spinner fades out while the check pops in
        state = "done"
        tween(prog, 0.25, { Size = UDim2.new(1, 0, 0, 3) })
        tween(spin, 0.25, { GroupTransparency = 1 })
        task.delay(0.12, function()
            tween(chk, 0.3, { GroupTransparency = 0 })
            tween(chkScale, 0.55, { Scale = 1 }, Enum.EasingStyle.Back)
        end)
        flash.BackgroundTransparency = 0.7
        tween(flash, 0.9, { BackgroundTransparency = 1 })
        cbMain.Text = "CLEANED"
        cbSub.Text = ("Freed %s  ·  %d handlers  ·  %d objects  ·  %d tasks  ·  %d caches"):format(fmtMB(rep.Freed), rep.Conns + rep.Dead, rep.Objects, rep.Tasks, rep.Caches)
        memText()
        Yqantg:_sfx("Toggle")
        if auto and rep.Freed >= 0.1 then
            Yqantg:Notify({ Title = "Auto Clear", Content = "Freed " .. fmtMB(rep.Freed) .. " of Lua memory", Type = "Success", Duration = 2.5 })
        end
        task.wait(animated and 2.4 or 0.2)
        tween(prog, 0.3, { BackgroundTransparency = 1 })
        tween(chk, 0.3, { GroupTransparency = 1 })
        tween(chkScale, 0.3, { Scale = 0.2 })
        tween(spin, 0.3, { GroupTransparency = 0.45 })
        cbMain.Text = "CLEAN MEMORY"
        cbSub.Text = "Free RAM · disconnect leaks · flush caches"
        state = "idle"; busy = false
        memText()
    end
    cleanBtn.MouseEnter:Connect(function() cbh.entry.on = true end)
    cleanBtn.MouseLeave:Connect(function() cbh.entry.on = false end)
    cleanBtn.MouseButton1Down:Connect(function(x) ripple(cleanBtn, x, scale, 0.82) end)
    cleanBtn.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); task.spawn(runClean, false) end)

    toggleRow(memCard, "Auto Clear", function() return Yqantg.AutoClean end, function(b) Yqantg.AutoClean = b; acT = 0; memText() end)
    sliderRow(memCard, "Auto Clear interval", 30, 600, 10, function() return Yqantg.AutoCleanInterval or 120 end,
        function(v) Yqantg.AutoCleanInterval = v; acT = 0 end, function(v) return v .. "s" end, true)
    connect(RunService.Heartbeat, function(dt)
        if not Yqantg.AutoClean or busy then return end
        acT = acT + dt
        if acT >= (Yqantg.AutoCleanInterval or 120) then acT = 0; task.spawn(runClean, true) end
    end)

    -- info: what exactly gets cleaned
    local INFO = {
        { "RAM / Memory Footprint", "Lua heap (shown above) shrinks as unused allocations are released." },
        { "Garbage Collection (GC)", 'collectgarbage("collect") runs twice to free unreachable data.' },
        { "Allocation / Deallocation", 'collectgarbage("count") before vs after = the amount freed.' },
        { "Memory Leak / Cyclic References", "Dropped references (nil assignment) let the GC free objects, including cycles." },
        { "Event handlers cleanup", "Connection:Disconnect() / unbind on dead + tracked connections." },
        { "Destroy()", "Tracked temporary Instances are destroyed." },
        { "task.cancel()", "Tracked background threads are cancelled." },
        { "Cache flushing / purging", "table.clear() on registered caches + library animator / row caches." },
        { "Weak tables", '__mode = "k" / "v" / "kv" entries vanish on GC (Yqantg:NewCache(mode)).' },
        { "Your script", "Yqantg:Track(conn | instance | thread | table)  ·  Yqantg:RegisterCleaner(name, fn)" },
    }
    local ITEM_H = 40
    local infoHead = create("TextButton", {
        Size = UDim2.new(1, 0, 0, 28), BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = nextLO(memCard), ZIndex = 33, Parent = memCard,
    })
    bind(infoHead, "BackgroundColor3", "Panel")
    corner(infoHead, 8)
    local ihl = text(infoHead, "What gets cleaned", 11, "Text", Enum.Font.GothamBold)
    ihl.Position = UDim2.fromOffset(10, 0); ihl.Size = UDim2.new(1, -40, 1, 0); ihl.ZIndex = 34
    local ihIcon = drawIcon(infoHead, "right", { size = 12, color = "SubText", z = 34, thick = 1.8, pos = UDim2.new(1, -16, .5, 0) })
    local infoBody = create("Frame", {
        Size = UDim2.new(1, 0, 0, 0), BackgroundTransparency = 1, ClipsDescendants = true, Visible = false,
        LayoutOrder = nextLO(memCard), ZIndex = 33, Parent = memCard,
    })
    create("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = infoBody })
    for idx, it in ipairs(INFO) do
        local r = create("Frame", { Size = UDim2.new(1, 0, 0, ITEM_H), BackgroundTransparency = 1, LayoutOrder = idx, ZIndex = 33, Parent = infoBody })
        local dot = create("Frame", { Position = UDim2.fromOffset(2, 6), Size = UDim2.fromOffset(5, 5), BorderSizePixel = 0, ZIndex = 34, Parent = r })
        bind(dot, "BackgroundColor3", "Accent")
        corner(dot, 3)
        local t1 = text(r, it[1], 11, "Text", Enum.Font.GothamBold)
        t1.Position = UDim2.fromOffset(14, 0); t1.Size = UDim2.new(1, -14, 0, 14); t1.ZIndex = 34
        local t2 = text(r, it[2], 9, "SubText", Enum.Font.Gotham)
        t2.Position = UDim2.fromOffset(14, 15); t2.Size = UDim2.new(1, -14, 0, 24); t2.ZIndex = 34
        t2.TextWrapped = true; t2.TextTruncate = Enum.TextTruncate.None; t2.TextYAlignment = Enum.TextYAlignment.Top
    end
    local infoOpen = false
    infoHead.MouseButton1Click:Connect(function()
        Yqantg:_sfx("Click")
        infoOpen = not infoOpen
        tween(ihIcon, 0.3, { Rotation = infoOpen and 90 or 0 }, Enum.EasingStyle.Back)
        if infoOpen then
            infoBody.Visible = true
            tween(infoBody, 0.4, { Size = UDim2.new(1, 0, 0, #INFO * ITEM_H) })
        else
            tween(infoBody, 0.3, { Size = UDim2.new(1, 0, 0, 0) }).Completed:Connect(function()
                if not infoOpen then infoBody.Visible = false end
            end)
        end
    end)

    -- RESET + info
    local defaults = {
        theme = self.CurrentTheme, scale = base, depth = Yqantg.Depth, par = Yqantg.Parallax, blur = Yqantg.BlurEnabled,
        snd = Yqantg.SoundEnabled, phy = Yqantg.PhysicsUI, rfx = Yqantg.RandomFX, rfh = Yqantg.RandomFXHover, vol = Yqantg.SoundVolume or 1, block = Yqantg.BlockInput, tips = Yqantg.Tooltips ~= false, bg = 0.6, auto = false, autoInt = 120,
    }
    local function resetAll()
        Yqantg:SetTheme(defaults.theme)
        setScale(defaults.scale)
        Yqantg:SetDepth(defaults.depth)
        Yqantg.Parallax = defaults.par
        Yqantg.BlurEnabled = defaults.blur; Yqantg:_syncBlur()
        Yqantg.SoundEnabled = defaults.snd
        Yqantg.PhysicsUI = defaults.phy
        Yqantg.RandomFX = defaults.rfx; Yqantg.RandomFXHover = defaults.rfh
        Yqantg.SoundVolume = defaults.vol
        Yqantg.BlockInput = defaults.block; Yqantg:_lock("refresh", false)
        Yqantg.Tooltips = defaults.tips
        Yqantg.AutoClean = defaults.auto; Yqantg.AutoCleanInterval = defaults.autoInt; acT = 0
        Window:SetBackgroundTransparency(defaults.bg)
        for _, f in ipairs(refreshers) do f() end
    end
    local footCard = card(nil)
    buttonRow(footCard, "RESET ALL SETTINGS", resetAll)
    local sup = Compat.report()
    local function onoff(b) return b and "on" or "off" end
    local credit = text(footCard, (cfg.Brand or "Yqantg UI") .. "  ·  v" .. self.Version, 10, "SubText", Enum.Font.GothamBold)
    credit.Size = UDim2.new(1, 0, 0, 12); credit.LayoutOrder = nextLO(footCard); credit.TextXAlignment = Enum.TextXAlignment.Center; credit.ZIndex = 33
    local info = text(footCard, ("%s  ·  files %s  ·  images %s  ·  clipboard %s"):format(sup.Executor, onoff(sup.Files), onoff(sup.Assets), onoff(sup.Clipboard)), 9, "SubText", Enum.Font.Gotham)
    info.Size = UDim2.new(1, 0, 0, 24); info.LayoutOrder = nextLO(footCard); info.TextXAlignment = Enum.TextXAlignment.Center
    info.TextWrapped = true; info.TextYAlignment = Enum.TextYAlignment.Top; info.ZIndex = 33

    -- open / close
    local pscale = create("UIScale", { Scale = 1, Parent = panel })
    local ptok = 0
    setPanel = function(state)
        if state == panelOpen then return end
        panelOpen = state
        ptok = ptok + 1
        if state and Window._galleryFill and not Window._galleryDone then Window._galleryDone = true; Window._galleryFill() end
        local my = ptok
        if state then
            panel.Size = UDim2.fromOffset(PW, math.clamp(fs.Y.Offset - TOP - 22, 160, 430))
            gt(panel, 1); pscale.Scale = 0.55
            panel.Position = UDim2.new(.5, 0, 0, TOP - 6)
            panel.Visible = true; scrim.Visible = true
            scroll.CanvasPosition = Vector2.new(0, 0)
            tween(panel, 0.25, { GroupTransparency = 0 })
            tween(panel, 0.5, { Position = UDim2.new(.5, 0, 0, TOP + 10) }, Enum.EasingStyle.Back)
            tween(pscale, 0.5, { Scale = 1 }, Enum.EasingStyle.Back)
        else
            scrim.Visible = false
            tween(panel, 0.18, { GroupTransparency = 1 })
            tween(pscale, 0.2, { Scale = 0.85 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            tween(panel, 0.2, { Position = UDim2.new(.5, 0, 0, TOP) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            task.delay(0.21, function() if my == ptok then panel.Visible = false end end)
        end
        applyGear()
    end
    scrim.MouseButton1Click:Connect(function() setPanel(false) end)
    pClose.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); setPanel(false) end)

    ------------------------------------------------ 3 dots: 3D styles + split layouts, auto save
    ;(function()
        local layouts = { "1 Block", "3 Blocks", "4 · Right", "4 · Left", "4 · Bottom" }
        local outline = {}
        for n, f in ipairs({ top, side, content }) do
            outline[n] = create("UIStroke", { Thickness = 1.4, Color = Color3.fromRGB(200, 200, 206), Enabled = false,
                ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = f })
        end
        local old = { main = Main.BackgroundTransparency, content = content.BackgroundTransparency,
            side = side.Position, cpos = content.Position, clip = Main.ClipsDescendants }

        local dock = create("Frame", { BackgroundColor3 = Color3.fromRGB(12, 12, 14), BorderSizePixel = 0, Visible = false, ZIndex = 8, Parent = Root })
        create("UICorner", { CornerRadius = UDim.new(0, 12), Parent = dock })
        create("UIStroke", { Thickness = 1.4, Color = Color3.fromRGB(200, 200, 206), Parent = dock })
        local list = create("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center,
            VerticalAlignment = Enum.VerticalAlignment.Center, Parent = dock })

        local function setLayout(n)
            n = layouts[n] and n or 1
            Yqantg.Layout3D = n
            local split = n > 1
            Main.BackgroundTransparency = split and 1 or old.main
            Main.ClipsDescendants = not split and old.clip
            slab.Visible, slab2.Visible, glow.Enabled = not split, not split, not split
            side.Position = split and UDim2.fromOffset(-14, 12) or old.side
            content.Position = split and UDim2.new(old.cpos.X.Scale, old.cpos.X.Offset, 0, 12) or old.cpos
            content.BackgroundColor3 = resolve("Panel")
            content.BackgroundTransparency = split and 0.04 or old.content
            for _, o in ipairs(outline) do o.Enabled = split end
            dock.Visible = n > 2 and not Window.Minimized
            local under = n == 5
            list.FillDirection = under and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical
            dock.Size = under and UDim2.fromOffset(250, 44) or UDim2.fromOffset(58, 190)
            dock.AnchorPoint = Vector2.new(under and .5 or (n == 4 and 1 or 0), 0)
            dock.Position = under and UDim2.new(.5, 0, 1, 20) or (n == 4 and UDim2.fromOffset(-26, TOP + 12) or UDim2.new(1, 12, 0, TOP + 12))
        end

        local function dockButton(label, fn)
            local b = create("TextButton", { Size = UDim2.fromOffset(52, 38), BackgroundColor3 = Color3.fromRGB(34, 34, 38),
                BorderSizePixel = 0, Text = label, TextSize = 11, Font = Enum.Font.GothamBold,
                TextColor3 = Color3.new(1, 1, 1), ZIndex = 9, Parent = dock })
            create("UICorner", { CornerRadius = UDim.new(0, 8), Parent = b })
            b.MouseButton1Click:Connect(fn)
        end
        dockButton("Style", function() Yqantg.Style3D = (Yqantg.Style3D or 1) % #Yqantg.P3D.styles + 1 end)
        dockButton("Split", function() setLayout((Yqantg.Layout3D or 1) % #layouts + 1) end)
        dockButton("Size", function() setScale(Window._scale >= 1.1 and 0.6 or Window._scale + 0.1) end)
        dockButton("Hide", function() Window:Toggle() end)

        local menu = create("ScrollingFrame", { Visible = false, ZIndex = 60, BorderSizePixel = 0, BackgroundColor3 = Color3.fromRGB(10, 10, 12),
            AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, TOP + 4), Size = UDim2.new(0, 280, 1, -TOP - 12),
            ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = Main })
        create("UIStroke", { Thickness = 1.4, Color = Color3.fromRGB(200, 200, 206), Parent = menu })
        create("UIGridLayout", { CellSize = UDim2.fromOffset(130, 30), CellPadding = UDim2.fromOffset(6, 6),
            SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center, Parent = menu })
        local order, marks = 0, {}
        local function mark()
            for b, isOn in pairs(marks) do
                local on = isOn()
                b.BackgroundColor3 = on and Color3.fromRGB(240, 240, 242) or Color3.fromRGB(32, 32, 36)
                b.TextColor3 = on and Color3.new(0, 0, 0) or Color3.new(1, 1, 1)
            end
        end
        local function item(label, isOn, pick)
            order = order + 1
            local b = create("TextButton", { LayoutOrder = order, ZIndex = 61, BorderSizePixel = 0, AutoButtonColor = false,
                Text = label, TextSize = 12, Font = Enum.Font.GothamBold, Parent = menu })
            create("UICorner", { CornerRadius = UDim.new(0, 7), Parent = b })
            marks[b] = isOn
            b.MouseButton1Click:Connect(function() pick(); mark() end)
        end
        for n, st in ipairs(Yqantg.P3D.styles) do
            item(st[1], function() return (Yqantg.Style3D or 1) == n end, function() Yqantg.Style3D = n end)
        end
        for n, name in ipairs(layouts) do
            item("▣ " .. name, function() return (Yqantg.Layout3D or 1) == n end, function() setLayout(n) end)
        end

        local dots = topButton(42)
        for x = -6, 6, 6 do bar(dots, x, 0, 3, 3) end
        dots.MouseButton1Click:Connect(function() menu.Visible = not menu.Visible; mark() end)

        -- auto save / auto load: poll, so every control is covered
        local path = Yqantg.ConfigFolder .. "/ui_settings.json"
        local keys = { "Depth", "Parallax", "BlurEnabled", "SoundEnabled", "PhysicsUI", "RandomFX", "RandomFXHover",
            "SoundVolume", "BlockInput", "Tooltips", "AutoClean", "AutoCleanInterval", "Effects3D", "Style3D", "Layout3D" }
        local function snapshot()
            local d = { theme = Yqantg.CurrentTheme, scale = Window._scale, bg = Window._bgAlpha }
            for _, k in ipairs(keys) do d[k] = Yqantg[k] end
            return d
        end
        local function same(a, b)
            for k, v in pairs(a) do if b[k] ~= v then return false end end
            for k, v in pairs(b) do if a[k] ~= v then return false end end
            return true
        end
        task.spawn(function()
            task.wait(0.2)
            local ok, d = pcall(function() return HttpService:JSONDecode(Compat.readfile(path)) end)
            if ok and type(d) == "table" then
                for _, k in ipairs(keys) do if d[k] ~= nil then Yqantg[k] = d[k] end end
                if d.theme then Yqantg:SetTheme(d.theme) end
                if d.scale then setScale(d.scale) end
                if d.bg then Window:SetBackgroundTransparency(d.bg) end
                Yqantg:SetDepth(Yqantg.Depth)
                Yqantg:_syncBlur()
                for _, f in ipairs(refreshers) do pcall(f) end
            end
            setLayout(Yqantg.Layout3D or 1)
            local last = snapshot()
            while not Yqantg._unloaded and Root.Parent do
                task.wait(1)
                local now = snapshot()
                dock.Visible = (Yqantg.Layout3D or 1) > 2 and not Window.Minimized
                if not same(now, last) then
                    last = now
                    pcall(function() Compat.writefile(path, HttpService:JSONEncode(now)) end)
                end
            end
        end)
    end)()

    ------------------------------------------------ window methods (3D open / close)
    local popItems, hdrBtns = {}, {}
    for _, b in ipairs({ avatar, closeBtn, minBtn, gearBtn }) do
        popItems[#popItems + 1] = create("UIScale", { Parent = b })
        hdrBtns[#hdrBtns + 1] = b
    end

    local restPos
    local tok = 0

    -- centre of the mini orb in the gui's own coordinates (nil when there is no orb)
    local function orbCenter()
        local o = Window._orb
        if not (o and o.Parent) then return nil end
        local gs = gui.AbsoluteSize
        if gs.X < 2 then
            local c = workspace.CurrentCamera
            gs = c and c.ViewportSize or Vector2.new(800, 600)
        end
        local p, sz = o.Position, o.Size
        return UDim2.fromOffset(p.X.Scale * gs.X + p.X.Offset + sz.X.Offset / 2, p.Y.Scale * gs.Y + p.Y.Offset + sz.Y.Offset / 2)
    end

    -- ===== entrance choreography: header buttons -> title -> sidebar tabs -> the page itself =====
    -- first boot: waits until the script that owns the window has finished building it (quiet for 0.2s)
    -- re-open: plays right away while the window is still flying in
    local Ent = {}
    do
        local lastBuild = os.clock()
        Root.DescendantAdded:Connect(function() lastBuild = os.clock() end)

        local function tabScale(t) return t.Button and t.Button:FindFirstChild("TabPress") end

        -- everything visible at its final state (also the failsafe if the entrance ever errors)
        function Ent.settle()
            Yqantg._hold = false
            for _, p in ipairs(popItems) do p.Scale = 1 end
            title.MaxVisibleGraphemes = -1; subtitle.MaxVisibleGraphemes = -1
            for _, t in ipairs(Window.Tabs) do
                local us = tabScale(t)
                if us then us.Scale = 1 end
            end
            local tab = Window.ActiveTab
            if tab and tab._secs then for _, sc in ipairs(tab._secs) do sc.Scale = 1 end end
        end

        -- hidden start state (runs before the window becomes visible, so nothing flashes)
        function Ent.prep()
            for _, p in ipairs(popItems) do p.Scale = 0.001 end
            title.MaxVisibleGraphemes = 0; subtitle.MaxVisibleGraphemes = 0
            for _, t in ipairs(Window.Tabs) do
                local us = tabScale(t)
                if us then us.Scale = 0.001 end
            end
            local tab = Window.ActiveTab
            if tab and tab._secs then for _, sc in ipairs(tab._secs) do sc.Scale = 0.001 end end
        end

        function Ent.chrome(base)
            for i, p in ipairs(popItems) do
                task.delay(base + (i - 1) * 0.06, function()
                    if FX.phys.on() then
                        FX.phys.drop(hdrBtns[i], { pop = p, drop = 56 + math.random(0, 30), bounce = 0.42, tilt = 9, hfb = 28 })
                    else
                        tween(p, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)
                    end
                end)
            end
            FX.typeText(title, base + 0.05)
            FX.typeText(subtitle, base + 0.25)
            for i, t in ipairs(Window.Tabs) do
                local us = tabScale(t)
                if us then
                    us.Scale = 0.001
                    task.delay(base + 0.1 + math.min(i - 1, 8) * 0.06, function()
                        if FX.phys.on() and t.Button then
                            FX.phys.drop(t.Button, { pop = us, drop = 60 + math.random(0, 24), bounce = 0.38, tilt = 4 })
                        else
                            tween(us, 0.6, { Scale = 1 }, Enum.EasingStyle.Back)
                        end
                        FX.shine(t.Button, 0.6)
                    end)
                end
            end
        end

        -- outro: everything loses its footing and falls (the bottom of the page lets go first)
        function Ent.out()
            local P = FX.phys
            if not P.on() then return 0 end
            for i, b in ipairs(hdrBtns) do P.fall(b, { pop = popItems[i], wait = math.random() * 0.1, fall = 260, hfb = 28 }) end
            for i, t in ipairs(Window.Tabs) do
                local us = tabScale(t)
                if us and t.Button and i <= 14 then P.fall(t.Button, { pop = us, wait = 0.02 * i + math.random() * 0.05, fall = 420 }) end
            end
            local tab = Window.ActiveTab
            if tab and tab._bodies then
                local list = tab:_bodies()
                local n = math.min(#list, 90)
                for i = 1, n do
                    local it = list[i]
                    P.fall(it.inst, { pop = it.pop, wait = (1 - i / n) * 0.2 + math.random() * 0.07, fall = 560, hfb = it.kind == "sec" and 140 or 36 })
                end
            end
            return 0.26
        end

        function Ent.play(my, first)
            local ok = pcall(function()
                if first then
                    local t0 = os.clock()
                    repeat
                        task.wait(0.05)
                    until my ~= tok or (os.clock() - t0 > 0.4 and os.clock() - lastBuild > 0.2) or os.clock() - t0 > 3
                else
                    task.wait(0.14)
                end
                Yqantg._hold = false
                if my ~= tok or not Window.Visible then Yqantg.P3D.veil(false); return end
                if first and Yqantg.Panel3D and Yqantg.PieceAssemble then
                    Ent.settle()                  -- everything in its final state ...
                    task.wait(0.35)
                    Yqantg.P3D.assemble(Window._scale, function(a)
                        Main.GroupTransparency = 1 - a
                        introV.Value = a
                    end)       -- ... then the 4 pieces fly together
                    return
                end
                Yqantg.P3D.veil(false)
                Yqantg._menuShown = true
                Ent.chrome(0)
                if Window.ActiveTab then Window.ActiveTab:_cascade(0.14) end
            end)
            if not ok then Yqantg.P3D.veil(false); Ent.settle() end
        end

        task.delay(10, function() if Yqantg._hold then Ent.settle() end end)   -- watchdog
    end

    local function intro()
        tok = tok + 1
        local my = tok
        FX.phys.restoreAll()                               -- cancel any fall that was still running
        local PHY = FX.phys.on()
        restPos = restPos or Root.Position
        Root.Visible = true
        -- smooth + light: one scale/move/fade, nothing else animates while it plays
        Window._busy = true
        Window._settled = false
        task.delay((PHY and not orbCenter()) and 0.95 or 0.4, function() if my == tok then Window._busy = false; Window._settled = true end end)
        local from = orbCenter()
        Root.Rotation = 0
        Root.Position = from or UDim2.new(restPos.X.Scale, restPos.X.Offset, restPos.Y.Scale, restPos.Y.Offset + 16)
        scale.Scale = Window._scale * (from and 0.12 or 0.92)
        gt(Main, 1)
        introV.Value = 1
        title.TextTransparency = 0; subtitle.TextTransparency = 0
        for _, t in ipairs(Window.Tabs) do t.Label.TextTransparency = 0 end
        local firstBoot = Yqantg._hold == true
        if firstBoot and Yqantg.Panel3D then Yqantg.P3D.veil(true) end
        Ent.prep()                                         -- chrome + page start hidden ...
        task.spawn(Ent.play, my, firstBoot)                -- ... and then fly in one after another
        tween(Main, 0.22, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
        tween(scale, 0.34, { Scale = Window._scale }, Enum.EasingStyle.Quint)
        if PHY and not from and not (firstBoot and Yqantg.Panel3D) then
            Root.Position = restPos                         -- the window itself drops in from above and bounces
            FX.phys.drop(Root, { free = true, drop = 340, bounce = 0.3, tilt = 2.2, g = 3400, land = false })
        else
            tween(Root, 0.34, { Position = restPos }, Enum.EasingStyle.Quint)
        end
        Yqantg:_syncBlur()
        Yqantg:_sfx("Open")
        if Yqantg.Island ~= false and HY() then
            pcall(function() Yqantg:IslandShow(tostring(cfg.Title or "Yqantg Hub"), "Menu opened", 2) end)
        end
    end

    local function outro()
        Yqantg:_lock("hover" .. tostring(Window), false)
        tok = tok + 1
        local my = tok
        if Window._settled ~= false then restPos = Root.Position end
        Window._busy = true
        setPanel(false)
        local PHY = FX.phys.on()
        local dly = PHY and Ent.out() or 0                 -- buttons, tabs and rows fall first ...
        local to = orbCenter()
        local hideT = 0.3
        local function shell()
            tween(Main, 0.2, { GroupTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            tween(scale, 0.26, { Scale = Window._scale * (to and 0.12 or 0.92) }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
            tween(Root, 0.26, {
                Position = to or UDim2.new(restPos.X.Scale, restPos.X.Offset, restPos.Y.Scale, restPos.Y.Offset + 16),
            }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
        end
        if not PHY then
            shell()
        elseif to then
            hideT = dly + 0.3                              -- ... then the shell flies into the orb
            task.delay(dly, function() if my == tok then shell() end end)
        else
            local gh = gui.AbsoluteSize.Y
            if gh < 2 then gh = 800 end
            -- ... then the window itself loses its footing and drops off the screen
            FX.phys.fall(Root, { free = true, wait = dly, fall = math.max(gh - Root.AbsolutePosition.Y, 320) + 60, g = 3800, spin = 14 })
            hideT = dly + 0.72
        end
        Window._outroDelay = hideT - 0.3
        Yqantg:_syncBlur()
        Yqantg:_sfx("Close")
        if Yqantg.Island ~= false and HY() and not Window._removing then
            pcall(function() Yqantg:IslandShow(tostring(cfg.Title or "Yqantg Hub"), "Hidden  ·  tap the mini to reopen", 2) end)
        end
        task.delay(hideT, function()
            if my ~= tok then return end
            Root.Visible = false
            Window._busy = false
            FX.phys.restoreAll()
            Root.Rotation = 0
            Root.Position = restPos
            scale.Scale = Window._scale
        end)
    end

    function Window:Toggle(state)
        if Window._removing or Window._removed or Window._confirm then return end
        if state == nil then state = not Window.Visible end
        if state == Window.Visible then return end
        Window.Visible = state
        if state then intro() else outro() end
    end

    -- minimize: collapses to a floating top bar (bobs in the air, drag it anywhere);
    -- restore: the window flies back to the exact spot it had before minimizing
    local savedPos
    animate(Main, function(t)
        Main.Position = UDim2.fromOffset(0, math.sin(t * 2.2) * 3)
        Main.Rotation = math.sin(t * 1.6) * 1.4
    end, function() return Window.Minimized end)

    function Window:Minimize()
        Window.Minimized = not Window.Minimized
        Yqantg:_syncBlur()   -- minimized = no blur, restored = blur again
        setPanel(false)
        Yqantg:_sfx("Click")
        grip.Visible = not Window.Minimized and not FL()
        if Window.Minimized then
            savedPos = Root.Position
            tween(liftV, 0.25, { Value = 12 })
            task.delay(0.3, function() tween(liftV, 0.6, { Value = 0 }, Enum.EasingStyle.Bounce) end)
            tween(Body, 0.2, { GroupTransparency = 1 })
            task.delay(0.12, function()
                if Window.Minimized then
                    tween(Root, 0.5, { Size = UDim2.fromOffset(fs.X.Offset, TOP) }, Enum.EasingStyle.Back)
                end
            end)
            task.delay(0.2, function() if Window.Minimized then Body.Visible = false end end)
        else
            Body.Visible = true
            Root.Rotation = -6
            tween(Main, 0.4, { Position = UDim2.fromOffset(0, 0), Rotation = 0 }, Enum.EasingStyle.Quad)
            tween(liftV, 0.25, { Value = 14 })
            task.delay(0.3, function() tween(liftV, 0.6, { Value = 0 }, Enum.EasingStyle.Bounce) end)
            -- float back to the old place while growing back to full size
            tween(Root, 0.75, { Size = fs, Position = savedPos or Root.Position, Rotation = 0 }, Enum.EasingStyle.Back)
            task.delay(0.3, function()
                if not Window.Minimized then
                    tween(Body, 0.35, { GroupTransparency = 0 })
                    if Window.ActiveTab then Window.ActiveTab:_cascade(0) end
                end
            end)
        end
    end

    -- X button: the window flies into the mini orb and stays there; tap the orb (or the toggle key) to reopen.
    -- Use Window:Destroy() if you really want it gone.
    function Window:Close()
        if not Window.Visible then return end
        if Window._makeOrb then Window._makeOrb() end   -- guarantee a mini exists, even if ToggleButton = false
        Window:Toggle(false)
        if Window._orbPop then task.delay(0.3 + (Window._outroDelay or 0), Window._orbPop) end
    end

    function Window:Destroy()
        Window._removed = true
        Window.Visible = false
        if Window._confirm then pcall(Window._confirm) end
        if Window._orb then Window._orb:Destroy() end
        Root:Destroy()
        for i = #Yqantg.Windows, 1, -1 do if Yqantg.Windows[i] == Window then table.remove(Yqantg.Windows, i) end end
        Yqantg:_lock("hover" .. tostring(Window), false)
        Yqantg:_lock("press" .. tostring(Window), false)
        Yqantg:_syncBlur()
        if #Yqantg.Windows == 0 then pcall(function() Yqantg:_destroyIsland() end) end   -- last window gone: Dynamic Island goes too
    end
    function Window:SetTitle(s, sub) title.Text = s or title.Text; task.delay(0.05, fitHeader); if Window._plateLbl and s then Window._plateLbl.Text = "//  " .. string.upper(tostring(s)) end; if sub then subtitle.Text = "●  " .. sub; task.delay(0.05, fitHeader) end end
    function Window:Notify(o) Yqantg:Notify(o) end

    -- background image (id / url / "anime"); transparency 0 = solid image, 1 = invisible
    Window._bgAlpha = 0.6
    Window._panels = {}
    function Window:_glass()
        local fl = FL()
        local on = bgImg.Visible or HY()
        local function rim(f, enabled)
            local st = f and f:FindFirstChildOfClass("UIStroke")
            if st then st.Enabled = enabled end
        end
        Main.BackgroundTransparency = HY() and 1 or 0
        if Window._pill and not Window._pillGlass then Window._pill.BackgroundTransparency = fl and 1 or 0.22; rim(Window._pill, not fl) end
        for _, p in ipairs(Window._panels) do
            if p.frame.Parent and not p.glass then            -- glass sections draw themselves (gradient fill + rim)
                p.frame.BackgroundTransparency = (p.clear or fl) and 1 or (on and 0.35 or 0)
                rim(p.frame, not fl)
            end
        end
        if not Window._sideGlass then
            side.BackgroundTransparency = fl and 1 or (on and 0.22 or 0)
            rim(side, not fl)
        end
        top.BackgroundTransparency  = HY() and 1 or (on and 0.25 or 0)
        if HY() then content.BackgroundTransparency = fl and 1 or (Yqantg.Hex and 0.9 or 0.3); rim(content, not fl) end
    end
    function Window:SetBackgroundTransparency(t)
        Window._bgAlpha = math.clamp(tonumber(t) or 0.6, 0, 1)
        if bgImg.Visible then tween(bgImg, 0.25, { ImageTransparency = Window._bgAlpha }) end
        if Window._bgLabel then Window._bgLabel.Text = math.floor((1 - Window._bgAlpha) * 100 + 0.5) .. "%" end
    end
    function Window:SetBackground(src, transparency)
        if Yqantg.Panel3D then src = nil end   -- pictures behind text hurt readability
        if transparency ~= nil then Window:SetBackgroundTransparency(transparency) end
        if not src then
            bgImg.Visible = false; bgImg.Image = ""; Window:_glass(); return
        end
        Yqantg:_image(src, function(asset)
            if not bgImg.Parent then return end
            bgImg.Image = asset
            bgImg.Visible = not FL()
            bgImg.ImageTransparency = 1
            Window:_glass()
            tween(bgImg, 0.5, { ImageTransparency = Window._bgAlpha })
        end)
    end

    -- BUILT-IN mascot (locked: not configurable from example / scripts).
    -- Anime girl peeks out from behind the LEFT edge of the window, no frame / no border,
    -- and moves with the UI: parallax with the cursor, lift while dragging, bob when minimized.
    -- Click her and she hops.
    local MASCOT = {
        Image = "https://raw.githubusercontent.com/anhyeeuemnhieulam-ai/makingkiba/refs/heads/main/2770-removebg-preview.png",
        Size  = 150,   -- picture size
        Show  = 100,   -- how many px stick out of the left edge (rest hides behind the window)
        Y     = 64,    -- distance from the window's top edge
    }
    if Yqantg.Panel3D or Yqantg.Decor == false or cfg.Decor == false then
        local sz, show = MASCOT.Size, MASCOT.Show
        local holder = create("Frame", {
            Name = "Mascot", AnchorPoint = Vector2.new(0, 0),
            Position = UDim2.fromOffset(-show, MASCOT.Y), Size = UDim2.fromOffset(sz, sz),
            BackgroundTransparency = 1, ZIndex = 1, Parent = Root,   -- below the window face (ZIndex 2) = peeks from behind
        })
        local pic = create("ImageButton", {
            Name = "Pic", AnchorPoint = Vector2.new(.5, 1), Position = UDim2.fromScale(.5, 1), Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1, AutoButtonColor = false, ImageTransparency = 1,
            ScaleType = Enum.ScaleType.Fit, BorderSizePixel = 0, ZIndex = 1, Parent = holder,   -- no corner, no stroke
        })
        Yqantg:_image(MASCOT.Image, function(asset)
            if not pic.Parent then return end
            pic.Image = asset
            tween(pic, 0.5, { ImageTransparency = 0 })
        end)

        local hop = 0
        animate(holder, function(t)
            local k = Yqantg.Depth
            -- same motion as the UI layers: slides against the cursor + lifts while dragging
            local ox = -par.x * 12 * k
            local oy = -par.y * 8 * k - liftV.Value * 0.6 * k
            local rot = 0
            -- same bob as the minimized window
            if Window.Minimized then
                oy = oy + math.sin(t * 2.2) * 3
                rot = math.sin(t * 1.6) * 1.4
            end
            holder.Position = UDim2.fromOffset(-show + ox, MASCOT.Y + oy)
            holder.Rotation = rot
            holder.Visible = not Window.Minimized
            -- idle breathing
            pic.Rotation = math.sin(t * 1.1) * 2
            pic.Size = UDim2.new(1, 0, 1 + math.sin(t * 2.2) * 0.025, 0)
            if hop > 0 then
                hop = math.max(0, hop - 0.12)
                pic.Position = UDim2.new(.5, 0, 1, -math.sin((1 - hop) * math.pi) * sz * 0.25)
            else
                pic.Position = UDim2.fromScale(.5, 1)
            end
        end, vgate)
        pic.MouseButton1Click:Connect(function()
            if hop <= 0 then hop = 1; Yqantg:_sfx("Click") end
        end)
    end

    minBtn.MouseButton1Click:Connect(function() Window:Minimize() end)
    ------------------------------------------------ X button: centred confirm dialog -> remove the UI
    -- Only the interface is removed. Nothing is unloaded: connections, loops and every feature that is
    -- switched ON keep running exactly as before (use Yqantg:Unload() if you ever want to stop everything).
    -- Texts can be overridden from CreateWindow: RemoveTitle / RemoveBody / RemoveConfirm / RemoveCancel
    local DANGER, DANGER_D = Color3.fromRGB(255, 84, 98), Color3.fromRGB(58, 12, 20)

    function Window:Remove()
        if Window._removed or Window._removing then return end
        Window._removing = true
        if Window._orb then pcall(function() Window._orb:Destroy() end); Window._orb = nil end
        Window._makeOrb = nil                      -- Close() must not bring the mini back
        local function finish()
            Window:Destroy()
            pcall(function()
                Yqantg:Notify({ Title = cfg.RemoveDoneTitle or "UI removed", Content = cfg.RemoveDoneBody or "Active features keep running.", Type = "Success" })
            end)
        end
        if Window.Visible then
            Window.Visible = false
            outro()                                -- same fall / fade as closing, but no mini to fly into
            task.delay((Window._outroDelay or 0) + 0.5, finish)
        else
            finish()
        end
    end

    function Window:ConfirmRemove()
        if Window._removed or Window._removing or Window._confirm then return end
        Yqantg:_sfx("Click")
        local W, H = 330, 184
        local gs = gui.AbsoluteSize
        if gs.X < 50 or gs.Y < 50 then
            local c = workspace.CurrentCamera
            gs = c and c.ViewportSize or Vector2.new(800, 450)
        end
        local base = math.min(Window._scale or 1, (gs.X - 24) / W, (gs.Y - 24) / H)
        local hw, hh = W * base / 2 + 8, H * base / 2 + 8
        -- centre of the menu (falls back to the centre of the screen)
        local cx, cy = gs.X / 2, gs.Y / 2
        pcall(function()
            if Root.Visible and not Window.Minimized then
                local a, sz = Root.AbsolutePosition - gui.AbsolutePosition, Root.AbsoluteSize
                cx = math.clamp(a.X + sz.X / 2, hw, math.max(gs.X - hw, hw))
                cy = math.clamp(a.Y + sz.Y / 2, hh, math.max(gs.Y - hh, hh))
            end
        end)

        -- dim layer: swallows clicks, tapping it = Cancel
        local dim = create("TextButton", {
            Name = "YqantgConfirmDim", AutoButtonColor = false, Text = "", BorderSizePixel = 0,
            BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1,
            Position = UDim2.new(0, 0, 0, -120), Size = UDim2.new(1, 0, 1, 240), ZIndex = 400, Active = true, Parent = gui,
        })
        local holder = create("Frame", {
            Name = "YqantgConfirm", AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromOffset(cx, cy),
            Size = UDim2.fromOffset(W, H), BackgroundTransparency = 1, ZIndex = 401, Parent = gui,
        })
        local hScale = create("UIScale", { Scale = base * 0.82, Parent = holder })
        softShadow(holder, { offset = 10, spread = 50, transparency = 0.3, z = 400 })
        local card = create("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, Active = true, ZIndex = 401, Parent = holder })
        card.BackgroundColor3 = resolve("Panel")
        corner(card, 14)
        create("UIStroke", { Thickness = 1.2, Color = resolve("Stroke"), Transparency = 0.15, Parent = card })

        -- accent hairline on top
        local hair = create("Frame", {
            AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 0), Size = UDim2.new(1, -44, 0, 2),
            BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 402, Parent = card,
        })
        create("UIGradient", { Color = resolve("AccentGrad"), Parent = hair })

        -- warning badge
        local ic = create("Frame", {
            AnchorPoint = Vector2.new(.5, 0), Position = UDim2.new(.5, 0, 0, 16), Size = UDim2.fromOffset(40, 40),
            BackgroundColor3 = DANGER_D, BorderSizePixel = 0, ZIndex = 402, Parent = card,
        })
        create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = ic })
        create("UIStroke", { Thickness = 1.6, Color = DANGER, Transparency = 0.15, Parent = ic })
        create("TextLabel", {
            BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Text = "!", TextColor3 = DANGER,
            TextSize = 24, Font = Enum.Font.GothamBlack, ZIndex = 403, Parent = ic,
        })

        create("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(14, 64), Size = UDim2.new(1, -28, 0, 20),
            Text = cfg.RemoveTitle or "Remove UI?", TextColor3 = resolve("Text"), TextSize = 16,
            Font = Enum.Font.GothamBold, ZIndex = 402, Parent = card,
        })
        create("TextLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(18, 88), Size = UDim2.new(1, -36, 0, 40),
            Text = cfg.RemoveBody or "The menu will be removed from the screen.\nFeatures that are ON keep running.",
            TextColor3 = resolve("SubText"), TextSize = 12, Font = Enum.Font.Gotham, TextWrapped = true,
            TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 402, Parent = card,
        })

        -- buttons
        local bw = math.floor((W - 38) / 2)
        local function mkBtn(label, x, danger)
            local wrap = create("Frame", {
                Position = UDim2.fromOffset(x, H - 52), Size = UDim2.fromOffset(bw, 36), BackgroundTransparency = 1, ZIndex = 402, Parent = card,
            })
            local us = create("UIScale", { Parent = wrap })
            local fill = create("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0, ZIndex = 402, Parent = wrap })
            corner(fill, 10)
            local st
            if danger then
                fill.BackgroundColor3 = WHITE
                create("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(246, 70, 90), Color3.fromRGB(170, 28, 50)), Parent = fill })
                st = create("UIStroke", { Thickness = 1, Color = Color3.fromRGB(255, 130, 140), Transparency = 0.4, Parent = fill })
            else
                fill.BackgroundColor3 = resolve("Element")
                st = create("UIStroke", { Thickness = 1, Color = resolve("Stroke"), Transparency = 0.2, Parent = fill })
            end
            local b = create("TextButton", {
                Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, AutoButtonColor = false, Text = label,
                TextColor3 = danger and WHITE or resolve("Text"), TextSize = 13, Font = Enum.Font.GothamBold, ZIndex = 403, Parent = wrap,
            })
            b.MouseEnter:Connect(function()
                tween(us, 0.18, { Scale = 1.04 }, Enum.EasingStyle.Back)
                if not danger then tween(fill, 0.15, { BackgroundColor3 = resolve("Stroke") }) end
                tween(st, 0.15, { Transparency = 0 })
            end)
            b.MouseLeave:Connect(function()
                tween(us, 0.2, { Scale = 1 }, Enum.EasingStyle.Quad)
                if not danger then tween(fill, 0.15, { BackgroundColor3 = resolve("Element") }) end
                tween(st, 0.15, { Transparency = danger and 0.4 or 0.2 })
            end)
            b.MouseButton1Down:Connect(function() tween(us, 0.08, { Scale = 0.94 }) end)
            b.MouseButton1Up:Connect(function() tween(us, 0.2, { Scale = 1.04 }, Enum.EasingStyle.Back) end)
            return b
        end
        local bCancel  = mkBtn(cfg.RemoveCancel or "Cancel", 14, false)
        local bConfirm = mkBtn(cfg.RemoveConfirm or "Remove UI", 14 + bw + 10, true)

        -- fade helper: remembers every transparency so the whole dialog can fade in / out
        local fades = {}
        for _, d in ipairs(holder:GetDescendants()) do
            if d:IsA("GuiObject") then
                fades[#fades + 1] = { d, "BackgroundTransparency", d.BackgroundTransparency }
                if d:IsA("TextLabel") or d:IsA("TextButton") then fades[#fades + 1] = { d, "TextTransparency", d.TextTransparency } end
                if d:IsA("ImageLabel") then fades[#fades + 1] = { d, "ImageTransparency", d.ImageTransparency } end
            elseif d:IsA("UIStroke") then
                fades[#fades + 1] = { d, "Transparency", d.Transparency }
            end
        end
        for _, f in ipairs(fades) do f[1][f[2]] = 1 end
        tween(dim, 0.22, { BackgroundTransparency = 0.45 })
        tween(hScale, 0.38, { Scale = base }, Enum.EasingStyle.Back)
        for _, f in ipairs(fades) do tween(f[1], 0.22, { [f[2]] = f[3] }, Enum.EasingStyle.Quad) end

        local done, keyConn = false, nil
        local function close(after)
            if done then return end
            done = true
            Window._confirm = nil
            if keyConn then keyConn:Disconnect() end
            if after then task.spawn(after) end
            tween(dim, 0.18, { BackgroundTransparency = 1 })
            tween(hScale, 0.18, { Scale = base * 0.9 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            for _, f in ipairs(fades) do tween(f[1], 0.16, { [f[2]] = 1 }, Enum.EasingStyle.Quad) end
            task.delay(0.24, function() dim:Destroy(); holder:Destroy() end)
        end
        Window._confirm = close

        bCancel.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); close() end)
        dim.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); close() end)
        bConfirm.MouseButton1Click:Connect(function()
            Yqantg:_sfx("Close")
            close(function() Window:Remove() end)
        end)
        keyConn = UserInputService.InputBegan:Connect(function(i)
            if i.KeyCode == Enum.KeyCode.Escape then close() end
        end)
    end

    closeBtn.MouseButton1Click:Connect(function() Window:ConfirmRemove() end)

    connect(UserInputService.InputBegan, function(i, gp)
        if not gp and i.KeyCode == (cfg.ToggleKey or Enum.KeyCode.RightShift) then Window:Toggle() end
    end)

    -- floating orb (mobile friendly)
    local function makeOrb()
        if Window._orb and Window._orb.Parent then return end
        local OS = 52
        local orb = create("TextButton", {
            Name = "YqantgOrb", Position = UDim2.new(0, 14, .5, -OS / 2), Size = UDim2.fromOffset(OS, OS),
            BackgroundColor3 = Color3.new(0, 0, 0), BorderSizePixel = 0, AutoButtonColor = false,
            Text = "", ZIndex = 50, Parent = Yqantg._gui,
        })
        corner(orb, 100)
        local osc = create("UIScale", { Parent = orb })

        -- your own avatar (headshot); Yqantg.OrbAvatar = false -> old behaviour (cfg.ToggleIcon / random picture)
        local letter = create("TextLabel", {
            BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 51,
            Text = (cfg.Title or "N"):sub(1, 1):upper(), TextColor3 = WHITE, TextSize = 20, Font = Enum.Font.GothamBlack, Parent = orb,
        })
        local pic = create("ImageLabel", {
            BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 1, -8), ZIndex = 51,
            ScaleType = Enum.ScaleType.Crop, ImageTransparency = 1, Parent = orb,
        })
        corner(pic, 100)
        if Yqantg.OrbAvatar ~= false then
            pic.Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150"
            tween(pic, 0.4, { ImageTransparency = 0 }); tween(letter, 0.3, { TextTransparency = 1 })
        else
            Yqantg:_image(cfg.ToggleIcon ~= nil and cfg.ToggleIcon or Yqantg.Icons.Orb, function(asset)
                if not pic.Parent then return end
                pic.Image = asset
                tween(pic, 0.4, { ImageTransparency = 0 }); tween(letter, 0.3, { TextTransparency = 1 })
            end)
        end

        -- "BLACK FLASH" rim: black ring + rotating comet edge + crackling lightning + orbiting sparks
        local black = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(OS + 6, OS + 6), BackgroundTransparency = 1, ZIndex = 49, Parent = orb })
        corner(black, 100)
        create("UIStroke", { Thickness = 3.5, Color = Color3.new(0, 0, 0), Transparency = 0.1, Parent = black })
        -- palette: crimson + coral red, with black / white in light and dark shades (independent of the theme)
        local BF_BLUE, BF_BLUE_D = Color3.fromRGB(236, 30, 60), Color3.fromRGB(96, 4, 22)       -- (names kept) crimson
        local BF_GREEN, BF_GREEN_D = Color3.fromRGB(255, 104, 96), Color3.fromRGB(124, 14, 20)   -- coral red
        local BF_ICE, BF_MINT, BF_BLACK = Color3.fromRGB(255, 206, 210), Color3.fromRGB(255, 150, 162), Color3.fromRGB(6, 0, 2)
        local BF_PAL = { BF_BLUE, BF_GREEN, BF_ICE, WHITE, BF_MINT }
        local function bfGrad(parent, c1, c2, d1, d2)      -- comet: bright head -> dark tail -> second colour -> back to the head
            return create("UIGradient", {
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, WHITE), ColorSequenceKeypoint.new(0.16, c1), ColorSequenceKeypoint.new(0.4, d1),
                    ColorSequenceKeypoint.new(0.55, BF_BLACK), ColorSequenceKeypoint.new(0.72, d2), ColorSequenceKeypoint.new(0.88, c2),
                    ColorSequenceKeypoint.new(1, WHITE),
                }), Parent = parent,
            })
        end
        local edge = create("UIStroke", { Thickness = 2.2, Color = WHITE, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Parent = orb })
        local og = bfGrad(edge, BF_BLUE, BF_GREEN, BF_BLUE_D, BF_GREEN_D)
        local ring2 = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(OS + 14, OS + 14), BackgroundTransparency = 1, ZIndex = 49, Parent = orb })
        corner(ring2, 100)
        local r2s = create("UIStroke", { Thickness = 1, Color = WHITE, Transparency = 0.35, Parent = ring2 })
        local og2 = bfGrad(r2s, BF_GREEN, BF_BLUE, BF_GREEN_D, BF_BLUE_D)

        local R = OS / 2 + 5
        local arcs = {}
        for i = 1, 9 do
            local f = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(2, 8), BorderSizePixel = 0, BackgroundTransparency = 1, ZIndex = 53, Parent = orb })
            f.BackgroundColor3 = BF_PAL[(i - 1) % #BF_PAL + 1]
            arcs[i] = { f = f, a = (i - 1) / 9 * math.pi * 2 }
        end
        local sparks = {}
        for i = 1, 3 do
            local f = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Size = UDim2.fromOffset(5, 5), Rotation = 45, BorderSizePixel = 0, BackgroundColor3 = ({ BF_ICE, BF_GREEN, WHITE })[i], ZIndex = 53, Parent = orb })
            sparks[i] = f
        end
        animate(orb, function(t)
            og.Rotation = (t * 150) % 360
            og2.Rotation = (-t * 70) % 360
            for _, ar in ipairs(arcs) do
                local f = ar.f
                if math.random() < 0.2 then
                    local ang = ar.a + (math.random() - 0.5) * 0.5 + t * 0.15
                    local rr = R + math.random() * 5
                    f.Position = UDim2.new(.5, math.sin(ang) * rr, .5, -math.cos(ang) * rr)
                    f.Rotation = math.deg(ang) + (math.random() - 0.5) * 60
                    f.Size = UDim2.fromOffset(2, 5 + math.random() * 10)
                    f.BackgroundTransparency = math.random() * 0.25
                else
                    f.BackgroundTransparency = math.min(1, f.BackgroundTransparency + 0.4)
                end
            end
            for i, f in ipairs(sparks) do
                local ang = t * (1.1 + i * 0.35) + i * 2.1
                local rr = R + 6 + math.sin(t * 2 + i) * 2
                f.Position = UDim2.new(.5, math.cos(ang) * rr, .5, math.sin(ang) * rr)
                f.BackgroundTransparency = 0.15 + (math.sin(t * 5 + i) + 1) * 0.2
            end
        end)

        -- periodic strike: shockwave + one diagonal slash + jolt (like the intro's finishing hit)
        local function strike()
            if not orb.Parent then return end
            local col = BF_PAL[math.random(#BF_PAL)]
            local ring = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(OS, OS), BackgroundTransparency = 1, ZIndex = 48, Parent = orb })
            corner(ring, 100)
            local rs = create("UIStroke", { Thickness = 4, Color = col, Parent = ring })
            tween(ring, 0.55, { Size = UDim2.fromOffset(OS + 70, OS + 70) }, Enum.EasingStyle.Quint)
            tween(rs, 0.55, { Transparency = 1, Thickness = 0.5 })
            local sl = create("Frame", { AnchorPoint = Vector2.new(.5, .5), Position = UDim2.fromScale(.5, .5), Size = UDim2.fromOffset(0, 2), Rotation = -32, BackgroundColor3 = BF_ICE, BorderSizePixel = 0, ZIndex = 54, Parent = orb })
            tween(sl, 0.12, { Size = UDim2.fromOffset(OS + 46, 2) }, Enum.EasingStyle.Quint)
            task.delay(0.1, function() tween(sl, 0.3, { BackgroundTransparency = 1 }) end)
            tween(osc, 0.08, { Scale = 1.2 })
            task.delay(0.08, function() tween(osc, 0.4, { Scale = 1 }, Enum.EasingStyle.Back) end)
            task.delay(0.9, function() ring:Destroy(); sl:Destroy() end)
        end
        task.spawn(function()
            while orb.Parent do
                task.wait(4 + math.random() * 3)
                if orb.Parent and not Window.Visible then strike() end   -- only while the menu is hidden
            end
        end)

        orb.MouseEnter:Connect(function() tween(osc, 0.25, { Scale = 1.1 }, Enum.EasingStyle.Back) end)
        orb.MouseLeave:Connect(function() tween(osc, 0.25, { Scale = 1 }, Enum.EasingStyle.Back) end)
        orb.MouseButton1Down:Connect(function() tween(osc, 0.1, { Scale = 0.9 }) end)
        orb.MouseButton1Up:Connect(function() tween(osc, 0.3, { Scale = 1.1 }, Enum.EasingStyle.Back) end)
        local moved = 0
        makeDraggable(orb, orb, nil, function(d) moved = math.max(moved, math.abs(d.X) + math.abs(d.Y)) end, "full")
        orb.InputBegan:Connect(function(i) if isPress(i) then moved = 0 end end)
        orb.MouseButton1Click:Connect(function()
            if moved < 8 then
                strike()
                Window:Toggle()
            end
        end)
        Window._orb = orb
        Window._orbPop = function() strike() end
    end
    Window._makeOrb = makeOrb
    if cfg.ToggleButton ~= false then makeOrb() end

    ------------------------------------------------ tabs
    function Window:SelectTab(tab)
        local prev = Window.ActiveTab
        local dir = (prev and prev ~= tab and tab.Index < prev.Index) and -1 or 1
        for _, t in ipairs(Window.Tabs) do
            local on = t == tab
            tween(t.Label, 0.25, { TextColor3 = on and WHITE or resolve(Yqantg.Hex and "Text" or "SubText"), Position = UDim2.fromOffset(Yqantg.Hex and 40 or (on and 18 or 14), 0) })
            if t.Lit then t.Lit(on) end
            t.Arrow.Visible = on
            if not on and t ~= prev then t.Group.Visible = false end
        end
        if prev ~= tab then
            Yqantg:_sfx("Tab")
            if prev then
                prev._tok = (prev._tok or 0) + 1
                local my = prev._tok
                tween(prev.Group, 0.14, { GroupTransparency = 1, Position = UDim2.fromOffset(-dir * 30, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
                task.delay(0.24, function()
                    if prev._tok == my and Window.ActiveTab ~= prev then prev.Group.Visible = false end
                end)
            end
            tab._tok = (tab._tok or 0) + 1
            tab.Group.Position = UDim2.fromOffset(dir * 30, 0)
            gt(tab.Group, 1)
            tab.Group.Visible = true
            tween(tab.Group, 0.3, { GroupTransparency = 0, Position = UDim2.fromOffset(0, 0) }, Enum.EasingStyle.Quint)
            tab:_cascade(0.05)
        else
            tab.Group.Visible = true
        end
        Window.ActiveTab = tab
        if tab._fxUpdate then task.delay(0.05, tab._fxUpdate) end
        task.spawn(function()
            RunService.Heartbeat:Wait()
            if tab.Button.Parent and Window.ActiveTab == tab then
                local y = (tab.Button.AbsolutePosition.Y - side.AbsolutePosition.Y) / scale.Scale
                if not indicator.Visible then
                    indicator.Position = UDim2.fromOffset(6, y)
                    indicator.Visible = true
                else
                    tween(indicator, 0.5, { Position = UDim2.fromOffset(6, y) }, Enum.EasingStyle.Back)
                    -- stretch while travelling, then settle
                    tween(indicator, 0.14, { Size = UDim2.new(1, -12, 0, 42) }, Enum.EasingStyle.Quad)
                    task.delay(0.14, function() tween(indicator, 0.4, { Size = UDim2.new(1, -12, 0, 32) }, Enum.EasingStyle.Back) end)
                end
            end
        end)
    end
    onTheme(function() if Window.ActiveTab then Window:SelectTab(Window.ActiveTab) end end)

    function Window:AddTab(o)
        if type(o) == "string" then o = { Name = o } end
        if not SEAL.build and type(o) == "table" then
            local n = tostring(o.Name or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
            if n == "info" or n == "information" then return ghost() end   -- only the source's Info tab may exist
        end
        local tab = setmetatable({ Name = o.Name or "Tab", Locked = o.Locked == true, Window = Window, Index = #Window.Tabs + 1, Fit = o.Fit, Pinned = o.Pinned == true }, Tab)

        local b = create("TextButton", {
            Size = UDim2.new(1, 0, 0, 32), BackgroundColor3 = WHITE, BackgroundTransparency = 1,
            BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = #Window.Tabs + 1, Parent = o.Pinned and pinHolder or tabList,
        })
        b.ClipsDescendants = true
        if Yqantg.Hex then
            tab.Lit = Yqantg.HexUI.tab(b, tab.Name, SIDE - 24)
        else
            corner(b, 500)
            liquidGlass(b, { nobg = true, strength = 0.6 })
        end
        local lab = text(b, tab.Name, 13, "SubText", Enum.Font.GothamBold)
        lab.Position = UDim2.fromOffset(Yqantg.Hex and 40 or 14, 0); lab.Size = UDim2.new(1, Yqantg.Hex and -60 or -44, 1, 0)
        lab.ZIndex = 3
        local arrow = drawIcon(b, "right", { size = 11, color = WHITE, pos = UDim2.new(1, -14, .5, 0), thick = 2 })
        arrow.Visible = false
        -- interaction FX: accent bar grows on hover, button squishes when pressed
        local tabInd = create("Frame", { AnchorPoint = Vector2.new(0, .5), Position = UDim2.new(0, 3, .5, 0), Size = UDim2.fromOffset(3, 0), BorderSizePixel = 0, ZIndex = 3, Parent = b })
        bind(tabInd, "BackgroundColor3", "Accent"); create("UICorner", { CornerRadius = UDim.new(1, 0), Parent = tabInd })
        local tabPress = create("UIScale", { Name = "TabPress", Parent = b })
        if Yqantg._hold then tabPress.Scale = 0.001 end
        if tab.Locked then
            drawIcon(b, "lock", { size = 13, color = Color3.fromRGB(206, 206, 214), pos = UDim2.new(1, -15, .5, 0), thick = 1.6 })
        end

        local group = create("Frame", {
            Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ClipsDescendants = true, Visible = false, Parent = content,
        })
        local page = create("ScrollingFrame", {
            Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = group,
        })
        bind(page, "ScrollBarImageColor3", "Accent")
        local pagePad = create("UIPadding", { PaddingTop = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12), Parent = page })
        local holder = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = page })
        create("UIListLayout", { Padding = UDim.new(0, 0), SortOrder = Enum.SortOrder.LayoutOrder, Parent = holder })
        local full = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 1, Parent = holder })
        create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = full })
        local fullPad = create("UIPadding", { Parent = full })
        local cols = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = holder })
        create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), VerticalAlignment = Enum.VerticalAlignment.Top, Parent = cols })
        local function column()
            local c = create("Frame", { Size = UDim2.new(0.5, -4, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Parent = cols })
            create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = c })
            return c
        end
        -- scroll FX: near the top / bottom edge elements shrink away (and grow back when scrolled the other way);
        -- a soft edge mask fades the page out at the edges that still have more content
        do
            local rowsFx, dirty = {}, true
            local mask = create("UIGradient", { Rotation = 90, Parent = group })
            local function collect()
                rowsFx = {}
                for inst, pop in pairs(ROWPOP) do
                    if pop.Parent and inst.Parent and inst:IsDescendantOf(page) then rowsFx[#rowsFx + 1] = { inst = inst, pop = pop, fx = 1 } end
                end
                dirty = false
            end
            page.DescendantAdded:Connect(function() dirty = true end)
            page.DescendantRemoving:Connect(function() dirty = true end)
            local lastMask = ""
            local function update()
                if not group.Visible then return end
                if dirty then collect() end
                local H = page.AbsoluteSize.Y
                if H <= 0 then return end
                local sc = math.max(Window._scale or 1, 0.01)
                local top, Z = page.AbsolutePosition.Y, 60 * sc
                for _, r in ipairs(rowsFx) do
                    local inst = r.inst
                    if inst.Parent and not inst:GetAttribute("_enter") then
                        local cy = inst.AbsolutePosition.Y + inst.AbsoluteSize.Y * 0.5 - top
                        local t = math.clamp(math.min(cy, H - cy) / Z, 0, 1)
                        local want = 0.74 + 0.26 * (1 - (1 - t) * (1 - t))
                        if t >= 1 then want = 1 end
                        if math.abs(want - r.fx) > 0.006 or (want == 1 and r.fx ~= 1) then
                            r.fx = want
                            r.pop.Scale = want
                        end
                    end
                end
                -- edge mask (only where there is more to scroll)
                local y = page.CanvasPosition.Y
                local maxY = math.max(page.AbsoluteCanvasSize.Y - H, 0)
                local ft = math.clamp(y / (30 * sc), 0, 1)
                local fb = math.clamp((maxY - y) / (30 * sc), 0, 1)
                local key = string.format("%.2f|%.2f", ft, fb)
                if key ~= lastMask then
                    lastMask = key
                    mask.Transparency = NumberSequence.new({
                        NumberSequenceKeypoint.new(0, ft),
                        NumberSequenceKeypoint.new(0.05, 0),
                        NumberSequenceKeypoint.new(0.95, 0),
                        NumberSequenceKeypoint.new(1, fb),
                    })
                end
            end
            page:GetPropertyChangedSignal("CanvasPosition"):Connect(update)
            page:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(function() task.defer(update) end)
            tab._fxUpdate = update
            tab._fxReset = function() dirty = true; update() end
        end
        tab.Left, tab.Right = column(), column()
        tab.Full, tab.FullPad = full, fullPad
        tab.Page, tab.Button, tab.Label, tab.Arrow, tab.Group = page, b, lab, arrow, group

        -- "Fit" tabs (info / YouTube cards): no scrolling, everything visible. The scrollbar only
        -- returns when the content is genuinely taller than the window.
        local function fitUpdate()
            local on = tab.Fit == true or (tab.Fit == nil and tab._info == true)
            if not on then return end
            if pagePad.PaddingTop.Offset ~= 6 then
                pagePad.PaddingTop = UDim.new(0, 6); pagePad.PaddingBottom = UDim.new(0, 6)
            end
            local view = page.AbsoluteWindowSize.Y
            if view <= 1 then return end
            local over = page.AbsoluteCanvasSize.Y > view + 2
            if page.ScrollingEnabled ~= over then page.ScrollingEnabled = over end
            local th = over and 3 or 0
            if page.ScrollBarThickness ~= th then page.ScrollBarThickness = th end
            if not over and page.CanvasPosition.Y ~= 0 then page.CanvasPosition = Vector2.zero end
        end
        tab._fitUpdate = fitUpdate
        page:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(fitUpdate)
        page:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fitUpdate)

        -- responsive columns: 1 column when narrow, 2 when wide (hysteresis stops flicker at the edge)
        tab.Columns = o.Columns
        local stacked
        local function relayout(force)
            local w = page.AbsoluteSize.X / math.max(scale.Scale, 0.01)
            local want = stacked
            if tab.Columns == 1 then want = true
            elseif tab.Columns == 2 then want = false
            elseif w > 1 then
                if stacked == nil then want = w < 660
                elseif stacked then want = w < 680
                else want = w < 640 end
            end
            if want == nil then return end
            if want == stacked and not force then return end
            stacked = want
            for _, r in ipairs(tab._sections or {}) do
                if r.frame.Parent then
                    r.frame.Parent = stacked and tab.Left or (r.right and tab.Right or tab.Left)
                end
            end
            tab.Left.Size = stacked and UDim2.new(1, 0, 0, 0) or UDim2.new(0.5, -4, 0, 0)
            tab.Right.Visible = not stacked
        end
        tab._relayout = relayout
        page:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() relayout(false) end)
        relayout(false)

        b.MouseButton1Click:Connect(function()
            if tab.Locked then
                Yqantg:Notify({ Title = "Access Denied", Content = o.LockedMessage or "This tab is locked.", Type = "Error" })
                return
            end
            Window:SelectTab(tab)
        end)

        b.MouseEnter:Connect(function()
            tween(tabInd, 0.25, { Size = UDim2.fromOffset(3, 16) }, Enum.EasingStyle.Back)
            if Window.ActiveTab ~= tab then
                tween(b, 0.2, { BackgroundTransparency = 0.94 })
                tween(lab, 0.2, { TextColor3 = resolve("Text"), Position = UDim2.fromOffset(18, 0) })
            end
        end)
        b.MouseLeave:Connect(function()
            tween(tabInd, 0.2, { Size = UDim2.fromOffset(3, 0) })
            tween(b, 0.2, { BackgroundTransparency = 1 })
            if Window.ActiveTab ~= tab then tween(lab, 0.2, { TextColor3 = resolve("SubText"), Position = UDim2.fromOffset(14, 0) }) end
        end)
        b.MouseButton1Down:Connect(function(x) tween(tabPress, 0.08, { Scale = 0.95 }); ripple(b, x, scale, 0.88) end)
        b.MouseButton1Up:Connect(function() tween(tabPress, 0.3, { Scale = 1 }, Enum.EasingStyle.Back) end)
        b.MouseLeave:Connect(function() tween(tabPress, 0.2, { Scale = 1 }) end)

        table.insert(Window.Tabs, tab)
        if not Window.ActiveTab and not tab.Locked then Window:SelectTab(tab) end
        return tab
    end

    -- ready-made profile tab (typed .yqcfg profiles, backup, share codes)
    function Window:AddConfigTab(name)
        local tab = Window:AddTab(name or "Config")
        local sec = tab:AddSection("Profiles")
        local nameBox = sec:AddInput({ Name = "Profile name", Placeholder = "my-profile", NoSave = true })
        local info
        local function refreshInfo(n)
            local i = n and Yqantg:GetConfigInfo(n)
            if not i then info:Set("No profile selected"); return end
            if i.legacy then info:Set(n .. "  ·  v2 json (saving upgrades it to v3)"); return end
            info:Set(("%s  ·  %s entries  ·  %s"):format(n, tostring(i.count or "?"), i.saved and os.date("%d/%m %H:%M", i.saved) or "?"))
        end
        local list = sec:AddDropdown({ Name = "Saved profiles", Options = Yqantg:ListConfigs(), NoSave = true,
            Callback = function(v) if type(v) == "string" then refreshInfo(v) end end })
        info = sec:AddLabel("No profile selected")
        local function relist(select)
            list:SetOptions(Yqantg:ListConfigs())
            if select then list:Set(select, true); refreshInfo(select) end
        end
        sec:AddButton({ Name = "Save profile", Callback = function()
            local n = nameBox.Value ~= "" and nameBox.Value or list.Value
            local saved = n and Yqantg:SaveConfig(n)
            if saved then
                relist(saved)
                Yqantg:Notify({ Title = "Profile saved", Content = tostring(saved) .. (Compat.canFiles and "" or "  (this session only)"), Type = "Success" })
            else
                Yqantg:Notify({ Title = "Save failed", Content = "Enter a profile name first.", Type = "Error" })
            end
        end })
        sec:AddButton({ Name = "Load profile", Callback = function()
            if list.Value and Yqantg:LoadConfig(list.Value) then
                Yqantg:Notify({ Title = "Profile loaded", Content = tostring(list.Value), Type = "Success" })
            else
                Yqantg:Notify({ Title = "Load failed", Content = "Pick a saved profile first.", Type = "Warning" })
            end
        end })
        sec:AddButton({ Name = "Delete profile", Callback = function()
            if list.Value and Yqantg:DeleteConfig(list.Value) then
                Yqantg:Notify({ Title = "Profile deleted", Content = tostring(list.Value), Type = "Warning" })
                list:Set(nil, true); relist(nil); refreshInfo(nil)
            else
                Yqantg:Notify({ Title = "Delete failed", Content = "Pick a saved profile first.", Type = "Error" })
            end
        end })
        sec:AddButton({ Name = "Refresh list", Callback = function() relist(nil) end })

        local share = tab:AddSection("Share")
        share:AddButton({ Name = "Copy share code", Callback = function()
            local code = Yqantg:ExportConfig()
            if Compat.copy(code) then
                Yqantg:Notify({ Title = "Share code copied", Content = #code .. " characters", Type = "Success" })
            else
                Yqantg:Notify({ Title = "Clipboard unavailable", Content = "This executor can't copy text.", Type = "Warning" })
            end
        end })
        local codeBox = share:AddInput({ Name = "Paste code", Placeholder = "YQ3:...", NoSave = true })
        share:AddButton({ Name = "Import share code", Callback = function()
            if Yqantg:ImportConfig(codeBox.Value) then
                Yqantg:Notify({ Title = "Imported", Content = "Settings applied from share code.", Type = "Success" })
            else
                Yqantg:Notify({ Title = "Import failed", Content = "Code is invalid or damaged.", Type = "Error" })
            end
        end })

        local auto = Yqantg:GetAutoLoad()
        local autoLbl = share:AddLabel(auto and ("Auto-load: " .. auto) or "Auto-load: off")
        share:AddButton({ Name = "Set as auto-load", Callback = function()
            local n = list.Value
            if n and Yqantg:SetAutoLoad(n) then
                autoLbl:Set("Auto-load: " .. tostring(n))
                Yqantg:Notify({ Title = "Auto-load", Content = tostring(n), Type = "Success" })
            else
                Yqantg:Notify({ Title = "Auto-load failed", Content = "Pick a saved profile first.", Type = "Warning" })
            end
        end })
        share:AddButton({ Name = "Clear auto-load", Callback = function()
            Yqantg:SetAutoLoad(nil); autoLbl:Set("Auto-load: off")
        end })
        return tab
    end

    -- block camera / game input while the pointer is over this window
    local hoverKey, pressKey = "hover" .. tostring(Window), "press" .. tostring(Window)
    local function inside(pos)
        local p, sz = Root.AbsolutePosition, Root.AbsoluteSize
        return Window.Visible and pos.X >= p.X and pos.X <= p.X + sz.X and pos.Y >= p.Y and pos.Y <= p.Y + sz.Y
    end
    local hovering = false
    animate(Root, function()
        local h = (not touchOnly()) and inside(Yqantg.P3D.mouse(Root))
        if h ~= hovering then hovering = h; Yqantg:_lock(hoverKey, h) end
    end)
    local pressed = {}   -- every finger that started on this window; unlock when all are up
    connect(UserInputService.InputBegan, function(i)
        if isPress(i) and inside(Yqantg.P3D.pos(i, Root)) then
            pressed[i] = true; Yqantg:_lock(pressKey, true)
        end
    end)
    connect(UserInputService.InputEnded, function(i)
        if pressed[i] then
            pressed[i] = nil
            if next(pressed) == nil then Yqantg:_lock(pressKey, false) end
        end
    end)

    if cfg.Background then
        local bg = cfg.Background
        if type(bg) == "table" and bg.Image == nil and bg[1] == nil then bg = { Image = "anime" } end
        if type(bg) == "table" and bg.Image ~= nil then
            Window:SetBackground(bg.Image, bg.Transparency)
        else
            Window:SetBackground(bg)
        end
    end

    -- built-in Info tab: always first, always shown, locked against edits from scripts
    do
        SEAL.build = true
        local infoTab = Window:AddTab({ Name = "Info" })
        local ic = infoTab:AddSection({ Side = "Full", NoHeader = true })
        if Yqantg.Hex then
            Yqantg.HexUI.info(ic)
        else
            ic:AddProfile()
            ic:AddOwner({ Name = "Yqantg Hub", Subtitle = "Official owner", Link = "https://github.com/anhyeeuemnhieulam-ai/Yqantg-Hub" })
            ic:AddAvatar3D({ Height = 150, Speed = 40 })
        end
        ic:AddStats()
        infoTab._sealed = true
        SEAL.build = false
    end

    -- ===== BUILT-IN CONSOLE TAB (pinned at the bottom of the sidebar) ===================
    -- real Roblox output (LogService.MessageOut + ScriptContext.Error traces), filters, search,
    -- CLEAR / COPY / PAUSE, ERRORS view (duplicates merged) and a SMART FIX guide.
    -- The guide is an offline rule-based assistant (no network, nothing is sent anywhere).
    ;(function()   -- own function = own local-variable budget
        local MAXN = tonumber(Yqantg.ConsoleMax) or 500
        local tab = Window:AddTab({ Name = "Console", Pinned = true })
        tab.Page.ScrollingEnabled = false
        tab.Page.ScrollBarThickness = 0
        local sec = tab:AddSection({ Side = "Full", NoHeader = true })
        local root = create("Frame", { Size = UDim2.new(1, 0, 0, 260), BackgroundTransparency = 1, Parent = sec.Body })

        local TAGC = { "#c8c8d0", "#6ec1ff", "#ffc04d", "#ff5a6a" }
        local TAGN = { "LOG", "INFO", "WARN", "ERR" }
        local KIND = {
            [Enum.MessageType.MessageOutput] = 1, [Enum.MessageType.MessageInfo] = 2,
            [Enum.MessageType.MessageWarning] = 3, [Enum.MessageType.MessageError] = 4,
        }
        local function hex(c) return ("#%02x%02x%02x"):format(math.floor(c.R * 255 + .5), math.floor(c.G * 255 + .5), math.floor(c.B * 255 + .5)) end
        local function rt(s) return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;")) end
        local function plainOf(s)
            return (s:gsub("<[^>]+>", ""):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("&amp;", "&"))
        end

        local function mini(parent, label, order)
            local b = create("TextButton", { BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = order or 0, Parent = parent })
            bind(b, "BackgroundColor3", "Element"); corner(b, 5)
            local st = stroke(b, "Stroke", 1, 0.35)
            local l = text(b, label, 10, "Text", Enum.Font.GothamBold)
            l.Size = UDim2.fromScale(1, 1); l.TextXAlignment = Enum.TextXAlignment.Center
            b.MouseEnter:Connect(function() tween(st, 0.15, { Color = resolve("Accent"), Transparency = 0 }) end)
            b.MouseLeave:Connect(function() tween(st, 0.2, { Color = resolve("Stroke"), Transparency = 0.35 }) end)
            b.MouseButton1Down:Connect(function(x) ripple(b, x, scale, 0.8) end)
            return b, l
        end
        local function lit(b, l, on)
            tween(b, 0.15, { BackgroundColor3 = on and resolve("Stroke") or resolve("Element") })
            tween(l, 0.15, { TextColor3 = on and resolve("Accent") or resolve("Text") })
        end

        ---------------------------------------------------------------- toolbar
        local bar = create("Frame", { Size = UDim2.new(1, 0, 0, 26), BackgroundTransparency = 1, Parent = root })
        create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = bar })
        local function tbtn(label, i)
            local b, l = mini(bar, label, i)
            b.Size = UDim2.new(0.2, -3.2, 1, 0)
            return b, l
        end
        local bClear = tbtn("CLEAR", 1)
        local bCopy = tbtn("COPY", 2)
        local bPause, lPause = tbtn("PAUSE", 3)
        local bErr, lErr = tbtn("ERRORS", 4)
        local bFix = tbtn("SMART FIX", 5)

        ---------------------------------------------------------------- filters + search
        local frow = create("Frame", { Position = UDim2.fromOffset(0, 30), Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, Parent = root })
        local chipHolder = create("Frame", { Size = UDim2.new(0, 236, 1, 0), BackgroundTransparency = 1, Parent = frow })
        create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder, Parent = chipHolder })
        local FILTERS = { "ALL", "LOG", "WARN", "ERR" }
        local filter, chips = "ALL", {}
        local needRebuild, statsDirty = true, true
        for i, f in ipairs(FILTERS) do
            local b, l = mini(chipHolder, f, i)
            b.Size = UDim2.fromOffset(56, 24)
            chips[f] = { b = b, l = l }
            b.MouseButton1Click:Connect(function()
                Yqantg:_sfx("Click"); filter = f; needRebuild = true; statsDirty = true
            end)
        end
        local search = create("TextBox", {
            Position = UDim2.fromOffset(242, 0), Size = UDim2.new(1, -242, 1, 0), BorderSizePixel = 0, Text = "",
            PlaceholderText = "Search console...", TextSize = 11, Font = Enum.Font.Gotham, ClearTextOnFocus = false,
            TextXAlignment = Enum.TextXAlignment.Left, Parent = frow,
        })
        bind(search, "BackgroundColor3", "Element"); bind(search, "TextColor3", "Text"); bind(search, "PlaceholderColor3", "SubText")
        corner(search, 5); stroke(search, "Stroke", 1, 0.5)
        create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = search })
        FX.typePop(search, { sparks = false })
        search:GetPropertyChangedSignal("Text"):Connect(function() needRebuild = true end)

        ---------------------------------------------------------------- log list
        local listFrame = create("Frame", { Position = UDim2.fromOffset(0, 60), Size = UDim2.new(1, 0, 0, 160), BorderSizePixel = 0, ClipsDescendants = true, Parent = root })
        bind(listFrame, "BackgroundColor3", "Panel"); corner(listFrame, 6); stroke(listFrame, "Stroke", 1, 0.45)
        local list = create("ScrollingFrame", {
            Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 3,
            AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = listFrame,
        })
        bind(list, "ScrollBarImageColor3", "Accent")
        create("UIPadding", { PaddingTop = UDim.new(0, 4), PaddingBottom = UDim.new(0, 4), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 6), Parent = list })
        create("UIListLayout", { Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list })
        local emptyLbl = text(listFrame, "Console is empty - waiting for output...", 11, "SubText", Enum.Font.Gotham)
        emptyLbl.Size = UDim2.fromScale(1, 1); emptyLbl.TextXAlignment = Enum.TextXAlignment.Center

        ---------------------------------------------------------------- smart fix panel
        local detail = create("Frame", { Size = UDim2.new(1, 0, 0, 120), BorderSizePixel = 0, Visible = false, ClipsDescendants = true, Parent = root })
        bind(detail, "BackgroundColor3", "Side"); corner(detail, 6); stroke(detail, "Accent", 1, 0.3)
        local dTitle = text(detail, "SMART FIX  ·  offline analysis", 10, "Accent", Enum.Font.GothamBold)
        dTitle.Position = UDim2.fromOffset(10, 0); dTitle.Size = UDim2.new(1, -120, 0, 24)
        local dClose = mini(detail, "X", 0); dClose.AnchorPoint = Vector2.new(1, 0); dClose.Position = UDim2.new(1, -4, 0, 3); dClose.Size = UDim2.fromOffset(24, 18)
        local dCopy = mini(detail, "COPY FIX", 0); dCopy.AnchorPoint = Vector2.new(1, 0); dCopy.Position = UDim2.new(1, -32, 0, 3); dCopy.Size = UDim2.fromOffset(64, 18)
        local dBody = create("ScrollingFrame", {
            Position = UDim2.fromOffset(0, 24), Size = UDim2.new(1, 0, 1, -24), BackgroundTransparency = 1, BorderSizePixel = 0,
            ScrollBarThickness = 3, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = detail,
        })
        bind(dBody, "ScrollBarImageColor3", "Accent")
        create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12), PaddingBottom = UDim.new(0, 8), Parent = dBody })
        local dText = create("TextLabel", {
            BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, RichText = true,
            TextWrapped = true, TextSize = 11, Font = Enum.Font.Gotham, TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top, Text = "", Parent = dBody,
        })
        bind(dText, "TextColor3", "Text")

        ---------------------------------------------------------------- layout (fills the tab)
        local H, detailOpen = 260, false
        local function relayout()
            local dH = detailOpen and math.floor(H * 0.52) or 0
            listFrame.Size = UDim2.new(1, 0, 0, math.max(H - 60 - (detailOpen and (dH + 6) or 0), 60))
            detail.Visible = detailOpen
            detail.Position = UDim2.new(0, 0, 0, H - dH)
            detail.Size = UDim2.new(1, 0, 0, dH)
            root.Size = UDim2.new(1, 0, 0, H)
        end
        local function fit()
            local h = tab.Page.AbsoluteWindowSize.Y / math.max(scale.Scale, 0.01) - 22
            if h > 100 then H = math.max(h, 230); relayout() end
        end
        tab.Page:GetPropertyChangedSignal("AbsoluteWindowSize"):Connect(fit)
        task.defer(fit); relayout()

        ---------------------------------------------------------------- smart fix rules
        local EXEC = {}
        for n in ([[writefile readfile isfile listfiles delfile makefolder isfolder getcustomasset getsynasset setclipboard toclipboard
            getgenv getrenv getrawmetatable setreadonly hookfunction hookmetamethod newcclosure checkcaller fireclickdetector
            firetouchinterest fireproximityprompt firesignal getconnections request http_request syn queue_on_teleport loadstring
            gethui cloneref getnilinstances decompile identifyexecutor getthreadidentity setthreadidentity Drawing mousemoverel keypress isrbxactive]]):gmatch("%S+") do
            EXEC[n] = true
        end
        local CHAR = { Humanoid = true, Character = true, HumanoidRootPart = true, PlayerGui = true, Backpack = true, Head = true, Torso = true }

        local RULES = {
            { p = "attempt to index nil with '([^']+)'", title = "A variable is nil (attempt to index nil)", fn = function(c)
                local steps = {
                    "Find the line shown in \"Where\" and look at the variable right BEFORE the dot - that is the nil one.",
                    "Print it just above the line:  print(thatVariable)  to confirm it is nil.",
                    "If it is an Instance that loads later, use :WaitForChild(\"Name\", 5) instead of dot access.",
                    "Guard the use:  if thatVariable then ... end",
                }
                if CHAR[c[1]] then steps[#steps + 1] = "'" .. c[1] .. "' usually means the character has not spawned yet - wait for it (see example)." end
                return ("Your script tried to read '%s' from something that is nil, so the object in front of the dot does not exist (yet)."):format(c[1]), steps,
                    "local char = player.Character or player.CharacterAdded:Wait()\nlocal hum = char:WaitForChild(\"Humanoid\", 5)\nif hum then\n    hum.WalkSpeed = 16\nend"
            end },
            { p = "attempt to index (%a+) with '?([^']*)'?", title = "Indexing the wrong type", fn = function(c)
                return ("A value of type '%s' was used like a table/Instance (indexed with '%s')."):format(c[1], c[2]), {
                    "Print typeof(value) before the failing line.",
                    "A function was probably used without calling it - add () : getThing().Name instead of getThing.Name.",
                    "Check that a variable was not overwritten by a number/string with the same name.",
                }, "print(typeof(value))   --> should be 'table' or 'Instance'"
            end },
            { p = "attempt to call a nil value %((%a+) '([^']+)'%)", title = "Calling a function that does not exist", fn = function(c)
                if EXEC[c[2]] then
                    return ("'%s' is an executor function and your executor does not provide it."):format(c[2]), {
                        "Check that your executor supports it (UNC level / identifyexecutor()).",
                        "Always guard optional executor functions:  if " .. c[2] .. " then ... end",
                        "Provide a fallback so the script still works without it.",
                    }, "local copy = setclipboard or toclipboard\nif copy then copy(\"text\") end"
                end
                return ("The %s '%s' is nil, so there is nothing to call."):format(c[1], c[2]), {
                    "Check spelling and capital letters of '" .. c[2] .. "' - Lua is case-sensitive.",
                    "Make sure it is defined BEFORE the line that calls it (local functions must be above).",
                    "If it comes from a ModuleScript, check that the module returns it and you required the right one.",
                    "Method calls need a colon:  obj:Method()  not  obj.Method()",
                }, "local function " .. c[2] .. "()\n    -- ...\nend\n" .. c[2] .. "()"
            end },
            { p = "attempt to call a nil value", title = "Calling a nil value", fn = function()
                return "Something that should be a function is nil.", {
                    "Look at the line in \"Where\" - the thing followed by ( ) is nil.",
                    "Print it first: print(thatThing). Check spelling and that it is defined above.",
                    "Optional executor/library functions must be checked with  if fn then ... end",
                }, "if typeof(callback) == \"function\" then callback() end"
            end },
            { p = "attempt to perform arithmetic", title = "Math on a non-number", fn = function()
                return "A calculation used nil, a string or a table instead of a number.", {
                    "Print every value in the expression with typeof().",
                    "Convert text with tonumber(x) and give it a default: tonumber(x) or 0.",
                    "A nil usually means a missing field/attribute - check where it is set.",
                }, "local n = tonumber(input) or 0\nlocal total = n + 5"
            end },
            { p = "attempt to compare", title = "Comparing incompatible values", fn = function()
                return "A comparison (<, >, <=, >=) mixed different types, e.g. nil with a number.", {
                    "Print both sides with typeof().",
                    "Default the nil side: (value or 0) > 5",
                    "Convert strings with tonumber() before comparing.",
                }, "if (tonumber(value) or 0) > 5 then ... end"
            end },
            { p = "attempt to concatenate", title = "Joining text with a non-text value", fn = function()
                return "The .. operator got nil, a table or a boolean.", {
                    "Wrap values with tostring(): \"HP: \" .. tostring(hp)",
                    "Or use string.format(\"HP: %d\", hp).",
                    "Find which value is nil with print().",
                }, "print(\"HP: \" .. tostring(hp))"
            end },
            { p = "([%w_]+) is not a valid member of ([%w_%.]+)", title = "Instance does not exist", fn = function(c)
                return ("'%s' was not found inside '%s'. It has a different name, does not exist yet, or lives somewhere else."):format(c[1], c[2]), {
                    "Check the exact name and capitals of '" .. c[1] .. "' (print(parent:GetChildren()) shows what is really there).",
                    "If it is created later (character, GUI, streamed parts) use :WaitForChild(\"" .. c[1] .. "\", 5).",
                    "Use :FindFirstChild(\"" .. c[1] .. "\") when it may be missing and handle nil.",
                    "The game may have been updated and renamed/moved it.",
                }, "local obj = parent:FindFirstChild(\"" .. c[1] .. "\") or parent:WaitForChild(\"" .. c[1] .. "\", 5)\nif obj then\n    -- use obj\nend"
            end },
            { p = "[Ii]nfinite yield possible on '([^']+)'", title = "WaitForChild never finishes", fn = function(c)
                return ("Your script is waiting forever for '%s'. It never appears under that parent/name."):format(c[1]), {
                    "Verify the path and spelling - this is the usual cause.",
                    "Add a timeout so the script continues:  :WaitForChild(\"Name\", 5)",
                    "Check the object is not created only on the server or after an event that has not happened.",
                }, "local x = parent:WaitForChild(\"Name\", 5)\nif not x then warn(\"Name never loaded\") return end"
            end },
            { p = "HTTP (%d%d%d)", title = "HTTP request failed", fn = function(c)
                local code = tonumber(c[1]) or 0
                local why = ({ [400] = "bad request (wrong parameters/body)", [401] = "not authorized (missing/invalid key)", [403] = "forbidden (blocked, key lacks permission, or the site refuses Roblox)",
                    [404] = "URL not found (dead link or typo)", [429] = "rate limited (too many requests)", [500] = "the server crashed", [502] = "bad gateway", [503] = "service unavailable", })[code] or "server returned an error"
                return ("The web request returned HTTP %d: %s."):format(code, why), {
                    "Open the URL in a browser to see if it still works.",
                    "Wrap requests in pcall and retry with a delay (task.wait) for 429/5xx.",
                    "Cache results instead of requesting every frame.",
                }, "local ok, res = pcall(function() return game:HttpGet(url) end)\nif not ok then warn(res) end"
            end },
            { p = "[Hh]ttp requests are not enabled", title = "HttpService is disabled", fn = function()
                return "HttpService requests are turned off in this game/context.", {
                    "In Studio: Game Settings > Security > Allow HTTP Requests.",
                    "In an executor use game:HttpGet / request instead of HttpService:GetAsync.",
                }, "local body = (request and request({Url = url}).Body) or game:HttpGet(url)"
            end },
            { p = "[Ss]tack [Oo]verflow", title = "Stack overflow (endless recursion)", fn = function()
                return "A function keeps calling itself (or a loop of functions) without ever stopping.", {
                    "Find the function in the trace that repeats.",
                    "Add a stop condition (return) at the top of the recursive function.",
                    "Make sure an event handler is not firing the same event it listens to.",
                }, "local function walk(n)\n    if n <= 0 then return end   -- stop condition\n    walk(n - 1)\nend"
            end },
            { p = "exhausted allowed execution time", title = "Script ran too long", fn = function()
                return "A loop ran without yielding, so Roblox stopped the script.", {
                    "Add task.wait() inside while/for loops that can run long.",
                    "Split heavy work into chunks and yield between them.",
                }, "while running do\n    -- work\n    task.wait()\nend"
            end },
            { p = "[Uu]nexpected symbol near '([^']*)'", title = "Syntax error", fn = function(c)
                return ("The code has a typo near '%s' that Lua cannot read."):format(c[1]), {
                    "Look at the line shown and the line just above it.",
                    "Check for a missing ) ] } , or =, or a stray character.",
                    "Make sure every 'then/do/function' has a matching 'end'.",
                }, "if a == b then   -- 'then' required\n    print(\"ok\")\nend"
            end },
            { p = "[Ee]xpected '([^']+)'", title = "Syntax error (missing token)", fn = function(c)
                return ("Lua expected '%s' but found something else."):format(c[1]), {
                    "A block was not closed (end / ) / }) or a keyword is missing.",
                    "Count your 'function/if/for/while' against your 'end'.",
                    "A formatter/indent view makes the missing 'end' obvious.",
                }, "for i = 1, 3 do\n    print(i)\nend"
            end },
            { p = "[Rr]equested module experienced an error", title = "ModuleScript failed to load", fn = function()
                return "A ModuleScript you require() threw an error while loading.", {
                    "Look at the error printed just ABOVE/BELOW this one - that is the real cause inside the module.",
                    "Make sure the module returns exactly one value at the end.",
                }, "local M = {}\nfunction M.hello() print(\"hi\") end\nreturn M"
            end },
            { p = "[Ff]ailed to load sound", title = "Asset failed to load", fn = function()
                return "A sound/asset id is invalid, private, deleted or not allowed for this game.", {
                    "Test the id in the Toolbox/browser.",
                    "Use assets that are public or owned by the game owner.",
                    "Swap in another id as a fallback.",
                }, "sound.SoundId = \"rbxassetid://1234567890\""
            end },
            { p = "[Ii]nvalid argument #(%d+)", title = "Wrong argument passed to a function", fn = function(c)
                return ("Argument #%s has the wrong type or value."):format(c[1]), {
                    "Look up the function and check what argument " .. c[1] .. " should be.",
                    "Print typeof() of the value you pass.",
                    "Don't pass nil - provide a default.",
                }, "print(typeof(arg" .. c[1] .. "))"
            end },
            { p = "[Aa]rgument (%d+) missing or nil", title = "Missing argument", fn = function(c)
                return ("Argument %s was nil or not passed at all."):format(c[1]), {
                    "Pass a real value for that argument.",
                    "Check the variable you pass is not nil (print it).",
                }, "fn(value or defaultValue)"
            end },
            { p = "[Uu]nable to cast", title = "Value has the wrong type", fn = function()
                return "A property/argument received a value of an incompatible type.", {
                    "Check the property's expected type (Color3 vs BrickColor, number vs string...).",
                    "Convert before assigning: tonumber(), tostring(), Color3.fromRGB().",
                }, "part.Color = Color3.fromRGB(255, 0, 0)"
            end },
            { p = "yield across a C%-call boundary", title = "Yield inside a protected call", fn = function()
                return "task.wait()/WaitForChild was called somewhere Roblox cannot pause (like inside a metamethod or table.sort).", {
                    "Move the waiting code out of that callback.",
                    "Use task.spawn(function() ... end) to run waiting code separately.",
                }, "task.spawn(function()\n    task.wait(1)\nend)"
            end },
            { p = "[Tt]able index is nil", title = "Table key is nil", fn = function()
                return "You used nil as a key in a table (t[nil] = ...).", {
                    "Print the key before the assignment.",
                    "Check the variable used as key is set.",
                }, "if key ~= nil then t[key] = value end"
            end },
            { p = "lacking capability", title = "Not allowed in this security context", fn = function()
                return "That API is restricted for the current identity/context.", {
                    "Use the executor-provided equivalent if one exists.",
                    "Wrap the call in pcall so the script keeps running.",
                }, "local ok, err = pcall(function() ... end)\nif not ok then warn(err) end"
            end },
            { p = "[Mm]aximum event re%-entrancy", title = "Event firing itself", fn = function()
                return "An event handler triggered the same event again and again.", {
                    "Disconnect or debounce the handler.",
                    "Do not change the property you are listening to inside its own Changed event.",
                }, "local busy = false\nevent:Connect(function()\n    if busy then return end\n    busy = true\n    -- work\n    busy = false\nend)"
            end },
        }

        local function explain(e)
            local msg = e.msg
            local where
            local a, ln = msg:match("([%w_%.%-%[%]]+):(%d+):")
            if a then where = ("%s - line %s"):format(a, ln)
            else
                local l2 = msg:match("%[string \".-\"%]:(%d+):")
                if l2 then where = "your executed script - line " .. l2 end
            end
            if not where and e.trace then
                local tl = e.trace:match("Script '([^']+)', Line (%d+)")
                if tl then where = tl end
            end
            local title, cause, steps, example
            for _, r in ipairs(RULES) do
                local c = { msg:match(r.p) }
                if #c == 0 then c = { msg:lower():match(r.p) } end
                if #c > 0 then
                    local ok, cs, st, ex = pcall(r.fn, c)
                    if ok then title, cause, steps, example = r.title, cs, st, ex; break end
                end
            end
            local acc = hex(resolve("Accent"))
            local out = {}
            if not title then
                if e.kind <= 2 then
                    title = "Normal output - nothing to fix"
                    cause = "This is a regular print/info line, not an error."
                    steps = { "If you expected an error, use the ERR filter or the ERRORS view.", "Use the search box to find a specific line." }
                else
                    title = (e.kind == 3) and "Warning" or "Unrecognised error"
                    cause = "I don't have a specific rule for this message, so here is a general approach."
                    steps = {
                        "Read the message from the start: the 'path:line:' prefix tells you where it happened.",
                        "Open that script at that line and print() every variable used on it.",
                        "Search the exact message text (without numbers/names) online for known causes.",
                        "Wrap the risky part in pcall to see the error without stopping the script.",
                    }
                    example = "local ok, err = pcall(function()\n    -- the failing code\nend)\nif not ok then warn(err) end"
                end
            end
            out[#out + 1] = ('<font color="%s"><b>%s</b></font>'):format(acc, rt(title))
            if where then out[#out + 1] = '<b>Where</b>  ' .. rt(where) end
            out[#out + 1] = '<b>What happened</b>\n' .. rt(cause)
            local sl = {}
            for i, s in ipairs(steps) do sl[#sl + 1] = ("%d. %s"):format(i, rt(s)) end
            out[#out + 1] = '<b>How to fix</b>\n' .. table.concat(sl, "\n")
            if example then out[#out + 1] = '<b>Example</b>\n<font color="#9fd3ff">' .. rt(example) .. '</font>' end
            local raw = e.msg
            if e.trace and e.trace ~= "" then raw = raw .. "\n" .. e.trace end
            if #raw > 700 then raw = raw:sub(1, 700) .. " ..." end
            out[#out + 1] = '<font color="#7d7d8a"><b>Original</b>\n' .. rt(raw) .. '</font>'
            local rich = table.concat(out, "\n\n")
            return rich, plainOf(rich)
        end

        ---------------------------------------------------------------- data + rows
        local entries, pending, rows = {}, {}, {}
        local paused, uniqueMode, selected, selRow, lastError, unread = false, false, nil, nil, nil, 0
        local fixPlain = ""
        local order = 0

        local function passes(e)
            if filter == "LOG" and e.kind > 2 then return false end
            if filter == "WARN" and e.kind ~= 3 then return false end
            if filter == "ERR" and e.kind ~= 4 then return false end
            local q = search.Text
            if q ~= "" and not e.msg:lower():find(q:lower(), 1, true) then return false end
            return true
        end

        local function rowText(e)
            local m = e.msg
            if #m > 360 then m = m:sub(1, 360) .. " ..." end
            local s = ('<font color="#7d7d8a">%s</font> <font color="%s"><b>%s</b></font> %s'):format(e.time, TAGC[e.kind], TAGN[e.kind], rt(m))
            if e.count and e.count > 1 then s = s .. ('  <font color="#ffd166"><b>x%d</b></font>'):format(e.count) end
            return s
        end

        local function showDetail(e)
            selected = e
            local rich, plain = explain(e)
            fixPlain = plain
            dText.Text = rich
            dBody.CanvasPosition = Vector2.new(0, 0)
            detailOpen = true
            relayout()
        end

        local function addRow(e)
            order = order + 1
            local b = create("TextButton", {
                Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1,
                BorderSizePixel = 0, AutoButtonColor = false, Text = "", LayoutOrder = order, Parent = list,
            })
            bind(b, "BackgroundColor3", "Accent")
            corner(b, 3)
            create("UIPadding", { PaddingTop = UDim.new(0, 2), PaddingBottom = UDim.new(0, 2), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = b })
            local l = create("TextLabel", {
                BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, RichText = true,
                TextWrapped = true, TextSize = 11, Font = Enum.Font.Code, TextXAlignment = Enum.TextXAlignment.Left,
                TextYAlignment = Enum.TextYAlignment.Top, Text = rowText(e), Parent = b,
            })
            bind(l, "TextColor3", "Text")
            b.MouseButton1Click:Connect(function()
                if selRow and selRow.Parent then selRow.BackgroundTransparency = 1 end
                selRow = b; b.BackgroundTransparency = 0.85
                selected = e
                if e.kind >= 3 or detailOpen then showDetail(e) end
            end)
            rows[#rows + 1] = b
            if #rows > 150 then
                local old = table.remove(rows, 1)
                if old == selRow then selRow = nil end
                old:Destroy()
            end
        end

        local function toBottom() task.defer(function() list.CanvasPosition = Vector2.new(0, 1e7) end) end

        local function rebuild()
            for _, r in ipairs(rows) do r:Destroy() end
            rows, selRow = {}, nil
            pending = {}
            local show = {}
            if uniqueMode then
                local groups, ord = {}, {}
                for _, e in ipairs(entries) do
                    if e.kind == 4 and passes(e) then
                        local key = e.msg:gsub("%d+", "#")
                        local g = groups[key]
                        if not g then
                            g = { kind = 4, msg = e.msg, trace = e.trace, time = e.time, count = 0 }
                            groups[key] = g; ord[#ord + 1] = g
                        end
                        g.count = g.count + 1; g.time = e.time
                        if e.trace and not g.trace then g.trace = e.trace end
                    end
                end
                for i = math.max(1, #ord - 149), #ord do show[#show + 1] = ord[i] end
            else
                for i = #entries, 1, -1 do
                    if passes(entries[i]) then
                        show[#show + 1] = entries[i]
                        if #show >= 150 then break end
                    end
                end
                for i = 1, math.floor(#show / 2) do show[i], show[#show - i + 1] = show[#show - i + 1], show[i] end
            end
            for _, e in ipairs(show) do addRow(e) end
            emptyLbl.Visible = #show == 0
            emptyLbl.Text = (#entries == 0) and "Console is empty - waiting for output..." or "Nothing matches this filter."
            toBottom()
        end

        local function updateStats()
            local c = { 0, 0, 0, 0 }
            for _, e in ipairs(entries) do c[e.kind] = c[e.kind] + 1 end
            chips.ALL.l.Text = "ALL " .. #entries
            chips.LOG.l.Text = "LOG " .. (c[1] + c[2])
            chips.WARN.l.Text = "WARN " .. c[3]
            chips.ERR.l.Text = "ERR " .. c[4]
            lErr.Text = c[4] > 0 and ("ERRORS (" .. c[4] .. ")") or "ERRORS"
            for _, f in ipairs(FILTERS) do lit(chips[f].b, chips[f].l, filter == f) end
            statsDirty = false
        end

        -- tab badge: unread error count
        local badge = create("TextLabel", {
            AnchorPoint = Vector2.new(1, .5), Position = UDim2.new(1, -10, .5, 0), Size = UDim2.fromOffset(22, 16),
            BackgroundColor3 = Color3.fromRGB(255, 70, 90), BorderSizePixel = 0, Text = "0", TextSize = 10,
            Font = Enum.Font.GothamBold, TextColor3 = WHITE, Visible = false, ZIndex = 5, Parent = tab.Button,
        })
        corner(badge, 8)
        local function updateBadge()
            badge.Visible = unread > 0
            badge.Text = unread > 99 and "99+" or tostring(unread)
        end

        local function push(msg, mtype, ts)
            if paused then return end
            local e = { kind = KIND[mtype] or 1, msg = tostring(msg), time = os.date("%H:%M:%S", ts or os.time()) }
            entries[#entries + 1] = e
            if #entries > MAXN then table.remove(entries, 1) end
            pending[#pending + 1] = e
            if #pending > 60 then needRebuild = true; pending = {} end
            statsDirty = true
            if e.kind == 4 then
                lastError = e
                if Window.ActiveTab ~= tab then unread = unread + 1; updateBadge() end
                if uniqueMode then needRebuild = true end
            end
        end

        pcall(function()
            local hist = LogService:GetLogHistory()
            for i = math.max(1, #hist - 200), #hist do push(hist[i].message, hist[i].messageType, hist[i].timestamp) end
        end)
        pcall(function() connect(LogService.MessageOut, function(m, t) push(m, t) end) end)
        pcall(function()
            connect(ScriptContext.Error, function(m, trace)
                for i = #entries, math.max(1, #entries - 6), -1 do
                    local e = entries[i]
                    if e.kind == 4 and not e.trace and e.msg:find(tostring(m):sub(1, 50), 1, true) then
                        e.trace = tostring(trace); return
                    end
                end
            end)
        end)

        -- flush loop (only while the Console tab is on screen)
        local function active() return Window.Visible and not Window.Minimized and Window.ActiveTab == tab end
        animate(root, function()
            if unread > 0 then unread = 0; updateBadge() end
            if needRebuild then
                needRebuild = false; statsDirty = true; rebuild()
            elseif #pending > 0 then
                local atBottom = list.CanvasPosition.Y + list.AbsoluteWindowSize.Y >= list.AbsoluteCanvasSize.Y - 30
                local n = math.min(#pending, 25)
                for i = 1, n do
                    local e = pending[i]
                    if not uniqueMode and passes(e) then addRow(e); emptyLbl.Visible = false end
                end
                for _ = 1, n do table.remove(pending, 1) end
                if atBottom then toBottom() end
            end
            if statsDirty then updateStats() end
        end, active)

        ---------------------------------------------------------------- buttons
        local function doClear()
            entries, pending, lastError, selected = {}, {}, nil, nil
            detailOpen = false; relayout()
            needRebuild = true; statsDirty = true
        end
        bClear.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); doClear() end)
        bCopy.MouseButton1Click:Connect(function()
            Yqantg:_sfx("Click")
            local lines = {}
            for i = math.max(1, #entries - 300), #entries do
                local e = entries[i]
                if passes(e) then lines[#lines + 1] = ("[%s] [%s] %s"):format(e.time, TAGN[e.kind], e.msg) end
            end
            if #lines == 0 then Yqantg:Notify({ Title = "Console", Content = "Nothing to copy.", Type = "Info" }); return end
            if Compat.copy(table.concat(lines, "\n")) then
                Yqantg:Notify({ Title = "Console copied", Content = #lines .. " lines", Type = "Success" })
            else
                Yqantg:Notify({ Title = "Clipboard unavailable", Content = "This executor can't copy text.", Type = "Warning" })
            end
        end)
        bPause.MouseButton1Click:Connect(function()
            Yqantg:_sfx("Click")
            paused = not paused
            lPause.Text = paused and "RESUME" or "PAUSE"
            lit(bPause, lPause, paused)
        end)
        bErr.MouseButton1Click:Connect(function()
            Yqantg:_sfx("Click")
            uniqueMode = not uniqueMode
            lit(bErr, lErr, uniqueMode)
            if uniqueMode then filter = "ALL" end
            needRebuild = true; statsDirty = true
        end)
        bFix.MouseButton1Click:Connect(function()
            Yqantg:_sfx("Click")
            local target = selected or lastError
            if not target then
                fixPlain = "No errors captured - the console is clean."
                dText.Text = '<font color="' .. hex(resolve("Accent")) .. '"><b>All clear</b></font>\n\nNo errors have been captured yet. When something fails, tap the red line (or press SMART FIX) and I will explain the cause and how to fix it.'
                detailOpen = true; relayout()
                return
            end
            showDetail(target)
        end)
        dClose.MouseButton1Click:Connect(function() Yqantg:_sfx("Click"); detailOpen = false; relayout() end)
        dCopy.MouseButton1Click:Connect(function()
            Yqantg:_sfx("Click")
            if fixPlain ~= "" and Compat.copy(fixPlain) then
                Yqantg:Notify({ Title = "Fix copied", Content = "Guide copied to clipboard.", Type = "Success" })
            end
        end)

        Window.Console = {
            Clear = doClear,
            Push = function(msg, kind) push(msg, ({ Enum.MessageType.MessageOutput, Enum.MessageType.MessageInfo, Enum.MessageType.MessageWarning, Enum.MessageType.MessageError })[kind or 1]) end,
        }
        updateStats()
    end)()

    -- entrance: same 3D choreography as re-opening the window
    Window.Root = Root
    Window:_glass()
    intro()

    if Yqantg.Wheel then Yqantg._wheelSkin(Window, gui, Root, Main, top, side, content) end
    return Window
end

Yqantg.Compat = Compat
-- what this executor supports: { Executor, Files, Assets, Http, Clipboard, HiddenUI, CloneRef }
function Yqantg:GetSupport() return Compat.report() end

-- always play the boot intro on load (blocks until finished; cannot be disabled by scripts)
playIntro(Yqantg)

----------------------------------------------------------------------
-- Anti-leak hardening (runs once, right before the library is handed
-- back to the loader). None of this can be turned off, skipped or
-- reconfigured from example.lua or any other outside script.
--
-- Honest limits: nothing running as plain Lua inside an executor can
-- be made un-dumpable — anyone with a working executor already has
-- full read access to everything they are running. What this DOES do
-- is close the easy, common theft paths:
--   • the built UI (ScreenGuis) can't be Clone()'d or caught by
--     SaveInstance-style dumpers (Archivable = false, set above)
--   • the public API (CreateWindow, Notify, SaveConfig, ...) can't be
--     monkey-patched / hooked by another script that got a reference
--     to this table, which is the usual way a "stealer" intercepts
--     typed keys, saved configs or callback data
--   • pairs()/dump-everything scans no longer see those functions at
--     all (they're moved off the raw table, see below)
--   • the table is never written to _G / getgenv(), and any script
--     that already put a reference there gets it scrubbed
----------------------------------------------------------------------
do
    -- 1) never let this module sit in a shared global namespace
    pcall(function()
        if _G then _G.Yqantg = nil; _G.YqantgUI = nil end
        if getgenv then
            local env = getgenv()
            if env then env.Yqantg = nil; env.YqantgUI = nil; env.Yqantg_Hub = nil end
        end
    end)

    -- 2) freeze pure method / constant tables: nothing ever rewrites
    --    these fields after load, so a full freeze is always safe
    local function seal(t)
        if not t then return end
        pcall(function()
            if table.freeze then table.freeze(t) end
        end)
        pcall(function() setmetatable(t, { __metatable = "locked" }) end)
    end
    seal(Section)
    seal(Tab)
    seal(Compat)
    seal(Yqantg.Themes)

    -- 3) lock the public + internal API surface on Yqantg itself
    --    without touching its mutable state (Flags, Options, Windows,
    --    CurrentTheme, settings toggles, ...), which must stay writable
    local LOCKED_METHODS = {
        "CreateWindow", "Notify", "Splash", "SetDepth", "SetTheme", "ToggleRGBFlow",
        "ListConfigs", "SaveConfig", "LoadConfig", "DeleteConfig",
        "SetAutoLoad", "GetAutoLoad", "LoadAuto", "Unload",
        "Track", "NewCache", "RegisterCleaner", "GetPending", "Clean", "GetSupport",
        "_sfx", "_blur", "_syncBlur", "_lock", "_download", "_randomAnime", "_warmPool",
        "_image", "_startAnimator", "_ensureGui", "_buildTip", "_showTip", "_hideTip",
        "_moveTip", "_queueAuto",
    }
    local vault = {}
    for _, name in ipairs(LOCKED_METHODS) do
        local fn = rawget(Yqantg, name)
        if type(fn) == "function" then
            vault[name] = fn
            Yqantg[name] = nil          -- remove the raw key so __newindex sees it as "new" again
        end
    end
    setmetatable(Yqantg, {
        __index = vault,
        __newindex = function(t, k, v)
            if vault[k] ~= nil then return end   -- silently refuse to re-point a locked method
            rawset(t, k, v)
        end,
        __metatable = "locked",
    })
end


return Yqantg
