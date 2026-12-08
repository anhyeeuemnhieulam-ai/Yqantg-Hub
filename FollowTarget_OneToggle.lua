--// Yqantg Guard Header (An toàn hơn khi dán ở đầu file)
-- v3: DA XOA remote blocker. Chi con anti-kick (hook Kick) + tat ScriptContext.Error.
-- guard nam trong ham: chay lan 2 thi bo qua guard nhung script chinh VAN chay (truoc day 'return' lam dung ca file -> mat panel)
local function _yqGuard_Install()

local _yqGuard_Players = game:GetService("Players")
local _yqGuard_CoreGui = game:GetService("CoreGui")
local _yqGuard_TweenService = game:GetService("TweenService")
local _yqGuard_ScriptContext = game:GetService("ScriptContext")

local _yqGuard_LocalPlayer = _yqGuard_Players.LocalPlayer
if not _yqGuard_LocalPlayer then
    _yqGuard_Players:GetPropertyChangedSignal("LocalPlayer"):Wait()
    _yqGuard_LocalPlayer = _yqGuard_Players.LocalPlayer
end

local function _yqGuard_ShowBanner()
    pcall(function()
        local targetParent = (gethui and gethui()) or _yqGuard_CoreGui
        local oldGui = targetParent:FindFirstChild("YqantgAntiLoaderGui")
        if oldGui then
            oldGui:Destroy()
        end

        local screenGui = Instance.new("ScreenGui")
        screenGui.Name = "YqantgAntiLoaderGui"
        screenGui.ResetOnSpawn = false
        screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        screenGui.DisplayOrder = 999999
        screenGui.Parent = targetParent

        local mainFrame = Instance.new("Frame")
        mainFrame.Name = "MainFrame"
        mainFrame.AnchorPoint = Vector2.new(0.5, 0)
        mainFrame.Position = UDim2.new(0.5, 0, 0, -110)
        mainFrame.Size = UDim2.new(0, 560, 0, 78)
        mainFrame.BackgroundColor3 = Color3.fromRGB(16, 18, 26)
        mainFrame.BackgroundTransparency = 0.08
        mainFrame.BorderSizePixel = 0
        mainFrame.ClipsDescendants = true
        mainFrame.Parent = screenGui

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, 14)
        corner.Parent = mainFrame

        local stroke = Instance.new("UIStroke")
        stroke.Thickness = 1.6
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Parent = mainFrame

        local strokeGradient = Instance.new("UIGradient")
        strokeGradient.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(0, 225, 255)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(155, 85, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 65, 145))
        })
        strokeGradient.Parent = stroke

        local accentBar = Instance.new("Frame")
        accentBar.Size = UDim2.new(0, 5, 1, 0)
        accentBar.Position = UDim2.new(0, 0, 0, 0)
        accentBar.BorderSizePixel = 0
        accentBar.Parent = mainFrame

        local accentGradient = Instance.new("UIGradient")
        accentGradient.Rotation = 90
        accentGradient.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(0, 225, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(185, 70, 255))
        })
        accentGradient.Parent = accentBar

        local titleLabel = Instance.new("TextLabel")
        titleLabel.BackgroundTransparency = 1
        titleLabel.Position = UDim2.new(0, 18, 0, 8)
        titleLabel.Size = UDim2.new(1, -30, 0, 42)
        titleLabel.Font = Enum.Font.GothamBold
        titleLabel.Text = "Yqantg Anti :Kick - Report - Tamper - Flag - Sus - Hack - Veritfy - flag - Cheat - Exploiting - suspicious Loader..."
        titleLabel.TextColor3 = Color3.fromRGB(245, 248, 255)
        titleLabel.TextSize = 13
        titleLabel.TextWrapped = true
        titleLabel.TextXAlignment = Enum.TextXAlignment.Left
        titleLabel.TextYAlignment = Enum.TextYAlignment.Center
        titleLabel.Parent = mainFrame

        local subLabel = Instance.new("TextLabel")
        subLabel.BackgroundTransparency = 1
        subLabel.Position = UDim2.new(0, 18, 1, -24)
        subLabel.Size = UDim2.new(1, -30, 0, 18)
        subLabel.Font = Enum.Font.GothamMedium
        subLabel.Text = "ACTIVE SHIELD  |  METATABLE & NAMECALL HOOK READY"
        subLabel.TextColor3 = Color3.fromRGB(80, 245, 175)
        subLabel.TextSize = 11
        subLabel.TextXAlignment = Enum.TextXAlignment.Left
        subLabel.Parent = mainFrame

        local progressTrack = Instance.new("Frame")
        progressTrack.BackgroundColor3 = Color3.fromRGB(35, 40, 56)
        progressTrack.BorderSizePixel = 0
        progressTrack.Position = UDim2.new(0, 5, 1, -3)
        progressTrack.Size = UDim2.new(1, -5, 0, 3)
        progressTrack.Parent = mainFrame

        local progressFill = Instance.new("Frame")
        progressFill.BackgroundColor3 = Color3.fromRGB(0, 225, 255)
        progressFill.BorderSizePixel = 0
        progressFill.Size = UDim2.new(1, 0, 1, 0)
        progressFill.Parent = progressTrack

        task.spawn(function()
            while screenGui.Parent do
                strokeGradient.Rotation = (strokeGradient.Rotation + 2) % 360
                task.wait(0.03)
            end
        end)

        local tweenIn = _yqGuard_TweenService:Create(
            mainFrame,
            TweenInfo.new(0.45, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
            { Position = UDim2.new(0.5, 0, 0, 18) }
        )
        tweenIn:Play()

        local tweenBar = _yqGuard_TweenService:Create(
            progressFill,
            TweenInfo.new(10, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
            { Size = UDim2.new(0, 0, 1, 0) }
        )
        tweenBar:Play()

        task.delay(10, function()
            if mainFrame and mainFrame.Parent then
                local tweenOut = _yqGuard_TweenService:Create(
                    mainFrame,
                    TweenInfo.new(0.4, Enum.EasingStyle.Quint, Enum.EasingDirection.In),
                    { Position = UDim2.new(0.5, 0, 0, -110) }
                )
                tweenOut:Play()
                tweenOut.Completed:Wait()
            end
            if screenGui and screenGui.Parent then
                screenGui:Destroy()
            end
        end)
    end)
end

_yqGuard_ShowBanner()

--// 1. (da xoa) bo chan remote - khong chan bat ky remote nao nua

--// 2. Tắt kết nối ScriptContext.Error nếu executor hỗ trợ getconnections
pcall(function()
    if type(getconnections) == "function" then
        for _, connection in ipairs(getconnections(_yqGuard_ScriptContext.Error)) do
            connection:Disable()
        end
    end
end)

--// 3. Anti-Kick (bọc an toàn khi thiếu hàm executor)
pcall(function()
    if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
        return
    end

    local _checkcaller = type(checkcaller) == "function" and checkcaller or function()
        return false
    end
    local _newcclosure = type(newcclosure) == "function" and newcclosure or function(fn)
        return fn
    end
    local _cloneref = type(cloneref) == "function" and cloneref or function(inst)
        return inst
    end
    local _clonefunction = type(clonefunction) == "function" and clonefunction or function(fn)
        return fn
    end

    if type(getgenv().ED_AntiKick) ~= "table" then
        getgenv().ED_AntiKick = {
            Enabled = true,
            SendNotifications = false,
            CheckCaller = true
        }
    else
        getgenv().ED_AntiKick.Enabled = true
        getgenv().ED_AntiKick.SendNotifications = false
    end

    local playersCached = _cloneref(_yqGuard_Players)
    local localPlayerCached = _cloneref(playersCached.LocalPlayer or _yqGuard_LocalPlayer)
    local findFirstChild = _clonefunction(game.FindFirstChild)

    local function compareInstances(a, b)
        return typeof(a) == "Instance" and typeof(b) == "Instance" and a == b
    end

    local function canCastToStdString(...)
        return pcall(findFirstChild, game, ...)
    end

    local oldIndex
    oldIndex = hookmetamethod(game, "__index", _newcclosure(function(self, key)
        if not _checkcaller() and compareInstances(self, localPlayerCached) and type(key) == "string" and key:lower() == "kick" then
            error("Expected ':' not '.' calling member function Kick", 2)
        end
        return oldIndex(self, key)
    end))

    local oldNamecall
    oldNamecall = hookmetamethod(game, "__namecall", _newcclosure(function(self, ...)
        local method = getnamecallmethod()
        local message = ...

        if not _checkcaller() then
            if compareInstances(self, localPlayerCached) and type(method) == "string" and method:lower() == "kick" then
                return nil
            end
        end

        local cfg = getgenv().ED_AntiKick
        local callerOk = (not cfg.CheckCaller) or (not _checkcaller())
        if cfg.Enabled and callerOk and compareInstances(self, localPlayerCached) and type(method) == "string" then
            local normalized = method:gsub("^%l", string.upper)
            if normalized == "Kick" and canCastToStdString(message) then
                return nil
            end
        end

        return oldNamecall(self, ...)
    end))

    if type(hookfunction) == "function" and localPlayerCached and type(localPlayerCached.Kick) == "function" then
        local oldKick
        oldKick = hookfunction(localPlayerCached.Kick, _newcclosure(function(...)
            local self, message = ...
            local cfg = getgenv().ED_AntiKick
            local callerOk = (not cfg.CheckCaller) or (not _checkcaller())
            if cfg.Enabled and callerOk and compareInstances(self, localPlayerCached) and canCastToStdString(message) then
                return nil
            end
            return oldKick(...)
        end))
    end
end)
end

if getgenv and not getgenv()._YqantgGuardLoaded then
    getgenv()._YqantgGuardLoaded = true
    pcall(_yqGuard_Install)
    task.wait(2.5)
end

-- FOLLOW TARGET + INVIS + AUTO ATTACK + HACKER UI
-- Based on your Attach_Target.txt. Changes (marked "CHANGED"/"ADDED"):
--  * fn7: RANDOM target (any valid player); when the target dies / leaves, a new random one is picked
--  * UI: Auto button -> RANDOM, new ATTACK toggle (original auto attack loop), new INVIS toggle
--  * Owner: Yqantg
--  * v3: LOWHP toggle (luon bam nguoi it mau nhat TOAN SERVER, khong co dinh) + WALLCOMBO toggle (port tu OrbitPanelUltra_Hook8)
--  * v4: AUTO SAVE / AUTO LOAD chay ngam (FollowTarget_config.json)

if not game:IsLoaded() then game.Loaded:Wait() end
do
	local P = game:GetService("Players")
	while not P.LocalPlayer do task.wait() end
end

-- ADDED: AUTO LOAD config (chay ngam)
local CONFIG_FILE = "FollowTarget_config.json"
local FT_Resume = {}
do
	local HttpService = game:GetService("HttpService")

	-- 1) load config da luu
	if isfile and readfile then
		pcall(function()
			if isfile(CONFIG_FILE) then
				local d = HttpService:JSONDecode(readfile(CONFIG_FILE))
				if type(d) == "table" then
					FT_Resume = d
				end
			end
		end)
	end

	-- 2) neu vua server hop -> trang thai resume ghi de len config
	if getgenv().FT_Resumed then
		getgenv().FT_Resumed = nil
		local raw = getgenv().FT_ResumeRaw

		if not raw and isfile and readfile then
			pcall(function()
				if isfile("FollowTarget_resume.json") then
					raw = readfile("FollowTarget_resume.json")
				end
			end)
		end

		if raw then
			local ok, data = pcall(function()
				return HttpService:JSONDecode(raw)
			end)

			if ok and type(data) == "table" then
				for k, v in pairs(data) do
					FT_Resume[k] = v
				end
			end
		end
	end
