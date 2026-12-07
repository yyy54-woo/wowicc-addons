HudMap3D = LibStub("AceAddon-3.0"):NewAddon("HudMap3D", "AceEvent-3.0", "AceHook-3.0", "AceComm-3.0", "AceSerializer-3.0")
local mod = HudMap3D
local L = LibStub("AceLocale-3.0"):GetLocale("HudMap3D")
local db

local Media = LibStub("LibSharedMedia-3.0")
-- local MapData = LibStub("LibMapData-1.0")
local outlines = {
	[""] = L["None"],
	OUTLINE = L["Outline"],
	THICKOUTLINE = L["Thick Outline"]
}
mod.outlines = outlines

BINDING_HEADER_HUDMAP3D 			= L["HudMap3D"]
BINDING_NAME_HUDMAP3D_ZOOMIN 	= L["Zoom In"]
BINDING_NAME_HUDMAP3D_ZOOMOUT = L["Zoom Out"]
BINDING_NAME_TOGGLE_HUDMAP3D 	= L["Toggle HudMap3D"]
BINDING_NAME_HUDMAP3D_TILTUP 	= "3D 斜視：更斜"
BINDING_NAME_HUDMAP3D_TILTDOWN = "3D 斜視：更正"
BINDING_NAME_HUDMAP3D_TILTTOGGLE = "3D 斜視：開／關"

local debugNames = {"Alpha", "Bravo", "Charlie", "Delta", "Echo", "Foxtrot", "Golf", "Hotel"}

--[[ Default upvals 
     This has a slight performance benefit, but upvalling these also makes it easier to spot leaked globals. ]]--
local _G = _G.getfenv(0)
local wipe, type, pairs, tinsert, tremove, tonumber = _G.wipe, _G.type, _G.pairs, _G.tinsert, _G.tremove, _G.tonumber
local math, math_abs, math_pow, math_sqrt, math_sin, math_cos, math_atan2 = _G.math, _G.math.abs, _G.math.pow, _G.math.sqrt, _G.math.sin, _G.math.cos, _G.math.atan2
local error, rawset, rawget, print = _G.error, _G.rawset, _G.rawget, _G.print
local tonumber, tostring = _G.tonumber, _G.tostring
local getmetatable, setmetatable, pairs, ipairs, select, unpack = _G.getmetatable, _G.setmetatable, _G.pairs, _G.ipairs, _G.select, _G.unpack
--[[ -------------- ]]--

local CallbackHandler = LibStub:GetLibrary("CallbackHandler-1.0")
local AceConfig = LibStub("AceConfig-3.0")
local AceConfigDialog = LibStub("AceConfigDialog-3.0")
local updateFrame = CreateFrame("Frame")
local onUpdate, zoneScalingData, zoneOverrides, minimapSize, indoors, Point, Edge
local followedUnits = {}
local paused
local callbacks = CallbackHandler:New(mod)
local showOverride, toggleOverride
local optionFrames = {}
local LDB = LibStub("LibDataBroker-1.1", true)
local Icon = LibStub("LibDBIcon-1.0")
local LDB_Plugin
local configFrame

local SN = setmetatable({}, {__index = function(t, k)
	local n = GetSpellInfo(k)
	rawset(t, k, n)
	return n
end})

mod.SN = SN

local GetNumRaidMembers, GetNumPartyMembers = _G.GetNumRaidMembers, _G.GetNumPartyMembers
local GetCVar, GetTime, UIParent = _G.GetCVar, _G.GetTime, _G.UIParent
local UnitExists, UnitIsUnit = _G.UnitExists, _G.UnitIsUnit

local targetCanvasAlpha
-- local HudMap3DMinimap, HudMap3DStandaloneCluster = _G.HudMap3DMinimap, _G.HudMap3DStandaloneCluster

local textureLookup = {
	diamond 	= [[Interface\TARGETINGFRAME\UI-RAIDTARGETINGICON_3.BLP]],
	star 			= [[Interface\TARGETINGFRAME\UI-RaidTargetingIcon_1.blp]],
	circle  	= [[Interface\TARGETINGFRAME\UI-RaidTargetingIcon_2.blp]],
	triangle 	= [[Interface\TARGETINGFRAME\UI-RaidTargetingIcon_4.blp]],
	moon			= [[Interface\TARGETINGFRAME\UI-RaidTargetingIcon_5.blp]],
	square		= [[Interface\TARGETINGFRAME\UI-RaidTargetingIcon_6.blp]],
	cross			= [[Interface\TARGETINGFRAME\UI-RaidTargetingIcon_7.blp]],
	skull			= [[Interface\TARGETINGFRAME\UI-RaidTargetingIcon_8.blp]],
	cross2		= [[Interface\RAIDFRAME\ReadyCheck-NotReady.blp]],
	check			= [[Interface\RAIDFRAME\ReadyCheck-Ready.blp]],
	question	= [[Interface\RAIDFRAME\ReadyCheck-Waiting.blp]],
	targeting = [[Interface\Minimap\Ping\ping5.blp]],
	highlight = [[Interface\AddOns\3DHudMap\assets\alert_circle]],
	radius 		= [[Interface\AddOns\3DHudMap\assets\radius]],
	radius_lg	= [[Interface\AddOns\3DHudMap\assets\radius_lg]],
	timer			= [[Interface\AddOns\3DHudMap\assets\timer]],
	glow			= [[Interface\GLUES\MODELS\UI_Tauren\gradientCircle]],
	party     = [[Interface\MINIMAP\PartyRaidBlips]],
	tank      = [[Interface\AddOns\3DHudMap\assets\roles]],
	dps	      = [[Interface\AddOns\3DHudMap\assets\roles]],
	healer    = [[Interface\AddOns\3DHudMap\assets\roles]],
	ring			= [[SPELLS\CIRCLE]],
	rune1			= [[SPELLS\AURARUNE256.BLP]],
	rune2			= [[SPELLS\AURARUNE9.BLP]],
	rune3			= [[SPELLS\AURARUNE_A.BLP]],
	rune4			= [[SPELLS\AURARUNE_B.BLP]],
	paw				= [[SPELLS\Agility_128.blp]],
	cyanstar  = [[SPELLS\CYANSTARFLASH.BLP]],
	summon    = [[SPELLS\DarkSummon.blp]],
	reticle   = [[SPELLS\Reticle_128.blp]],
	fuzzyring = [[SPELLS\WHITERINGTHIN128.BLP]],
	fatring 	= [[SPELLS\WhiteRingFat128.blp]],
	swords		= [[SPELLS\Strength_128.blp]],
	-- tank      = [[Interface\LFGFrame\LFGRole_BW]],
	-- dps	      = [[Interface\LFGFrame\LFGRole_BW]],
	-- healer    = [[Interface\LFGFrame\LFGRole_BW]]
}
local textureKeys, textureVals = {}, {}
mod.textureKeys, mod.textureVals = textureKeys, textureVals

local texBlending = {
	highlight = "ADD",
	targeting = "ADD",
	glow 			= "ADD",
	ring      = "ADD",
	rune1			= "ADD",
	rune2			= "ADD",
	rune3			= "ADD",
	rune4			= "ADD",
	paw				= "ADD",
	reticle   = "ADD",
	cyanstar  = "ADD",
	summon		= "ADD",
	fuzzyring	= "ADD",
	fatring		= "ADD",
	swords		= "ADD"
	-- timer			= "ADD",
}

local texCoordLookup = {
	party = {0.525, 0.6, 0.04, 0.2},
	tank = {0.5, 0.75, 0, 1},
	dps = {0.75, 1, 0, 1},
	healer = {0.25, 0.5, 0, 1},
	paw = {0.124, 0.876, 0.091, 0.903},
	rune4 = {0.032, 0.959, 0.035, 0.959},
	reticle = {0.05, 0.95, 0.05, 0.95}
}

local frameScalars = {
	rune1 = 0.86,
	rune2 = 0.86,
	rune3 = 0.77,
	summon = 0.86,
}

local function UnregisterAllCallbacks(obj)
	-- Cancel all registered callbacks. CBH doesn't seem to provide a method to do this.
	if obj.callbacks.insertQueue then
		for eventname, callbacks in pairs(obj.callbacks.insertQueue) do
			for k, v in pairs(callbacks) do
				callbacks[k] = nil
			end
		end
	end
	for eventname, callbacks in pairs(obj.callbacks.events) do
		for k, v in pairs(callbacks) do
			callbacks[k] = nil
		end
		if obj.callbacks.OnUnused then
			obj.callbacks.OnUnused(obj.callbacks, target, eventname)
		end
	end
end

mod.RegisterTexture = function(self, key, tex, blend, cx1, cx2, cy1, cy2, scalar)
	if key then
		textureLookup[key] = tex
		if blend then texBlending[key] = blend end
		if cx1 and cx2 and cy1 and cy2 then
			texCoordLookup[key] = {cx1, cx2, cy1, cy2}
		end
		if scalar then
			frameScalars[key] = scalar
		end
	end
	wipe(textureKeys)
	for k, v in pairs(textureLookup) do tinsert(textureKeys, k) end
	wipe(textureVals)
	for k, v in pairs(textureLookup) do textureVals[v] = v end
end
mod:RegisterTexture()

mod.UnitIsMappable = function(unit, allowSelf)
	local x, y = GetPlayerMapPosition(unit)
	if (not allowSelf and UnitIsUnit("player", unit)) or
		 (x == 0 and y == 0) or
		 not UnitIsConnected(unit) or
		 UnitIsConnected(unit) == 0
		 then return false end
	return true
end

mod.free = function(e, owner, id, noAnimate)
	if e and not e.freed then
		if owner and id then
			if e:Owned(owner, id) then
				e:Free(noAnimate)
			else
				return e
			end
		else
			e:Free()
		end
	end
	return nil
end

local options = {
	type = "group",
	args = {}
}
mod.options = options

