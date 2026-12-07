-- 自动查询全局变量
GLOBAL.setmetatable(env, {
    __index = function(t, k)
        return GLOBAL.rawget(GLOBAL, k)
    end
})

if TheNet:IsDedicated() then return end -- 判断

-- 语言检测

local lang = GetModConfigData("lang", true) or "auto"
if lang == "auto" then
    lang = GLOBAL.LanguageTranslator.defaultlang
end

local chinese_languages =
{
    zh = "zh", -- Chinese for Steam
    zhr = "zh", -- Chinese for WeGame
    ch = "zh", -- Chinese mod
    chs = "zh", -- Chinese mod
    sc = "zh", -- simple Chinese
    zht = "zh", -- traditional Chinese for Steam
	tc = "zh", -- traditional Chinese
	cht = "zh", -- Chinese mod
}

if chinese_languages[lang] ~= nil then
    lang = chinese_languages[lang]
else
    lang = "en"
end

modimport("languages/"..lang..".lua") -- 加载翻译文件

local function Import(modulename)
	local f = GLOBAL.kleiloadlua(modulename)
	if f and type(f) == "function" then
        GLOBAL.setfenv(f, GLOBAL)
        return f()
	end
end

modimport("registerrightmousedrag.lua") -- 在模组环境注册通用右键拖动函数

local ping = Import(MODROOT .. "ping.lua")
local myname = TheNet:GetLocalUserName()
local last_say
local function Say(str)
    TheNet:Say(str)
    last_say = GetTime()
end

-- 捕获聊天信息，存在关键词就发送自己的Ping
if not TheNet:GetIsServer() and GetModConfigData("Chat_Command", true) then -- 判断当前机器是不是服务端，非服务端才能执行这个代码，否则崩溃(?)
    local oldNetworking_Say = GLOBAL.Networking_Say
    GLOBAL.Networking_Say = function(guid, userid, name, prefab, message, ...)
        local low_str = string.lower(message or "")
        if low_str == "#所有人宣告ping" or
            low_str == "#@".. myname .. " ping" or
            low_str == STRINGS.LMB .. ' ' .. "#@".. myname .. " ping" or -- 兼容快捷宣告(NoMu)触发的，如果有人想在自定义宣告中触发本模组的指令
            low_str == "#allping"
        then
            if not last_say or GetTime() - last_say > 10 then
                if TheNet:GetPing() <= 2 then
                    Say(string.format(STRINGS.SAYABOUTYOURPING.PING_LOCAL, TheNet:GetPing()))
                elseif TheNet:GetPing() <= 30 then
                    Say(string.format(STRINGS.SAYABOUTYOURPING.PING_LOW, TheNet:GetPing()))
                elseif TheNet:GetPing() <= 50 then
                    Say(string.format(STRINGS.SAYABOUTYOURPING.PING_MEDIUM, TheNet:GetPing()))
                elseif TheNet:GetPing() <= 120 then
                    Say(string.format(STRINGS.SAYABOUTYOURPING.PING_HIGH, TheNet:GetPing()))
                elseif TheNet:GetPing() <= 500 then
                    Say(string.format(STRINGS.SAYABOUTYOURPING.PING_VERY_HIGH, TheNet:GetPing()))
                else
                    Say(string.format(STRINGS.SAYABOUTYOURPING.PING_EXTREME, TheNet:GetPing()))
                end
            end
        end
        return oldNetworking_Say(guid, userid, name, prefab, message, ...)
    end
end

TUNING.SAYABOUTYOURPING_MODCONFIGDATA = {}
TUNING.SAYABOUTYOURPING_MODCONFIGDATA["show_ping_client"] = true -- 其它MOD可通过这个参数判断此MOD是否开启

-- 等待 SetMainCharacter 创建并挂载 Controls 后注册
AddClassPostConstruct("screens/playerhud", function(self)
    local old_SetMainCharacter = self.SetMainCharacter
    self.SetMainCharacter = function(_self, maincharacter, ...)
        old_SetMainCharacter(_self, maincharacter, ...)
        if maincharacter then
            _self.controls.ping = _self.controls.bottom_root:AddChild(ping())
            local widget = _self.controls.ping
            widget.dragbinding = RegisterRightMouseDrag(widget.ping, {
                position = { x = 0.92, y = 0 },
                bounds = function(button)
                    local width, height = button:GetSize()
                    return -width / 2, -height / 2, width / 2, height / 2
                end,
                onsave = function(_, position)
                    TheSim:SetPersistentString("Say_about_your_ping.json", json.encode({ position = position }))
                end,
            })

            if GetModConfigData("remember", true) then
                TheSim:GetPersistentString("Say_about_your_ping.json", function(success, str)
                    if not widget.inst:IsValid() then return end
                    if success and #str > 0 then
                        local data = json.decode(str)
                        if data and data.position then
                            widget.dragbinding:SetPosition(data.position.x, data.position.y)
                        end
                    end
                end)
            end
        end
    end
end)