end

-- ADDED: declarations that live elsewhere in the original file
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")
local localPlayer = Players.LocalPlayer
local currentCamera = workspace.CurrentCamera

local flag3 = false     -- CHANGED: master switch, mac dinh TAT de ban chon target truoc (bat bang UI hoac F6)
local flag4             -- true while targeting
local cFrame
local v2                -- current target (Player)
local flag6 = false
local flag7 = false
local flag8 = false
local flag9 = false
local fn7
local selectedPlayer = nil -- (da xoa chon target / random)
local FT_UI = {} -- UI block gan FT_UI.get de luu vi tri / thu nho
local targetDirty = false -- ADDED: UI bao 'doi target' -> heartbeat chon lai
local setFollowEnabled     -- ADDED: gan trong khoi chinh
local setAllEnabled        -- NUT GOP: bat/tat tat ca 1 lan
local getCandidates        -- ADDED: danh sach target cho HUD (gan trong khoi chinh)
local flag5 = false        -- ADDED: used by the original attack loop
local autoAttackOn = FT_Resume.attack == true -- ADDED: ATTACK toggle
local lowHpOn = true -- ADDED: LOWHP: luon bam nguoi it mau nhat server (khong co dinh)
local awcOn = FT_Resume.awc == true -- ADDED: WALLCOMBO toggle (Auto Wall Combo tu OrbitPanelUltra), co auto save/load
local awcBusy = false      -- ADDED: dang chay chuoi wall combo -> follow/attack tam dung
local invisEnabled = FT_Resume.invis ~= false -- ADDED: INVIS toggle (invis only runs while FOLLOW is ON)
local setInvisEnabled      -- ADDED: assigned in the main block