local coreOptions = {
	type = "group",
	name = L["General"],
	order = 1,
	args = {
		adaptiveZoom = {
			type = "group",
			name = L["Adaptive Zoom"],
			disabled = function() return not db.useAdaptiveZoom end,
			args = {
				interestRadius = {
					type = "range",
					name = L["Interest Radius"],
					min = 20,
					max = 200,
					step = 5,
					bigStep = 5,
					get = function()
						return db.interestRadius
					end,
					set = function(info, v)
						db.interestRadius = v
					end,
					order = 101,
				},
				minRadius = {
					type = "range",
					name = L["Minimum Radius"],
					min = 5,
					max = 50,
					step = 5,
					bigStep = 5,
					get = function()
						return db.minRadius
					end,
					set = function(info, v)
						db.minRadius = v
					end,
					order = 102,
				},
			}
		},
		staticZoom = {
			type = "group",
			name = L["Static Zoom"],
			disabled = function() return db.useAdaptiveZoom end,
			args = {
				zoomLevel = {
					type = "range",
					name = L["Fixed Zoom"],
					min = 20,
					max = 200,
					step = 5,
					bigStep = 5,
					get = function()
						return db.zoomLevel
					end,
					set = function(info, v)
						db.zoomLevel = v
						mod:SetZoom(v)
					end,
					order = 102,					
				},
				zoomInBinding = {
					type = "keybinding",
					name = L["Zoom In"],
					order = 105,
					get = function() return GetBindingKey("HUDMAP3D_ZOOMIN") end,
					set = function(info, v)
						SetBinding(v, "HUDMAP3D_ZOOMIN")
						SaveBindings(GetCurrentBindingSet())
					end
				},
				zoomOutBinding = {
					type = "keybinding",
					name = L["Zoom Out"],
					order = 106,
					get = function() return GetBindingKey("HUDMAP3D_ZOOMOUT") end,
					set = function(info, v)
						SetBinding(v, "HUDMAP3D_ZOOMOUT")
						SaveBindings(GetCurrentBindingSet())
					end
				}
			}
		},
		labels = {
			type = "group",
			order = 200,
			name = L["Labels"],
			args = {
				useText = {
					type = "toggle",
					name = L["Show Labels"],
					get = function() return db.labels.enable end,
					set = function(info, v)
						db.labels.enable = v
						mod:UpdateLabels()
					end
				},
				font = {
					type = "select",
					name = L["Font"],
					desc = L["Font"],
					dialogControl = 'LSM30_Font',
					values = AceGUIWidgetLSMlists.font,
					get = function() return db.labels.font end,
					set = function(info, v) 
						db.labels.font = v
						mod:UpdateLabels()
					end
				},
				fontsize = {
					type = "range",
					name = L["Font size"],
					desc = L["Font size"],
					min = 4,
					max = 30,
					step = 1,
					bigStep = 1,
					get = function() return db.labels.size end,
					set = function(info, v)
						db.labels.size = v
						mod:UpdateLabels()
					end
				},
				outline = {
					type = "select",
					name = L["Font Outline"],
					desc = L["Font outlining"],
					values = outlines,
					get = function() return db.labels.outline or "" end,
					set = function(info, v) 
						db.labels.outline = v
						mod:UpdateLabels()
					end
				}				
			}
		},
		tilt = {
			type = "group",
			name = "3D 斜視（地板模式）",
			order = 150,
			get = function(info) return db.tilt[info[#info]] end,
			set = function(info, v) db.tilt[info[#info]] = v end,
			args = {
				desc = {
					type = "description",
					order = 1,
					name = "把雷達畫面變成「躺平的地板」：前方的東西變小、圓圈變橢圓，配合斜著看的鏡頭，範圍圈就像畫在地上。\n" ..
						"遊戲沒有提供鏡頭角度，所以請把下面的「傾斜角度」調到跟你平常的鏡頭差不多（也可以綁快捷鍵即時調整）。\n" ..
						"請用「一般選項 > 設定可視範圍」把雷達中心移到你角色的腳下。只在 HUD 模式有效。",
				},
				enable = {
					type = "toggle",
					name = "啟用 3D 斜視",
					order = 2,
				},
				lock45 = {
					type = "toggle",
					name = "固定 25 度斜視",
					desc = "鏡頭角度固定 25 度（0＝正上方垂直俯視），不用再調整。左右方向一直跟著角色面向轉（360 度不限）。",
					order = 2.5,
					get = function() return db.tilt.lock45 ~= false end,
					set = function(info, v) db.tilt.lock45 = v end,
				},
				angle = {
					type = "range",
					name = "傾斜角度（0＝正上方俯視；取消「固定 25 度」才能調）",
					disabled = function() return db.tilt.lock45 ~= false end,
					order = 3,
					min = 0, max = 80, step = 1, bigStep = 5,
				},
				camDist = {
					type = "range",
					name = "透視強度（鏡頭距離，碼；越小越有遠近感）",
					order = 4,
					min = 8, max = 80, step = 1, bigStep = 5,
				},
				floor = {
					type = "toggle",
					name = "顯示地板",
					order = 10,
				},
				floorAlpha = {
					type = "range",
					name = "地板不透明度",
					order = 11,
					min = 0, max = 1, step = 0.05, bigStep = 0.05,
				},
				floorColor = {
					type = "color",
					name = "地板顏色",
					order = 12,
					get = function() local c = db.tilt.floorColor return c[1], c[2], c[3] end,
					set = function(info, r, g, b) db.tilt.floorColor = {r, g, b} end,
				},
				rings = {
					type = "toggle",
					name = "顯示距離圈（每 10 碼）",
					order = 13,
				},
				tiltUpBinding = {
					type = "keybinding",
					name = "快捷鍵：更斜（+5 度）",
					order = 20,
					get = function() return GetBindingKey("HUDMAP3D_TILTUP") end,
					set = function(info, v)
						SetBinding(v, "HUDMAP3D_TILTUP")
						SaveBindings(GetCurrentBindingSet())
					end
				},
				tiltDownBinding = {
					type = "keybinding",
					name = "快捷鍵：更正（-5 度）",
					order = 21,
					get = function() return GetBindingKey("HUDMAP3D_TILTDOWN") end,
					set = function(info, v)
						SetBinding(v, "HUDMAP3D_TILTDOWN")
						SaveBindings(GetCurrentBindingSet())
					end
				},
				testMarkers = {
					type = "execute",
					name = "顯示測試圖案",
					desc = "在你身邊放幾個範圍圈，方便對齊角度。",
					order = 30,
					func = function() mod:TiltTest() end,
				},
			}
		},
		general = {
			type = "group",
			name = L["General Options"],
			order = 1,
			args = {
				mode = {
					type = "select",
					name = L["Mode"],
					values = {
						hud = L["HUD"],
						minimap = L["Minimap"]
					},
					get = function() return db.mode end,
					set = function(info, v)
						db.mode = v
						mod:UpdateFrame()
						if not configFrame:IsVisible() then
							mod:SetArea()
						end
					end
				},
				enableMinimap = {
					type = "toggle",
					name = L["Enable Minimap Button"],
					get = function()
						return not db.minimapIcon.hide
					end,
					disabled = function() return Icon == nil end,
					set = function(info, v)
						db.minimapIcon.hide = not v
						if Icon then
							if db.minimapIcon.hide then
								Icon:Hide("HudMap3D")
							else
								Icon:Show("HudMap3D")
							end
						end
					end
				},
				adjust = {
					type = "execute",
					name = L["Set Visible Area"],
					func = function() mod:SetArea() end,
					order = 200
				},
				reset = {
					type = "execute",
					name = L["Reset Visible Area"],
					func = function()
						db.canvasX = nil
						db.canvasY = nil
						mod:UpdateCanvasPosition()
					end,					
					order = 201
				},

				rotateMap = {
					type = "toggle",
					name = L["Rotate Map"],
					desc = L["Rotates the map around you as you move."],
					get = function()
						return db.rotateMap
					end,
					set = function(info, v)
						db.rotateMap = v
					end,
					order = 50
				},
				useAutozoom = {
					type = "toggle",
					name = L["Use Adaptive Zoom"],
					get = function()
						return db.useAdaptiveZoom
					end,
					set = function(info, v)
						db.useAdaptiveZoom = v
					end,
					order = 51
				},
				alpha = {
					type = "range",
					name = L["Master Opacity"],
					order = 6,
					min = 0,
					max = 1,
					step = 0.01,
					bigStep = 0.01,
					get = function()
						return db.alpha
					end,
					set = function(info, v)
						db.alpha = v
						mod.canvas:SetAlpha(v)
					end,
					order = 101
				},
				binding = {
					type = "keybinding",
					name = L["Toggle Binding"],
					order = 2,
					get = function()
						return GetBindingKey("TOGGLE_HUDMAP3D")
					end,
					set = function(info, v)
						SetBinding(v, "TOGGLE_HUDMAP3D")
						SaveBindings(GetCurrentBindingSet())
					end,
					order = 150
				},
				clipFar = {
					type = "toggle",
					name = L["Clip Far Objects"],
					desc = L["Hide objects that are outside of your zoom level or interest radius"],
					order = 125,
					get = function() return db.clipFar end,
					set = function(info, v) db.clipFar = v end
				},
				clipRadius = {
					type = "toggle",
					name = L["Include Radius For Clip"],
					desc = L["When checked, objects whose radius falls outside the zoom level will be hidden. When unchecked, objects whose center falls outside the zoom level will be hidden."],
					order = 126,
					get = function() return db.clipRadius end,
					set = function(info, v) db.clipRadius = v end
				},
				autoHide = {
					type = "toggle",
					name = L["Auto hide"],
					desc = L["Hide when there are no other active HUD objects."],
					get = function()
						return db.autoHide
					end,
					set = function(info, v)
						toggleOverride = nil
						db.autoHide = v
						mod:UpdateVisibility()
					end
				}
			}
		},
		modules = {
			type = "group",
			name = L["Modules"],
			order = 2,
			args = {}
		},
		minimapMode = {
			type = "group",
			name = L["Border & Background"],
			get = function(info)
				local t = db.frameSettings[info[#info]]
				if type(t) == "table" then
					return unpack(t)
				else
					return t
				end
			end,
			set = function(info, ...)
				if select("#", ...) > 1 then
					for i = 1, select("#", ...) do
						db.frameSettings[info[#info]][i] = select(i, ...)
					end
				else
					db.frameSettings[info[#info]] = ...
				end
				mod:UpdateFrame()
			end,
			args = {
				background = {
					name = L["Background"],
					type = "select",
					dialogControl = 'LSM30_Background',
					values = AceGUIWidgetLSMlists.background,
					order = 10
				},
				backgroundColor = {
					type = "color",
					hasAlpha = true,
					name = L["Background Color"],
					order = 11
				},
				border = {
					name = L["Border"],
					type = "select",
					dialogControl = 'LSM30_Border',
					values = AceGUIWidgetLSMlists.border,
					order = 20,
				},
				borderColor = {
					type = "color",
					hasAlpha = true,
					name = L["Border Color"],
					order = 21
				},				
				inset = {
					name = L["Insets"],
					type = "range",
					min = 0,
					max = 20,
					step = 1,
					bigStep = 1,						
				}
			}
		},
		visibility = {
			type = "group",
			order = 105,
			name = L["Show when..."],
			get = function(info)
				return db.visibility[info[#info]]
			end,
			set = function(info, v)
				db.visibility[info[#info]] = v
				toggleOverride = nil
				mod:UpdateVisibility()
			end,
			args = {
				anywhere = {
					name = L["Anywhere"],
					type = "toggle",
					order = 1
				},
				battleground = {
					name = L["Battlegrounds"],
					type = "toggle",
					disabled = function() return db.visibility.anywhere end
				},
				party = {
					name = L["5-man Instance"],
					type = "toggle",
					disabled = function() return db.visibility.anywhere end
				},
				raid = {
					name = L["Raid Instance"],
					type = "toggle",
					disabled = function() return db.visibility.anywhere end
				}
			}
		}
	}
}

local defaults = {
	profile = {
		useGatherMate = true,
		useQuestHelper = true,
		useRoutes = true,
		hudColor = {},
		textColor = {r = 0.5, g = 1, b = 0.5, a = 1},
		scale = 6,
		alpha = 1,
		maxSize = UIParent:GetHeight() * 0.48,
		maxSizeSet = false,
		interestRadius = 100,
		minRadius = 15,
		zoomLevel = 100,
		enabled = true,
		useAdaptiveZoom = true,
		visibility = {
			anywhere = true
		},
		rotateMap = true,
		labels = {
			enable = true,
			size = 12,
			outline = "THICKOUTLINE"
		},
		clipFar = true,
		clipRadius = true,
		frameSettings = {
			inset = 3,
			border = "Blizzard Tooltip",
			background = "Blizzard Dialog Background",
			borderColor = {1, 1, 1, 1},
			backgroundColor = {0, 0, 0, 1},
		},
		autoHide = true,
		minimapIcon = {},
		modules = {},
		mode = "hud",
		-- 3D 斜視（仿地板）：angle＝鏡頭往下看的角度（0＝正上方俯視）；camDist＝透視強度（鏡頭距離，碼）
		tilt = {
			enable = true,
			angle = 25,
			lock45 = true, -- 固定角度俯視（FIXED_ANGLE，不用再調角度）
			camDist = 25,
			floor = false, -- 黑色底盤預設不顯示（只留距離圈）
			floorAlpha = 0.35,
			floorColor = {0.05, 0.08, 0.12},
			rings = true,
		}
	}
}

do
	configFrame = CreateFrame("Frame", "HudMap3DConfigFrame", UIParent)
	local closer
	configFrame:SetBackdrop({bgFile = "Interface/Tooltips/UI-Tooltip-Background"})
	configFrame:SetPoint("CENTER")
	configFrame:SetBackdropColor(0, 0.5, 0, 0.5)
	configFrame:Hide()
	configFrame.testDots = {}
	configFrame:SetScript("OnHide", function(self)
		for _, dot in ipairs(self.testDots) do
			dot:Free()
		end
	end)
	configFrame:SetMinResize(100, 100)
	configFrame:SetResizable(true)
	configFrame:SetMovable(true)
	configFrame:EnableMouse(true)
	local onUpdate = function(self)
		local x, y = self:GetCenter()
		local x2, y2 = UIParent:GetCenter()
		db.canvasX = x - x2
		db.canvasY = y - y2
		mod:UpdateCanvasPosition()
	end
	configFrame:SetScript("OnMouseDown", function(self, button)
		if button == "LeftButton" then
			self:StartMoving()
			self:SetScript("OnUpdate", onUpdate)
		end
	end)
	configFrame:SetScript("OnMouseUp", function(self)
		self:StopMovingOrSizing()
		self:SetScript("OnUpdate", nil)
	end)
	configFrame:SetScript("OnSizeChanged", function(self)
		if not self.lastSize or self.noForceResize then
			self.noForceResize = false
			return
		end
		local xd = math.abs(self:GetWidth() - self.lastSize)
		local yd = math.abs(self:GetHeight() - self.lastSize)
		self.noForceResize = true
		local size = xd > yd and self:GetWidth() or self:GetHeight()		
		self.lastSize = size
		self:SetSize(size, size)
		db.maxSize = size / 2
		db.maxSizeSet = true
		self:ClearAllPoints()
		self:SetPoint("CENTER", UIParent, "CENTER", db.canvasX, db.canvasY)
		mod:UpdateCanvasPosition()
	end)
	
	local locations = {"RIGHT", "BOTTOM"}
	for index, location in ipairs(locations) do
		local arrow = CreateFrame("Button", nil, configFrame)
		arrow:SetNormalTexture([[Interface\GLUES\COMMON\Glue-LeftArrow-Button-Up.blp]])
		arrow:SetHighlightTexture([[Interface\GLUES\COMMON\Glue-LeftArrow-Button-Highlight.blp]])
		arrow:SetPushedTexture([[Interface\GLUES\COMMON\Glue-LeftArrow-Button-Down.blp]])
		local rot = math.pi * (1 - ((index - 1) * 0.5))
		arrow:GetNormalTexture():SetRotation(rot)
		arrow:GetHighlightTexture():SetRotation(rot)
		arrow:GetPushedTexture():SetRotation(rot)
		arrow:SetPoint(location)
		arrow:SetSize(32, 32)
		arrow:SetScript("OnMouseDown", function(self)
			self:GetParent():StartSizing()			
		end)
		arrow:SetScript("OnMouseUp", function(self)
			self:GetParent():StopMovingOrSizing()
		end)
	end
	
	local closer = CreateFrame("Button", nil, configFrame)
	closer:SetNormalTexture([[Interface\BUTTONS\UI-Panel-MinimizeButton-Up.blp]])
	closer:SetHighlightTexture([[Interface\BUTTONS\UI-Panel-MinimizeButton-Highlight.blp]])
	closer:SetPushedTexture([[Interface\BUTTONS\UI-Panel-MinimizeButton-Down.blp]])
	closer:SetPoint("TOPRIGHT")
	closer:SetSize(32, 32)
	closer:SetScript("OnClick", function(self)
		self:GetParent():Hide()
		showOverride = false
		mod:UpdateVisibility()
	end)
	configFrame.closer = closer
end

if LDB then	
	LDB_Plugin = CreateFrame("Frame", "Broker_HudMap3D")
	LDB_Plugin.obj = LDB:NewDataObject("Broker_HudMap3D", {type = "data source", icon = [[Interface\ICONS\Spell_Arcane_TeleportShattrath]], label = "HudMap3D"})

	function LDB_Plugin.obj.OnClick(self, button)
		if button == "RightButton" then
			if IsControlKeyDown() then
				HudMap3D:SetArea()
			else
				-- AceConfigDialog:Open("HudMap3D")
				InterfaceOptionsFrame_OpenToCategory(optionFrames.default)
			end
		elseif button == "MiddleButton" then
			mod:Debug()
		else
			HudMap3D:Toggle(nil)
		end			
	end
	
	function LDB_Plugin.obj.OnTooltipShow(self)
		GameTooltip:SetOwner(UIParent, "ANCHOR_PRESERVE")
		GameTooltip:ClearLines()
		GameTooltip:SetText(L["HudMap3D"])
		GameTooltip:AddDoubleLine(
			("|cff00ff00%s|r"):format(L["Left Click"]),
			L["Toggle HudMap3D"]
		)
		GameTooltip:AddDoubleLine(
			("|cff00ff00%s|r"):format(L["Right Click"]),
			L["Configure"]
		)
		GameTooltip:AddDoubleLine(
			("|cff00ff00%s|r"):format(L["Ctrl-Right Click"]),
			L["Move HudMap3D"]
		)
		GameTooltip:AddDoubleLine(
			("|cff00ff00%s|r"):format(L["Middle Click"]),
			L["Debug Mode"]
		)
		GameTooltip:Show()
	end
end

local function groupIter(state, index)
	if index < 0 then return end
	local raid, party = GetNumRaidMembers(), GetNumPartyMembers()
	local prefix = raid > 0 and "raid" or "party"
	local unit = prefix .. index
	if UnitExists(unit) then
		return index + 1, unit
	elseif raid == 0 then
		return -1, "player"
	end
end

local function group()
	return groupIter, nil, 1
end

mod.group = group

local ACD3 = LibStub("AceConfigDialog-3.0")
local coloredTextures = {}
local gatherCircle, gatherLine
local indicators = {"N", "NE", "E", "SE", "S", "SW", "W", "NW"}
local new, free
local pointCache, edgeCache = {}, {}
local activePointList, activeEdgeList = {}, {}

local zoomScale, targetZoomScale = 45, 40
local zoomMin, zoomMax = 15, 100

do
	local fine, coarse = 1 / 60, 3
	local fineTotal, fineFrames, coarseTotal = 0, 0, 0
	local zoomDelay, fadeInDelay, fadeOutDelay = 0.5, 0.25, 0.5
	
	local function computeNewScale()
		local px, py = mod:GetUnitPosition("player")
		local maxDistance = 0
		local activeObjects = 0
		for point, _ in pairs(activePointList) do
			local d = point:Distance(px, py, true)
			local maxSize
			if not db.clipFar then
				maxSize = UIParent:GetWidth()
			else
				maxSize = db.useAdaptiveZoom and db.interestRadius or db.zoomLevel
			end
			if (d > 0 and d < maxSize and not point.persist) or point.alwaysShow then
				activeObjects = activeObjects + 1				
			end

			if d > 0 and d < db.interestRadius and d > maxDistance then
				maxDistance = d
			end
		end
		if maxDistance < db.minRadius then maxDistance = db.minRadius end
		return maxDistance, activeObjects
	end
	
	local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max
	function onUpdate(self, t)
		fineTotal = fineTotal + t
		coarseTotal = coarseTotal + t
		
		if coarseTotal > coarse then
			coarseTotal = coarseTotal % coarse
			mod:UpdateZoneData()
		end
		
		if fineTotal > fine then
			local steps = floor(fineTotal / fine)
			local elapsed = fine * steps
			fineTotal = fineTotal - elapsed
			
			local zoom
			zoom, mod.activeObjects = computeNewScale()
			if db.useAdaptiveZoom then
				targetZoomScale = zoom
			end
			mod:UpdateVisibility()
			
			local currentAlpha = mod.canvas:GetAlpha()
			if targetCanvasAlpha and currentAlpha ~= targetCanvasAlpha then
				local newAlpha
				if targetCanvasAlpha > currentAlpha then
					newAlpha = min(targetCanvasAlpha, currentAlpha + db.alpha * elapsed / fadeInDelay)
				else
					newAlpha = max(targetCanvasAlpha, currentAlpha - db.alpha * elapsed / fadeOutDelay)
				end
				if newAlpha == 0 and targetCanvasAlpha then
					mod.canvas:Hide()
				end
				mod.canvas:SetAlpha(newAlpha)
			elseif targetCanvasAlpha == 0 and currentAlpha == 0 then
				mod.canvas:Hide()
			end
			
			if paused then
				zoomScale = targetZoomScale
			else
				if zoomScale < targetZoomScale then
					zoomScale = min(targetZoomScale, zoomScale + ceil((targetZoomScale - zoomScale) * elapsed / zoomDelay))
				elseif zoomScale > targetZoomScale then
					zoomScale = max(targetZoomScale, zoomScale - ceil((zoomScale - targetZoomScale) * elapsed / zoomDelay))
				end
		
				mod:Update()
				callbacks:Fire("Update", mod)
			end
		end
	end
end

function mod:OnProfileChanged()
end

function mod:OnInitialize()
	self.db = LibStub("AceDB-3.0"):New("HudMap3DDB", defaults)
	db = self.db.profile
	self.db.RegisterCallback(self, "OnProfileChanged")
	self.db.RegisterCallback(self, "OnProfileReset", "OnProfileChanged")
	self.db.RegisterCallback(self, "OnProfileCopied", "OnProfileChanged")
	
	self:RegisterComm("HUD3D")
	
	if LDB and Icon then
		Icon:Register("HudMap3D", LDB_Plugin.obj, db.minimapIcon)
	end
	
	AceConfig:RegisterOptionsTable("HudMap3D", options, {"hudmap3d", "3dhud"})
	-- optFrame = AceConfigDialog:AddToBlizOptions("HudMap3D", "HudMap3D")
	self:RegisterModuleOptions("General", coreOptions, L["General"], true)
	self:RegisterModuleOptions("GeneralOptions", coreOptions, L["General Options"], true)
	
	self.canvas = CreateFrame("Frame", "HudMap3DCanvas", UIParent)
	self.canvas:SetSize(UIParent:GetWidth(), UIParent:GetHeight())
	self.canvas:SetPoint("CENTER")
	self.canvas:SetScript("OnShow", function() paused = true; mod:UpdateZoneData(); end)
	self.canvas:SetScript("OnHide", function() paused = false end)
	
	self.activeObjects = 0
end

function mod:OnCommReceived(prefix, text, distribution, target, priority)
	local result, data = self:Deserialize(text)
	if data.id and self:PointExists(data.id) then
		return
	end
			
	local point = Point:New(data.zone, data.x, data.y, data.follow, data.lifetime, data.texfile, data.size, data.blend, data.r, data.g, data.b, data.a)
	if(data.label) then
		local ld = data.label
		point:SetLabel(ld.text, ld.anchorFrom, ld.anchorTo, ld.r, ld.g, ld.b, ld.a, ld.xOff, ld.yOff, ld.fontSize, ld.outline)
		point.id = data.id
	end
	
	if data.ar then
		point:SetAlertColor(data.ar, data.ag, data.ab, data.aa)
	end
	
	if data.shouldUpdateRange then
		point:RegisterForAlerts(data.shouldUpdateRange, data.alertLabel)
	end
	
	if data.pulseSize then
		point:Pulse(data.pulseSize, data.pulseSpeed)
	end
	
	if data.rotateAmount then
		point:Rotate(data.rotateAmount, data.rotateSpeed)
	end
	
	point:Appear()
end

function mod:OnProfileChanged()
	for name, module in self:IterateModules() do
		module:Disable()
		if db.modules[name] then
			module:Enable()
		end
	end
end

function mod:OnEnable()
	db = self.db.profile
	-- 一次性：拿掉黑色底盤（之前開過的設定也關掉；之後想要可以在 3D 斜視設定再打開）
	if db.tilt and not db.tilt.floorOffV1 then
		db.tilt.floor = false
		db.tilt.floorOffV1 = true
	end
	-- 一次性：改成固定角度，地圖跟著角色面向轉（360 度不限）
	if db.tilt and not db.tilt.lock45V1 then
		db.tilt.lock45 = true
		db.tilt.angle = 45
		db.rotateMap = true
		db.tilt.lock45V1 = true
	end
	-- 一次性：固定角度改成 25 度（0＝正上方垂直俯視）
	if db.tilt and not db.tilt.angle25V1 then
		db.tilt.lock45 = true
		db.tilt.angle = 25
		db.tilt.angle25V1 = true
	end
	Media.RegisterCallback(mod, "LibSharedMedia_Registered")
	self:RegisterEvent("PLAYER_ENTERING_WORLD",	"UpdateZoneData")
	self:RegisterEvent("ZONE_CHANGED", 					"UpdateZoneData")
	self:RegisterEvent("ZONE_CHANGED_NEW_AREA",	"UpdateZoneData")
	self:RegisterEvent("ZONE_CHANGED_INDOORS", 	"UpdateZoneData")	
	self:RegisterEvent("COMBAT_LOG_EVENT_UNFILTERED")
	updateFrame:SetScript("OnUpdate", onUpdate)
	self.canvas:SetAlpha(db.alpha)
	self:UpdateCanvasPosition()
	
	if not self.addedProfiles then
		self:RegisterModuleOptions("Profiles", LibStub("AceDBOptions-3.0"):GetOptionsTable(self.db), L["Profiles"], true)
		self.addedProfiles = true
	end
	
	self:HookScript(WorldMapFrame, "OnShow", function() paused = true end)
	self:HookScript(WorldMapFrame, "OnHide", function() paused = false end)
	
	targetZoomScale = db.scale	
	mod.pixelsPerYard = UIParent:GetHeight() / self:GetMinimapSize()	
	self:UpdateZoneData()
	self:SetZoom()
	self:UpdateFrame()
end

function mod:ShowCanvas()
	if not self.canvas:IsVisible() then
		zoomScale = targetZoomScale
		self:UpdateZoneData()
		self.canvas:SetAlpha(0)
		self.canvas:Show()
	end
	targetCanvasAlpha = db.alpha
end

function mod:HideCanvas()
	targetCanvasAlpha = 0
end

-- This is used both in :UpdateVisibility and :Toggle
function mod:TestVisibility(ignoreToggle)
	if toggleOverride ~= nil and not ignoreToggle then
		return toggleOverride
	elseif showOverride then
		return true
	end
	local inInstance, instanceType = IsInInstance()
	if db.visibility.anywhere or
		(db.visibility.battleground and instanceType == "pvp") or
		(db.visibility.party and instanceType == "party") or
		(db.visibility.raid and instanceType == "raid") then
		return not db.autoHide or mod.activeObjects > 0
	end
	return false
end

function mod:UpdateVisibility()
	if self:TestVisibility() then
		self:ShowCanvas()
	else
		self:HideCanvas()
	end
end

do
	local backdrop = {		
		tile = false,
		tileSize = 0,
		edgeSize = 16, 
		insets = { left = 0, right = 0, top = 0, bottom = 0 }
	}
	function mod:UpdateFrame()
		if db.mode == "minimap" then
			backdrop.bgFile = Media:Fetch("background", db.frameSettings.background)
			backdrop.edgeFile = Media:Fetch("border", db.frameSettings.border)
			local i = db.frameSettings.inset
			backdrop.insets.left, backdrop.insets.right, backdrop.insets.top, backdrop.insets.bottom = i, i, i, i 
			self.canvas:SetBackdrop(backdrop)
			self.canvas:SetBackdropColor(unpack(db.frameSettings.backgroundColor))
			self.canvas:SetBackdropBorderColor(unpack(db.frameSettings.borderColor))
		else
			self.canvas:SetBackdrop(nil)
		end
	end
end

function mod:LibSharedMedia_Registered()
	self:UpdateLabels()
end

function mod:UpdateLabels()
	for k, v in pairs(activePointList) do
		k:SetLabel(k.text:GetText())
	end
end

function mod:PointExists(id)
	for k, v in pairs(activePointList) do
		if(k.id == id) then
			return true
		end
	end
	return false
end

do
	local serial = 0
	local lastDot
	local debugging = false	
	function mod:ReplaceMarker()
		if not debugging then return end
		serial = (serial + 1) % 8
		local x,y = HudMap3D:GetUnitPosition("player", true)
		local mx = math.random(94) - 47
		local my = math.random(94) - 47
		local r, g, b, a = math.random(), math.random(), math.random(), (math.random(128) + 128) / 255
		local lifetime = math.random() * 8
		local radius = math.random() * 8 + 5
		local tex = "highlight" -- textureKeys[math.random(#textureKeys)]
		local rot = math.random(2) == 1 and -1 or 1
		local dot = HudMap3D:PlaceRangeMarker(tex, x+mx, y+my, radius, lifetime, r, g, b, a):Appear():Rotate(360 * rot, lifetime):SetLabel(debugNames[serial + 1])
		local edge = HudMap3D:AddEdge(r, g, b, a, lifetime, "player", nil, nil, nil, x+mx, y+my)
		dot:AttachEdge(edge)
		if lastDot and not lastDot.freed then
			edge = HudMap3D:AddEdge(r, g, b, a, lifetime, nil, nil, lastDot.stickX, lastDot.stickY, x+mx, y+my)
			dot:AttachEdge(edge)
			lastDot:AttachEdge(edge)
		end
		dot.RegisterCallback(self, "Free", "ReplaceMarker")
		lastDot = dot
	end

	function mod:Debug(num)
		debugging = not debugging
		print("|cffffff00HudMap3D|r: Debug mode", debugging and "|cff00ff00ON|r" or "|cffff0000OFF|r")
		showOverride = debugging
		mod:UpdateVisibility()
		if not debugging then return end
		for i = 1, (num or 10) do
			self:ReplaceMarker()
		end
	end
end

function mod:RegisterModuleOptions(name, optionTbl, displayName, noDisable)
	options.args[name] = (type(optionTbl) == "function") and optionTbl() or optionTbl
	if not noDisable then
		coreOptions.args.modules.args[name] = {
			type = "toggle",
			name = displayName,
			get = function()
				return mod:GetModule(name):IsEnabled()
			end,
			set = function(info, v)
				db.modules[name] = v
				if v then
					mod:GetModule(name):Enable()
				else
					mod:GetModule(name):Disable()
				end
			end,
			order = 1
		}
		options.args[name].disabled = function()
			return not mod:GetModule(name):IsEnabled()
		end
		local s = db.modules[name]
		local module = mod:GetModule(name)
		local state = mod.defaultState == nil and true or mod.defaultState
		module:SetEnabledState(((s == nil) and state) or (s == true and s) or false)
	end
	
	if not optionFrames.default then
		optionFrames.default = ACD3:AddToBlizOptions("HudMap3D", "3DHudMap", nil, name)
	else
		optionFrames[name] = ACD3:AddToBlizOptions("HudMap3D", displayName, "3DHudMap", name)
	end
end

function mod:UpdateCanvasPosition()
	self.canvas:ClearAllPoints()
	configFrame:ClearAllPoints()
	if db.canvasX and db.canvasY then
		configFrame:SetPoint("CENTER", UIParent, "CENTER", db.canvasX, db.canvasY)
		self.canvas:SetPoint("CENTER", UIParent, "CENTER", db.canvasX, db.canvasY)
	else
		configFrame:SetPoint("CENTER", UIParent, "CENTER")
		self.canvas:SetPoint("CENTER", UIParent, "CENTER")
	end	
	self.canvas:SetSize(db.maxSize * 2, db.maxSize * 2)
end

function mod:COMBAT_LOG_EVENT_UNFILTERED(ev, timestamp, event, sourceGUID, sourceName, sourceFlags, destGUID, destName, destFlags, spellID, ...)
	if event == "UNIT_DIED" then
		for k, v in pairs(followedUnits) do
			if sourceName and k and UnitIsUnit(sourceName, k) and not v.persist then
				v:Free()
			end
		end
	end
end

function mod:Toggle(flag)
	if showOverride then return end
	if flag == nil then
		-- Guess what the user wants: show when actually hidden (or fading out) or hide when actually shown
		flag = not self.canvas:IsVisible() or (targetCanvasAlpha == 0)
	end
	-- What would be done without toggleOverride
	local visible = self:TestVisibility(true)
	if flag and not visible then
		-- HudMap3D should be hidden but the user wants to show it: override to show
		toggleOverride = true
	elseif not flag and visible then
		-- HudMap3D should be shown but the user wants to hide it: override to hide
		toggleOverride = false
	else
		-- Not-overriden state is what user wants: do not override
		toggleOverride = nil
	end
	-- Apply the change
	self:UpdateVisibility()
end

function mod.SetArea()
	if configFrame:IsVisible() then
		configFrame.closer:Click()
		return
	end
	showOverride = true
	mod:UpdateVisibility()
	mod:UpdateCanvasPosition()
	local size = db.maxSizeSet and (db.maxSize * 2) or 0.96 * UIParent:GetHeight()
	configFrame.lastSize = size
	configFrame:SetSize(size, size)
	configFrame:Show()
	local x,y = HudMap3D:GetUnitPosition("player", true)
	local a, b, c, d
	a = HudMap3D:PlaceRangeMarker("highlight", x+20, y, 8, nil, 1, 0, 0, 0.5):Appear():Pulse(1.2, 0.5):SetLabel(debugNames[1])
	b = HudMap3D:PlaceRangeMarker("highlight", x-20, y, 8, nil, 0, 1, 0, 0.5):Appear():Pulse(1.2, 1):SetLabel(debugNames[2])
	c = HudMap3D:PlaceRangeMarker("highlight", x, y+20, 8, nil, 0, 0, 1, 0.5):Appear():Pulse(1.2, 1.5):SetLabel(debugNames[3])
	d = HudMap3D:PlaceRangeMarker("highlight", x, y-20, 8, nil, 1, 0, 1, 0.5):Appear():Pulse(1.2, 2):SetLabel(debugNames[4])
	tinsert(configFrame.testDots, a)
	tinsert(configFrame.testDots, b)
	tinsert(configFrame.testDots, c)
	tinsert(configFrame.testDots, d)
end

function mod:GetMinimapShape()
	return "ROUND"
end

-- function mod:SetScales()
	-- HudMap3DMinimap:SetZoom(0)
	-- HudMap3DMinimap:ClearAllPoints()
	-- HudMap3DMinimap:SetPoint("CENTER", UIParent, "CENTER")
	
	-- HudMap3DStandaloneCluster:ClearAllPoints()
	-- HudMap3DStandaloneCluster:SetPoint("CENTER")
	
	-- local size = UIParent:GetHeight() / db.scale * 0.9
	-- HudMap3DMinimap:SetWidth(size)
	-- HudMap3DMinimap:SetHeight(size)
	-- HudMap3DStandaloneCluster:SetHeight(size)
	-- HudMap3DStandaloneCluster:SetWidth(size)
	
	-- HudMap3DStandaloneCluster:SetScale(db.scale)
-- end

-----------------------------------
--- Points
-----------------------------------

mod.textures = textureLookup

local animations = {
	onLoad = function(self)
		self.regionParent = self:GetRegionParent()
	end,
	scale = function(self)
		local p = self:GetProgress()
		local progress = self:GetParent():GetLoopState() == "REVERSE" and (1 - p) or p
		
		if progress < 0 then progress = 0
		elseif progress > 1 then progress = 1
		end
		
		local scale = 1 + ((self.pulseTarget - 1) * progress)
		self.regionParent:SetScale(scale)
	end, 
	alpha = function(self)
		self.regionParent:SetAlpha(self:GetProgress())
	end,
	fullOpacity = function(self)
		self.regionParent:SetAlpha(1)
	end,
	scaleIn = function(self)
		local scale = 1 + ((1 - self:GetProgress()) * 0.5)
		self.regionParent:SetScale(scale)
	end,
	hideParent = function(self)
		self:GetRegionParent():Hide()
	end,
	replay = function(self)
		self:Play()
	end	
}

local function DrawRouteLineCustom(T, C, sx, sy, ex, ey, w, relPoint)
   if (not relPoint) then relPoint = "BOTTOMLEFT"; end

   -- Determine dimensions and center point of line
   local dx,dy = ex - sx, ey - sy;
   local cx,cy = (sx + ex) / 2, (sy + ey) / 2;

   -- Normalize direction if necessary
	 local reverse = dx < 0 and -1 or 1
   if (dx < 0) then
      dx,dy = -dx,-dy;
   end

   -- Calculate actual length of line
   local l = math_sqrt((dx * dx) + (dy * dy));

   -- Quick escape if it's zero length
   if (l == 0) then
      T:SetTexCoord(0,0,0,0,0,0,0,0);
      T:SetPoint("BOTTOMLEFT", C, relPoint, cx,cy);
      T:SetPoint("TOPRIGHT",   C, relPoint, cx,cy);
      return;
   end

   -- Sin and Cosine of rotation, and combination (for later)
   local s,c = -dy / l, dx / l;
   local sc = s * c;

   -- Calculate bounding box size and texture coordinates
   local Bwid, Bhgt, BLx, BLy, TLx, TLy, TRx, TRy, BRx, BRy;
   if (dy >= 0) then
      Bwid = ((l * c) - (w * s)) * TAXIROUTE_LINEFACTOR_2;
      Bhgt = ((w * c) - (l * s)) * TAXIROUTE_LINEFACTOR_2;
      BLx, BLy, BRy = (w / l) * sc, s * s, (l / w) * sc;
      BRx, TLx, TLy, TRx = 1 - BLy, BLy, 1 - BRy, 1 - BLx; 
      TRy = BRx;
   else
      Bwid = ((l * c) + (w * s)) * TAXIROUTE_LINEFACTOR_2;
      Bhgt = ((w * c) + (l * s)) * TAXIROUTE_LINEFACTOR_2;
      BLx, BLy, BRx = s * s, -(l / w) * sc, 1 + (w / l) * sc;
      BRy, TLx, TLy, TRy = BLx, 1 - BRx, 1 - BLx, 1 - BLy;
      TRx = TLy;
   end
	 Bwid = Bwid * reverse
	 Bhgt = Bhgt * reverse

   -- Set texture coordinates and anchors
   T:ClearAllPoints();
   T:SetTexCoord(TLx, TLy, BLx, BLy, TRx, TRy, BRx, BRy);
   T:SetPoint("BOTTOMLEFT", C, relPoint, cx - Bwid, cy - Bhgt);
   T:SetPoint("TOPRIGHT",   C, relPoint, cx + Bwid, cy + Bhgt);
end

local max, min, abs = math.max, math.min, math.abs

local animationNames = {"fadeOutGroup", "fadeOut", "repeatAnimations", "pulseAnimations", "pulse", "rotate", "fadeInGroup"}
local Object = {
	Serial = function(self, prefix)
		self.serials = self.serials or {}
		self.serials[prefix] = (self.serials[prefix] or 0) + 1
		return prefix .. self.serials[prefix]
	end,
	
	OnAcquire = function(self)
		if self.freed == false then
			error("ERROR: Attempted to reallocate a freed object.")
		end
		
		self.radiusClipOffset = nil
		self.fixedClipOffset = nil
		self.ownerModule = nil
		self.id = nil
		self.freed = false
		
		-- print("Acquiring", self.serial)
		self.frame:Show()
		self.frame:SetAlpha(1)
		self.frame:StopAnimating()
		
		-- This shouldn't be necessary, but some animations aren't stopping.
		for _, anim in ipairs(animationNames) do
			if self[anim] then self[anim]:Stop() end
		end
	end,
	
	OnFree = function(self, noAnimate)
		if self.freed then return false end
		self.freed = true
		self.callbacks:Fire("Free", self)
		UnregisterAllCallbacks(self)
		self:Hide(noAnimate)
	end,

	ParseSize = function(self, size)
		local yards, fixed, t
		if type(size) == "string" then
			t = size:match("(%d+)px")
			if t then
				fixed = tonumber(t)
			else
				t = size:match("(%d+)yd")
				if t then
					yards = tonumber(t)
				end
			end				
		else
			yards = size
		end
		return yards, fixed
	end,
	
	SetClipOffset = function(self, offset)
		self.radiusClipOffset, self.fixedClipOffset = self:ParseSize(offset)
		return self
	end,
	
	Identify = function(self, ownerModule, id)
		self.ownerModule = ownerModule
		self.id = id
		return self
	end,
	
	Owned = function(self, ownerModule, id)
		return not self.freed and ownerModule == self.ownerModule and id == self.id
	end,
	
	Show = function(self, noAnimate)
	end,
	
	Hide = function(self, noAnimate)
		if noAnimate then
			self.frame:Hide()				
			self.frame:StopAnimating()
		else
			self.fadeOutGroup:Play()
		end
	end
}

local object_mt = {__index = Object}
local edge_mt, point_mt = {}, {}

Edge = setmetatable({
	Free = function(self, noAnimate)
		if self:OnFree(noAnimate) == false then return end
		
		for point, _ in pairs(self.points) do
			point:DetachEdge(self)
		end		
		wipe(self.points)
		self.srcPlayer, self.dstPlayer, self.sx, self.sy, self.dx, self.dy = nil, nil, nil, nil, nil, nil
		activeEdgeList[self] = nil
		
		tinsert(edgeCache, self)
		return nil
	end,
	New = function(self, r, g, b, a, srcPlayer, dstPlayer, sx, sy, dx, dy, lifetime)
		local t = tremove(edgeCache)
		if not t then
			t = setmetatable({}, edge_mt)
			t.points = {}
			t.serial = self:Serial("Edge")
			t.callbacks = CallbackHandler:New(t)
			t.frame = CreateFrame("Frame", nil, mod.canvas)
			t.frame:SetFrameStrata("LOW")
			t.texture = t.frame:CreateTexture()
			t.texture:SetAllPoints()
			-- local line = "Interface\\TaxiFrame\\UI-Taxi-Line"
			local line = "Interface\\AddOns\\3DHudMap\\assets\\line"
			t.texture:SetTexture(line)
			
			t.fadeOutGroup = t.frame:CreateAnimationGroup()
			t.fadeOut = t.fadeOutGroup:CreateAnimation("alpha")
			t.fadeOut:SetChange(-1)
			t.fadeOut:SetDuration(0.25)
			t.fadeOut:SetScript("OnFinished", animations.hideParent)
		end
		t:OnAcquire()
		t.srcPoint = nil
		t.dstPoint = nil
		
		t.lifetime = type(lifetime) == "number" and GetTime() + lifetime or nil
		t:SetColor(r, g, b, a)
		t.srcPlayer, t.dstPlayer = srcPlayer, dstPlayer
		t.sx, t.sy, t.dx, t.dy = sx, sy, dx, dy
		activeEdgeList[t] = true
		return t
	end,
	SetColor = function(self, r, g, b, a)
		self.r = r or 1
		self.g = g or 1
		self.b = b or 1
		self.a = a or 1
		self.texture:SetVertexColor(r, g, b, a)	
	end,	
	AttachPoint = function(self, point)
		self.points[point] = true
	end,
	DetachPoint = function(self, point)
		self.points[point] = nil
	end,	
	TrackFrom = function(self, src_or_x, y)
		if type(src_or_x) == "string" then
			self.srcPlayer = src_or_x
		elseif type(src_or_x) == "table" then
			self.srcPoint = src_or_x
		elseif src_or_x and y then
			self.srcPlayer = nil
			self.sx = src_or_x
			self.sy = y
		end
		return self	end,
	TrackTo = function(self, dst_or_x, y)
		if type(dst_or_x) == "string" then
			self.dstPlayer = dst_or_x
		elseif type(dst_or_x) == "table" then
			self.dstPoint = dst_or_x
		elseif dst_or_x and y then
			self.dstPlayer = nil
			self.dx = dst_or_x
			self.dy = y
		end
		return self
	end,
	UpdateAll = function(self)
		if(self ~= Edge) then return end
		for t, _ in pairs(activeEdgeList) do
			t:Update()
		end	
	end,
	Update = function(self)
		if self.lifetime and GetTime() > self.lifetime then
			self:Free()
			return
		end
		local sx, sy, dx, dy		
		if self.srcPlayer then
			sx, sy = mod:GetUnitPosition(self.srcPlayer)
		elseif self.srcPoint then
			sx, sy = self.srcPoint:Location()
		elseif self.sx and self.sy then
			sx, sy = self.sx, self.sy
		end
		
		if self.dstPlayer then
			dx, dy = mod:GetUnitPosition(self.dstPlayer)
		elseif self.dstPoint then
			dx, dy = self.dstPoint:Location()
		elseif self.dx and self.dy then
			dx, dy = self.dx, self.dy
		end
		
		local visible
		if sx and sy and dx and dy then
			local px, py = mod:GetUnitPosition("player")
			local radius = zoomScale * zoomScale 
			local d1 = math_pow(px - sx, 2) + math_pow(py - sy, 2)
			local d2 = math_pow(px - dx, 2) + math_pow(py - dy, 2)
			visible = d1 < radius or d2 < radius
			
			sx, sy = mod:LocationToMinimapOffset(sx, sy, db.clipFar, self.radiusClipOffset, self.fixedClipOffset)
			dx, dy = mod:LocationToMinimapOffset(dx, dy, db.clipFar, self.radiusClipOffset, self.fixedClipOffset)
		end
		if visible then
			local ox = mod.canvas:GetWidth() / 2
			local oy = mod.canvas:GetHeight() / 2
			sx = sx + ox
			dx = dx + ox
			sy = sy + oy
			dy = dy + oy
			local ax = dx - sx
			local ay = dy - sy
			local hyp = math_pow((ax*ax) + (ay*ay), 0.5)
			if hyp > 15 then
				self.texture:Show()
				DrawRouteLineCustom(self.texture, mod.canvas, sx, sy, dx, dy, 100);
			else
				self.texture:Hide()
			end
		end
	end,
}, object_mt)

function mod:AddEdge(r, g, b, a, lifetime, srcPlayer, dstPlayer, sx, sy, dx, dy)
	return Edge:New(r, g, b, a, srcPlayer, dstPlayer, sx, sy, dx, dy, lifetime)
end

do
	Point = setmetatable({
		Free = function(self, noAnimate)
			if self:OnFree(noAnimate) == false then return end
			
			if self.follow then
				followedUnits[self.follow] = nil
			end
			for edge, _ in pairs(self.edges) do
				edge:Free()
			end
			wipe(self.edges)
			
			self.stickX = nil
			self.stickY = nil
			self.follow = nil
			self.lifetime = nil
			self.lastPPY = nil
			self.lastRadius = nil
			
			activePointList[self] = nil
			tinsert(pointCache, self)

			return nil
		end,
		
		AttachEdge = function(self, edge)
			self.edges[edge] = true
			edge:AttachPoint(self)
		end,
		
		DetachEdge = function(self, edge)
			self.edges[edge] = nil
			edge:DetachPoint(self)
		end,	
		
		Stick = function(self, zone, x, y)
			self.follow = nil
			self.stickX = x
			self.stickY = y
			return self
		end,
		
		Follow = function(self, unit)
			self.stickX = nil
			self.stickY = nil
			self.follow = unit
			followedUnits[unit] = self
			return self
		end,
		
		Location = function(self)
			if self.stickX then
				return self.stickX, self.stickY
			elseif self.follow then
				return mod:GetUnitPosition(self.follow)
			end
		end,
		
		Update = function(self)
			if self.zone and mod.currentZone ~= self.zone and not self.persist then self:Free(); return end
			if not self.lifetime or self.lifetime > 0 and self.lifetime < GetTime() then self:Free(); return end
			local x, y
			
			self.callbacks:Fire("Update", self)
			
			if db.clipFar and not self.alwaysShow then
				local distance
				local px, py = mod:GetUnitPosition("player")
				distance, x, y = self:Distance(px, py, db.clipRadius)
				if distance > (db.useAdaptiveZoom and db.interestRadius or db.zoomLevel) then
					self:Hide()
					return
				end
			else
				x, y = self:Location()
			end
			
			if not x or not y or (x == 0 and y == 0) then
				self:Free()
				return
			elseif not self.frame:IsVisible() then
				self.frame:Show()
				self.fadeIn:Play()
			end
			
			x, y = mod:LocationToMinimapOffset(x, y, self.alwaysShow, self.radiusClipOffset or self.radius, self.fixedClipOffset or self.fixedSize)
			
			local needUpdate = false
			if self.follow == "player" then
				needUpdate = not self.placed
			else
				needUpdate = self.lastX ~= x or self.lastY ~= y
			end
			
			self:UpdateSize()

			-- 旋轉：斜視時轉貼圖座標；切回俯視時恢復成整個框旋轉
			if self.spinPeriod then
				if mod:TiltCos() < 1 then
					if self.repeatAnimations:IsPlaying() then self.repeatAnimations:Stop() end
					self:SpinCoords()
					self.spinning = true
				elseif self.spinning then
					self.spinning = nil
					self:SetTexture(self.texfile, self.blend)
					self.repeatAnimations:Play()
				end
			end

			if needUpdate then
				self.frame:ClearAllPoints()
				self.frame:SetPoint("CENTER", self.frame:GetParent(), "CENTER", x, y)
			end
			self.placed = true
			self.lastX = x
			self.lastY = y
			if self.shouldUpdateRange then
				self:UpdateAlerts()
			end
		end,
		
		UpdateSize = function(self)
			if self.radius then
				-- 3D 斜視：大小跟著透視倍率變、高度壓扁成橢圓（每次都要算，因為遠近一直在變）
				local tiltCos = mod:TiltCos()
				local persp = (tiltCos < 1) and (mod.lastPersp or 1) or 1
				if self.lastPPY ~= mod.pixelsPerYard or self.lastRadius ~= self.radius or tiltCos < 1 or self.lastTilt ~= tiltCos then
					self.lastPPY = mod.pixelsPerYard
					self.lastRadius = self.radius
					self.lastTilt = tiltCos
					local radius = self.radius / (frameScalars[self.texfile] or 1)
					local pixels = mod:RangeToPixels(radius * 2) * persp
					self.frame:SetSize(pixels, pixels * tiltCos)
				end
			elseif self.fixedSize then
				self.frame:SetSize(self.fixedSize, self.fixedSize)
			end	
		end,
		
		UpdateAll = function(self)
			if(self ~= Point) then return end
			for t, _ in pairs(activePointList) do
				t:Update()
			end
		end,
		
		Pulse = function(self, size, speed)
			self.pulseSize = size
			self.pulseSpeed = speed
		
			self.pulse:SetDuration(speed)
			self.pulse:SetScale(size, size)
			self.pulseIn:SetDuration(speed)
			self.pulseIn:SetScale(1 / size, 1 / size)
			self.pulseAnimations:Play()
			return self
		end,

		Rotate = function(self, amount, speed)
			self.rotateAmount = amount
			self.rotateSpeed = speed
			
			local norm = 360 / amount
			speed = speed * norm
			amount = -360
			if speed < 0 then
				speed = speed * -1
				amount = 360
			end

			self.rotate:SetDuration(speed)
			self.rotate:SetDegrees(amount)
			-- 3D 斜視時改轉「貼圖座標」：圖案在橢圓裡轉，看起來像貼在地板上轉（整個框轉的話橢圓會歪掉）
			self.spinPeriod = speed
			self.spinDir = amount < 0 and 1 or -1
			self.spinStart = GetTime()
			if mod:TiltCos() < 1 then
				self.repeatAnimations:Stop()
			else
				self.repeatAnimations:Play()
			end
			return self
		end,

		SpinCoords = function(self)
			local base = texCoordLookup[self.texfile]
			local l, r, tp, b = 0, 1, 0, 1
			if base then l, r, tp, b = base[1], base[2], base[3], base[4] end
			local cx, cy, hw, hh = (l + r) / 2, (tp + b) / 2, (r - l) / 2, (b - tp) / 2
			local ang = (GetTime() - self.spinStart) / self.spinPeriod * 2 * math.pi * self.spinDir
			local c, s = math_cos(ang), math_sin(ang)
			-- 四個角（左上、左下、右上、右下）對應到旋轉後的貼圖位置
			self.texture:SetTexCoord(
				cx + (-c + s) * hw, cy + (-s - c) * hh,
				cx + (-c - s) * hw, cy + (-s + c) * hh,
				cx + (c + s) * hw, cy + (s - c) * hh,
				cx + (c - s) * hw, cy + (s + c) * hh)
		end,

		-- 蓄力：圖案從中心慢慢長到全尺寸（像 FF14 的範圍預警慢慢填滿）
		Charge = function(self, duration)
			if not self.chargeGroup then
				self.chargeGroup = self.frame:CreateAnimationGroup()
				local s1 = self.chargeGroup:CreateAnimation("scale")
				s1:SetDuration(0)
				s1:SetScale(0.05, 0.05)
				s1:SetOrder(1)
				self.chargeGrow = self.chargeGroup:CreateAnimation("scale")
				self.chargeGrow:SetScale(20, 20)
				self.chargeGrow:SetOrder(2)
			end
			self.chargeGrow:SetDuration(duration or 2)
			self.chargeGroup:Stop()
			self.chargeGroup:Play()
			return self
		end,
		
		Appear = function(self)
			self.fadeInGroup:Play()
			return self
		end,
		
		SetTexCoords = function(self, a, b, c, d)
			self.texture:SetTexCoord(a,b,c,d)
			return self
		end,
		
		Alert = function(self, bool)
			local r, g, b, a
			r = bool and self.alert.r or self.normal.r or 1
			g = bool and self.alert.g or self.normal.g or 1
			b = bool and self.alert.b or self.normal.b or 1
			a = bool and self.alert.a or self.normal.a or 1
			self.texture:SetVertexColor(r, g, b, a)
			if bool then
				self:SetLabel(self.alertLabel)
			else
				self:SetLabel(nil)
			end
			return self
		end,
		
		RegisterForAlerts = function(self, bool, alertLabel)
			if bool == nil then bool = true end
			self.alertLabel = alertLabel
			self.shouldUpdateRange = bool
			return self
		end,
		
		Distance = function(self, x2, y2, includeRadius)
			local x, y = self:Location()
			if not x or not y or (x == 0 and y == 0) then
				return -1
			end
			local e = x2-x
			local f = y2-y
			return math_sqrt((e*e)+(f*f)) + (includeRadius and self.radius or 0), x, y
		end,
		
		Persist = function(self, bool)
			self.persist = bool == nil and true or bool
			return self
		end,
		
		AlwaysShow = function(self, bool)
			if bool == nil then bool = true end
			self.alwaysShow = bool
			return self
		end,
		
		UpdateAlerts = function(self)
			if not self.radius then return end
			local x, y = self:Location()
			
			local alert = false
			if self.shouldUpdateRange == "all" or (self.follow and UnitIsUnit(self.follow, "player")) then
				for index, unit in group() do
					if not UnitIsUnit(unit, "player") then
						alert = mod:DistanceToPoint(unit, x, y) < self.radius
						if alert then break end
					end
				end
			else
				alert = mod:DistanceToPoint("player", x, y) < self.radius
			end
			self:Alert(alert)	
		end,
		
		SetColor = function(self, r, g, b, a)
			self.normal.r = r or 1
			self.normal.g = g or 1
			self.normal.b = b or 1
			self.normal.a = a or 0.5
			self:Alert(false)
			return self
		end,
		
		SetAlertColor = function(self, r, g, b, a)
			self.alert.r = r or 1
			self.alert.g = g or 0
			self.alert.b = b or 0
			self.alert.a = a or 0.5
			return self
		end,
		
		SetTexture = function(self, texfile, blend)
			local tex = self.texture
			texfile = texfile or "glow"
			tex:SetTexture(textureLookup[texfile] or texfile or [[Interface\GLUES\MODELS\UI_Tauren\gradientCircle]])
			if texCoordLookup[texfile] then
				tex:SetTexCoord(unpack(texCoordLookup[texfile]))
			else
				tex:SetTexCoord(0, 1, 0, 1)
			end	
			blend = blend or texBlending[texfile] or "BLEND"
			tex:SetBlendMode(blend)
			return self
		end,
		
		SetLabel = function(self, text, anchorFrom, anchorTo, r, g, b, a, xOff, yOff, fontSize, outline)
			self.text.anchorFrom = anchorFrom or self.text.anchorFrom
			self.text.anchorTo = anchorTo or self.text.anchorTo
			self.text:ClearAllPoints()

			if not r and text then
				local _, cls = UnitClass(text)
				if cls and RAID_CLASS_COLORS[cls] then
					r, g, b, a = unpack(RAID_CLASS_COLORS[cls])
				end
			end
			self.text.r = r or self.text.r
			self.text.g = g or self.text.g
			self.text.b = b or self.text.b
			self.text.a = a or self.text.a
			
			self.text.xOff = xOff or self.text.xOff or 0
			self.text.yOff = yOff or self.text.yOff or 0
			
			if not text or text == "" or not db.labels.enable then
				self.text:SetText(nil)
				self.text:Hide()
			else
				self.text:SetPoint(self.text.anchorFrom, self.frame, self.text.anchorTo, self.text.xOff, self.text.yOff)
				self.text:SetTextColor(self.text.r, self.text.g, self.text.b, self.text.a)
				self.text:Show()
				local f, s, m = self.text:GetFont() 			
				local font = Media:Fetch("font", db.labels.font or f)
				local size = fontSize or db.labels.size or s
				local outline = outline or db.labels.outline or m
				self.text:SetFont(font, size, outline)
				self.text:SetText(text)
			end
			
			-- LabelData is for sending to remote clients
			self.labelData = self.labelData or {}
			wipe(self.labelData)
			self.labelData.text = text
			self.labelData.anchorFrom = anchorFrom
			self.labelData.anchorTo = anchorTo
			self.labelData.r = r
			self.labelData.g = g
			self.labelData.b = b
			self.labelData.a = a
			self.labelData.xOff = xOff
			self.labelData.yOff = yOff
			self.labelData.fontSize = fontSize
			self.labelData.outline = outline
			return self
		end,
		
		SetSize = function(self, size)
			self.lastRadius = nil
			self.size = size
			self.radius, self.fixedSize = self:ParseSize(size)
			if not self.radius and not self.fixedSize then
				self.fixedSize = 20
			end
			self:UpdateSize()
			return self
		end,
		
		EdgeFrom = function(self, point_or_unit_or_x, to_y, lifetime, r, g, b, a)
			local fromPlayer = self.follow
			local unit, x, y
			if type(point_or_unit_or_x) == "table" then
				unit = point_or_unit_or_x.follow
				x = point_or_unit_or_x.stickX
				y = point_or_unit_or_x.stickY
			else
				unit = to_y == nil and point_or_unit_or_x
				x = to_y ~= nil and point_or_unit_or_x
				y = to_y
			end
			local edge = Edge:New(r, g, b, a, fromPlayer, unit, self.stickX, self.stickY, x, y, lifetime)
			self:AttachEdge(edge)
			if type(point_or_unit_or_x) == "table" then
				point_or_unit_or_x:AttachEdge(edge)
				edge:SetClipOffset(point_or_unit_or_x.fixedSize and point_or_unit_or_x.fixedSize .. "px" or point_or_unit_or_x.radius)
			else
				edge:SetClipOffset(self.fixedSize and self.fixedSize .. "px" or self.radius)
			end
			return edge
		end,
		
		EdgeTo = function(self, point_or_unit_or_x, from_y, lifetime, r, g, b, a)
			local toPlayer = self.follow
			local unit, x, y
			if type(point_or_unit_or_x) == "table" then
				unit = point_or_unit_or_x.follow
				x = point_or_unit_or_x.stickX
				y = point_or_unit_or_x.stickY
			else
				unit = to_y == nil and point_or_unit_or_x
				x = to_y ~= nil and point_or_unit_or_x
				y = to_y
			end
			
			local edge = Edge:New(r, g, b, a, unit, toPlayer, x, y, self.stickX, self.stickY, lifetime)
			self:AttachEdge(edge)
			if type(point_or_unit_or_x) == "table" then
				point_or_unit_or_x:AttachEdge(edge)
			end
			edge:SetClipOffset(self.fixedSize and self.fixedSize .. "px" or self.radius)
			return edge
		end,
		
		Broadcast = function(self)
			local data = self.sendData or {}
			wipe(data)
			
			-- Base
			data.zone = self.zone
			data.x, data.y = self:Location()			
			data.lifetime = self.baseLifetime
			data.texfile = self.texfile
			data.size = self.size
			data.blend = self.blend
			data.r = self.normal.r
			data.g = self.normal.g
			data.b = self.normal.b
			data.a = self.normal.a
			data.ar = self.alert.r
			data.ag = self.alert.g
			data.ab = self.alert.b
			data.aa = self.alert.a
			data.id = self.id			
			data.pulseSize = self.pulseSize
			data.pulseSpeed = self.pulseSpeed			
			data.rotateAmount = self.rotateAmount
			data.rotateSpeed = self.rotateSpeed			
			
			-- Alert
			data.alertLabel = self.alertLabel
			data.shouldUpdateRange = self.shouldUpdateRange
			
			-- Label
			data.label = self.labelData
			local text = mod:Serialize(data)
			
			mod:SendCommMessage("HUD3D", text, "RAID", nil, "ALERT")
		end,
		
		New = function(self, zone, x, y, follow, lifetime, texfile, size, blend, r, g, b, a)
			local t = tremove(pointCache)
			if not t then
				t = setmetatable({}, point_mt)
				t.serial = self:Serial("Circle")
				t.callbacks = CallbackHandler:New(t)
				t.frame = CreateFrame("Frame", nil, mod.canvas)
				t.frame:SetFrameStrata("MEDIUM")
				t.frame.owner = t
				t.text = t.frame:CreateFontString()
				t.text:SetFont(STANDARD_TEXT_FONT, 10, "")
				t.text:SetDrawLayer("OVERLAY")
				t.text:SetPoint("BOTTOM", t.frame, "CENTER")
				t.edges = {}
				t.texture = t.frame:CreateTexture()
				t.texture:SetAllPoints()
				t.repeatAnimations = t.frame:CreateAnimationGroup()
				t.repeatAnimations:SetLooping("REPEAT")
				
				t.pulseAnimations = t.frame:CreateAnimationGroup()
				t.pulseAnimations:SetScript("OnFinished", animations.replay)				
				
				t.pulse = t.pulseAnimations:CreateAnimation("scale")
				t.pulse:SetOrder(1)
				t.pulseIn = t.pulseAnimations:CreateAnimation("scale")
				t.pulseIn:SetOrder(2)
				t.pulse:SetScript("OnPlay", animations.onLoad)
				
				t.rotate = t.repeatAnimations:CreateAnimation("rotation")
				
				t.normal, t.alert = {}, {}				
				
				do
					t.fadeInGroup = t.frame:CreateAnimationGroup()
					
					local scaleOut = t.fadeInGroup:CreateAnimation("scale")
					scaleOut:SetDuration(0)
					scaleOut:SetScale(1.5, 1.5)
					scaleOut:SetOrder(1)
					
					t.fadeIn = t.fadeInGroup:CreateAnimation()
					t.fadeIn:SetDuration(0.35)
					t.fadeIn:SetScript("OnPlay", function(self)
						animations.onLoad(self)
						t.fadeOutGroup:Stop()
					end)

					t.fadeIn:SetScript("OnUpdate", animations.alpha)
					t.fadeIn:SetScript("OnStop", animations.fullOpacity)
					t.fadeIn:SetOrder(2)

					local scaleIn = t.fadeInGroup:CreateAnimation("scale")
					scaleIn:SetDuration(0.35)
					scaleIn:SetScale(1 / 1.5, 1 / 1.5)
					scaleIn:SetOrder(2)
				end
				
				t.fadeOutGroup = t.frame:CreateAnimationGroup()
				t.fadeOut = t.fadeOutGroup:CreateAnimation("alpha")
				t.fadeOut:SetChange(-1)
				t.fadeOut:SetDuration(0.25)
				t.fadeOut:SetScript("OnFinished", animations.hideParent)
				t.fadeOutGroup:SetScript("OnPlay", function() t.fadeInGroup:Stop() end)
			end
			
			-- These need to be reset so that reconstitution via broadcasts don't get pooched up.
			t.id = nil
			t.shouldUpdateRange = nil
			t.pulseSize = nil
			t.rotateAmount = nil
			t.spinPeriod = nil
			t.spinning = nil
			t.lastTilt = nil
			if t.chargeGroup then t.chargeGroup:Stop() end

			t:OnAcquire()
			
			t.texture:SetDrawLayer("ARTWORK")
			t.alwaysShow = nil
			t.persist = nil
			t.placed = false

			t:SetLabel(nil, "BOTTOM", "CENTER", r, g, b, a)
			
			t.texfile = texfile
			t:SetTexture(texfile, blend)
			t:SetSize(size or 20)
			
			t:SetColor(r, g, b, a)
			t:SetAlertColor(1, 0, 0, a)
			t:Alert(false)
			
			t.shouldUpdateRange = false
			
			if x and y then
				t:Stick(zone, x, y)
			elseif follow then
				t:Follow(follow)
			end
			t.baseLifetime = lifetime
			t.lifetime = lifetime and (GetTime() + lifetime) or -1
			t.zone = zone
			activePointList[t] = true
			t.callbacks:Fire("New", t)
			return t
		end,
	}, object_mt)
end
edge_mt.__index = Edge
point_mt.__index = Point

function mod:UpdateMode()
end

function mod:PlaceRangeMarker(texture, x, y, radius, duration, r, g, b, a, blend)
	return Point:New(self.currentZone, x, y, nil, duration, texture, radius, blend, r, g, b, a)	
end

function mod:PlaceStaticMarkerOnPartyMember(texture, person, radius, duration, r, g, b, a, blend)
	local x, y = self:GetUnitPosition(person)
	return Point:New(nil, x, y, nil, duration, texture, radius, blend, r, g, b, a)
end

function mod:PlaceRangeMarkerOnPartyMember(texture, person, radius, duration, r, g, b, a, blend)
	return Point:New(nil, nil, nil, person, duration, texture, radius, blend, r, g, b, a)
end

local ABS, POW = math.abs, math.pow
function mod:DistanceToPoint(unit, x, y)
	local x1, y1 = self:GetUnitPosition(unit)
	local x2, y2 = x, y
	local dx = x2 - x1
	local dy = y2 - y1
	return ABS(POW((dx*dx)+(dy*dy), 0.5))
end

function mod:UnitDistance(unitA, unitB)
	local x1, y1 = self:GetUnitPosition(unitA)
	local x2, y2 = self:GetUnitPosition(unitB)
	local dx = x2 - x1
	local dy = y2 - y1
	-- 
	return ABS(POW((dx*dx)+(dy*dy), 0.5))
end

function mod:GetUnitPosition(unit, forceZone)
	if not unit then return nil, nil end
	if forceZone then SetMapToCurrentZone()	end
	local x, y = GetPlayerMapPosition(unit)
	return self:CoordsToPosition(x, y)
end

function mod:CoordsToPosition(x, y)
	if not x or not y or (x == 0 and y == 0) then return x, y end
	if not self.zoneScale then
		return x * 1500, (1 - y) * 1000
	end
	return x * self.zoneScale[1], (1 - y) * self.zoneScale[2]
end

function mod:UpdateZoneData()
	if not self.canvas:IsVisible() or WorldMapFrame:IsVisible() then
		paused = true
		return
	end
	paused = false
	
	SetMapToCurrentZone()
	
	local cx, cy = GetPlayerMapPosition("player")
	if cx == 0 and cy == 0 then
		paused = true
		return
	end
	
	local area, level, key
	area = GetMapInfo()
	level = GetCurrentMapDungeonLevel()
	
	-- Thanks Cyprias!
	if area == "Ulduar" or area == "CoTStratholme" then
		level = level - 1
	end
	key = level > 0 and (area .. level) or area
	self.currentZone = zoneOverrides[GetSubZoneText()] or key	
	self.zoneScale = zoneScalingData[self.currentZone]
end

do
	local a, b
	function mod:Measure(restart)
		local a2, b2 = self:GetUnitPosition("player", true)
		if restart or not a then
			a, b = a2, b2
		else
			local c, d = (a2 - a), (b2 - b)
			print(math.sqrt((c*c)+(d*d)))
			a, b = nil, nil
		end
	end
end

function mod:SetZoom(zoom, zoomChange)
	if zoom then
		targetZoomScale = zoom
	elseif zoomChange then
		targetZoomScale = targetZoomScale + zoomChange
	else
		targetZoomScale = db.zoomLevel
	end
	db.zoomLevel = targetZoomScale
	if targetZoomScale < 20 then
		targetZoomScale = 20
	elseif targetZoomScale > 200 then
		targetZoomScale = 200
	end
end

function mod:Update()
	Point:UpdateAll()
	Edge:UpdateAll()
	self:UpdateFloor()
end

------------------------------------------------------------
-- 3D 斜視的地板：半透明圓盤＋每 10 碼一圈的虛線圈（都照透視畫）
------------------------------------------------------------
do
	local DOTS = 48       -- 每一圈的點數
	local MAXRINGS = 6
	local floorFrame, disc, dots, labels
	local lastKey

	local function Create()
		floorFrame = CreateFrame("Frame", nil, mod.canvas)
		floorFrame:SetFrameStrata("BACKGROUND")
		floorFrame:SetAllPoints(mod.canvas)
		disc = floorFrame:CreateTexture(nil, "BACKGROUND")
		disc:SetTexture([[Interface\GLUES\MODELS\UI_Tauren\gradientCircle]])
		disc:SetBlendMode("BLEND")
		dots, labels = {}, {}
		for ring = 1, MAXRINGS do
			dots[ring] = {}
			for i = 1, DOTS do
				local d = floorFrame:CreateTexture(nil, "ARTWORK")
				d:SetTexture([[Interface\Buttons\WHITE8X8]])
				dots[ring][i] = d
			end
			local fs = floorFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
			labels[ring] = fs
		end
	end

	function mod:UpdateFloor()
		local t = db.tilt
		if not (t and t.enable and db.mode == "hud") then
			if floorFrame then floorFrame:Hide() end
			return
		end
		if not floorFrame then Create() end
		floorFrame:Show()
		local ppy = mod.pixelsPerYard or 1
		local R = db.maxSize
		local key = format("%.3f:%.1f:%.1f:%.2f:%s:%s", ppy, t.angle, t.camDist, t.floorAlpha, tostring(t.floor), tostring(t.rings))
		if key == lastKey then return end
		lastKey = key
		local canvas = mod.canvas
		-- 圓盤：用前後左右四個點的投影框出一個橢圓
		if t.floor then
			local _, yFar = mod:Project(0, R)
			local _, yNear = mod:Project(0, -R)
			local xSide = mod:Project(R, 0)
			disc:ClearAllPoints()
			disc:SetPoint("TOPLEFT", canvas, "CENTER", -xSide * 1.15, yFar)
			disc:SetPoint("BOTTOMRIGHT", canvas, "CENTER", xSide * 1.15, yNear)
			local c = t.floorColor or {0, 0, 0}
			disc:SetVertexColor(c[1], c[2], c[3], t.floorAlpha or 0.35)
			disc:Show()
		else
			disc:Hide()
		end
		-- 距離圈：10、20、30… 碼（超出可視範圍就不畫）
		for ring = 1, MAXRINGS do
			local yards = ring * 10
			local show = t.rings and yards * ppy <= R
			local rpx = yards * ppy
			for i = 1, DOTS do
				local d = dots[ring][i]
				if show then
					local a = (i / DOTS) * 2 * math.pi
					local x, y, p = mod:Project(rpx * math_cos(a), rpx * math_sin(a))
					local s = math.max(1.5, 2.5 * p)
					d:ClearAllPoints()
					d:SetPoint("CENTER", canvas, "CENTER", x, y)
					d:SetWidth(s)
					d:SetHeight(s)
					d:SetVertexColor(0.6, 0.8, 1, 0.45)
					d:Show()
				else
					d:Hide()
				end
			end
			local fs = labels[ring]
			if show then
				local x, y = mod:Project(0, rpx)
				fs:ClearAllPoints()
				fs:SetPoint("BOTTOM", canvas, "CENTER", x, y + 1)
				fs:SetText(yards .. "碼")
				fs:SetTextColor(0.6, 0.8, 1, 0.7)
				fs:Show()
			else
				fs:Hide()
			end
		end
	end

	-- 測試圖案：自己腳下一個轉圈的紅圈，東南西北 15 碼各一個，持續 15 秒
	function mod:TiltTest()
		local x, y = mod:GetUnitPosition("player", true)
		if not x or (x == 0 and y == 0) then
			print("|cff66ccffHudMap3D|r 這裡沒有地圖座標，請到副本或野外再試。")
			return
		end
		mod:PlaceRangeMarkerOnPartyMember("timer", "player", 8, 15, 1, 0.2, 0.2, 0.6):Appear():Rotate(360, 4)
		local cols = { {1, 0.8, 0}, {0.2, 1, 0.3}, {0.3, 0.6, 1}, {1, 0.3, 1} }
		local offs = { {0, 15}, {15, 0}, {0, -15}, {-15, 0} }
		for i = 1, 4 do
			local c = cols[i]
			mod:PlaceRangeMarker("highlight", x + offs[i][1], y + offs[i][2], 5, 15, c[1], c[2], c[3], 0.7):Appear():Rotate(360, 3)
		end
		mod:PlaceRangeMarker("fatring", x, y + 25, 6, 15, 1, 0.1, 0.1, 0.8):Charge(3)
		print("|cff66ccffHudMap3D|r 已放測試圖案（15 秒）。調整角度直到地上的圈看起來平貼在地面。")
	end

	-- 快捷鍵：鏡頭斜一點／正一點
	-- 實際使用的角度：勾「固定角度」時一律用 FIXED_ANGLE
	local FIXED_ANGLE = 25
	function mod:TiltAngle()
		local t = db.tilt
		if not t then return FIXED_ANGLE end
		if t.lock45 ~= false then return FIXED_ANGLE end
		return t.angle or FIXED_ANGLE
	end

	function mod:AdjustTilt(delta)
		if db.tilt.lock45 ~= false then
			print("|cff66ccffHudMap3D|r 目前固定 25 度斜視。要自己調角度，請先在 3D 斜視設定取消「固定 25 度」。")
			return
		end
		db.tilt.angle = math.max(0, math.min(80, (db.tilt.angle or 25) + delta))
		if not db.tilt.enable then db.tilt.enable = true end
		print(format("|cff66ccffHudMap3D|r 3D 斜視角度：%d 度", db.tilt.angle))
	end
	function mod:ToggleTilt()
		db.tilt.enable = not db.tilt.enable
		print("|cff66ccffHudMap3D|r 3D 斜視：" .. (db.tilt.enable and "開" or "關"))
	end
end

function mod:GetMinimapSize()
	return zoomScale -- math.pow(zoomScale, 2)
	-- return minimapSize[indoors and "indoor" or "outdoor"][HudMap3DMinimap:GetZoom()]
end

do
	local function ClipPointToRadius(dx, dy, offset)
		local clipped
		local px, py = 0, 0
		local e = px - dx
		local f = py - dy
		local distance = math_sqrt((e*e)+(f*f)) + offset
		local scaleFactor = 1 - (db.maxSize / distance)
		if distance > db.maxSize then
			dx = dx + (scaleFactor * e)
			dy = dy + (scaleFactor * f)
			clipped = true
		end
		return dx, dy
	end

	local function ClipPointToEdges(dx, dy, offset)
		local nx, ny
		local px, py = 0, 0
		local z2 = db.maxSize
		dx, dy = ClipPointToRadius(dx, dy, offset)
		nx = min(max(dx, px - z2 + offset), px + z2 - offset)
		ny = min(max(dy, py - z2 + offset), py + z2 - offset)
		return nx, ny, nx ~= dx or ny ~= dy
	end

	function mod:GetFacing()
		return GetPlayerFacing()
	end
	
	function mod:LocationToMinimapOffset(x, y, alwaysShow, radiusOffset, pixelOffset)
		mod.pixelsPerYard = db.maxSize / zoomScale
		local px, py = self:GetUnitPosition("player")
		local dx, dy
		local nx, ny
		if db.rotateMap then
			dx = (px - x) * mod.pixelsPerYard
			dy = (py - y) * mod.pixelsPerYard
		else
			dx = (x - px) * mod.pixelsPerYard
			dy = (y - py) * mod.pixelsPerYard
		end
		
		-- Now adjust for rotation
		if db.rotateMap then
			local bearing = GetPlayerFacing()
			local angle = math_atan2(dx, dy)
			local hyp = math.abs(math_sqrt((dx * dx) + (dy * dy)))
			local x, y = math_sin(angle + bearing), math_cos(angle + bearing)
			nx, ny = -x * hyp, -y * hyp
		else
			nx, ny = dx, dy
		end
		
		if alwaysShow then
			local offset = (radiusOffset and radiusOffset * mod.pixelsPerYard) or (pixelOffset and pixelOffset / 2) or 0
			if db.mode == "hud" then
				nx, ny = ClipPointToRadius(nx, ny, offset)
			else	
				nx, ny = ClipPointToEdges(nx, ny, offset)
			end
		end
		mod.lastPersp = 1
		if db.tilt and db.tilt.enable and db.mode == "hud" then
			nx, ny, mod.lastPersp = mod:Project(nx, ny)
		end
		return nx, ny
	end

	------------------------------------------------------------
	-- 3D 斜視：把「俯視的雷達座標」投影成「斜著看的地板」
	--   往前（畫面上方）的東西：變遠 → 縮小、往中間擠；往後的東西變大
	--   圓圈變橢圓（高度 × cos 角度）
	--   回傳 x, y, 透視倍率（標記的大小要乘上這個倍率）
	------------------------------------------------------------
	function mod:Project(nx, ny)
		local t = db.tilt
		local a = math.rad(mod:TiltAngle())
		local cosA, sinA = math_cos(a), math_sin(a)
		local dist = (t.camDist or 25) * (mod.pixelsPerYard or 1)
		local z = dist + ny * sinA
		if z < dist * 0.25 then z = dist * 0.25 end
		local p = dist / z
		return nx * p, ny * cosA * p, p
	end

	function mod:TiltCos()
		if db.tilt and db.tilt.enable and db.mode == "hud" then
			return math_cos(math.rad(mod:TiltAngle()))
		end
		return 1
	end

	function mod:RangeToPixels(range)
		mod.pixelsPerYard = db.maxSize / zoomScale
		return mod.pixelsPerYard * range
	end
end

------------------------------------
-- Data
------------------------------------

minimapSize = {
	indoor = {
		[0] = 290,
		[1] = 230,
		[2] = 175,
		[3] = 119,
		[4] = 79,
		[5] = 49.8,
	},
	outdoor = {
		[0] = 450,
		[1] = 395,
		[2] = 326,
		[3] = 265,
		[4] = 198,
		[5] = 132
	},
}
mod.minimapSize = minimapSize

zoneOverrides = {
	[L["The Frozen Throne"]] = "IcecrownCitadel7"
}

zoneScalingData = setmetatable({
	Arathi = { 3599.99987792969, 2399.99992370605, 1},
	Ogrimmar = { 1402.6044921875, 935.416625976563, 2},
	Undercity = { 959.375030517578, 640.104125976563, 4},
	Barrens = { 10133.3330078125, 6756.24987792969, 5},
	Darnassis = { 1058.33325195313, 705.7294921875, 6},
	AzuremystIsle = { 4070.8330078125, 2714.5830078125, 7},
	UngoroCrater = { 3699.99981689453, 2466.66650390625, 8},
	BurningSteppes = { 2929.16659545898, 1952.08349609375, 9},
	Wetlands = { 4135.41668701172, 2756.25, 10},
	Winterspring = { 7099.99984741211, 4733.33325195313, 11},
	Dustwallow = { 5250.00006103516, 3499.99975585938, 12},
	Darkshore = { 6549.99975585938, 4366.66650390625, 13},
	LochModan = { 2758.33312988281, 1839.5830078125, 14},
	BladesEdgeMountains = { 5424.99975585938, 3616.66638183594, 15},
	Durotar = { 5287.49963378906, 3524.99987792969, 16},
	Silithus = { 3483.333984375, 2322.916015625, 17},
	ShattrathCity = { 1306.25, 870.833374023438, 18},
	Ashenvale = { 5766.66638183594, 3843.74987792969, 19},
	Azeroth = { 40741.181640625, 27149.6875, 20},
	Nagrand = { 5525.0, 3683.33316802979, 21},
	TerokkarForest = { 5399.99975585938, 3600.00006103516, 22},
	EversongWoods = { 4925.0, 3283.3330078125, 23},
	SilvermoonCity = { 1211.45849609375, 806.7705078125, 24},
	Tanaris = { 6899.99952697754, 4600.0, 25},
	Stormwind = { 1737.499958992, 1158.3330078125, 26},
	SwampOfSorrows = { 2293.75, 1529.1669921875, 27},
	EasternPlaguelands = { 4031.25, 2687.49987792969, 28},
	BlastedLands = { 3349.99987792969, 2233.333984375, 29},
	Elwynn = { 3470.83325195313, 2314.5830078125, 30},
	DeadwindPass = { 2499.99993896484, 1666.6669921875, 31},
	DunMorogh = { 4924.99975585938, 3283.33325195313, 32},
	TheExodar = { 1056.7705078125, 704.687744140625, 33},
	Felwood = { 5749.99963378906, 3833.33325195313, 34},
	Silverpine = { 4199.99975585938, 2799.99987792969, 35},
	ThunderBluff = { 1043.74993896484, 695.833312988281, 36},
	Hinterlands = { 3850.0, 2566.66662597656, 37},
	StonetalonMountains = { 4883.33312988281, 3256.24981689453, 38},
	Mulgore = { 5137.49987792969, 3424.99984741211, 39},
	Hellfire = { 5164.5830078125, 3443.74987792969, 40},
	Ironforge = { 790.625061035156, 527.6044921875, 41},
	ThousandNeedles = { 4399.99969482422, 2933.3330078125, 42},
	Stranglethorn = { 6381.24975585938, 4254.166015625, 43},
	Badlands = { 2487.5, 1658.33349609375, 44},
	Teldrassil = { 5091.66650390625, 3393.75, 45},
	Moonglade = { 2308.33325195313, 1539.5830078125, 46},
	ShadowmoonValley = { 5500.0, 3666.66638183594, 47},
	Tirisfal = { 4518.74987792969, 3012.49981689453, 48},
	Aszhara = { 5070.83276367188, 3381.24987792969, 49},
	Redridge = { 2170.83325195313, 1447.916015625, 50},
	BloodmystIsle = { 3262.4990234375, 2174.99993896484, 51},
	WesternPlaguelands = { 4299.99990844727, 2866.66653442383, 52},
	Alterac = { 2799.99993896484, 1866.66665649414, 53},
	Westfall = { 3499.99981689453, 2333.3330078125, 54},
	Duskwood = { 2699.99993896484, 1800.0, 55},
	Netherstorm = { 5574.99967193604, 3716.66674804688, 56},
	Ghostlands = { 3300.0, 2199.99951171875, 57},
	Zangarmarsh = { 5027.08349609375, 3352.08325195313, 58},
	Desolace = { 4495.8330078125, 2997.91656494141, 59},
	Kalimdor = { 36799.810546875, 24533.2001953125, 60},
	SearingGorge = { 2231.24984741211, 1487.49951171875, 61},
	Expansion01 = { 17464.078125, 11642.71875, 62},
	Feralas = { 6949.99975585938, 4633.3330078125, 63},
	Hilsbrad = { 3199.99987792969, 2133.33325195313, 64},
	Sunwell = { 3327.0830078125, 2218.7490234375, 65},
	Northrend = { 17751.3984375, 11834.2650146484, 66},
	BoreanTundra = { 5764.5830078125, 3843.74987792969, 67},
	Dragonblight = { 5608.33312988281, 3739.58337402344, 68},
	GrizzlyHills = { 5249.99987792969, 3499.99987792969, 69},
	HowlingFjord = { 6045.83288574219, 4031.24981689453, 70},
	IcecrownGlacier = { 6270.83331298828, 4181.25, 71},
	SholazarBasin = { 4356.25, 2904.16650390625, 72},
	TheStormPeaks = { 7112.49963378906, 4741.666015625, 73},
	ZulDrak = { 4993.75, 3329.16650390625, 74},
	ScarletEnclave = { 3162.5, 2108.33337402344, 76},
	CrystalsongForest = { 2722.91662597656, 1814.5830078125, 77},
	LakeWintergrasp = { 2974.99987792969, 1983.33325195313, 78},
	StrandoftheAncients = { 1743.74993896484, 1162.49993896484, 79},
	Dalaran = { 0.0, 0.0, 80},
	Naxxramas = { 1856.24975585938, 1237.5, 81},
	Naxxramas1 = { 1093.830078125, 729.219970703125, 82},
	Naxxramas2 = { 1093.830078125, 729.219970703125, 83},
	Naxxramas3 = { 1200.0, 800.0, 84},
	Naxxramas4 = { 1200.330078125, 800.219970703125, 85},
	Naxxramas5 = { 2069.80981445313, 1379.8798828125, 86},
	Naxxramas6 = { 655.93994140625, 437.2900390625, 87},
	TheForgeofSouls = { 11399.9995117188, 7599.99975585938, 88},
	TheForgeofSouls1 = { 1448.09985351563, 965.400390625, 89},
	AlteracValley = { 4237.49987792969, 2824.99987792969, 90},
	WarsongGulch = { 1145.83331298828, 764.583312988281, 91},
	IsleofConquest = { 2650.0, 1766.66658401489, 92},
	TheArgentColiseum = { 2599.99996948242, 1733.33334350586, 93},
	TheArgentColiseum1 = { 369.986186981201, 246.657989501953, 94},
	TheArgentColiseum1 = { 369.986186981201, 246.657989501953, 95},
	TheArgentColiseum2 = { 739.996017456055, 493.330017089844, 96},
	HrothgarsLanding = { 3677.08312988281, 2452.083984375, 97},
	AzjolNerub = { 1072.91664505005, 714.583297729492, 98},
	AzjolNerub1 = { 752.973999023438, 501.983001708984, 99},
	AzjolNerub2 = { 292.973999023438, 195.315979003906, 100},
	AzjolNerub3 = { 367.5, 245.0, 101},
	Ulduar77 = { 3399.99981689453, 2266.66666412354, 102},
	Ulduar771 = { 920.196014404297, 613.466064453125, 103},
	DrakTharonKeep = { 627.083312988281, 418.75, 104},
	DrakTharonKeep1 = { 619.941009521484, 413.293991088867, 105},
	DrakTharonKeep2 = { 619.941009521484, 413.293991088867, 106},
	HallsofReflection = { 12999.9995117188, 8666.66650390625, 107},
	HallsofReflection1 = { 879.02001953125, 586.01953125, 108},
	TheObsidianSanctum = { 1162.49991798401, 775.0, 109},
	HallsofLightning = { 3399.99993896484, 2266.66666412354, 110},
	HallsofLightning1 = { 566.235015869141, 377.489990234375, 111},
	HallsofLightning2 = { 708.237014770508, 472.160034179688, 112},
	IcecrownCitadel = { 12199.9995117188, 8133.3330078125, 113},
	IcecrownCitadel1 = { 1355.47009277344, 903.647033691406, 114},
	IcecrownCitadel2 = { 1067.0, 711.333690643311, 115},
	IcecrownCitadel3 = { 195.469970703125, 130.315002441406, 116},
	IcecrownCitadel4 = { 773.710083007813, 515.810302734375, 117},
	IcecrownCitadel5 = { 1148.73999023438, 765.820068359375, 118},
	IcecrownCitadel6 = { 373.7099609375, 249.1298828125, 119},
	IcecrownCitadel7 = { 293.260009765625, 195.507019042969, 120},
	IcecrownCitadel8 = { 247.929931640625, 165.287994384766, 121},
	VioletHold = { 383.333312988281, 256.25, 122},
	VioletHold1 = { 256.22900390625, 170.820068359375, 123},
	NetherstormArena = { 2270.83319091797, 1514.58337402344, 124},
	CoTStratholme = { 1824.99993896484, 1216.66650390625, 125},
	CoTStratholme1 = { 1125.29998779297, 750.199951171875, 126},
	TheEyeofEternity = { 3399.99981689453, 2266.66666412354, 127},
	TheEyeofEternity1 = { 430.070068359375, 286.713012695313, 128},
	Nexus80 = { 2600.0, 1733.33322143555, 129},
	Nexus801 = { 514.706970214844, 343.138977050781, 130},
	Nexus802 = { 664.706970214844, 443.138977050781, 131},
	Nexus803 = { 514.706970214844, 343.138977050781, 132},
	Nexus804 = { 294.700988769531, 196.463989257813, 133},
	VaultofArchavon = { 2599.99987792969, 1733.33325195313, 134},
	VaultofArchavon1 = { 1398.25500488281, 932.170013427734, 135},
	Ulduar = { 3287.49987792969, 2191.66662597656, 136},
	Ulduar1 = { 669.450988769531, 446.300048828125, 137},
	Ulduar2 = { 1328.46099853516, 885.639892578125, 138},
	Ulduar3 = { 910.5, 607.0, 139},
	Ulduar4 = { 1569.4599609375, 1046.30004882813, 140},
	Ulduar5 = { 619.468994140625, 412.97998046875, 141},
	Dalaran1 = { 830.015014648438, 553.33984375, 142},
	Dalaran2 = { 563.223999023438, 375.48974609375, 143},
	Gundrak = { 1143.74996948242, 762.499877929688, 144},
	Gundrak1 = { 905.033050537109, 603.35009765625, 145},
	TheNexus = { 0.0, 0.0, 146},
	TheNexus1 = { 1101.2809753418, 734.1875, 147},
	PitofSaron = { 1533.33331298828, 1022.91667175293, 148},
	Ahnkahet = { 972.91667175293, 647.916610717773, 149},
	Ahnkahet1 = { 972.41796875, 648.279022216797, 150},
	ArathiBasin = { 1756.24992370605, 1170.83325195313, 151},
	UtgardePinnacle = { 6549.99951171875, 4366.66650390625, 152},
	UtgardePinnacle1 = { 548.936019897461, 365.957015991211, 153},
	UtgardePinnacle2 = { 756.179943084717, 504.119003295898, 154},
	UtgardeKeep = { 0.0, 0.0, 155},
	UtgardeKeep1 = { 734.580993652344, 489.721500396729, 156},
	UtgardeKeep2 = { 481.081008911133, 320.720293045044, 157},
	UtgardeKeep3 = { 736.581008911133, 491.054512023926, 158},
	TheRubySanctum = { 752.083312988281, 502.083251953125, 159},
}, {__index = function(t, k)
	if k then
		error("HudMap3D has no zone data for " .. k .. ". Please report this as a bug.")
		rawset(t, k, false)
	end
	return rawget(t, k)
end })
