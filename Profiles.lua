local _, addon = ...
local codec = { maxLength = 65536 }
addon.ProfileCodec = codec

local prefix = "HUDTUNER:1:"

function codec.CleanName(name)
    if type(name) ~= "string" or #name > 96 or name:find("[%c|]") then return end
    local trimmed = name:match("^%s*(.-)%s*$")
    if trimmed ~= "" then return trimmed end
end

function codec.Encode(name, settings)
    local ok, payload = pcall(function()
        local data = C_EncodingUtil.SerializeCBOR({ name = name, settings = settings })
        return prefix .. C_EncodingUtil.EncodeBase64(data)
    end)
    if ok and #payload <= codec.maxLength then return payload end
end

function codec.Decode(code)
    if type(code) ~= "string" or #code > codec.maxLength then return end
    code = code:gsub("%s", "")
    if code:sub(1, #prefix) ~= prefix then return end
    local data = code:sub(#prefix + 1)
    if data == "" or not data:match("^[A-Za-z0-9+/]+=*$") then return end

    local ok, profile = pcall(function()
        return C_EncodingUtil.DeserializeCBOR(C_EncodingUtil.DecodeBase64(data))
    end)
    if not ok or type(profile) ~= "table" or type(profile.settings) ~= "table"
        or type(profile.settings.enabled) ~= "boolean" then return end

    local name = codec.CleanName(profile.name)
    if name then return name, profile.settings end
end