do
	local flag10 = false
	local v3 = nil
	local v4 = nil
	local v5 = nil
	local tbl5 = {}
	local model = Instance.new("Model", workspace)
	local humanoid = Instance.new("Humanoid", model)
	local part2 = Instance.new("Part", model)
	part2.Name = "HumanoidRootPart"
	part2.CanCollide = false
	part2.Transparency = 1
	part2.Anchored = true
	part2.Size = Vector3.new(2, 2, 1)
	getgenv().InvisHumanoid = humanoid
	getgenv().InvisPart30 = part2
	local flag11 = false

	local function fn10()
		if not flag11 then
			return
		end
		flag11 = false
		getgenv().InvisActive = false
		flag10 = false

		if v3 then
			pcall(function()
				if v3.IsPlaying then
					v3:Stop()
				end
			end)

			v3 = nil
		end

		v4 = nil
		local character = localPlayer.Character

		if character then
			local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")

			if humanoidRootPart and v5 then
				pcall(function()
					humanoidRootPart.CFrame = v5
				end)
			end

			v5 = nil
			local humanoid2 = character:FindFirstChildOfClass("Humanoid")

			if humanoid2 then
				pcall(function()
					workspace.CurrentCamera.CameraSubject = humanoid2
				end)
			end

			pcall(function()
				character:SetAttribute("NoHeadLerp", false)
			end)

			for _, v6 in pairs(tbl5) do
				pcall(function()
					v6:Disconnect()
				end)
			end

			tbl5 = {}

			for _, descendant in pairs(character:GetDescendants()) do
				if descendant:IsA("BasePart") and descendant.Name ~= "HumanoidRootPart" then
					descendant.LocalTransparencyModifier = 0
				end
			end
		end
	end

	local function fn11()
		if v3 then
			pcall(function()
				if v3.IsPlaying then
					v3:Stop()
				end
			end)

			v3 = nil
		end

		v4 = nil
		v5 = nil
		flag10 = false
	end

	local function fn12(arg)
		if not arg:IsA("BasePart") then
			return
		end

		if arg.Name == "HumanoidRootPart" then
			return
		end

		if arg.Transparency == 1 then
			return
		end

		if arg.Name:lower():find("hitbox") then
			return
		end
		arg.LocalTransparencyModifier = 0.5

		local connection3 = arg:GetPropertyChangedSignal("LocalTransparencyModifier"):Connect(function()
			if not flag11 then
				return
			end

			if arg.LocalTransparencyModifier ~= 0.5 then
				arg.LocalTransparencyModifier = 0.5
			end
		end)

		table.insert(tbl5, connection3)
	end

	local function fn13(arg)
		for _, descendant in pairs(arg:GetDescendants()) do
			fn12(descendant)
		end

		local connection3 = arg.DescendantAdded:Connect(function(descendant)
			if flag11 then
				fn12(descendant)
			end
		end)

		table.insert(tbl5, connection3)
	end

	local function fn14()
		if flag11 then
			fn10()
			return
		end
		local character = localPlayer.Character
		if not character then
			return
		end
		local humanoid2 = character:FindFirstChildOfClass("Humanoid")
		local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")
		if not humanoid2 or not humanoidRootPart then
			return
		end
		flag11 = true
		getgenv().InvisActive = true
		flag10 = false
		local character2 = localPlayer.Character

		if character2 then
			fn13(character2)
		end
	end

	RunService.Heartbeat:Connect(function()
		if not flag3 then
			return
		end

		if flag6 or flag8 then
			getgenv().desync = nil
		end

		local flag12 = getgenv().desync ~= nil
		if not flag11 and not flag12 then
			return
		end

		if flag10 then
			return
		end
		flag10 = true
		local character = localPlayer.Character
		local humanoid2 = character and character:FindFirstChildOfClass("Humanoid")
		local humanoidRootPart = character and character:FindFirstChild("HumanoidRootPart")
		if not character or not humanoid2 or not humanoidRootPart then
			flag10 = false
			return
		end

		if humanoid2.Health <= 0 then
			if flag11 then
				task.spawn(fn11)
			end

			flag10 = false
			return
		end

		local cFrame2 = humanoidRootPart.CFrame
		local velocity = humanoidRootPart.Velocity
		if not awcBusy then
			v5 = cFrame2 -- khong luu CFrame dang bi wall combo spoof
		end
		local currentCamera2 = workspace.CurrentCamera
		local flag13 = flag12 and not localPlayer.Character:FindFirstChild("AbsoluteImmortal")
		local cFrame3 = nil

		if flag13 then
			cFrame3 = getgenv().desync.CFrame
			cFrame3 = cFrame3 or nil
		end

		if cFrame3 then
			local flag14

			if currentCamera2 then
				flag14 = not (flag11 and not flag12)
			else
				flag14 = currentCamera2
			end

			if flag14 then
				character:SetAttribute("NoHeadLerp", true)
				currentCamera2.CameraSubject = humanoid
			end

			if flag4 and cFrame then
				part2.CFrame = cFrame
			else
				part2.CFrame = cFrame2
			end

			humanoidRootPart.CFrame = cFrame3
		end

		local v6 = nil

		if flag11 then
			if v4 ~= humanoid2 then
				if v3 then
					pcall(function()
						if v3.IsPlaying then
							v3:Stop()
						end

						v3:Destroy()
					end)

					v3 = nil
				end

				v4 = humanoid2
			end

			local animator = humanoid2:FindFirstChildOfClass("Animator")

			if animator then
				if not v3 or v3.Parent == nil then
					local animation = Instance.new("Animation")
					animation.AnimationId = "rbxassetid://71181015443030"
					v3 = animator:LoadAnimation(animation)
					v3.Priority = Enum.AnimationPriority.Action4
					v3:Play()
					v3:AdjustSpeed(0)
					v3:AdjustWeight(2e9)
				end

				v6 = v3
				v6.TimePosition = 13.45
			end
		end

		RunService.RenderStepped:Wait()
		humanoid.CameraOffset = humanoid2.CameraOffset

		if v6 and v6.IsPlaying then
			pcall(function()
				v6:Stop()
			end)
		end

		if cFrame3 then
			if flag4 and cFrame then
				humanoidRootPart.CFrame = cFrame
			else
				local flag14 = currentCamera2 and UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter and not flag12

				if flag14 then
					flag14 = not (flag11 and not flag12)
				end

				if flag14 then
					local lookVector = currentCamera2.CFrame.LookVector
					local vector = Vector3.new(lookVector.X, 0, lookVector.Z)

					if vector.Magnitude > 0.001 then
						humanoidRootPart.CFrame = CFrame.new(cFrame2.Position, cFrame2.Position + vector)
					else
						humanoidRootPart.CFrame = cFrame2
					end
				else
					humanoidRootPart.CFrame = cFrame2
				end
			end
		end

		humanoidRootPart.Velocity = velocity
		flag10 = false
	end)

	-- CHANGED: khong tu bat invis luc khoi dong; chi bat khi Follow ON (setFollowEnabled)

	task.spawn(function()
		local function fn15(arg)
			while true do
				task.wait()
				if not (localPlayer.Character == arg and arg:FindFirstChild("HumanoidRootPart") and arg:FindFirstChildOfClass("Humanoid")) then
					continue
				end
				break
			end

			if localPlayer.Character ~= arg then
				return
			end
			local humanoidRootPart = arg:FindFirstChild("HumanoidRootPart")

			task.spawn(function()
				while task.wait() and (not localPlayer.Character or localPlayer.Character == arg) do
					if getgenv().desync and not arg:FindFirstChild("AbsoluteImmortal") then
						local tbl6 = {}

						local ok, result = pcall(function()
							return ReplicatedStorage.Resources.NinjaUlt.Afterimage_Despawn:Clone()
						end)

						local ok2, result2 = pcall(function()
							return ReplicatedStorage.Resources.VanishingKick.tpthing:Clone()
						end)

						if ok and result then
							result.Parent = humanoidRootPart
							tbl6[1] = result

							for _, child in pairs(result:GetChildren()) do
								if child:IsA("ParticleEmitter") then
									child.Enabled = true
									child.Rate = 100
								end
							end
						end

						if ok2 and result2 then
							result2.Parent = humanoidRootPart
							tbl6[2] = result2
							result2.Enabled = true
							result2.Rate = 100
						end

						while true do
							if tbl6[1] and tbl6[1].Parent then
								tbl6[1].CFrame = humanoidRootPart.CFrame
							end

							RunService.RenderStepped:Wait()
							if not (not getgenv().desync or arg:FindFirstChild("AbsoluteImmortal")) then
								continue
							end
							break
						end

						for _, v6 in pairs(tbl6) do
							pcall(function()
								v6:Destroy()
							end)
						end
					end
				end
			end)

			task.spawn(function()
				for _, descendant in pairs(arg:GetDescendants()) do
					if descendant:IsA("BasePart") and descendant ~= humanoidRootPart and descendant.Transparency ~= 1 and not descendant.Name:lower():find("hitbox") then
						task.spawn(function()
							while task.wait() and (not localPlayer.Character or localPlayer.Character == arg) do
								if descendant and (flag11 or getgenv().desync and not arg:FindFirstChild("AbsoluteImmortal")) then
									descendant.Transparency = 0.5

									while true do
										RunService.RenderStepped:Wait()
										local flag12 = not flag11
										local absoluteImmortal

										if flag12 then
											absoluteImmortal = not getgenv().desync or arg:FindFirstChild("AbsoluteImmortal")
										else
											absoluteImmortal = flag12
										end

										absoluteImmortal = absoluteImmortal or localPlayer.Character and localPlayer.Character ~= arg
										if not absoluteImmortal then
											continue
										end
										break
									end

									descendant.Transparency = 0
								end
							end
						end)
					end
				end
			end)
		end

		if localPlayer.Character then
			task.spawn(fn15, localPlayer.Character)
		end

		localPlayer.CharacterAdded:Connect(function(character)
			task.spawn(fn15, character)
		end)
	end)

	local function fn20(arg, arg2)
		if not arg then
			return false
		end

		for _, v6 in pairs(arg:GetPlayingAnimationTracks()) do
			if v6.Animation.AnimationId:match(arg2) then
				return true
			end
		end

		return false
	end

	-- CHANGED: tach phan kiem tra hop le ra de dung chung cho che do tu dong va chon tay
	local ignoreUntil = {} -- [Player] = tick: auto tam bo qua target vua tha (tranh chon lai ngay)

	local function isValidTarget(player)
		if player == localPlayer then
			return false
		end

		local character = player.Character
		if not character then
			return false
		end

		local root = character:FindFirstChild("HumanoidRootPart")
		if not root or root.Position.Y < workspace.FallenPartsDestroyHeight + 60 then
			return false -- khong co root / dang roi xuong void -> khong bam
		end

		local humanoid2 = character:FindFirstChildOfClass("Humanoid")
		if not humanoid2 or humanoid2.Health <= 0 then
			return false
		end

		local torso = character:FindFirstChild("Torso")
		if not torso or torso.Transparency == 1 then
			return false
		end

		if fn20(humanoid2, "15128849047") then
			return false
		end

		if character:FindFirstChildWhichIsA("ForceField") then
			return false
		end

		if (character:GetAttribute("Ulted") and (character:GetAttribute("Character") == "Batter" or character:GetAttribute("Character") == "Bald")) or character:FindFirstChild("Counter") then
			return false
		end

		return true
	end

	-- ADDED: target nay follow loop co bi tha ngay khong? (tranh vong lap chon -> tha -> chon)
	local function followable(player)
		if not isValidTarget(player) then
			return false
		end

		local character = player.Character

		if character:GetAttribute("Ulted") then
			return false
		end

		local hum = character:FindFirstChildOfClass("Humanoid")

		if character:FindFirstChild("AbsoluteImmortal") and hum.Health <= 20 then
			return false
		end

		return true
	end

	-- ADDED: nguoi it mau nhat TOAN SERVER (khong gioi han vung)
	local function pickLowestHp()
		local best, bestHp = nil, math.huge

		for _, player in ipairs(Players:GetPlayers()) do
			if (ignoreUntil[player] or 0) <= tick() and followable(player) then
				local hp = player.Character:FindFirstChildOfClass("Humanoid").Health

				if hp > 0 and hp < bestHp then
					best, bestHp = player, hp
				end
			end
		end

		return best
	end

	-- CHANGED: chon target. Co selectedPlayer -> chi bam nguoi do (nil neu tam thoi khong hop le).
	-- CHANGED: khong co -> chon NGAU NHIEN 1 nguoi hop le trong khu vuc.
	fn7 = function()
		return pickLowestHp()
	end

	-- ADDED: danh sach toi da `maxCount` target cho HUD: target hien tai truoc, roi nguoi it mau nhat
	getCandidates = function(maxCount)
		local out = {}

		if v2 and v2.Parent == Players then
			table.insert(out, v2)
		end

		local list = {}

		for _, player in ipairs(Players:GetPlayers()) do
			if player ~= v2 and isValidTarget(player) then
				local character = player.Character
				local position = character.HumanoidRootPart.Position

				if lowHpOn or (position.X >= -500 and position.X <= 800 and position.Z >= -600 and position.Z <= 700) then
					table.insert(list, { player = player, hp = character:FindFirstChildOfClass("Humanoid").Health })
				end
			end
		end

		table.sort(list, function(x, y)
			return x.hp < y.hp
		end)

		for _, e in ipairs(list) do
			if #out >= maxCount then
				break
			end

			table.insert(out, e.player)
		end

		return out
	end

	local function fn19()
		local character = localPlayer.Character

		if sethiddenproperty then
			if character and character.Parent then
				pcall(function()
					sethiddenproperty(character.HumanoidRootPart, "PhysicsRepRootPart", nil)
				end)
			end
		end

		if character and character.Parent then
			pcall(function()
				if currentCamera then
					character:SetAttribute("NoHeadLerp", false)

					if character.Humanoid then
						currentCamera.CameraSubject = character.Humanoid
					end
				end
			end)

			local now = tick()

			repeat
				pcall(function()
					character.HumanoidRootPart.CFrame = CFrame.new(character.HumanoidRootPart.Position)
				end)

				RunService.Heartbeat:Wait()
			until tick() - now > 0.15

			pcall(function()
				character.HumanoidRootPart.AssemblyLinearVelocity = Vector3.zero
			end)

			pcall(function()
				character.HumanoidRootPart.AssemblyAngularVelocity = Vector3.zero
			end)

			pcall(function()
				character.HumanoidRootPart.Velocity = Vector3.zero
			end)

			pcall(function()
				character.HumanoidRootPart.RotVelocity = Vector3.zero
			end)

			local humanoid = character:FindFirstChildOfClass("Humanoid")

			if humanoid then
				pcall(function()
					humanoid.AutoRotate = true
				end)
			end
		end
	end

	local function fn21(arg, arg2, arg3)
		local cframe = CFrame.new(0, 0, 0)
		local v3, v4 = cframe:ToEulerAnglesYXZ()
		local cframe2 = CFrame.fromEulerAnglesYXZ(0, v4, 0)
		return CFrame.new((CFrame.new(cframe.Position) * cframe2 * CFrame.new(0, arg2, arg3)).Position) * cframe2
	end

	local releasing = false

	local respawnBusy = false -- dang hoi sinh: tam dung bam

	local homeCF = nil -- vi tri THAT cua nhan vat ngay truoc khi bat dau bam

	-- Ve cho cu. Bo PhysicsRepRootPart va dat lai CFrame trong CUNG 1 frame,
	-- de server khong bao gio thay minh o vi tri "bam" (toa do goc) -> tranh bi die luc tha target.
	local function goHome()
		local character = localPlayer.Character
		local hrp = character and character:FindFirstChild("HumanoidRootPart")

		if hrp then
			if sethiddenproperty then
				pcall(function()
					sethiddenproperty(hrp, "PhysicsRepRootPart", nil)
				end)
			end

			if homeCF then
				pcall(function()
					hrp.CFrame = homeCF
					hrp.AssemblyLinearVelocity = Vector3.zero
					hrp.AssemblyAngularVelocity = Vector3.zero
				end)

				v5 = homeCF
			end
		end

		fn19() -- reset camera / AutoRotate, giu yen 0.15s o cho cu
		homeCF = nil
	end

	local lastSearch = 0
	local lastLowCheck = 0

	-- Tha target. Chi goi fn19 (reset vi tri/camera) neu dang THUC SU bam,
	-- con lai khong dung vao nhan vat -> luc chua bam thi nhan vat binh thuong.
	local function dropTarget()
		if releasing then
			return
		end

		releasing = true
		local needHome = flag4 or homeCF ~= nil
		if v2 then ignoreUntil[v2] = tick() + 1.5 end -- auto: tam bo qua target vua tha
		flag4 = false

		if needHome then
			goHome()
		end

		v2 = nil
		v2 = fn7()
		releasing = false
	end

	local function fn22()
		local now = nil
		v2 = fn7()

		RunService.Heartbeat:Connect(function()
			if releasing or respawnBusy or awcBusy then
				return
			end

			if not flag3 then
				if flag4 then
					dropTarget()
				end

				return
			end

			if flag9 then
				return
			end

			-- vua doi target trong UI / vua bat -> chon lai tu dau
			if targetDirty then
				targetDirty = false
				v2 = fn7()
			end

			if not v2 then
				if flag4 then
					dropTarget()
				elseif tick() - lastSearch > 0.2 then
					lastSearch = tick()
					v2 = fn7()
				end

				return
			end

			-- ADDED: LOWHP - moi 0.2s kiem tra 1 lan; thay nguoi it mau hon trong server la doi sang ngay (khong co dinh)
			if lowHpOn and tick() - lastLowCheck > 0.2 then
				lastLowCheck = tick()
				local best = fn7()

				if best and best ~= v2 then
					local curHum = v2.Character and v2.Character:FindFirstChildOfClass("Humanoid")
					local bestHum = best.Character and best.Character:FindFirstChildOfClass("Humanoid")

					if curHum and bestHum and bestHum.Health + 1 < curHum.Health then
						v2 = best
						now = nil
					end
				end
			end

			local character = v2.Character
			local character2 = localPlayer.Character
			if not character2 then
				return
			end

			local ownHum = character2:FindFirstChildOfClass("Humanoid")
			if not ownHum or ownHum.Health <= 0 then
				flag4 = false -- minh dang chet: dung bam
				return
			end

			if character2:GetAttribute("Ulted") then
				flag6 = true
				flag4 = false
				return
			end

			flag6 = false
			if flag8 then
				return
			end

			if not character then
				dropTarget()
				return
			end

			if character:GetAttribute("Ulted") or character:FindFirstChild("Counter") then
				dropTarget()
				return
			end

			local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			local humanoidRootPart2 = character2:FindFirstChild("HumanoidRootPart")
			local humanoid2 = character2:FindFirstChildOfClass("Humanoid")

			if not humanoidRootPart or not humanoid or not humanoidRootPart2 or not humanoid2 then
				dropTarget()
				return
			end

			if character:FindFirstChild("AbsoluteImmortal") then
				if humanoid.Health <= 20 then
					dropTarget()
					return
				end

				if not now then
					now = tick()
				elseif tick() - now >= 5 or character:FindFirstChildOfClass("Humanoid") and character.Humanoid.Health <= 10 then
					now = nil
					dropTarget()
					return
				end
			end

			if humanoid.Health <= 0 then
				dropTarget()
				return
			end

			-- target bi day xuong void giua chung: tha ngay, khong bam theo xuong chet
			if humanoidRootPart.Position.Y < workspace.FallenPartsDestroyHeight + 60 then
				dropTarget()
				return
			end

			local torso = character:FindFirstChild("Torso")

			if not torso or torso.Transparency == 1 then
				dropTarget()
				return
			end

			if not flag4 then
				print("[Struglix] Targeting: " .. v2.Name)
				if not homeCF then
					homeCF = humanoidRootPart2.CFrame -- ghi nho cho cu truoc khi bam
				end
				flag4 = true
				humanoid2.AutoRotate = false
			end

			humanoidRootPart2.AssemblyLinearVelocity = Vector3.zero
			humanoidRootPart2.AssemblyAngularVelocity = Vector3.zero

			if currentCamera then
				character2:SetAttribute("NoHeadLerp", true)
				currentCamera.CameraSubject = humanoid
			end

			if not getgenv().desync then
				humanoidRootPart2.CFrame = fn21(humanoidRootPart, 0, 5)
				cFrame = humanoidRootPart2.CFrame
			else
				cFrame = fn21(humanoidRootPart, 0, 5)
			end

			if sethiddenproperty then
				sethiddenproperty(humanoidRootPart2, "PhysicsRepRootPart", humanoidRootPart)
			end
		end)
	end

	-- ADDED: bat/tat follow. Tat = nhan vat hoan toan binh thuong (het invis, tra vi tri). Bat = chay nhu goc.
	setFollowEnabled = function(state)
		state = state and true or false
		if flag3 == state then
			return
		end

		flag3 = state
		targetDirty = true

		if state then
			if invisEnabled and not flag11 then
				fn14()
			end
		else
			-- TAT: ve cho cu truoc, roi moi tat invis (fn10 dat CFrame = v5 = homeCF)
			task.spawn(function()
				releasing = true
				local was = flag4
				flag4 = false

				if was or homeCF then
					goHome()
				elseif sethiddenproperty then
					local c = localPlayer.Character
					local r = c and c:FindFirstChild("HumanoidRootPart")
					if r then
						pcall(function()
							sethiddenproperty(r, "PhysicsRepRootPart", nil)
						end)
					end
				end

				if not flag3 and flag11 then
					fn10()
				end

				if not flag3 then
					homeCF = nil
				end

				v2 = nil
				releasing = false
			end)
		end
	end

	-- ADDED: INVIS toggle. Only changes the invis state while FOLLOW is ON (invis never runs while FOLLOW is OFF).
	setInvisEnabled = function(state)
		invisEnabled = state and true or false

		if not flag3 then
			return
		end

		if invisEnabled and not flag11 then
			fn14()
		elseif not invisEnabled and flag11 then
			fn10()
		end
	end

	-- ADDED: chet / hoi sinh. Don sach moi thu ma script da dung vao, roi tra lai nut goc cua game.
	local aliveGui = {} -- ScreenGui cua game dang bat luc nhan vat con song

	task.spawn(function()
		while true do
			task.wait(1)
			local c = localPlayer.Character
			local h = c and c:FindFirstChildOfClass("Humanoid")
			local pg = localPlayer:FindFirstChild("PlayerGui")

			if h and h.Health > 0 and pg then
				local snap = {}

				for _, g in ipairs(pg:GetChildren()) do
					if g:IsA("ScreenGui") and g.Enabled then
						snap[g.Name] = true
					end
				end

				aliveGui = snap
			end
		end
	end)

	local function repairAfterRespawn(char)
		task.wait(1.5) -- de game tu dung xong UI cua no truoc

		if localPlayer.Character ~= char then
			return
		end

		local hum = char:FindFirstChildOfClass("Humanoid")

		if hum then
			pcall(function()
				hum.AutoRotate = true
			end)

			pcall(function()
				workspace.CurrentCamera.CameraSubject = hum
			end)
		end

		pcall(function()
			char:SetAttribute("NoHeadLerp", false)
		end)

		-- bat lai dieu khien mac dinh (nut di chuyen / nhay tren mobile)
		pcall(function()
			local scripts = localPlayer:FindFirstChild("PlayerScripts")
			local pm = scripts and scripts:FindFirstChild("PlayerModule")

			if pm then
				require(pm):GetControls():Enable()
			end
		end)

		-- bat lai GUI cua game ma luc song dang bat nhung sau khi chet bi tat
		local pg = localPlayer:FindFirstChild("PlayerGui")

		if pg then
			for _, g in ipairs(pg:GetChildren()) do
				if g:IsA("ScreenGui") and not g.Enabled and aliveGui[g.Name] then
					pcall(function()
						g.Enabled = true
					end)
				end
			end
		end
	end

	local function onDeath(char)
		flag4 = false
		homeCF = nil
		v2 = nil

		local hrp = char:FindFirstChild("HumanoidRootPart")

		if hrp and sethiddenproperty then
			pcall(function()
				sethiddenproperty(hrp, "PhysicsRepRootPart", nil)
			end)
		end

		fn11() -- dung animation invis
	end

	local function hookDeath(char)
		task.spawn(function()
			local hum = char:WaitForChild("Humanoid", 10)

			if hum then
				hum.Died:Connect(function()
					onDeath(char)
				end)
			end
		end)
	end

	local function onRespawn(char)
		respawnBusy = true
		flag4 = false
		homeCF = nil
		v2 = nil
		releasing = false

		local wasInvis = flag11

		if flag11 then
			for _, c in pairs(tbl5) do
				pcall(function()
					c:Disconnect()
				end)
			end

			tbl5 = {}
			flag11 = false
			getgenv().InvisActive = false
			fn11()
		end

		task.spawn(function()
			char:WaitForChild("Humanoid", 10)
			char:WaitForChild("HumanoidRootPart", 10)
			repairAfterRespawn(char)

			-- invis chi ap lai SAU khi da tra nut goc
			if flag3 and invisEnabled and wasInvis and localPlayer.Character == char and not flag11 then
				fn14()
			end

			targetDirty = true
			respawnBusy = false
		end)
	end

	if localPlayer.Character then
		hookDeath(localPlayer.Character)
	end

	localPlayer.CharacterAdded:Connect(function(char)
		hookDeath(char)
		onRespawn(char)
	end)


	-- ORIGINAL auto attack loop (fn20 in the source), gated by the ATTACK toggle
	local function fnAttack()
		local now = nil
		local tbl6 = { { Goal = "LeftClick", MousePos = CFrame.new(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0) } }
		local tbl7 = { { Goal = "LeftClickRelease" } }
		local tbl8 = { { Mobile = true, Goal = "LeftClick", MousePos = CFrame.new(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0) } }

		local tbl9 = {
			{
				Dash = Enum.KeyCode.W,
				Key = Enum.KeyCode.Q,
				Goal = "KeyPress",
				MousePos = CFrame.new(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
			},
		}

		local tbl10 = {
			"17799224866",
			"17838006839",
			"17838619895",
			"17857788598",
			"17857880283",
			"18179181663",
			"18182425133",
			"18464351556",
			"18464356233",
			"18464372850",
			"18464362124",
			"136370737633649",
			"130301810149072",
			"17889290569",
			"10479335397",
			"18896229321",
		}

		local function fn21(arg)
			if not arg then
				return false
			end

			for _, v3 in pairs(arg:GetPlayingAnimationTracks()) do
				local animationId = v3.Animation.AnimationId

				for _, v4 in ipairs(tbl10) do
					if animationId:match(v4) then
						flag5 = true
						return true
					end
				end
			end

			flag5 = false
			return false
		end

		local function fn22(arg)
			if not arg then
				return false
			end

			for _, v3 in pairs(arg:GetPlayingAnimationTracks()) do
				local animationId = v3.Animation.AnimationId
				if animationId:match("18435535291") or animationId:match("18435383478") then
					return true
				end
			end

			return false
		end

		local flag11 = false

		RunService.Heartbeat:Connect(function()
			if not flag3 then
				return
			end

			if not autoAttackOn then -- ADDED: ATTACK toggle
				return
			end

			if awcBusy then -- ADDED: dang chay wall combo
				return
			end

			if flag11 then
				return
			end

			if getgenv().desync then
				return
			end

			if flag7 then
				return
			end

			if flag6 then
				VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game)
				task.wait(0.001)
				VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game)
				task.wait(0.05)
				local character = localPlayer.Character
				if not character then
					return
				end
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				local humanoidRootPart = character:FindFirstChild("HumanoidRootPart")
				if not humanoid or not humanoidRootPart then
					return
				end

				if fn22(humanoid) or humanoidRootPart.Anchored == true then
					return
				end
				local playerGui = localPlayer:FindFirstChild("PlayerGui")
				if not playerGui then
					return
				end
				local hotbar = playerGui:FindFirstChild("Hotbar")
				if not hotbar then
					return
				end
				local backpack = hotbar:FindFirstChild("Backpack")
				if not backpack then
					return
				end
				local hotbar2 = backpack:FindFirstChild("Hotbar")
				if not hotbar2 then
					return
				end
				local n22 = hotbar2:FindFirstChild("2")

				if n22 then
					local base = n22:FindFirstChild("Base")

					if base then
						if base:FindFirstChild("Cooldown") == nil or base:FindFirstChild("Cooldown").Size.Y.Scale >= -0.2 then
							VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Two, false, game)
							task.wait(0.001)
							VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Two, false, game)
							task.wait(0.05)
						end
					end
				end
			else
				if not v2 then
					return
				end
				local character = v2.Character
				local character2 = localPlayer.Character
				if not character or not character2 then
					return
				end

				if character:FindFirstChildWhichIsA("ForceField") then
					return
				end

				if character:FindFirstChild("AbsoluteImmortal") then
					return
				end

				if character:FindFirstChild("BeingGrabbed") then
					return
				end

				if character:FindFirstChild("HunterCounter") then
					return
				end

				if character:FindFirstChild("AtomicCounter") then
					return
				end
				local humanoid = character2:FindFirstChildOfClass("Humanoid")
				if fn21(humanoid) then
					return
				end
				local humanoid2 = character:FindFirstChildOfClass("Humanoid")
				local torso = character:FindFirstChild("Torso")
				if not humanoid2 or not torso or torso.Transparency == 1 then
					return
				end
				flag11 = true
				local communicate = character2:FindFirstChild("Communicate")
				if not communicate then
					flag11 = false
					return
				end

				if not character2:GetAttribute("HoldingSpace") then
					local communicate2 = character2:FindFirstChild("Communicate")

					pcall(communicate2.FireServer, communicate2, {
						Goal = "KeyPress",
						Key = Enum.KeyCode.Space,
						MousePos = CFrame.new(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
					})
				end

				if character2:FindFirstChild("Ragdoll") or character2:FindFirstChild("RagdollSim") then
					communicate:FireServer({ Dash = Enum.KeyCode.S, Key = Enum.KeyCode.Q, Goal = "KeyPress" })
				end

				if character:FindFirstChild("Ragdoll") or character:FindFirstChild("RagdollSim") or humanoid2.Health <= 10 then
					if character2:GetAttribute("HoldingM1") then
						communicate:FireServer(unpack(tbl7))
						task.wait(0.1)
					end

					print("spaming moves")

					if not (humanoid2.Health <= 10) then
						if not now or tick() - now >= 7 then
							communicate:FireServer(unpack(tbl9))
							now = tick()
						end
					end

					VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.One, false, game)
					task.wait(0.001)
					VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.One, false, game)
					task.wait(0.05)
					VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Two, false, game)
					task.wait(0.001)
					VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Two, false, game)
					task.wait(0.05)
					VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Three, false, game)
					task.wait(0.001)
					VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Three, false, game)
					task.wait(0.05)
					VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Four, false, game)
					task.wait(0.001)
					VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Four, false, game)
				else
					task.wait(0.1)
					print("spaming m1")

					if character2:GetAttribute("mobile") then
						communicate:FireServer(unpack(tbl8))
					else
						communicate:FireServer(unpack(tbl6))
					end

					task.wait(0.1)
					communicate:FireServer(unpack(tbl7))
					task.wait(0.1)
				end
			end

			flag11 = false
		end)
	end

	-- ===== ADDED: AUTO WALL COMBO (anywhere) - port tu OrbitPanelUltra_Hook8 "Auto Wall Combo Mode 2" =====
	-- Khi Combo cua minh dat 5: khoa camera ~0.7s, moi Heartbeat desync CFrame (nam ngua, -0.5 Y) roi tra ve that o RenderStepped,
	-- sau do spam {Goal = "Wall Combo"} 20 lan. Follow / attack tam dung trong luc nay. Chi chay khi WALLCOMBO ON + FOLLOW ON.
	local awcSpoof, awcLastCombo, awcAttrConn = nil, nil, nil

	local function awcSpam()
		local ch = localPlayer.Character
		local comm = ch and (ch:FindFirstChild("Communicate") or ch:WaitForChild("Communicate", 2))

		if not comm then
			return
		end

		for _ = 1, 20 do
			pcall(function()
				comm:FireServer({ Goal = "Wall Combo" })
			end)
		end
	end

	local function awcTrigger(ch)
		if not (awcOn and flag3) or awcBusy then
			return
		end

		local root = ch and ch:FindFirstChild("HumanoidRootPart")

		if not root then
			return
		end

		awcBusy = true

		task.spawn(function()
			local cam = workspace.CurrentCamera
			local savedType = cam.CameraType
			local savedCF = cam.CFrame

			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = savedCF

			pcall(function()
				-- vi tri + spoof duoc Heartbeat ben duoi xu ly MOI FRAME (bam theo target that), o day chi giu cua so 0.6s
				local t0 = os.clock()
				awcSpoof = true

				repeat
					task.wait()
				until os.clock() >= t0 + 0.6 or not flag3

				awcSpoof = nil

				if flag3 then
					task.spawn(awcSpam)
				end
			end)

			awcSpoof = nil
			cam.CameraType = savedType
			awcBusy = false
		end)
	end

	RunService.Heartbeat:Connect(function()
		local ch = localPlayer.Character

		-- du phong: neu AttributeChanged khong ban, doc truc tiep Combo moi frame
		if ch and awcOn and flag3 then
			local c = ch:GetAttribute("Combo")

			if c ~= awcLastCombo then
				awcLastCombo = c

				if c == 5 then
					awcTrigger(ch)
				end
			end
		end

		if not awcSpoof then
			return
		end

		local root = ch and ch:FindFirstChild("HumanoidRootPart")
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")

		if root and hum and hum.Health > 0 then
			local base = root.CFrame
			local tr = v2 and v2.Character and v2.Character:FindFirstChild("HumanoidRootPart")

			if tr then
				-- follow dang tam dung: tu bo PhysicsRepRootPart va bam sat target that (cap nhat moi frame, target di dau theo do)
				if sethiddenproperty then
					pcall(sethiddenproperty, root, "PhysicsRepRootPart", nil)
				end

				base = tr.CFrame * CFrame.new(0, 0, 3)
			end

			root.CFrame = base * CFrame.new(0, -0.5, 0) * CFrame.Angles(math.rad(-90), 0, 0)
			RunService.RenderStepped:Wait()
			root.CFrame = base
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end)

	local function awcInit(ch)
		awcLastCombo = nil

		if awcAttrConn then
			awcAttrConn:Disconnect()
		end

		awcAttrConn = ch.AttributeChanged:Connect(function(a)
			if a == "Combo" and ch:GetAttribute("Combo") == 5 then
				awcTrigger(ch)
			end
		end)
	end

	if localPlayer.Character then
		task.spawn(awcInit, localPlayer.Character)
	end

	localPlayer.CharacterAdded:Connect(awcInit)

	task.wait(1)
	fn22()
	fnAttack()
end

local espEnabled = FT_Resume.hud ~= false -- bat/tat bang HUD 3 target
local FixLag = { on = false } -- ADDED: FIXLAG toggle (tach tu autofarmsoucrev4), dinh nghia ham ben duoi

-- ============================================================
-- ADDED: AUTO SERVERHOP (server hien tai < MIN_PLAYERS nguoi -> sang server khac, tranh server full)
-- ============================================================
local HopCtl = { on = (FT_Resume.hop == true), busy = false, status = "" }
local ResetCtl = { on = (FT_Resume.reset == true), count = 0, limit = 9 } -- ADDED: AUTORESET: dat du limit kill ma chua chet -> tu reset

do
	local HttpService = game:GetService("HttpService")
	local TeleportService = game:GetService("TeleportService")

	local MIN_PLAYERS = 5     -- server hien tai < so nay thi hop; server dich cung phai >= so nay
	local SLOT_BUFFER = 2     -- chi vao server con trong it nhat bay nhieu slot (tranh full khi hop)
	local GRACE = 15          -- giay cho sau khi vao server (cho player load xong) roi moi kiem tra
	local CHECK_EVERY = 3     -- chu ky kiem tra (giay)
	local RETRY_WAIT = 4      -- cho giua cac lan thu lai (giay)
	local PAGES = 5           -- so trang server quet (moi trang 100 server)
	local REEXEC_SRC = ""     -- (tuy chon) dan loadstring(game:HttpGet("..."))() de tu chay lai script sau khi hop
	local REEXEC_FILE = "Attach_Target.lua" -- neu REEXEC_SRC trong: tu chay lai tu file nay trong thu muc workspace cua executor
	local RESUME_FILE = "FollowTarget_resume.json"

	local joinedAt = os.clock()
	local tried = {}          -- server da thu / server hien tai -> khong chon lai
	tried[game.JobId] = true

	local httpReq = (syn and syn.request) or (http and http.request) or http_request or request or (fluxus and fluxus.request)
	local queueTp = queue_on_teleport or (syn and syn.queue_on_teleport)

	local canFile = writefile ~= nil and readfile ~= nil
	local queued = false

	local function getReexec()
		if REEXEC_SRC ~= "" then
			return REEXEC_SRC
		end

		if isfile and isfile(REEXEC_FILE) then
			return 'loadstring(readfile("' .. REEXEC_FILE .. '"))()'
		end
	end

	-- luu cac nut dang bat + dat lenh chay lai script o server moi. Tra ve true neu da san sang resume.
	local function prepareResume()
		local reexec = getReexec()

		if not queueTp or not reexec then
			return false
		end

		local ok, json = pcall(function()
			return HttpService:JSONEncode({
				follow = flag3,
				attack = autoAttackOn,
				lowhp = lowHpOn,
				awc = awcOn,
				invis = invisEnabled,
				hud = espEnabled,
				hop = HopCtl.on,
				reset = ResetCtl.on,
				fixlag = FixLag.on,
			})
		end)

		if not ok then
			return false
		end

		if canFile then
			pcall(writefile, RESUME_FILE, json) -- moi lan thu hop deu cap nhat lai file
		end

		if queued then
			return true -- da queue roi (tranh chay script 2 lan)
		end

		queued = true

		local prefix = "getgenv().FT_Resumed = true; "

		if not canFile then
			prefix = "getgenv().FT_ResumeRaw = [==[" .. json .. "]==]; " .. prefix
		end

		pcall(queueTp, prefix .. reexec)
		return true
	end

	local function fetch(url)
		if httpReq then
			local ok, res = pcall(httpReq, { Url = url, Method = "GET" })
			if ok and res and res.Body and (res.StatusCode == nil or res.StatusCode == 200) then
				return res.Body
			end
		end

		local ok, body = pcall(function()
			return game:HttpGet(url)
		end)

		if ok then
			return body
		end
	end

	local function findServer()
		local cursor = ""
		local pool = {}

		for _ = 1, PAGES do
			local url = ("https://games.roblox.com/v1/games/%d/servers/Public?sortOrder=Desc&limit=100"):format(game.PlaceId)

			if cursor ~= "" then
				url = url .. "&cursor=" .. cursor
			end

			local body = fetch(url)
			local ok, data = pcall(function()
				return body and HttpService:JSONDecode(body)
			end)

			if not ok or type(data) ~= "table" or type(data.data) ~= "table" then
				break
			end

			for _, s in ipairs(data.data) do
				if s.id and not tried[s.id] and s.playing and s.maxPlayers
					and s.playing >= MIN_PLAYERS
					and s.playing <= s.maxPlayers - SLOT_BUFFER then
					table.insert(pool, s)
				end
			end

			if #pool >= 3 or not data.nextPageCursor then
				break
			end

			cursor = data.nextPageCursor
		end

		if #pool == 0 then
			return nil
		end

		table.sort(pool, function(a, b)
			return a.playing > b.playing
		end)

		return pool[math.random(1, math.min(3, #pool))] -- chon ngau nhien trong top 3 de do dung do nhau
	end

	function HopCtl.hop()
		if HopCtl.busy then
			return
		end

		HopCtl.busy = true
		HopCtl.status = "searching server..."

		task.spawn(function()
			local server = findServer()

			if not server then
				HopCtl.status = "no server found, retry..."
				task.wait(RETRY_WAIT)
				HopCtl.busy = false
				return
			end

			tried[server.id] = true
			local resumed = prepareResume()
			HopCtl.status = string.format("hop -> %d/%d%s", server.playing, server.maxPlayers, resumed and "" or " (no auto-resume)")

			local ok = pcall(function()
				TeleportService:TeleportToPlaceInstance(game.PlaceId, server.id, localPlayer)
			end)

			if not ok then
				task.wait(RETRY_WAIT)
				HopCtl.busy = false
				return
			end

			-- an toan: neu 25s ma chua teleport duoc thi cho phep thu server khac
			task.delay(25, function()
				HopCtl.busy = false
			end)
		end)
	end

	-- hop that bai (server full / het cho...) -> thu server khac
	TeleportService.TeleportInitFailed:Connect(function(player)
		if player == localPlayer then
			HopCtl.status = "hop failed, next server..."
			task.wait(RETRY_WAIT)
			HopCtl.busy = false
		end
	end)

	task.spawn(function()
		while true do
			task.wait(CHECK_EVERY)

			if HopCtl.on
				and not HopCtl.busy
				and os.clock() - joinedAt > GRACE
				and #Players:GetPlayers() < MIN_PLAYERS then
				HopCtl.hop()
			end
		end
	end)
end

-- ============================================================
-- ADDED: hien so KILL (leaderstats.Kills) tren man hinh
-- ============================================================
do
	local parentGui = (gethui and gethui()) or game:GetService("CoreGui")
	local GREEN = Color3.fromRGB(0, 255, 120)

	local sg = Instance.new("ScreenGui")
	sg.Name = "FollowTargetKills"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 6
	sg.Parent = parentGui

	local lbl = Instance.new("TextLabel")
	lbl.AnchorPoint = Vector2.new(0.5, 0)
	lbl.Position = UDim2.new(0.5, 0, 0, 8)
	lbl.Size = UDim2.fromOffset(190, 30)
	lbl.BackgroundColor3 = Color3.fromRGB(3, 10, 6)
	lbl.BackgroundTransparency = 0.15
	lbl.BorderSizePixel = 0
	lbl.Font = Enum.Font.Code
	lbl.TextSize = 16
	lbl.TextColor3 = GREEN
	lbl.Text = "KILLS: --"
	lbl.Parent = sg

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = lbl

	local stroke = Instance.new("UIStroke")
	stroke.Color = GREEN
	stroke.Thickness = 1.2
	stroke.Parent = lbl

	local base = nil -- so kill luc bat dau -> hien (+n) trong phien
	local prev = nil -- gia tri Kills o lan doc truoc -> tinh so kill moi tang

	-- chet / respawn -> dem lai tu 0
	local function watchChar(char)
		ResetCtl.count = 0
		local hum = char:WaitForChild("Humanoid", 10)

		if hum then
			hum.Died:Connect(function()
				ResetCtl.count = 0
			end)
		end
	end

	localPlayer.CharacterAdded:Connect(watchChar)

	if localPlayer.Character then
		task.spawn(watchChar, localPlayer.Character)
	end

	-- ADDED: ep reset: lap lai cho den khi nhan vat chet that / duoc thay bang nhan vat moi (toi da 8s).
	-- Moi vong dung het cac cach: Health=0, ChangeState(Dead), BreakJoints, TakeDamage, pha Neck, roi xuong void.
	local forcing = false

	local function doReset()
		if forcing then
			return
		end

		forcing = true

		pcall(function()
			game:GetService("StarterGui"):SetCore("SendNotification", {
				Title = "AutoReset", Text = "Dat " .. ResetCtl.limit .. " kill -> ep reset", Duration = 2,
			})
		end)

		local startChar = localPlayer.Character
		local conns = {}

		local function voidDrop()
			local ch = localPlayer.Character
			local root = ch and ch:FindFirstChild("HumanoidRootPart")

			if root then
				local y = math.max(workspace.FallenPartsDestroyHeight - 300, -100000)
				pcall(function()
					root.AssemblyLinearVelocity = Vector3.zero
					root.CFrame = CFrame.new(root.Position.X, y, root.Position.Z)
				end)
			end
		end

		task.spawn(function()
			local t0 = os.clock()
			local step = 0

			while os.clock() - t0 < 8 do
				local ch = localPlayer.Character
				local hum = ch and ch:FindFirstChildOfClass("Humanoid")

				if ch ~= startChar or not hum or hum.Health <= 0 then
					break -- da chet that / da hoi sinh
				end

				step = step + 1

				pcall(function()
					hum.Health = 0
				end)
				pcall(function()
					hum:ChangeState(Enum.HumanoidStateType.Dead)
				end)
				pcall(function()
					hum:TakeDamage(1e9)
				end)
				pcall(function()
					ch:BreakJoints()
				end)

				if step >= 2 then
					-- pha Neck (nhieu game giet nhan vat khi mat Neck)
					for _, d in ipairs(ch:GetDescendants()) do
						if d:IsA("Motor6D") and d.Name == "Neck" then
							pcall(function()
								d:Destroy()
							end)
						end
					end

					-- roi xuong void moi frame (ghi o ca Stepped va Heartbeat de thang cac script khac ghi CFrame)
					if #conns == 0 then
						table.insert(conns, RunService.Stepped:Connect(voidDrop))
						table.insert(conns, RunService.Heartbeat:Connect(voidDrop))
					end
				end

				task.wait(0.1)
			end

			for _, c in ipairs(conns) do
				c:Disconnect()
			end

			forcing = false
		end)
	end

	task.spawn(function()
		while sg.Parent do
			local val
			local ok = pcall(function()
				val = game:GetService("Players").LocalPlayer.leaderstats.Kills.Value
			end)

			if ok and val ~= nil then
				if base == nil or (type(val) == "number" and val < base) then
					base = val -- reset khi doi server / bi reset leaderstats
				end

				if type(val) == "number" then
					if prev ~= nil and val > prev then
						ResetCtl.count = ResetCtl.count + (val - prev) -- moi lan Kills tang
					end

					prev = val

					if ResetCtl.on and ResetCtl.count >= ResetCtl.limit then
						ResetCtl.count = 0
						doReset()
					end

					lbl.Text = string.format("KILLS: %d  (+%d)", val, val - base)

					if ResetCtl.on then
						lbl.Text = lbl.Text .. string.format(" | %d/%d", ResetCtl.count, ResetCtl.limit)
					end
				else
					lbl.Text = "KILLS: " .. tostring(val)
				end
			else
				lbl.Text = "KILLS: --"
			end

			task.wait(0.2)
		end
	end)
end

-- ============================================================
-- ADDED: HUD kieu hacker - bang mo phong 3 nhan vat (1 dang khoa + 2 hang cho)
-- ============================================================
do
	local parentGui = (gethui and gethui()) or game:GetService("CoreGui")

	local GREEN = Color3.fromRGB(0, 255, 120)
	local DIM = Color3.fromRGB(0, 150, 75)
	local RED = Color3.fromRGB(255, 60, 60)
	local FONT = Enum.Font.Code
	local CARD_H, GAP, TOP = 100, 6, 46

	local function new(class, props, parent)
		local o = Instance.new(class)

		for k, v in pairs(props) do
			o[k] = v
		end

		o.Parent = parent
		return o
	end

	local function text(parent, x, y, h, size, color, align)
		return new("TextLabel", {
			BackgroundTransparency = 1,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.new(1, -(x + 6), 0, h),
			Font = FONT,
			TextSize = size,
			TextColor3 = color,
			TextXAlignment = align or Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = "",
		}, parent)
	end

	local sg = new("ScreenGui", { Name = "FollowTargetHUD", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 6 }, parentGui)

	local panel = new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -8, 0, 8),
		Size = UDim2.fromOffset(292, TOP + 3 * CARD_H + 2 * GAP + 30),
		BackgroundColor3 = Color3.fromRGB(3, 10, 6),
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Visible = false,
	}, sg)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, panel)
	local panelStroke = new("UIStroke", { Color = GREEN, Thickness = 1.5 }, panel)
	local uiScale = new("UIScale", {}, panel)

	-- header
	local title = text(panel, 8, 4, 16, 13, GREEN)
	local online = text(panel, 8, 4, 16, 11, DIM, Enum.TextXAlignment.Right)
	local hex = text(panel, 8, 22, 12, 10, DIM)
	new("Frame", {
		Position = UDim2.fromOffset(6, 40),
		Size = UDim2.new(1, -12, 0, 1),
		BackgroundColor3 = GREEN,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
	}, panel)

	-- tia quet chay doc bang
	local scan = new("Frame", {
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = GREEN,
		BackgroundTransparency = 0.8,
		BorderSizePixel = 0,
		ZIndex = 10,
	}, panel)

	-- 3 the nhan vat
	local slots = {}

	for i = 1, 3 do
		local card = new("Frame", {
			Position = UDim2.fromOffset(6, TOP + (i - 1) * (CARD_H + GAP)),
			Size = UDim2.new(1, -12, 0, CARD_H),
			BackgroundColor3 = Color3.fromRGB(5, 22, 13),
			BackgroundTransparency = 0.2,
			BorderSizePixel = 0,
		}, panel)
		local stroke = new("UIStroke", { Color = DIM, Thickness = 1 }, card)

		local vp = new("ViewportFrame", {
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.fromOffset(80, CARD_H - 8),
			BackgroundColor3 = Color3.fromRGB(2, 16, 9),
			BackgroundTransparency = 0.1,
			BorderSizePixel = 0,
			Ambient = Color3.fromRGB(0, 170, 85),
			LightColor = Color3.fromRGB(0, 255, 140),
		}, card)
		new("UIStroke", { Color = DIM, Thickness = 1 }, vp)
		local cam = new("Camera", { FieldOfView = 32 }, vp)
		vp.CurrentCamera = cam

		local l1 = text(card, 90, 4, 14, 12, GREEN)
		local name = text(card, 90, 19, 16, 14, Color3.fromRGB(220, 255, 235))
		local barBg = new("Frame", {
			Position = UDim2.fromOffset(90, 40),
			Size = UDim2.new(1, -96, 0, 8),
			BackgroundColor3 = Color3.fromRGB(10, 40, 24),
			BorderSizePixel = 0,
		}, card)
		local barFill = new("Frame", { Size = UDim2.fromScale(1, 1), BorderSizePixel = 0 }, barBg)
		local hpTxt = text(card, 90, 51, 12, 10, GREEN)
		local posTxt = text(card, 90, 65, 12, 10, DIM)
		local stat = text(card, 90, 79, 12, 10, DIM)
		local empty = new("TextLabel", {
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			Font = FONT,
			TextSize = 12,
			TextColor3 = DIM,
			Text = "-- NO SIGNAL --",
			Visible = false,
		}, card)

		slots[i] = {
			card = card, stroke = stroke, vp = vp, cam = cam,
			l1 = l1, name = name, barFill = barFill, hpTxt = hpTxt, posTxt = posTxt, stat = stat, empty = empty,
			parts = { vp, l1, name, barBg, hpTxt, posTxt, stat },
			char = nil, model = nil, center = Vector3.zero, size = Vector3.new(2, 5, 1),
		}
	end

	local footer = text(panel, 8, TOP + 3 * CARD_H + 2 * GAP + 6, 14, 10, DIM)

	-- ===== mo phong nhan vat: ban sao mau xanh "hologram" quay tron trong ViewportFrame =====
	local REMOVE = {
		"Script", "LocalScript", "ModuleScript", "Humanoid", "Shirt", "Pants", "ShirtGraphic",
		"SurfaceAppearance", "Decal", "Texture", "ForceField", "Highlight", "ParticleEmitter",
		"Beam", "Trail", "Sound", "BillboardGui", "SurfaceGui", "PointLight", "SpotLight", "SurfaceLight",
	}

	local function clearModel(slot)
		if slot.model then
			pcall(function()
				slot.model:Destroy()
			end)

			slot.model = nil
		end
	end

	local function buildModel(slot, char)
		clearModel(slot)

		local ok, clone = pcall(function()
			local old = char.Archivable
			char.Archivable = true
			local c = char:Clone()
			char.Archivable = old
			return c
		end)

		if not ok or not clone then
			return
		end

		for _, d in ipairs(clone:GetDescendants()) do
			pcall(function()
				local kill = false

				for _, cls in ipairs(REMOVE) do
					if d:IsA(cls) then
						kill = true
						break
					end
				end

				if kill then
					d:Destroy()
				elseif d:IsA("BasePart") then
					local hidden = d.Transparency >= 0.99 or d.Name == "HumanoidRootPart" or d.Name:lower():find("hitbox") ~= nil
					d.Anchored = true
					d.CanCollide = false
					d.Material = Enum.Material.ForceField
					d.Color = GREEN
					d.Transparency = hidden and 1 or 0.1

					if d:IsA("MeshPart") then
						d.TextureID = ""
					end
				end
			end)
		end

		clone.Parent = slot.vp

		local okBox, cf, size = pcall(function()
			return clone:GetBoundingBox()
		end)

		if okBox then
			slot.center = cf.Position
			slot.size = size
		else
			slot.center = (clone:GetPivot()).Position
			slot.size = Vector3.new(2, 5, 1)
		end

		slot.model = clone
	end

	-- danh sach player cho 3 slot (cap nhat 4 lan / giay)
	local list = {}

	task.spawn(function()
		while sg.Parent do
			if espEnabled and flag3 and getCandidates then
				local ok, res = pcall(getCandidates, 3)

				if ok then
					list = res
				end
			end

			task.wait(0.25)
		end
	end)

	-- keo bang bang header
	do
		local dragging, dragStart, startPos

		title.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = input.Position
				startPos = panel.Position
			end
		end)

		UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local d = (input.Position - dragStart) / uiScale.Scale
				panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end)

		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
	end

	local lastHex = 0

	RunService.RenderStepped:Connect(function()
		local show = espEnabled and flag3
		panel.Visible = show

		if not show then
			return
		end

		local t = os.clock()
		local cam = workspace.CurrentCamera

		if cam then
			uiScale.Scale = math.clamp(cam.ViewportSize.Y / 600, 0.55, 1)
		end

		-- header: con tro nhap nhay, thinh thoang giat, dong hex chay lien tuc
		title.Text = "> TARGET_ACQUISITION" .. ((math.floor(t * 2) % 2 == 0) and "_" or " ")

		if math.random() < 0.02 then
			title.Position = UDim2.fromOffset(8 + math.random(-2, 2), 4)
		else
			title.Position = UDim2.fromOffset(8, 4)
		end

		online.Text = flag4 and "[ENGAGED]" or "[ONLINE]"
		online.TextColor3 = flag4 and RED or DIM

		if t - lastHex > 0.12 then
			lastHex = t
			hex.Text = string.format("0x%06X 0x%06X 0x%06X 0x%06X", math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF), math.random(0, 0xFFFFFF))
		end

		scan.Position = UDim2.fromScale(0, (t * 0.45) % 1)
		panelStroke.Color = flag4 and RED or GREEN

		-- 3 the
		for i, slot in ipairs(slots) do
			local player = list[i]
			local char = player and player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local ok = hum ~= nil and hrp ~= nil

			slot.empty.Visible = not ok

			for _, p in ipairs(slot.parts) do
				p.Visible = ok
			end

			if not ok then
				if slot.char then
					slot.char = nil
					clearModel(slot)
				end

				slot.stroke.Color = DIM
			else
				if slot.char ~= char then
					slot.char = char
					buildModel(slot, char)
					slot.name.Text = "> " .. string.upper(player.Name)
				end

				local locked = player == v2
				local maxHp = math.max(hum.MaxHealth, 1)
				local ratio = math.clamp(hum.Health / maxHp, 0, 1)
				local color = Color3.fromHSV(0.33 * ratio, 0.85, 1)

				if locked then
					slot.l1.Text = string.format("TGT-%02d :: %s", i, flag4 and "LOCKED" or "ACQUIRING")
					slot.l1.TextColor3 = RED
					slot.stroke.Color = RED
					slot.stroke.Transparency = 0.5 - 0.5 * math.sin(t * 6) * 0.5
				else
					slot.l1.Text = string.format("TGT-%02d :: QUEUE", i)
					slot.l1.TextColor3 = GREEN
					slot.stroke.Color = DIM
					slot.stroke.Transparency = 0
				end

				slot.barFill.Size = UDim2.fromScale(ratio, 1)
				slot.barFill.BackgroundColor3 = color
				slot.hpTxt.Text = string.format("HP %d/%d [%d%%]", math.floor(hum.Health), math.floor(maxHp), math.floor(ratio * 100))

				local p = hrp.Position
				slot.posTxt.Text = string.format("X:%d Y:%d Z:%d", math.floor(p.X), math.floor(p.Y), math.floor(p.Z))

				local badges = {}
				if char:GetAttribute("Ulted") then table.insert(badges, "ULTED") end
				if char:FindFirstChild("AbsoluteImmortal") then table.insert(badges, "IMMORTAL") end
				if char:FindFirstChild("Counter") then table.insert(badges, "COUNTER") end
				if char:FindFirstChildWhichIsA("ForceField") then table.insert(badges, "SHIELD") end

				if #badges > 0 then
					slot.stat.Text = "! " .. table.concat(badges, " ")
					slot.stat.TextColor3 = RED
				else
					slot.stat.Text = "STATUS: CLEAR"
					slot.stat.TextColor3 = DIM
				end

				-- mo hinh quay quanh nhan vat
				if slot.model then
					local a = t * 0.9 + i
					local dist = math.max(slot.size.Y, 5) * 2
					local c = slot.center
					slot.cam.CFrame = CFrame.lookAt(c + Vector3.new(math.sin(a) * dist, slot.size.Y * 0.15, math.cos(a) * dist), c)
				end
			end
		end

		footer.Text = string.format("SCAN %d/%d  MODE:%s  FOLLOW:%s", #list, math.max(#Players:GetPlayers() - 1, 0), "LOWHP", flag4 and "ENGAGED" or "IDLE")
	end)
end

-- ============================================================
-- ADDED: FIXLAG (tach tu autofarmsoucrev4.txt "Super Fix Lag")
-- ON : xoa ParticleEmitter / Trail / Beam / Fire / Smoke / Sparkles / Explosion / Sound + cac Folder/Model map nang
--      (Thrown, Preload, Built, Benchs, Floor/Roads, GrassBottom, GrassTop, Stuff, Trash, Trees, Grass, Walls, Tunnel)
--      trong workspace, va xoa tiep moi thu moi xuat hien.
-- OFF: chi ngung xoa them. Vat da xoa KHONG khoi phuc duoc (phai rejoin).
-- ============================================================
do
	local KILL_CLASSES = { "ParticleEmitter", "Trail", "Beam", "Fire", "Smoke", "Sparkles", "Explosion", "Sound" }

	local KILL_NAMES = {
		Thrown = true,
		Preload = true,
		Built = true,
		Benchs = true,
		["Floor/Roads"] = true,
		GrassBottom = true,
		GrassTop = true,
		Stuff = true,
		Trash = true,
		Trees = true,
		Grass = true,
		Walls = true,
		Tunnel = true,
	}

	local conn = nil
	local sweepToken = 0

	local function shouldKill(inst)
		for _, cls in ipairs(KILL_CLASSES) do
			if inst:IsA(cls) then
				return true
			end
		end

		if (inst:IsA("Folder") or inst:IsA("Model")) and KILL_NAMES[inst.Name] then
			return true
		end

		return false
	end

	-- quet vat co san, nhuong frame moi 400 vat de khong dung hinh
	local function sweep(token)
		local n = 0

		for _, d in ipairs(workspace:GetDescendants()) do
			if token ~= sweepToken or not FixLag.on then
				return
			end

			if d.Parent and shouldKill(d) then
				pcall(d.Destroy, d)
			end

			n = n + 1

			if n % 400 == 0 then
				task.wait()
			end
		end
	end

	function FixLag.set(state)
		state = state and true or false

		if FixLag.on == state then
			return
		end

		FixLag.on = state
		sweepToken = sweepToken + 1

		if state then
			conn = workspace.DescendantAdded:Connect(function(d)
				if shouldKill(d) then
					task.defer(function()
						if d and d.Parent then
							pcall(d.Destroy, d)
						end
					end)
				end
			end)

			task.spawn(sweep, sweepToken)
		elseif conn then
			conn:Disconnect()
			conn = nil
		end
	end

	-- auto load: lan truoc dang ON thi bat lai
	if FT_Resume.fixlag == true then
		task.spawn(FixLag.set, true)
	end
end

-- ============================================================
-- ADDED: UI chon target (kieu hacker)
-- ============================================================
local refreshToggle -- gan ben duoi, F6 cung goi ham nay

do
	local CoreGui = game:GetService("CoreGui")

	local BG = Color3.fromRGB(3, 10, 6)
	local CARD = Color3.fromRGB(5, 22, 13)
	local ON_BG = Color3.fromRGB(6, 38, 22)
	local OFF_BG = Color3.fromRGB(5, 16, 10)
	local SEL_BG = Color3.fromRGB(8, 60, 34)
	local GREEN = Color3.fromRGB(0, 255, 120)
	local DIM = Color3.fromRGB(0, 150, 75)
	local RED = Color3.fromRGB(255, 60, 60)
	local TXT = Color3.fromRGB(170, 240, 200)
	local FONT = Enum.Font.Code

	local function new(class, props, parent)
		local o = Instance.new(class)

		for k, v in pairs(props) do
			o[k] = v
		end

		o.Parent = parent
		return o
	end

	local gui = new("ScreenGui", { Name = "FollowTargetUI", ResetOnSpawn = false, DisplayOrder = 7 }, (gethui and gethui()) or CoreGui)

	local main = new("Frame", {
		Size = UDim2.fromOffset(190, 112),
		Position = UDim2.new(0, 12, 0.5, -56),
		BackgroundColor3 = BG,
		BackgroundTransparency = 0.08,
		BorderSizePixel = 0,
		ClipsDescendants = true,
	}, gui)
	new("UICorner", { CornerRadius = UDim.new(0, 4) }, main)
	local mainStroke = new("UIStroke", { Color = GREEN, Thickness = 1.5 }, main)
	local uiScale = new("UIScale", {}, main)

	-- tia quet chay doc khung
	local scan = new("Frame", {
		Size = UDim2.new(1, 0, 0, 2),
		BackgroundColor3 = GREEN,
		BackgroundTransparency = 0.82,
		BorderSizePixel = 0,
		ZIndex = 10,
	}, main)

	-- header (keo de di chuyen)
	local title = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -50, 0, 16),
		Font = FONT,
		TextSize = 13,
		TextColor3 = GREEN,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "> FOLLOW_TARGET.exe",
	}, main)

	local sub = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(10, 21),
		Size = UDim2.new(1, -44, 0, 12),
		Font = FONT,
		TextSize = 9,
		TextColor3 = DIM,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "SYS://TRACK  [ROOT]",
	}, main)

	local minBtn = new("TextButton", {
		Position = UDim2.new(1, -32, 0, 7),
		Size = UDim2.fromOffset(22, 20),
		BackgroundColor3 = CARD,
		TextColor3 = GREEN,
		Font = FONT,
		TextSize = 14,
		Text = "-",
		AutoButtonColor = true,
	}, main)
	new("UIStroke", { Color = DIM, Thickness = 1 }, minBtn)

	new("Frame", {
		Position = UDim2.fromOffset(6, 36),
		Size = UDim2.new(1, -12, 0, 1),
		BackgroundColor3 = GREEN,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
	}, main)

	local body = new("Frame", {
		Position = UDim2.fromOffset(0, 40),
		Size = UDim2.new(1, 0, 1, -40),
		BackgroundTransparency = 1,
	}, main)

	-- 1 NUT DUY NHAT: bat 1 la bat het (follow + attack + invis + lowhp + wallcombo + autohop + autoreset + fixlag + hud)
	local row = new("Frame", {
		Position = UDim2.fromOffset(10, 4),
		Size = UDim2.new(1, -20, 0, 28),
		BackgroundTransparency = 1,
	}, body)

	local allBtn = new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		Font = FONT,
		TextSize = 13,
		TextColor3 = DIM,
		BackgroundColor3 = OFF_BG,
		AutoButtonColor = true,
		Text = "",
	}, row)
	local allStroke = new("UIStroke", { Color = DIM, Thickness = 1 }, allBtn)

	local function styleBtn(btn, stroke, on, accent)
		accent = accent or GREEN
		btn.TextColor3 = on and accent or DIM
		btn.BackgroundColor3 = on and ON_BG or OFF_BG
		stroke.Color = on and accent or DIM
	end

	-- dong trang thai kieu terminal
	local status = new("TextLabel", {
		BackgroundTransparency = 1,
		Position = UDim2.new(0, 10, 1, -34),
		Size = UDim2.new(1, -20, 0, 30),
		Font = FONT,
		TextSize = 11,
		TextColor3 = GREEN,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		TextWrapped = true,
		Text = "",
	}, body)

	refreshToggle = function()
		allBtn.Text = flag3 and "ALL:ON" or "ALL:OFF"
		styleBtn(allBtn, allStroke, flag3, RED)
	end

	setAllEnabled = function(state)
		state = state and true or false

		autoAttackOn = state
		lowHpOn = true
		awcOn = state
		espEnabled = state
		HopCtl.on = state
		ResetCtl.on = state
		targetDirty = true

		if setInvisEnabled then
			setInvisEnabled(state) -- dat invis truoc khi bat follow
		end

		FixLag.set(state)
		setFollowEnabled(state)
		refreshToggle()
	end

	allBtn.MouseButton1Click:Connect(function()
		setAllEnabled(not flag3)
	end)

	-- thu nho / mo rong
	local minimized = false

	minBtn.MouseButton1Click:Connect(function()
		minimized = not minimized
		body.Visible = not minimized
		main.Size = minimized and UDim2.fromOffset(190, 38) or UDim2.fromOffset(190, 112)
		minBtn.Text = minimized and "+" or "-"
	end)

	-- ADDED: luu/khoi phuc vi tri + trang thai thu nho
	FT_UI.get = function()
		return main.Position, minimized
	end

	local u = FT_Resume.ui
	if type(u) == "table" then
		pcall(function()
			local vs = workspace.CurrentCamera.ViewportSize
			local x = math.clamp(u.xs * vs.X + u.xo, 0, math.max(vs.X - 100, 0))
			local y = math.clamp(u.ys * vs.Y + u.yo, 0, math.max(vs.Y - 60, 0))
			main.Position = UDim2.fromOffset(x, y)
		end)

		if u.min then
			minimized = true
			body.Visible = false
			main.Size = UDim2.fromOffset(190, 38)
			minBtn.Text = "+"
		end
	end

	-- keo UI (chuot + cam ung)
	do
		local dragging, dragStart, startPos

		title.InputBegan:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = true
				dragStart = input.Position
				startPos = main.Position
			end
		end)

		UserInputService.InputChanged:Connect(function(input)
			if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
				local d = (input.Position - dragStart) / uiScale.Scale
				main.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
			end
		end)

		UserInputService.InputEnded:Connect(function(input)
			if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
				dragging = false
			end
		end)
	end

	-- hieu ung: tia quet, con tro nhap nhay, vien doi mau khi dang bam
	RunService.RenderStepped:Connect(function()
		if not gui.Parent then
			return
		end

		local t = os.clock()
		local cam = workspace.CurrentCamera

		if cam then
			uiScale.Scale = math.clamp(cam.ViewportSize.Y / 600, 0.6, 1)
		end

		scan.Position = UDim2.fromScale(0, (t * 0.35) % 1)
		title.Text = "> FOLLOW_TARGET.exe" .. ((math.floor(t * 2) % 2 == 0) and "_" or " ")
		mainStroke.Color = flag4 and RED or GREEN
		sub.Text = flag4 and "SYS://TRACK  [ENGAGED]" or "SYS://TRACK  [ROOT]"
		sub.TextColor3 = flag4 and RED or DIM
	end)

	-- cap nhat trang thai
	task.spawn(function()
		while gui.Parent do
			local text

			if not flag3 then
				text = "idle - follow disabled"
			elseif v2 and flag4 then
				local hum = v2.Character and v2.Character:FindFirstChildOfClass("Humanoid")
				text = string.format("%stracking %s  hp=%d", lowHpOn and "[lowhp] " or "", v2.Name, hum and math.floor(hum.Health) or 0)
			else
				text = "scanning lowest hp..."
			end

			if HopCtl.busy and HopCtl.status ~= "" then
				text = "[hop] " .. HopCtl.status
			end

			status.Text = "$ " .. text
			task.wait(0.2)
		end
	end)

	-- dong bo: neu lan truoc FOLLOW tat thi tat luon cac muc con lai (nut ALL la cong tac chung)
	if FT_Resume.follow ~= true then
		setAllEnabled(false)
	end

	refreshToggle()
end

-- ADDED: sau khi hop -> bat lai FOLLOW neu truoc do dang bat
if FT_Resume.follow == true then
	task.spawn(function()
		local t = os.clock()

		while os.clock() - t < 20 do
			local c = localPlayer.Character

			if c and c:FindFirstChildOfClass("Humanoid") and c:FindFirstChild("HumanoidRootPart") then
				break
			end

			task.wait(0.25)
		end

		task.wait(1)
		setAllEnabled(true)

		if refreshToggle then
			refreshToggle()
		end
	end)
end

-- ADDED: F6 toggles the master switch (flag3)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	if input.KeyCode == Enum.KeyCode.F6 then
		setAllEnabled(not flag3)
		if refreshToggle then refreshToggle() end
		pcall(function()
			game:GetService("StarterGui"):SetCore("SendNotification", {
				Title = "Follow Target", Text = flag3 and "Enabled" or "Disabled", Duration = 2,
			})
		end)
	end
end)

-- ADDED: AUTO SAVE (chay ngam, chi ghi file khi co thay doi)
task.spawn(function()
	if not writefile then
		return
	end

	local HttpService = game:GetService("HttpService")

	-- cho FOLLOW duoc bat lai xong de khong ghi de follow=false luc khoi dong
	if FT_Resume.follow == true then
		local t = os.clock()

		while not flag3 and os.clock() - t < 30 do
			task.wait(0.5)
		end
	end

	local last = ""

	while true do
		task.wait(1)

		pcall(function()
			local ui

			if FT_UI.get then
				local pos, min = FT_UI.get()
				ui = { xs = pos.X.Scale, xo = pos.X.Offset, ys = pos.Y.Scale, yo = pos.Y.Offset, min = min }
			end

			local json = HttpService:JSONEncode({
				follow = flag3,
				attack = autoAttackOn,
				lowhp = lowHpOn,
				awc = awcOn,
				invis = invisEnabled,
				hud = espEnabled,
				hop = HopCtl.on,
				reset = ResetCtl.on,
				fixlag = FixLag.on,
				all = flag3,
				ui = ui,
			})

			if json ~= last then
				writefile(CONFIG_FILE, json)
				last = json
			end
		end)
	end
end)
task.wait(600)
--[[
	WARNING: Heads up! This script has not been verified by ScriptBlox. Use at your own risk!
]]
local ts = game:GetService("TeleportService")



local p = game:GetService("Players").LocalPlayer







ts:TeleportToPlaceInstance(game.PlaceId, game.JobId, p)
